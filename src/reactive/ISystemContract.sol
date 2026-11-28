// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Minimal interface for the Reactive Network system contract (Omni).
/// @dev Written from the official docs (dev.reactive.network: reactive-contracts,
/// callback-contracts). The on-chain system contract lives at
/// 0x8888888888888888888888888888888888888888; the legacy contract that emits
/// the Cron events lives at 0x0000000000000000000000000000000000fffFfF.
/// This file is our own minimal interface — it does NOT import the
/// Reactive-Network libraries (see README.md "Why no reactive-lib").
interface IPayable {
    receive() external payable;

    /// @notice Outstanding debt of a contract (unpaid reactive txs / callbacks).
    function debt(address _contract) external view returns (uint256);
}

interface IPayer {
    /// @notice Called by the system contract / callback proxy when a fee is due.
    /// Implementations MUST check msg.sender.
    function pay(uint256 amount) external;

    receive() external payable;
}

interface ISubscriptionService is IPayable {
    /// @notice Subscribe to events. Use REACTIVE_IGNORE for a wildcard topic.
    function subscribe(
        uint256 chainId,
        address _contract,
        uint256 topic0,
        uint256 topic1,
        uint256 topic2,
        uint256 topic3
    ) external;

    function unsubscribe(
        uint256 chainId,
        address _contract,
        uint256 topic0,
        uint256 topic1,
        uint256 topic2,
        uint256 topic3
    ) external;
}

interface ISystemContract is ISubscriptionService {
    struct CallbackConfiguration_V_1_0 {
        uint256 chainId;
        address recipient;
        uint64 gasLimit;
        bytes payload;
    }

    /// @notice Request a callback on the destination chain.
    /// The payload's first argument slot MUST be address(0); Reactive overwrites
    /// its first 160 bits with the reactive contract's address so the destination
    /// can authenticate the sender.
    function requestCallbackV_1_0(CallbackConfiguration_V_1_0 calldata config) external;
}
