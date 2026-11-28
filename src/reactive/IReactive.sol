// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Log record delivered to a reactive contract by the system contract.
/// @dev Field order matches the on-chain struct (positional ABI encoding), so
/// this is ABI-compatible with the system contract regardless of field names.
struct LogRecord {
    uint256 chainId;
    address contractAddress;
    uint256 topic0;
    uint256 topic1;
    uint256 topic2;
    uint256 topic3;
    bytes data;
    uint256 blockNumber;
    uint256 opCode;
    uint256 blockHash;
    uint256 txHash;
    uint256 logIndex;
}

interface IReactive {
    /// @notice Entry point for event notifications. Only the system contract may call it.
    function react(LogRecord calldata log) external;
}
