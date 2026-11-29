// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../src/ReactiveEscrowWatcher.sol";
import "../src/ReactiveEscrow.sol";
import "../src/reactive/ReactiveConstants.sol";
import "../src/reactive/IReactive.sol";
import "./mocks/MockSystemContract.sol";

contract ReactiveEscrowWatcherTest is Test {
    MockSystemContract sys;
    ReactiveEscrowWatcher watcher;

    address escrowAddr = makeAddr("escrow");
    address client = makeAddr("client");
    address worker = makeAddr("worker");
    address arbiter = makeAddr("arbiter");
    address token = makeAddr("token");

    uint256 constant AMOUNT = 100e6;
    uint256 constant DEADLINE_HOURS = 72;

    function setUp() public {
        sys = new MockSystemContract();
        watcher = new ReactiveEscrowWatcher(address(sys), address(sys));
    }

    function _log(
        uint256 topic0,
        address contractAddr,
        uint256 topic1,
        uint256 topic2,
        uint256 topic3,
        bytes memory data
    ) internal pure returns (LogRecord memory) {
        return
            LogRecord({
                chainId: ReactiveConstants.BASE_SEPOLIA_CHAIN_ID,
                contractAddress: contractAddr,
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

    function _createdLog(uint256 id, uint256 createdAt) internal view returns (LogRecord memory) {
        bytes memory data = abi.encode(arbiter, token, AMOUNT, DEADLINE_HOURS, createdAt);
        return _log(watcher.TOPIC_ESCROW_CREATED(), escrowAddr, id, uint256(uint160(client)), uint256(uint160(worker)), data);
    }

    function _deliveredLog(uint256 id) internal view returns (LogRecord memory) {
        return _log(watcher.TOPIC_DELIVERED(), escrowAddr, id, uint256(uint160(worker)), 0, "");
    }

    function _votedLog(uint256 id, address voter, bool release) internal view returns (LogRecord memory) {
        return _log(watcher.TOPIC_VOTED(), escrowAddr, id, uint256(uint160(voter)), 0, abi.encode(release));
    }

    function _settledLog(uint256 id, uint8 outcome) internal view returns (LogRecord memory) {
        return _log(watcher.TOPIC_SETTLED(), escrowAddr, id, 0, 0, abi.encode(outcome));
    }

    function _cronLog() internal view returns (LogRecord memory) {
        return
            LogRecord({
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
    }

    /// @notice Read the watcher's tracked flags for an escrow.
    function _tracked(
        uint256 id
    ) internal view returns (bool delivered, bool releaseRequested, bool refundRequested, bool settled) {
        (, , , , , delivered, , , , releaseRequested, refundRequested, settled) = watcher.tracked(id);
    }

    function testConstructorSubscribesCron() public view {
        assertTrue(sys.hasSubscription(block.chainid, address(sys), ReactiveConstants.CRON_TOPIC_1000));
        assertTrue(watcher.cronSubscribed());
    }

    function testSetEscrowSubscribesToEvents() public {
        watcher.setEscrow(escrowAddr);
        assertEq(watcher.escrow(), escrowAddr);
        assertTrue(sys.hasSubscription(ReactiveConstants.BASE_SEPOLIA_CHAIN_ID, escrowAddr, watcher.TOPIC_ESCROW_CREATED()));
        assertTrue(sys.hasSubscription(ReactiveConstants.BASE_SEPOLIA_CHAIN_ID, escrowAddr, watcher.TOPIC_DELIVERED()));
        assertTrue(sys.hasSubscription(ReactiveConstants.BASE_SEPOLIA_CHAIN_ID, escrowAddr, watcher.TOPIC_VOTED()));
        assertTrue(sys.hasSubscription(ReactiveConstants.BASE_SEPOLIA_CHAIN_ID, escrowAddr, watcher.TOPIC_SETTLED()));
    }

    function testSetEscrowOnlyOwner() public {
        address stranger = makeAddr("stranger");
        vm.prank(stranger);
        vm.expectRevert("only owner");
        watcher.setEscrow(escrowAddr);
    }

    function testReactOnlySystem() public {
        LogRecord memory log = _createdLog(0, block.timestamp);
        vm.expectRevert("only system");
        watcher.react(log);
    }

    function testOnCreatedTracksEscrow() public {
        watcher.setEscrow(escrowAddr);
        sys.trigger(address(watcher), _createdLog(0, block.timestamp));
        (bool delivered, bool releaseRequested, bool refundRequested, bool settled) = _tracked(0);
        assertFalse(delivered);
        assertFalse(releaseRequested);
        assertFalse(refundRequested);
        assertFalse(settled);
        assertEq(watcher.openCount(), 1);
    }

    function testReleaseRequestedOnMajorityAfterDelivery() public {
        watcher.setEscrow(escrowAddr);
        sys.trigger(address(watcher), _createdLog(0, block.timestamp));
        sys.trigger(address(watcher), _deliveredLog(0));
        assertEq(sys.callbackCount(), 0); // delivered, but no votes yet
        sys.trigger(address(watcher), _votedLog(0, client, true));
        assertEq(sys.callbackCount(), 0); // 1 vote — not a majority
        sys.trigger(address(watcher), _votedLog(0, worker, true));
        assertEq(sys.callbackCount(), 1); // 2 votes — release requested
        (uint256 chainId, address recipient, uint64 gasLimit, bytes memory payload) = sys.callbacks(0);
        assertEq(chainId, ReactiveConstants.BASE_SEPOLIA_CHAIN_ID);
        assertEq(recipient, escrowAddr);
        assertEq(gasLimit, 500_000);
        assertEq(payload, abi.encodeWithSelector(ReactiveEscrow.release.selector, address(0), uint256(0)));
        // a third vote does NOT request a duplicate callback
        sys.trigger(address(watcher), _votedLog(0, arbiter, true));
        assertEq(sys.callbackCount(), 1);
    }

    function testNoReleaseWithoutDelivery() public {
        watcher.setEscrow(escrowAddr);
        sys.trigger(address(watcher), _createdLog(0, block.timestamp));
        sys.trigger(address(watcher), _votedLog(0, client, true));
        sys.trigger(address(watcher), _votedLog(0, worker, true));
        sys.trigger(address(watcher), _votedLog(0, arbiter, true));
        assertEq(sys.callbackCount(), 0); // majority, but never delivered
    }

    function testCronSweepRefundsOverdue() public {
        watcher.setEscrow(escrowAddr);
        uint256 createdAt = block.timestamp;
        sys.trigger(address(watcher), _createdLog(0, createdAt));
        sys.trigger(address(watcher), _createdLog(1, createdAt));
        // tick before the deadline: nothing
        sys.trigger(address(watcher), _cronLog());
        assertEq(sys.callbackCount(), 0);
        // warp past the deadline and tick: both refunded
        vm.warp(createdAt + 73 hours);
        sys.trigger(address(watcher), _cronLog());
        assertEq(sys.callbackCount(), 2);
        (uint256 chainId, address recipient, uint64 gasLimit, bytes memory payload) = sys.callbacks(0);
        assertEq(chainId, ReactiveConstants.BASE_SEPOLIA_CHAIN_ID);
        assertEq(recipient, escrowAddr);
        assertEq(gasLimit, 500_000);
        assertEq(payload, abi.encodeWithSelector(ReactiveEscrow.refund.selector, address(0), uint256(0)));
        // a second tick does NOT re-request (refundRequested flag)
        sys.trigger(address(watcher), _cronLog());
        assertEq(sys.callbackCount(), 2);
    }

    function testCronSweepSkipsDelivered() public {
        watcher.setEscrow(escrowAddr);
        uint256 createdAt = block.timestamp;
        sys.trigger(address(watcher), _createdLog(0, createdAt));
        sys.trigger(address(watcher), _deliveredLog(0));
        vm.warp(createdAt + 200 hours);
        sys.trigger(address(watcher), _cronLog());
        assertEq(sys.callbackCount(), 0); // delivered -> never auto-refunded
    }

    function testSettledObservedClearsSweep() public {
        watcher.setEscrow(escrowAddr);
        uint256 createdAt = block.timestamp;
        sys.trigger(address(watcher), _createdLog(0, createdAt));
        // simulate the escrow settling (e.g. via manual settle) and the event arriving
        sys.trigger(address(watcher), _settledLog(0, 1)); // Outcome.Released
        (, , , bool settled) = _tracked(0);
        assertTrue(settled);
        vm.warp(createdAt + 200 hours);
        sys.trigger(address(watcher), _cronLog());
        assertEq(sys.callbackCount(), 0); // settled -> skipped
    }

    function testPauseStopsReacting() public {
        watcher.setEscrow(escrowAddr);
        watcher.setPaused(true);
        sys.trigger(address(watcher), _createdLog(0, block.timestamp));
        assertEq(watcher.openCount(), 0); // ignored while paused
        watcher.setPaused(false);
        sys.trigger(address(watcher), _createdLog(0, block.timestamp));
        assertEq(watcher.openCount(), 1);
    }

    function testUnsubscribeResubscribeCron() public {
        watcher.unsubscribeCron();
        assertFalse(watcher.cronSubscribed());
        assertFalse(sys.hasSubscription(block.chainid, address(sys), ReactiveConstants.CRON_TOPIC_1000));
        watcher.subscribeCron();
        assertTrue(watcher.cronSubscribed());
        assertTrue(sys.hasSubscription(block.chainid, address(sys), ReactiveConstants.CRON_TOPIC_1000));
    }

    function testSetCallbackGasLimit() public {
        vm.expectRevert("gas < 100k");
        watcher.setCallbackGasLimit(99_999);
        watcher.setCallbackGasLimit(100_000);
        assertEq(watcher.callbackGasLimit(), 100_000);
    }

    function testRegisterEscrowBackfill() public {
        watcher.setEscrow(escrowAddr);
        uint256 createdAt = block.timestamp;
        watcher.registerEscrow(7, client, worker, arbiter, DEADLINE_HOURS, createdAt, true, true, true, false);
        (bool delivered, bool releaseRequested, , ) = _tracked(7);
        assertTrue(delivered);
        assertFalse(releaseRequested);
        // a vote event arriving later still triggers the release
        sys.trigger(address(watcher), _votedLog(7, arbiter, true));
        assertEq(sys.callbackCount(), 1);
    }

    function testResetRequestFlags() public {
        watcher.setEscrow(escrowAddr);
        sys.trigger(address(watcher), _createdLog(0, block.timestamp));
        sys.trigger(address(watcher), _deliveredLog(0));
        sys.trigger(address(watcher), _votedLog(0, client, true));
        sys.trigger(address(watcher), _votedLog(0, worker, true));
        assertEq(sys.callbackCount(), 1);
        watcher.resetRequestFlags(0);
        // a new vote re-requests the callback (retry path after a failed callback)
        sys.trigger(address(watcher), _votedLog(0, arbiter, true));
        assertEq(sys.callbackCount(), 2);
    }

    function testUnknownEventsIgnored() public {
        watcher.setEscrow(escrowAddr);
        LogRecord memory log = _log(0xdeadbeef, escrowAddr, 0, 0, 0, "");
        sys.trigger(address(watcher), log);
        assertEq(sys.callbackCount(), 0);
        assertEq(watcher.openCount(), 0);
    }
}
