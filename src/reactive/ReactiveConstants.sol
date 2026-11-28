// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Verified constants for Reactive Network (Omni).
/// @dev Sources: dev.reactive.network (reactive-contracts, callback-contracts,
/// Lasna / economy docs). Cron topic0s were independently verified with
/// `cast keccak "CronN(uint256)"` — they are the keccak256 of the Cron event
/// signatures, e.g. Cron1000(uint256) = 0xe20b31294d84... (exact match).
/// The legacy test-lib ships SYNTHETIC cron topics (same 4-byte prefix, wrong
/// suffix) and the legacy system address — do NOT use those values.
library ReactiveConstants {
    /// @notice Omni system contract (subscribe + requestCallback).
    address internal constant SYSTEM = 0x8888888888888888888888888888888888888888;

    /// @notice Legacy system contract — emits the Cron events.
    address internal constant LEGACY_SYSTEM = 0x0000000000000000000000000000000000fffFfF;

    /// @notice Wildcard for subscribe() topic fields (matches any topic).
    uint256 internal constant REACTIVE_IGNORE =
        0xa65f96fc951c35ead38878e0f0b7a3c744a6f5ccc1476b313353ce31712313ad;

    // ---- Chain IDs ----
    uint256 internal constant LASNA_CHAIN_ID = 5318007;
    uint256 internal constant REACTIVE_MAINNET_CHAIN_ID = 1597;
    uint256 internal constant BASE_SEPOLIA_CHAIN_ID = 84532;
    uint256 internal constant UNICHAIN_SEPOLIA_CHAIN_ID = 1301;
    uint256 internal constant ETH_SEPOLIA_CHAIN_ID = 11155111;

    // ---- Cron event topic0s: keccak256("CronN(uint256)") ----
    /// @notice Fires every block (~1s on Lasna).
    uint256 internal constant CRON_TOPIC_1 =
        0xf02d6ea5c22a71cffe930a4523fcb4f129be6c804db50e4202fb4e0b07ccb514;
    /// @notice Fires every 10 blocks (~10s).
    uint256 internal constant CRON_TOPIC_10 =
        0x04463f7c1651e6b9774d7f85c85bb94654e3c46ca79b0c16fb16d4183307b687;
    /// @notice Fires every 100 blocks (~2 min).
    uint256 internal constant CRON_TOPIC_100 =
        0xb49937fb8970e19fd46d48f7e3fb00d659deac0347f79cd7cb542f0fc1503c70;
    /// @notice Fires every 1000 blocks (~17 min).
    uint256 internal constant CRON_TOPIC_1000 =
        0xe20b31294d84c3661ddc8f423abb9c70310d0cf172aa2714ead78029b325e3f4;
    /// @notice Fires every 10000 blocks (~3 hours).
    uint256 internal constant CRON_TOPIC_10000 =
        0xd214e1d84db704ed42d37f538ea9bf71e44ba28bc1cc088b2f5deca654677a56;

    /// @notice Minimum callback gas limit enforced by the system contract.
    uint64 internal constant CALLBACK_GAS_MIN = 100_000;

    // ---- Reactive faucet contracts (send Sepolia ETH -> receive testnet REACT) ----
    /// @notice Max 5 ETH per tx -> 500 REACT. Do NOT send more (excess is lost).
    uint256 internal constant FAUCET_MAX_ETH = 5 ether;
    /// @notice Faucet on Ethereum Sepolia.
    address internal constant FAUCET_SEPOLIA = 0x9b9BB25f1A81078C544C829c5EB7822d747Cf434;
    /// @notice Faucet on Base Sepolia.
    address internal constant FAUCET_BASE_SEPOLIA = 0x2afaFD298b23b62760711756088F75B7409f5967;
}
