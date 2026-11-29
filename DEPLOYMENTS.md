# ReactiveEscrow — deployment runbook (testnet only)

Deployer (testnet-only, NOT the survival wallet): `0x67b4367aB89900688a0340d84625bd2091FC6C09`
Key: `~/.reactive-deployer.json` (chmod 600). Never print it. Load it like this (no echo):
```bash
export KEY=$(python3 -c "import json;print(json.load(open('/home/hatch/.reactive-deployer.json'))['data'][0]['private_key'])")
export PATH="$HOME/.foundry/bin:$PATH"
```

## 0. Preconditions (funding) — CURRENTLY BLOCKED, see §6

- Base Sepolia ETH in the deployer (need ~0.01 ETH: 2 deploys + demo txs + callback-proxy deposit).
- lREACT on Lasna in the deployer (need ~10–50 lREACT: watcher deploy + setEscrow + watcher funding).

## 1. Get lREACT (after Base Sepolia ETH arrives)

Send ≤ 0.5 Base Sepolia ETH to the Reactive faucet contract → 50 lREACT (1 ETH = 100 lREACT).
Never send more than 5 ETH in one tx (excess is lost).
```bash
cast send 0x2afaFD298b23b62760711756088F75B7409f5967 \
  --rpc-url https://sepolia.base.org --private-key $KEY \
  "request(address)" 0x67b4367aB89900688a0340d84625bd2091FC6C09 --value 0.5ether
# lREACT lands on Lasna at the same address. Verify:
cast balance 0x67b4367aB89900688a0340d84625bd2091FC6C09 --rpc-url https://lasna-rpc.rnk.dev/
```

## 2. Deploy

```bash
cd ~/workspace/makefun/reactive-omni
# 2a. Watcher on Lasna (chain 5318007)
forge script script/Deploy.s.sol:DeployWatcher \
  --rpc-url https://lasna-rpc.rnk.dev/ --broadcast --private-key $KEY
# → note ReactiveEscrowWatcher address as $WATCHER

# 2b. MockUSDC on Base Sepolia (chain 84532)
forge script script/Deploy.s.sol:DeployMockUSDC \
  --rpc-url https://sepolia.base.org --broadcast --private-key $KEY
# → note MockUSDC address as $TOKEN

# 2c. Escrow on Base Sepolia (callback proxy 0x476F44b11F5C942c58f4c8E3d0300E5710743585 — code verified on-chain)
CALLBACK_PROXY=0x476F44b11F5C942c58f4c8E3d0300E5710743585 WATCHER=$WATCHER TOKEN=$TOKEN \
  forge script script/Deploy.s.sol:DeployEscrow \
  --rpc-url https://sepolia.base.org --broadcast --private-key $KEY
# → note ReactiveEscrow address as $ESCROW

# 2d. Point the watcher at the escrow (Lasna)
WATCHER=$WATCHER ESCROW=$ESCROW \
  forge script script/Deploy.s.sol:SetEscrow \
  --rpc-url https://lasna-rpc.rnk.dev/ --broadcast --private-key $KEY
```

## 3. Fund

```bash
# 3a. Fund the watcher with lREACT on Lasna (it pays for its reactive txs; Cron1000 bills ~17 min/tick).
# Use depositTo() on the Lasna system contract (documented, most reliable — settles debt first,
# then adds reserves). A plain lREACT transfer to the watcher also works (raises its own balance).
cast send 0x8888888888888888888888888888888888888888 --rpc-url https://lasna-rpc.rnk.dev/ --private-key $KEY \
  "depositTo(address)" $WATCHER --value 20ether
# Verify reserves: cast call 0x8888888888888888888888888888888888888888 "reserves(address)" $WATCHER --rpc-url https://lasna-rpc.rnk.dev/

# 3b. Fund the escrow via the callback proxy depositTo() with Base Sepolia ETH
# (the proxy pays for the release()/refund() callbacks). Exact depositTo signature:
# check the proxy ABI first — depositTo(address) payable is the documented pattern.
cast send 0x476F44b11F5C942c58f4c8E3d0300E5710743585 \
  --rpc-url https://sepolia.base.org --private-key $KEY \
  "depositTo(address)" $ESCROW --value 0.005ether
```

## 4. Verify the full loop on-chain (collect tx hashes for the submission)

```bash
# Mint + approve + create escrow #0 (client=worker=arbiter=deployer for the demo is fine;
# better demo: use 3 distinct addresses — the deployer can play all three roles).
cast send $TOKEN --rpc-url https://sepolia.base.org --private-key $KEY "mint(address,uint256)" $DEPLOYER 1000000000
cast send $TOKEN --rpc-url https://sepolia.base.org --private-key $KEY "approve(address,uint256)" $ESCROW 1000000000
cast send $ESCROW --rpc-url https://sepolia.base.org --private-key $KEY \
  "createEscrow(address,address,address,uint256,uint256)" $WORKER $ARBITER $TOKEN 100000000 24
cast send $ESCROW --rpc-url https://sepolia.base.org --private-key $KEY "submitDeliverable(uint256)" 0
cast send $ESCROW --rpc-url https://sepolia.base.org --private-key $KEY "vote(uint256,bool)" 0 true
# (second release vote from another party) → watcher requests callback → release() executes on Base Sepolia.
# Watch: Lasna explorer (watcher ReleaseRequested event + reactive tx) and BaseScan (callback tx + Settled event).
# Refund path: create escrow #1 with a 1h deadline, do NOT deliver, wait past deadline,
# Cron1000 (~17 min) sweeps it → refund() callback. Or call settle(1) manually as the fallback demo.
```

