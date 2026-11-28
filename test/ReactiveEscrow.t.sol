// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../src/ReactiveEscrow.sol";
import "../src/MockUSDC.sol";
import "./mocks/MockCallbackProxy.sol";

contract ReactiveEscrowTest is Test {
    MockUSDC token;
    MockCallbackProxy proxy;
    ReactiveEscrow escrow;

    address client = makeAddr("client");
    address worker = makeAddr("worker");
    address arbiter = makeAddr("arbiter");
    address watcher = makeAddr("watcher");

    uint256 constant AMOUNT = 100e6; // 100 MockUSDC (6 decimals)
    uint256 constant DEADLINE_HOURS = 72;

    function setUp() public {
        token = new MockUSDC();
        proxy = new MockCallbackProxy();
        escrow = new ReactiveEscrow(address(proxy), watcher);
        token.mint(client, 1000e6);
        vm.deal(address(escrow), 1 ether); // for coverDebt / pay tests
    }

    function _createEscrow() internal returns (uint256 id) {
        vm.prank(client);
        token.approve(address(escrow), AMOUNT);
        vm.prank(client);
        id = escrow.createEscrow(worker, arbiter, address(token), AMOUNT, DEADLINE_HOURS);
    }

    function _deliverAndVoteRelease(uint256 id) internal {
        vm.prank(worker);
        escrow.submitDeliverable(id);
        vm.prank(client);
        escrow.vote(id, true);
        vm.prank(worker);
        escrow.vote(id, true);
    }

    function testCreateEscrow() public {
        vm.prank(client);
        token.approve(address(escrow), AMOUNT);
        vm.prank(client);
        uint256 id = escrow.createEscrow(worker, arbiter, address(token), AMOUNT, DEADLINE_HOURS);
        assertEq(id, 0);
        assertEq(token.balanceOf(address(escrow)), AMOUNT);
        assertEq(token.balanceOf(client), 900e6);
        assertEq(escrow.nextId(), 1);
        (address c, address w, address a, , uint256 amt, uint256 dl, , , , , , , , , , ) = escrow.escrows(id);
        assertEq(c, client);
        assertEq(w, worker);
        assertEq(a, arbiter);
        assertEq(amt, AMOUNT);
        assertEq(dl, DEADLINE_HOURS);
    }

    function testCreateEscrowReverts() public {
        vm.prank(client);
        token.approve(address(escrow), AMOUNT);
        vm.prank(client);
        vm.expectRevert("zero amount");
        escrow.createEscrow(worker, arbiter, address(token), 0, DEADLINE_HOURS);
        vm.prank(client);
        vm.expectRevert("deadline 1-255h");
        escrow.createEscrow(worker, arbiter, address(token), AMOUNT, 0);
        vm.prank(client);
        vm.expectRevert("deadline 1-255h");
        escrow.createEscrow(worker, arbiter, address(token), AMOUNT, 256);
        vm.prank(client);
        vm.expectRevert("zero address");
        escrow.createEscrow(address(0), arbiter, address(token), AMOUNT, DEADLINE_HOURS);
    }

    function testSubmitDeliverable() public {
        uint256 id = _createEscrow();
        vm.prank(client);
        vm.expectRevert("only worker");
        escrow.submitDeliverable(id);
        vm.prank(worker);
        escrow.submitDeliverable(id);
        vm.prank(worker);
        vm.expectRevert("already delivered");
        escrow.submitDeliverable(id);
    }

    function testVote() public {
        uint256 id = _createEscrow();
        address stranger = makeAddr("stranger");
        vm.prank(stranger);
        vm.expectRevert("not a party");
        escrow.vote(id, true);
        vm.prank(client);
        escrow.vote(id, true);
        vm.prank(client);
        escrow.vote(id, false); // a vote can be changed before settlement
        vm.prank(worker);
        escrow.vote(id, true);
        vm.prank(arbiter);
        escrow.vote(id, false);
        assertEq(uint8(escrow.decision(id)), uint8(ReactiveEscrow.Decision.Pending));
    }

    function testDecisionFuzz(bool cVote, bool wVote, bool aVote, bool deliver, uint256 hoursElapsed) public {
        hoursElapsed = bound(hoursElapsed, 0, 500);
        uint256 id = _createEscrow();
        if (deliver) {
            vm.prank(worker);
            escrow.submitDeliverable(id);
        }
        vm.prank(client);
        escrow.vote(id, cVote);
        vm.prank(worker);
        escrow.vote(id, wVote);
        vm.prank(arbiter);
        escrow.vote(id, aVote);
        vm.warp(block.timestamp + hoursElapsed * 1 hours);
        uint256 releaseVotes = (cVote ? 1 : 0) + (wVote ? 1 : 0) + (aVote ? 1 : 0);
        ReactiveEscrow.Decision expected;
        if (releaseVotes >= 2 && deliver) expected = ReactiveEscrow.Decision.Release;
        else if (hoursElapsed >= DEADLINE_HOURS && !deliver) expected = ReactiveEscrow.Decision.Refund;
        else expected = ReactiveEscrow.Decision.Pending;
        assertEq(uint8(escrow.decision(id)), uint8(expected));
    }

    function testReleaseViaCallback() public {
        uint256 id = _createEscrow();
        _deliverAndVoteRelease(id);
        // only the proxy may call release
        vm.expectRevert("only callback proxy");
        escrow.release(watcher, id);
        // proxy + wrong sender reverts
        vm.prank(address(proxy));
        vm.expectRevert("only callback sender");
        escrow.release(makeAddr("notwatcher"), id);
        // proxy + correct sender releases to the worker
        uint256 before = token.balanceOf(worker);
        vm.prank(address(proxy));
        escrow.release(watcher, id);
        assertEq(token.balanceOf(worker), before + AMOUNT);
        assertEq(token.balanceOf(address(escrow)), 0);
        // cannot settle twice
        vm.prank(address(proxy));
        vm.expectRevert("not open");
        escrow.release(watcher, id);
    }

    function testRefundViaCallback() public {
        uint256 id = _createEscrow();
        vm.warp(block.timestamp + 73 hours);
        // release is not the decision -> "decision mismatch"
        vm.prank(address(proxy));
        vm.expectRevert("decision mismatch");
        escrow.release(watcher, id);
        uint256 before = token.balanceOf(client);
        vm.prank(address(proxy));
        escrow.refund(watcher, id);
        assertEq(token.balanceOf(client), before + AMOUNT);
    }

    function testManualSettleRelease() public {
        uint256 id = _createEscrow();
        _deliverAndVoteRelease(id);
        // anyone can call settle (here: a stranger) — funds only go where the rule says
        address stranger = makeAddr("stranger");
        uint256 before = token.balanceOf(worker);
        vm.prank(stranger);
        escrow.settle(id);
        assertEq(token.balanceOf(worker), before + AMOUNT);
    }

    function testManualSettleRefund() public {
        uint256 id = _createEscrow();
        vm.warp(block.timestamp + 73 hours);
        address stranger = makeAddr("stranger");
        uint256 before = token.balanceOf(client);
        vm.prank(stranger);
        escrow.settle(id);
        assertEq(token.balanceOf(client), before + AMOUNT);
    }

    function testManualSettleRevertsWhenPending() public {
        uint256 id = _createEscrow();
        vm.expectRevert("still pending");
        escrow.settle(id);
    }

    function testElapsedHours() public {
        uint256 id = _createEscrow();
        assertEq(escrow.elapsedHours(id), 0);
        vm.warp(block.timestamp + 50 hours);
        assertEq(escrow.elapsedHours(id), 50);
    }

    function testCoverDebt() public {
        proxy.setDebt(address(escrow), 0.1 ether);
        uint256 proxyBefore = address(proxy).balance;
        escrow.coverDebt();
        assertEq(address(proxy).balance, proxyBefore + 0.1 ether);
    }

    function testPayOnlyVendor() public {
        vm.expectRevert("authorized sender only");
        escrow.pay(0.1 ether);
        vm.prank(address(proxy));
        uint256 proxyBefore = address(proxy).balance;
        escrow.pay(0.1 ether);
        assertEq(address(proxy).balance, proxyBefore + 0.1 ether);
    }
}
