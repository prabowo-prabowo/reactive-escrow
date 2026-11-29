// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./reactive/AbstractReactive.sol";
import "./reactive/ISystemContract.sol";
import "./reactive/IReactive.sol";
import "./reactive/ReactiveConstants.sol";
import "./ReactiveEscrow.sol";

/// @title ReactiveEscrowWatcher — reactive contract (Lasna)
/// @notice Watches ReactiveEscrow on Base Sepolia. On Delivered / Voted it
/// re-evaluates the release rule; on each Cron1000 tick (~17 min) it sweeps
/// open escrows past deadline without delivery. When a decision is reached it
/// requests a callback to the escrow's release() / refund().
/// @dev Deploy order (per docs): watcher first, then the escrow with the
/// watcher address, then setEscrow(). The Cron1000 subscription is created in
/// the constructor (the legacy contract is a fixed address); escrow-event
/// subscriptions are created in setEscrow().
/// The watcher never holds user funds — it only tracks event-derived state and
/// requests callbacks. It needs a testnet REACT balance to pay for its own
/// reactive txs (see README / faucet).
/// Event topic0s (keccak256 of the event signatures — verified with cast):
///   EscrowCreated(uint256,address,address,address,address,uint256,uint256,uint256)
///   Delivered(uint256,address)
///   Voted(uint256,address,bool)
///   Settled(uint256,uint8)   (enum Outcome is uint8 in the signature)
contract ReactiveEscrowWatcher is AbstractReactive {
    uint256 public constant TOPIC_ESCROW_CREATED =
        0x8fa9a8e008d0660af03c7144460d4b27b4de83b4572a42d5e35c61d40814e806;
    uint256 public constant TOPIC_DELIVERED =
        0x9d8742de7f296be98449d09f24fc03df2faccaa4d84bf7456f4f6429caa53b52;
    uint256 public constant TOPIC_VOTED =
        0xf2913dbe661ee2acc4a046d8fbcdc792373bda34c41c6086484b5345e5785e5f;
    uint256 public constant TOPIC_SETTLED =
        0xf39b12dab1e296d5c5311ee414744ffe9fd484ce1958152953a2e1cdf427c8f1;

    address public escrow;
    bool public paused;
    bool public cronSubscribed;
    /// @notice Callback gas for release()/refund(). MUST be >= 500_000.
    /// @dev 200_000 (the original default) is NOT enough: the Base Sepolia
    /// callback proxy withholds ~80k extraGas + a payment-settlement budget
    /// from the limit before forwarding gas to the recipient, and release()
    /// alone needs ~71.5k gas. With a 200k limit the delivery failed with
    /// InsufficientGas (proxy emitted CallbackFailure, fee still charged)
    /// on BOTH escrow #0 and escrow #1 (verified 29 Nov 2026). 500k works:
    /// escrow #1 auto-settled via callback tx 0xca080f45... (105,694 gas used).
    uint256 public callbackGasLimit = 500_000;

    struct Tracked {
        address client;
        address worker;
        address arbiter;
        uint256 deadlineHours;
        uint256 createdAt;
        bool delivered;
        bool clientVote;
        bool workerVote;
        bool arbiterVote;
        bool releaseRequested;
        bool refundRequested;
        bool settled;
    }

    mapping(uint256 => Tracked) public tracked;
    uint256[] public openIds;

    event EscrowSet(address indexed escrow);
    event TrackedEscrow(uint256 indexed id);
    event ReleaseRequested(uint256 indexed id);
    event RefundRequested(uint256 indexed id);
    event SettledObserved(uint256 indexed id, ReactiveEscrow.Outcome outcome);
    event Paused(bool paused);
    event CallbackGasLimitSet(uint256 gasLimit);

    constructor(address system_, address legacySystem_) AbstractReactive(system_, legacySystem_) {
        _subscribeCron();
    }

    /// @notice Point the watcher at the escrow and subscribe to its events.
    /// @dev Callable again to re-point (re-subscribes; the old subscription is
    /// left in place — the system contract dedupes identical subscriptions).
    function setEscrow(address escrow_) external onlyOwner {
        require(escrow_ != address(0), "zero escrow");
        escrow = escrow_;
        system.subscribe(
            ReactiveConstants.BASE_SEPOLIA_CHAIN_ID,
            escrow_,
            TOPIC_ESCROW_CREATED,
            ReactiveConstants.REACTIVE_IGNORE,
            ReactiveConstants.REACTIVE_IGNORE,
            ReactiveConstants.REACTIVE_IGNORE
        );
        system.subscribe(
            ReactiveConstants.BASE_SEPOLIA_CHAIN_ID,
            escrow_,
            TOPIC_DELIVERED,
            ReactiveConstants.REACTIVE_IGNORE,
            ReactiveConstants.REACTIVE_IGNORE,
            ReactiveConstants.REACTIVE_IGNORE
        );
        system.subscribe(
            ReactiveConstants.BASE_SEPOLIA_CHAIN_ID,
            escrow_,
            TOPIC_VOTED,
            ReactiveConstants.REACTIVE_IGNORE,
            ReactiveConstants.REACTIVE_IGNORE,
            ReactiveConstants.REACTIVE_IGNORE
        );
        system.subscribe(
            ReactiveConstants.BASE_SEPOLIA_CHAIN_ID,
            escrow_,
            TOPIC_SETTLED,
            ReactiveConstants.REACTIVE_IGNORE,
            ReactiveConstants.REACTIVE_IGNORE,
            ReactiveConstants.REACTIVE_IGNORE
        );
        emit EscrowSet(escrow_);
    }

    /// @notice Manually register an escrow's current state (backfill if the
    /// EscrowCreated event was missed). Read the values from escrow.escrows(id).
    function registerEscrow(
        uint256 id,
        address client,
        address worker,
        address arbiter,
        uint256 deadlineHours,
        uint256 createdAt,
        bool delivered,
        bool clientVote,
        bool workerVote,
        bool arbiterVote
    ) external onlyOwner {
        Tracked storage t = tracked[id];
        t.client = client;
        t.worker = worker;
        t.arbiter = arbiter;
        t.deadlineHours = deadlineHours;
        t.createdAt = createdAt;
        t.delivered = delivered;
        t.clientVote = clientVote;
        t.workerVote = workerVote;
        t.arbiterVote = arbiterVote;
        openIds.push(id);
        emit TrackedEscrow(id);
    }

    /// @notice Pause / resume reacting (no new callbacks while paused).
    function setPaused(bool p) external onlyOwner {
        paused = p;
        emit Paused(p);
    }

    /// @notice Callback gas for release()/refund() (min 100_000 per docs).
    function setCallbackGasLimit(uint256 gasLimit) external onlyOwner {
        require(gasLimit >= ReactiveConstants.CALLBACK_GAS_MIN, "gas < 100k");
        callbackGasLimit = gasLimit;
        emit CallbackGasLimitSet(gasLimit);
    }

    /// @notice Stop the Cron1000 billing (unsubscribe). Re-enable with subscribeCron().
    function unsubscribeCron() external onlyOwner {
        _unsubscribeCron();
    }

    /// @notice Re-subscribe to Cron1000 after unsubscribeCron().
    function subscribeCron() external onlyOwner {
        _subscribeCron();
    }

    /// @notice Clear a stuck request flag so a failed callback can be retried
    /// (the next Delivered/Voted event or Cron1000 tick will re-request it).
    function resetRequestFlags(uint256 id) external onlyOwner {
        tracked[id].releaseRequested = false;
        tracked[id].refundRequested = false;
    }

    function _subscribeCron() internal {
        legacySystem.subscribe(
            block.chainid,
            address(legacySystem),
            ReactiveConstants.CRON_TOPIC_1000,
            ReactiveConstants.REACTIVE_IGNORE,
            ReactiveConstants.REACTIVE_IGNORE,
            ReactiveConstants.REACTIVE_IGNORE
        );
        cronSubscribed = true;
    }

    function _unsubscribeCron() internal {
        legacySystem.unsubscribe(
            block.chainid,
            address(legacySystem),
            ReactiveConstants.CRON_TOPIC_1000,
            ReactiveConstants.REACTIVE_IGNORE,
            ReactiveConstants.REACTIVE_IGNORE,
            ReactiveConstants.REACTIVE_IGNORE
        );
        cronSubscribed = false;
    }

    /// @notice System contract entry point. Only the system contract may call it.
    function react(LogRecord calldata log) external override onlySystem {
        if (paused) return;
        if (log.topic0 == ReactiveConstants.CRON_TOPIC_1000) {
            _sweep();
            return;
        }
        if (log.contractAddress != escrow) return;
        if (log.topic0 == TOPIC_ESCROW_CREATED) {
            _onCreated(log);
        } else if (log.topic0 == TOPIC_DELIVERED) {
            _onDelivered(log);
        } else if (log.topic0 == TOPIC_VOTED) {
            _onVoted(log);
        } else if (log.topic0 == TOPIC_SETTLED) {
            _onSettled(log);
        }
    }

    function _onCreated(LogRecord calldata log) internal {
        uint256 id = log.topic1;
        // topic2 = client, topic3 = worker (both indexed).
        // data = abi.encode(arbiter, token, amount, deadlineHours, createdAt).
        (address arbiter, , , uint256 deadlineHours, uint256 createdAt) = abi.decode(
            log.data,
            (address, address, uint256, uint256, uint256)
        );
        Tracked storage t = tracked[id];
        t.client = address(uint160(log.topic2));
        t.worker = address(uint160(log.topic3));
        t.arbiter = arbiter;
        t.deadlineHours = deadlineHours;
        t.createdAt = createdAt;
        openIds.push(id);
        emit TrackedEscrow(id);
    }

    function _onDelivered(LogRecord calldata log) internal {
        uint256 id = log.topic1;
        tracked[id].delivered = true;
        _maybeRelease(id);
    }

    function _onVoted(LogRecord calldata log) internal {
        uint256 id = log.topic1;
        address voter = address(uint160(log.topic2));
        bool release = abi.decode(log.data, (bool));
        Tracked storage t = tracked[id];
        if (voter == t.client) t.clientVote = release;
        else if (voter == t.worker) t.workerVote = release;
        else if (voter == t.arbiter) t.arbiterVote = release;
        _maybeRelease(id);
    }

    function _onSettled(LogRecord calldata log) internal {
        uint256 id = log.topic1;
        Tracked storage t = tracked[id];
        t.settled = true;
        ReactiveEscrow.Outcome outcome = ReactiveEscrow.Outcome(uint8(abi.decode(log.data, (uint8))));
        emit SettledObserved(id, outcome);
    }

    /// @notice On a Cron1000 tick, refund every open escrow past deadline without delivery.
    function _sweep() internal {
        for (uint256 i = 0; i < openIds.length; i++) {
            uint256 id = openIds[i];
            Tracked storage t = tracked[id];
            if (t.settled || t.refundRequested || t.delivered) continue;
            if (t.createdAt == 0) continue; // never tracked (should not happen)
            if (block.timestamp >= t.createdAt + t.deadlineHours * 1 hours) {
                t.refundRequested = true;
                _requestCallback(id, ReactiveEscrow.refund.selector);
                emit RefundRequested(id);
            }
        }
    }

    /// @notice After a delivery / vote, release if 2-of-3 votes say release.
    function _maybeRelease(uint256 id) internal {
        Tracked storage t = tracked[id];
        if (t.settled || t.releaseRequested || !t.delivered) return;
        uint256 releaseVotes = (t.clientVote ? 1 : 0) + (t.workerVote ? 1 : 0) + (t.arbiterVote ? 1 : 0);
        if (releaseVotes >= 2) {
            t.releaseRequested = true;
            _requestCallback(id, ReactiveEscrow.release.selector);
            emit ReleaseRequested(id);
        }
    }

    /// @notice Build the callback payload. The first arg slot is address(0);
    /// Reactive overwrites its first 160 bits with this contract's address.
    function _requestCallback(uint256 id, bytes4 selector) internal {
        bytes memory payload = abi.encodeWithSelector(selector, address(0), id);
        system.requestCallbackV_1_0(
            ISystemContract.CallbackConfiguration_V_1_0({
                chainId: ReactiveConstants.BASE_SEPOLIA_CHAIN_ID,
                recipient: escrow,
                gasLimit: uint64(callbackGasLimit),
                payload: payload
            })
        );
    }

    /// @notice Number of escrows ever tracked (openIds is append-only; settled ones are skipped).
    function openCount() external view returns (uint256) {
        return openIds.length;
    }
}