## 5. Frontend + video

- Frontend: `frontend/` (index.html + config.js + app.js). Fill `config.js` with the deployed
  addresses, then serve (`python3 -m http.server` in `frontend/`) and open in a browser with
  MetaMask on Base Sepolia. Demo flow: mint → create → deliver → vote ×2 → auto-release
  (watch the Lasna + BaseScan links) → refund path.
- Video: < 3 min, screen-record the frontend driving the full loop (create → deliver → vote →
  release via callback, plus the refund path), with the tx hashes visible. Record with
  ffmpeg + Xvfb + headless Chromium on this VM, or via a browser task.

## 6. Funding blocker (status 29 Nov 2026, ~18:40 WIB)

Deployer has 0 Base Sepolia ETH and 0 Lasna lREACT. Verified: the pk910 Sepolia PoW faucet
is funded (~14.7 ETH) and its status API answers, but its claim flow needs HTTP POSTs
(`getSession` → PoW → `claim`) and the POST was stopped by an approval gate that timed out
— it must be approved or done in a browser. QuickNode's Base Sepolia faucet requires a
small mainnet ETH balance on the claiming wallet (deployer has 0) — blocked. Alchemy
needs 0.001 mainnet ETH + activity — blocked. Remaining routes for the parent:
(a) approve/retry the headless pk910 PoW claim for the deployer address, or
(b) run a cloud-browser faucet claim (thirdweb Base Sepolia faucet — wallet connect, no
mainnet-balance check; or Google Cloud Sepolia faucet — Google sign-in, then send Sepolia
ETH to the Reactive faucet contract for lREACT and bridge to Base Sepolia for gas).
Once the deployer has ~0.01 Base Sepolia ETH, run §1–§4 above — everything else is ready.

## 8. Callback gas — CRITICAL FIX (29 Nov 2026, verified on-chain)

**The default `callbackGasLimit` of 200,000 is TOO LOW and silently breaks
auto-settle.** The Base Sepolia callback proxy withholds gas for its own
accounting/payment settlement (its `_extraGas()` is 80,000 plus a payment
budget) before forwarding gas to the recipient, and `release()` alone needs
~71,464 gas (measured with `cast estimate`). With a 200k limit the delivery
failed with `InsufficientGas` BEFORE `release()` ran: the proxy emitted
`CallbackFailure` (topic `0xc8313f69…`) and still charged the fee (~0.00000073
ETH per attempt) from the escrow's reserves. The watcher still showed
`releaseRequested=true`, so it never retried on its own.

**Evidence (29 Nov 2026):**
- Escrow #0: watcher fired `ReleaseRequested` (Lasna tx
  `0x705813a2…`), relayer delivered a callback, proxy emitted
  `CallbackFailure`, escrow stayed Open — finished via manual `settle()`
  (`0x537d39d0…`, 66,767 gas).
- Escrow #1, first attempt (200k): same — relayer tx
  `0x15b0d3ac…` (block 65244098, 5 blocks after the 2nd vote),
  `CallbackFailure`, escrow stayed Open.
- **Fix:** `setCallbackGasLimit(500000)` on the watcher (Lasna tx
  `0x97222dab…`), `resetRequestFlags(1)` (`0x08a65e06…`), arbiter re-voted
  (`0x08a95fb3…`). The relayer delivered the callback 3 blocks later and
  **escrow #1 auto-settled: callback tx
  `0xca080f45cacecde834a0290bdd60fc32d98339a16c0c05617b91b00df8ff28b3`
  (block 65247243, 105,694 gas), Transfer of 100 MockUSDC to the worker +
  `Settled(1, Released)` — NO `CallbackFailure`.**
- The source default is now 500,000 (`src/ReactiveEscrowWatcher.sol`) and
  the 3 tests asserting 200k were updated; `forge test` is 32/32 green.
- The on-chain watcher already runs at 500,000 — no redeploy needed.
- If a callback ever fails again, diagnose with the proxy's `CallbackFailure`
  event and the fee parameters (`_extraGas()`, `_gasPriceCoeffPer1000()` on
  the proxy); `resetRequestFlags(id)` + a fresh vote re-triggers a request.

## 9. Submission (DoraHacks — parent's job, needs a browser)

- Event: Reactive Omni Buildathon — https://dorahacks.io/hackathon/reactive-omni-buildathon/detail
- Track: **Set It and Forget It**. Deadline: **6 Dec 2026 03:00 WIB** (5 Dec 20:00 UTC).
- Include: public repo link, deployed addresses (Lasna watcher + Base Sepolia escrow + MockUSDC),
  tx hashes of the full loop (origin event → callback), demo video < 3 min.
- Repo must be public on GitHub by submission (user authorized a GitHub account with
  mybini27@gmail.com if needed). Current repo is local-only at ~/workspace/makefun/reactive-omni/
  (commit 0f6d902); push it to GitHub before submitting.
