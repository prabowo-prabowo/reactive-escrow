// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../src/ReactiveEscrow.sol";
import "../src/ReactiveEscrowWatcher.sol";
import "../src/MockUSDC.sol";
import "../src/reactive/ReactiveConstants.sol";
import "../src/reactive/IReactive.sol";
import "./mocks/MockSystemContract.sol";
import "./mocks/MockCallbackProxy.sol";

/// @notice End-to-end loop with mocks standing in for the real system contract
/// and callback proxy:
///   escrow event -> system delivers log -> watcher requests callback
///   -> proxy delivers payload (with Reactive's sender overwrite simulated)
///   -> escrow settles -> Settled event -> watcher marks it settled.
contract ReactiveEscrowIntegrationTest is Test {
    MockUSDC token;
    MockCallbackProxy proxy;
    MockSystemContract sys;
    ReactiveEscrow escrow;
    ReactiveEscrowWatcher watcher;

    address client = makeAddr("client");
    address worker = makeAddr("worker");
    address arbiter = makeAddr("arbiter");

    uint256 constant AMOUNT = 100e6;
    uint256 constant DEADLINE_HOURS = 72;

    function setUp() public {
        token = new MockUSDC();
        proxy = new MockCallbackProxy();
        sys = new MockSystemContract();
        watcher = new ReactiveEscrowWatcher(address(sys), address(sys));
        escrow = new ReactiveEscrow(address(proxy), address(watcher));
        watcher.setEscrow(address(escrow));
        token.mint(client, 1000e6);
    }

    function _log(
        uint256 topic0,
        uint256 topic1,
        uint256 topic2,
        uint256 topic3,
        bytes memory data
    ) internal view returns (LogRecord memory) {
        return
            LogRecord({
                chainId: ReactiveConstants.BASE_SEPOLIA_CHAIN_ID,
                contractAddress: address(escrow),
                topic0: topic0,
                topic1: topic1,
                topic2: topic2,
                topic3: topic3,
                data: data,
                blockNumber: 1,
                opCode: 0,
                blockHash: 0,
                txHash: 0,
                logIndex: 0
            });
    }

    function _deliverLog(LogRecord memory log) internal {
        sys.trigger(address(watcher), log);
    }

    /// @notice Simulate Reactive overwriting the payload's first arg slot with
    /// the watcher address, then the proxy executing the callback.
    function _executeCallback(uint256 index) internal returns (bool) {
        (, address recipient, , bytes memory payload) = sys.callbacks(index);
        bytes4 selector = bytes4(payload);
        // decode the escrow id from the payload's second arg slot
        (, uint256 id) = abi.decode(_argsSlice(payload), (address, uint256));
        bytes memory finalPayload = abi.encodeWithSelector(selector, address(watcher), id);
        return proxy.deliver(recipient, finalPayload);
    }

    /// @notice The ABI-encoded args after the 4-byte selector.
    function _argsSlice(bytes memory payload) internal pure returns (bytes memory) {
        bytes memory args = new bytes(payload.length - 4);
        for (uint256 i = 0; i < args.length; i++) {
            args[i] = payload[i + 4];
        }
        return args;
    }

    function testFullLoopRelease() public {
        // 1. client creates the escrow (real on-chain call)
        uint256 createdAt = block.timestamp;
        vm.prank(client);
        token.approve(address(escrow), AMOUNT);
        vm.prank(client);
        uint256 id = escrow.createEscrow(worker, arbiter, address(token), AMOUNT, DEADLINE_HOURS);

        // 2. system delivers EscrowCreated -> watcher tracks it
        _deliverLog(
            _log(
                watcher.TOPIC_ESCROW_CREATED(),
                id,
                uint256(uint160(client)),
                uint256(uint160(worker)),
                abi.encode(arbiter, address(token), AMOUNT, DEADLINE_HOURS, createdAt)
            )
        );
        assertEq(watcher.openCount(), 1);

        // 3. worker delivers; system delivers Delivered -> watcher marks it
        vm.prank(worker);
        escrow.submitDeliverable(id);
        _deliverLog(_log(watcher.TOPIC_DELIVERED(), id, uint256(uint160(worker)), 0, ""));
        assertEq(sys.callbackCount(), 0);

        // 4. client + worker vote release; system delivers Voted -> watcher requests the callback
        vm.prank(client);
        escrow.vote(id, true);
        _deliverLog(_log(watcher.TOPIC_VOTED(), id, uint256(uint160(client)), 0, abi.encode(true)));
        vm.prank(worker);
        escrow.vote(id, true);
        _deliverLog(_log(watcher.TOPIC_VOTED(), id, uint256(uint160(worker)), 0, abi.encode(true)));
        assertEq(sys.callbackCount(), 1);

        // 5. the callback is requested with the placeholder sender address(0)
        (, address recipient, uint64 gasLimit, bytes memory payload) = sys.callbacks(0);
        assertEq(recipient, address(escrow));
        assertEq(gasLimit, 200_000);
        assertEq(payload, abi.encodeWithSelector(ReactiveEscrow.release.selector, address(0), id));

        // 6. proxy executes it (sender overwritten with the watcher address) -> worker is paid
        uint256 before = token.balanceOf(worker);
        assertTrue(_executeCallback(0));
        assertEq(token.balanceOf(worker), before + AMOUNT);
        assertEq(token.balanceOf(address(escrow)), 0);

        // 7. system delivers Settled -> watcher marks it settled
        _deliverLog(_log(watcher.TOPIC_SETTLED(), id, 0, 0, abi.encode(uint8(1)))); // Outcome.Released
        (, , , bool settled) = _tracked(id);
        assertTrue(settled);
    }

    function testFullLoopRefund() public {
        uint256 createdAt = block.timestamp;
        vm.prank(client);
        token.approve(address(escrow), AMOUNT);
        vm.prank(client);
        uint256 id = escrow.createEscrow(worker, arbiter, address(token), AMOUNT, DEADLINE_HOURS);
        _deliverLog(
            _log(
                watcher.TOPIC_ESCROW_CREATED(),
                id,
                uint256(uint160(client)),
                uint256(uint160(worker)),
                abi.encode(arbiter, address(token), AMOUNT, DEADLINE_HOURS, createdAt)
            )
        );
        // no delivery; warp past the deadline; a Cron1000 tick triggers the refund
        vm.warp(createdAt + 73 hours);
        LogRecord memory cron = LogRecord({
            chainId: block.chainid,
            contractAddress: address(sys),
            topic0: ReactiveConstants.CRON_TOPIC_1000,
            topic1: 0,
            topic2: 0,
            topic3: 0,
            data: abi.encode(uint256(1000)),
            blockNumber: 1000,
            opCode: 0,
            blockHash: 0,
            txHash: 0,
            logIndex: 0
        });
        sys.trigger(address(watcher), cron);
        assertEq(sys.callbackCount(), 1);
        (, , , bytes memory payload) = sys.callbacks(0);
        assertEq(payload, abi.encodeWithSelector(ReactiveEscrow.refund.selector, address(0), id));
        uint256 before = token.balanceOf(client);
        assertTrue(_executeCallback(0));
        assertEq(token.balanceOf(client), before + AMOUNT);
    }

    function testManualSettleFallbackWithoutWatcher() public {
        // The escrow is fully usable even if the reactive path is down:
        // anyone can settle once the decision rule says so.
        vm.prank(client);
        token.approve(address(escrow), AMOUNT);
        vm.prank(client);
        uint256 id = escrow.createEscrow(worker, arbiter, address(token), AMOUNT, DEADLINE_HOURS);
        vm.prank(worker);
        escrow.submitDeliverable(id);
        vm.prank(client);
        escrow.vote(id, true);
        vm.prank(arbiter);
        escrow.vote(id, true);
        uint256 before = token.balanceOf(worker);
        escrow.settle(id);
        assertEq(token.balanceOf(worker), before + AMOUNT);
    }

    function _tracked(
        uint256 id
    ) internal view returns (bool delivered, bool releaseRequested, bool refundRequested, bool settled) {
        (, , , , , delivered, , , , releaseRequested, refundRequested, settled) = watcher.tracked(id);
    }
}
