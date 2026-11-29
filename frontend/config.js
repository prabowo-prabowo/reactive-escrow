// ReactiveEscrow frontend config.
// Fill in the deployed addresses after deployment (see DEPLOYMENTS.md).
// Chain IDs: Base Sepolia 84532, Lasna 5318007.
window.REACTIVE_ESCROW_CONFIG = {
  baseSepolia: {
    chainId: 84532,
    chainIdHex: "0x14a34",
    rpcUrl: "https://sepolia.base.org",
    explorer: "https://sepolia.basescan.org",
    escrow: "0x5FF543fFd9B7a9482E4733Bc76eA6A9709433EE4",    // ReactiveEscrow address (Base Sepolia) — fill after deploy
    mockUsdc: "0x458fdCaAE9B36F498baDB4E5A271bbfAc18b9454",  // MockUSDC address (Base Sepolia) — fill after deploy
    callbackProxy: "0x476F44b11F5C942c58f4c8E3d0300E5710743585",
  },
  lasna: {
    chainId: 5318007,
    rpcUrl: "https://lasna-rpc.rnk.dev/",
    explorer: "https://lasna.reactscan.net",
    watcher: "0xEeC160Aba2037a762C8E29C231EE85828777bFFe",   // ReactiveEscrowWatcher address (Lasna) — fill after deploy
    systemContract: "0x8888888888888888888888888888888888888888",
  },
};

// Minimal human-readable ABIs (ethers v6).
window.REACTIVE_ESCROW_ABI = [
  "function createEscrow(address worker, address arbiter, address token, uint256 amount, uint256 deadlineHours) returns (uint256)",
  "function submitDeliverable(uint256 id)",
  "function vote(uint256 id, bool releaseVote)",
  "function settle(uint256 id)",
  "function decision(uint256 id) view returns (uint8)",
  "function elapsedHours(uint256 id) view returns (uint256)",
  "function nextId() view returns (uint256)",
  "function escrows(uint256) view returns (address client, address worker, address arbiter, address token, uint256 amount, uint256 deadlineHours, uint256 createdAt, bool delivered, bool clientVote, bool workerVote, bool arbiterVote, bool clientVoted, bool workerVoted, bool arbiterVoted, uint8 status, uint8 outcome)",
  "event EscrowCreated(uint256 indexed id, address indexed client, address indexed worker, address arbiter, address token, uint256 amount, uint256 deadlineHours, uint256 createdAt)",
  "event Delivered(uint256 indexed id, address indexed worker)",
  "event Voted(uint256 indexed id, address indexed voter, bool release)",
  "event Settled(uint256 indexed id, uint8 outcome)",
];

window.MOCK_USDC_ABI = [
  "function mint(address to, uint256 amount)",
  "function approve(address spender, uint256 amount) returns (bool)",
  "function balanceOf(address) view returns (uint256)",
  "function allowance(address,address) view returns (uint256)",
  "function decimals() view returns (uint8)",
  "function symbol() view returns (string)",
];

window.WATCHER_ABI = [
  "function escrow() view returns (address)",
  "function paused() view returns (bool)",
  "function cronSubscribed() view returns (bool)",
  "function callbackGasLimit() view returns (uint256)",
  "function openCount() view returns (uint256)",
  "function tracked(uint256) view returns (address client, address worker, address arbiter, uint256 deadlineHours, uint256 createdAt, bool delivered, bool clientVote, bool workerVote, bool arbiterVote, bool releaseRequested, bool refundRequested, bool settled)",
];
