// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./reactive/AbstractCallback.sol";
import "./IERC20.sol";

/// @title ReactiveEscrow — auto-settling escrow (destination contract, Base Sepolia)
/// @notice A client locks ERC20 (demo: MockUSDC) for a worker. The worker submits
/// a deliverable; client / worker / arbiter vote release-or-refund; a Reactive
/// watcher (on Lasna) settles it automatically via callback. A permissionless
/// manual settle() is the fallback if the reactive path ever fails.
/// @dev Decision rule (reused from TapeEscrow, proven by exhaustive verification):
///   RELEASE = majority(votes) AND delivered
///   REFUND  = elapsedHours >= deadlineHours AND NOT delivered
///   otherwise PENDING.
/// Votes are booleans: true = vote to release, false = vote to refund.
/// An un-cast vote counts as false (refund), so release needs 2 of 3 explicit
/// release votes. Deadlines use TIMESTAMPS (Base Sepolia has 200ms blocks —
/// never block counts).
contract ReactiveEscrow is AbstractCallback {
    enum Status {
        Open,
        Settled
    }
    enum Outcome {
        None,
        Released,
        Refunded
    }
    enum Decision {
        Pending,
        Release,
        Refund
    }

    struct Escrow {
        address client;
        address worker;
        address arbiter;
        address token;
        uint256 amount;
        uint256 deadlineHours;
        uint256 createdAt;
        bool delivered;
        bool clientVote;
        bool workerVote;
        bool arbiterVote;
        bool clientVoted;
        bool workerVoted;
        bool arbiterVoted;
        Status status;
        Outcome outcome;
    }

    uint256 public nextId;
    mapping(uint256 => Escrow) public escrows;

    event EscrowCreated(
        uint256 indexed id,
        address indexed client,
        address indexed worker,
        address arbiter,
        address token,
        uint256 amount,
        uint256 deadlineHours,
        uint256 createdAt
    );
    event Delivered(uint256 indexed id, address indexed worker);
    event Voted(uint256 indexed id, address indexed voter, bool release);
    event Settled(uint256 indexed id, Outcome outcome);

    constructor(address callbackProxy_, address callbackSender_) AbstractCallback(callbackProxy_, callbackSender_) {}

    /// @notice Client locks `amount` of `token` for `worker`. Deadline in hours (1-255).
    function createEscrow(
        address worker,
        address arbiter,
        address token,
        uint256 amount,
        uint256 deadlineHours
    ) external returns (uint256 id) {
        require(worker != address(0) && arbiter != address(0) && token != address(0), "zero address");
        require(amount > 0, "zero amount");
        require(deadlineHours >= 1 && deadlineHours <= 255, "deadline 1-255h");
        require(IERC20(token).transferFrom(msg.sender, address(this), amount), "transferFrom failed");
        id = nextId++;
        Escrow storage e = escrows[id];
        e.client = msg.sender;
        e.worker = worker;
        e.arbiter = arbiter;
        e.token = token;
        e.amount = amount;
        e.deadlineHours = deadlineHours;
        e.createdAt = block.timestamp;
        e.status = Status.Open;
        emit EscrowCreated(id, msg.sender, worker, arbiter, token, amount, deadlineHours, block.timestamp);
    }

    /// @notice Worker submits the deliverable. Once only.
    function submitDeliverable(uint256 id) external {
        Escrow storage e = escrows[id];
        require(e.status == Status.Open, "not open");
        require(msg.sender == e.worker, "only worker");
        require(!e.delivered, "already delivered");
        e.delivered = true;
        emit Delivered(id, msg.sender);
    }

    /// @notice Client / worker / arbiter vote release (true) or refund (false).
    /// A vote can be changed any time before settlement.
    function vote(uint256 id, bool releaseVote) external {
        Escrow storage e = escrows[id];
        require(e.status == Status.Open, "not open");
        if (msg.sender == e.client) {
            e.clientVote = releaseVote;
            e.clientVoted = true;
        } else if (msg.sender == e.worker) {
            e.workerVote = releaseVote;
            e.workerVoted = true;
        } else if (msg.sender == e.arbiter) {
            e.arbiterVote = releaseVote;
            e.arbiterVoted = true;
        } else {
            revert("not a party");
        }
        emit Voted(id, msg.sender, releaseVote);
    }

    /// @notice Callback entry: release funds to the worker. Called by the callback proxy.
    /// @param sender The reactive contract address (filled in by Reactive from the
    /// payload's first slot — see ReactiveEscrowWatcher).
    function release(address sender, uint256 id) external onlyServiceProvider onlyCallbackSender(sender) {
        _settle(id, Decision.Release);
    }

    /// @notice Callback entry: refund funds to the client. Called by the callback proxy.
    function refund(address sender, uint256 id) external onlyServiceProvider onlyCallbackSender(sender) {
        _settle(id, Decision.Refund);
    }

    /// @notice Permissionless manual fallback: settles if the decision rule says so.
    /// Anyone can call it — the funds can only go where the rule says.
    function settle(uint256 id) external {
        Decision d = decision(id);
        require(d != Decision.Pending, "still pending");
        _settle(id, d);
    }

    function _settle(uint256 id, Decision expected) internal {
        Escrow storage e = escrows[id];
        require(e.status == Status.Open, "not open");
        Decision d = decision(id);
        require(d == expected, "decision mismatch");
        e.status = Status.Settled;
        if (d == Decision.Release) {
            e.outcome = Outcome.Released;
            require(IERC20(e.token).transfer(e.worker, e.amount), "payout failed");
        } else {
            e.outcome = Outcome.Refunded;
            require(IERC20(e.token).transfer(e.client, e.amount), "refund failed");
        }
        emit Settled(id, e.outcome);
    }

    /// @notice The decision rule, as a view (also used by settle()).
    function decision(uint256 id) public view returns (Decision) {
        Escrow storage e = escrows[id];
        if (e.status != Status.Open) return Decision.Pending;
        uint256 elapsed = (block.timestamp - e.createdAt) / 1 hours;
        uint256 releaseVotes = (e.clientVote ? 1 : 0) + (e.workerVote ? 1 : 0) + (e.arbiterVote ? 1 : 0);
        bool majorityRelease = releaseVotes >= 2;
        if (majorityRelease && e.delivered) return Decision.Release;
        if (elapsed >= e.deadlineHours && !e.delivered) return Decision.Refund;
        return Decision.Pending;
    }

    /// @notice Whole hours elapsed since creation (saturates naturally via uint division).
    function elapsedHours(uint256 id) external view returns (uint256) {
        Escrow storage e = escrows[id];
        return (block.timestamp - e.createdAt) / 1 hours;
    }
}
