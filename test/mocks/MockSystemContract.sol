// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "../../src/reactive/ISystemContract.sol";
import "../../src/reactive/IReactive.sol";

/// @notice Test-only mock of the Reactive system contract (Omni interface).
/// Records subscribe / unsubscribe / requestCallback calls and can invoke
/// react() on a reactive contract, simulating the system contract's delivery.
/// @dev Used as BOTH the system contract and the legacy (cron) contract in
/// tests — the watcher is constructed with this mock for both addresses.
contract MockSystemContract is ISystemContract {
    struct Subscription {
        uint256 chainId;
        address _contract;
        uint256 topic0;
        uint256 topic1;
        uint256 topic2;
        uint256 topic3;
    }

    struct CallbackRequest {
        uint256 chainId;
        address recipient;
        uint64 gasLimit;
        bytes payload;
    }

    Subscription[] public subscriptions;
    CallbackRequest[] public callbacks;
    mapping(address => uint256) public debts;

    receive() external payable override {}

    function debt(address _contract) external view override returns (uint256) {
        return debts[_contract];
    }

    function setDebt(address _contract, uint256 amount) external {
        debts[_contract] = amount;
    }

    function subscribe(
        uint256 chainId,
        address _contract,
        uint256 topic0,
        uint256 topic1,
        uint256 topic2,
        uint256 topic3
    ) external override {
        subscriptions.push(Subscription(chainId, _contract, topic0, topic1, topic2, topic3));
    }

    function unsubscribe(
        uint256 chainId,
        address _contract,
        uint256 topic0,
        uint256 topic1,
        uint256 topic2,
        uint256 topic3
    ) external override {
        for (uint256 i = 0; i < subscriptions.length; i++) {
            Subscription storage s = subscriptions[i];
            if (
                s.chainId == chainId &&
                s._contract == _contract &&
                s.topic0 == topic0 &&
                s.topic1 == topic1 &&
                s.topic2 == topic2 &&
                s.topic3 == topic3
            ) {
                subscriptions[i] = subscriptions[subscriptions.length - 1];
                subscriptions.pop();
                return;
            }
        }
    }

    function requestCallbackV_1_0(CallbackConfiguration_V_1_0 calldata config) external override {
        callbacks.push(CallbackRequest(config.chainId, config.recipient, config.gasLimit, config.payload));
    }

    function subscriptionCount() external view returns (uint256) {
        return subscriptions.length;
    }

    function callbackCount() external view returns (uint256) {
        return callbacks.length;
    }

    function hasSubscription(
        uint256 chainId,
        address _contract,
        uint256 topic0
    ) external view returns (bool) {
        for (uint256 i = 0; i < subscriptions.length; i++) {
            Subscription storage s = subscriptions[i];
            if (s.chainId == chainId && s._contract == _contract && s.topic0 == topic0) return true;
        }
        return false;
    }

    /// @notice Deliver a log record to a reactive contract, as the system would.
    /// msg.sender inside react() will be this mock (the "system contract").
    function trigger(address reactive, LogRecord calldata log) external {
        IReactive(reactive).react(log);
    }
}
