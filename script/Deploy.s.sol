// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import "../src/ReactiveEscrow.sol";
import "../src/ReactiveEscrowWatcher.sol";
import "../src/MockUSDC.sol";
import "../src/reactive/ReactiveConstants.sol";

/// @notice Deploy the watcher on Lasna (chain 5318007).
/// @dev Run with: forge script script/Deploy.s.sol:DeployWatcher --rpc-url <lasna-rpc>
///      --broadcast --private-key <key>  (key is the operator's; never stored here)
/// Fund the watcher with testnet REACT afterwards (see README "Deploy").
contract DeployWatcher is Script {
    function run() external {
        vm.startBroadcast();
        ReactiveEscrowWatcher watcher = new ReactiveEscrowWatcher(
            ReactiveConstants.SYSTEM,
            ReactiveConstants.LEGACY_SYSTEM
        );
        vm.stopBroadcast();
        console2.log("ReactiveEscrowWatcher:", address(watcher));
    }
}

/// @notice Deploy MockUSDC on Base Sepolia (chain 84532) for the demo.
contract DeployMockUSDC is Script {
    function run() external {
        vm.startBroadcast();
        MockUSDC usdc = new MockUSDC();
        vm.stopBroadcast();
        console2.log("MockUSDC:", address(usdc));
    }
}

/// @notice Deploy the escrow on Base Sepolia (chain 84532).
/// @dev Requires env vars (read at deploy time, never committed):
///   CALLBACK_PROXY — Base Sepolia callback proxy address (dev.reactive.network,
///                    "Origins & Destinations" page)
///   WATCHER        — the deployed ReactiveEscrowWatcher address (Lasna)
///   TOKEN          — ERC20 token for the demo (MockUSDC address)
/// Run with: forge script script/Deploy.s.sol:DeployEscrow --rpc-url <base-sepolia-rpc>
///      --broadcast --private-key <key>
contract DeployEscrow is Script {
    function run() external {
        address callbackProxy = vm.envAddress("CALLBACK_PROXY");
        address watcher = vm.envAddress("WATCHER");
        vm.startBroadcast();
        ReactiveEscrow escrow = new ReactiveEscrow(callbackProxy, watcher);
        vm.stopBroadcast();
        console2.log("ReactiveEscrow:", address(escrow));
        console2.log("token (pass to createEscrow):", vm.envAddress("TOKEN"));
    }
}

/// @notice Point the watcher at the escrow (Lasna). Run after DeployEscrow.
contract SetEscrow is Script {
    function run() external {
        address watcher = vm.envAddress("WATCHER");
        address escrow = vm.envAddress("ESCROW");
        vm.startBroadcast();
        ReactiveEscrowWatcher(payable(watcher)).setEscrow(escrow);
        vm.stopBroadcast();
        console2.log("watcher", watcher, "now watches escrow", escrow);
    }
}
