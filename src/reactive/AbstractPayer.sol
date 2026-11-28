// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./ISystemContract.sol";

/// @notice Shared payment/ownership base for reactive and callback contracts.
/// @dev Own implementation of the documented IPayer pattern: the vendor
/// (system contract, or callback proxy for destination contracts) collects
/// fees by calling pay(); anyone can trigger coverDebt() to settle the
/// outstanding debt from this contract's native-token balance. A contract in
/// debt receives no reactive txs / callbacks until the debt is covered.
abstract contract AbstractPayer is IPayer {
    IPayable internal immutable vendor;
    address public owner;
    mapping(address => bool) internal authorizedSenders;

    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    constructor(address vendor_) {
        require(vendor_ != address(0), "zero vendor");
        vendor = IPayable(payable(vendor_));
        owner = msg.sender;
        authorizedSenders[vendor_] = true;
        emit OwnershipTransferred(address(0), msg.sender);
    }

    modifier onlyOwner() {
        require(msg.sender == owner, "only owner");
        _;
    }

    receive() external payable virtual {}

    /// @notice Called by the vendor when a fee is due. Pays msg.sender (the vendor).
    function pay(uint256 amount) external virtual {
        require(authorizedSenders[msg.sender], "authorized sender only");
        _send(payable(msg.sender), amount);
    }

    /// @notice Pay off the outstanding debt to the vendor from this balance.
    function coverDebt() external virtual {
        uint256 amount = vendor.debt(address(this));
        _send(payable(address(vendor)), amount);
    }

    function _send(address payable to, uint256 amount) internal {
        require(address(this).balance >= amount, "insufficient funds");
        if (amount > 0) {
            (bool ok, ) = to.call{value: amount}("");
            require(ok, "transfer failed");
        }
    }

    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "zero owner");
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }

    /// @notice Reclaim native tokens (e.g. excess REACT / ETH). Owner only.
    function withdraw(address to, uint256 amount) external onlyOwner {
        _send(payable(to), amount);
    }
}
