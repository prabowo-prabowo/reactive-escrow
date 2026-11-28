// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./AbstractPayer.sol";
import "./ISystemContract.sol";

/// @notice Minimal base for Omni callback (destination) contracts.
/// @dev Own implementation of the documented pattern. The contract is funded
/// in the destination chain's native token via the callback proxy (the vendor).
/// Entry points are callable only by the proxy, and the reactive sender is
/// authenticated from the payload's first slot (see onlyCallbackSender).
abstract contract AbstractCallback is AbstractPayer {
    address internal immutable callbackSender;

    constructor(address callbackProxy_, address callbackSender_) AbstractPayer(callbackProxy_) {
        require(callbackSender_ != address(0), "zero callback sender");
        callbackSender = callbackSender_;
    }

    /// @notice Only the callback proxy (the service provider on this chain).
    modifier onlyServiceProvider() {
        require(msg.sender == address(vendor), "only callback proxy");
        _;
    }

    /// @notice The reactive contract address, delivered in the payload's first slot.
    modifier onlyCallbackSender(address sender) {
        require(sender == callbackSender, "only callback sender");
        _;
    }

    /// @notice The callback proxy address (the vendor).
    function callbackProxy() external view returns (address) {
        return address(vendor);
    }

    /// @notice The reactive contract allowed to trigger this contract.
    function callbackSenderAddress() external view returns (address) {
        return callbackSender;
    }
}
