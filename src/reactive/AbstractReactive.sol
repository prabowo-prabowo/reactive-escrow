// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./AbstractPayer.sol";
import "./ISystemContract.sol";
import "./IReactive.sol";

/// @notice Minimal base for Omni reactive contracts.
/// @dev Own implementation of the documented pattern. The system / legacy
/// addresses are constructor args so tests can inject mocks; deploy with the
/// real addresses (ReactiveConstants.SYSTEM / LEGACY_SYSTEM).
/// The vendor (for pay/coverDebt) is the system contract.
abstract contract AbstractReactive is AbstractPayer, IReactive {
    ISystemContract internal immutable system;
    ISystemContract internal immutable legacySystem;

    constructor(address system_, address legacySystem_) AbstractPayer(system_) {
        require(system_ != address(0) && legacySystem_ != address(0), "zero address");
        system = ISystemContract(payable(system_));
        legacySystem = ISystemContract(payable(legacySystem_));
    }

    modifier onlySystem() {
        require(msg.sender == address(system), "only system");
        _;
    }
}
