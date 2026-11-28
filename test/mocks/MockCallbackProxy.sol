// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Test-only mock of the Reactive callback proxy on the destination chain.
/// Forwards a recorded callback payload to the recipient (simulating the
/// service provider executing the callback) and accepts funding via depositTo.
/// @dev The real proxy overwrites the payload's first arg slot with the reactive
/// contract's address before delivering; tests build that final payload
/// explicitly (see the integration test).
contract MockCallbackProxy {
    mapping(address => uint256) public debts;

    event CallbackDelivered(address indexed recipient, bytes payload, bool success);

    receive() external payable {}

    function debt(address _contract) external view returns (uint256) {
        return debts[_contract];
    }

    function setDebt(address _contract, uint256 amount) external {
        debts[_contract] = amount;
    }

    /// @notice Fund a callback contract (mirrors the real proxy's depositTo).
    function depositTo(address _contract) external payable {
        // Funds are held by the proxy and credited to _contract on the real
        // network; the mock just accepts the ETH.
        _contract;
    }

    /// @notice Execute a callback payload on the recipient. Returns success.
    function deliver(address recipient, bytes calldata payload) external returns (bool) {
        (bool ok, ) = recipient.call(payload);
        emit CallbackDelivered(recipient, payload, ok);
        return ok;
    }
}
