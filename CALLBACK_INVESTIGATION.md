# Callback investigation — 29 Nov 2026 (23:43–~01:00 WIB)

## Deployed state (verified 29 Nov 23:43 WIB, start of this run)
- Watcher (Lasna): `0xEeC160Aba2037a762C8E29C231EE85828777bFFe`
- Escrow (Base Sepolia): `0x5FF543fFd9B7a9482E4733Bc76eA6A9709433EE4`
- MockUSDC (Base Sepolia): `0x458fdCaAE9B36F498baDB4E5A271bbfAc18b9454`
- Callback proxy (Base Sepolia): `0x476F44b11F5C942c58f4c8E3d0300E5710743585`
- Deployer: `0x67b4367aB89900688a0340d84625bd2091FC6C09`

## 1. Demo keys
The /tmp demo keys from the deploy run were gone (VM restart wiped /tmp).
Fresh demo wallets created and funded (0.001 Base Sepolia ETH each):
- worker: `0xe6a1Fc4937D2fd6e6b94F798Ce70CF57b9b9A943`
- arbiter: `0x48Ad1047a5C834D85a7440B59C8fCc3Ab2e54198`
- Keys: `keys/worker.json`, `keys/arbiter.json` (chmod 600, gitignored — do NOT commit).

## 2. Why the #0 auto-settle callback failed — ROOT CAUSE: gas limit too low
- Configuration verified correct: `callbackSenderAddress()` == watcher,
  `callbackProxy()` == correct proxy, watcher `paused=false`,
  `callbackGasLimit` was 200,000, topic hashes all match `cast keccak`,
  `release(address,uint256)` selector `0x0357371d` matches the payload in the
  Lasna callback-request log.
- `release()` needs ~71,464 gas (`cast estimate`, from the proxy).
  `settle()` used 66,767 gas on-chain.
- The Base Sepolia callback proxy withholds gas for its own accounting and
  payment settlement before forwarding gas to the recipient: its
  `_extraGas()` = 80,000 and `_gasPriceCoeffPer1000()` = 1100. With a 200,000
  limit, the gas left for `release()` falls below ~71,464, so delivery fails
  with `InsufficientGas` before the method runs (per Reactive docs,
  Debugging page). The proxy emits `CallbackFailure(address,bytes)`
  (topic `0xc8313f69…`) and still charges the fee (~0.00000073 ETH per
  attempt) from the escrow's reserves.
- Evidence: escrow #0's relayer callback and escrow #1's first attempt both
  produced `CallbackFailure` and left the escrow Open. The failed #1 attempt:
  relayer tx `0x15b0d3ac573ee9c0bd6edda80ea6a08d884014271137955a5e583f647732fbc9`
  (block 65244098, 5 blocks after the 2nd vote), status 1, gasUsed 87,947,
  single log = `CallbackFailure`, no `Settled` event.
- Ruled out: wrong selector, wrong sender/proxy, wrong decision state,
  insufficient reserves (escrow had ~0.005 ETH), watcher not tracking
  (tracked(0) was correct, `releaseRequested=true`).

## 3. Fix + PROOF (escrow #1, retry)
- `setCallbackGasLimit(500000)` — Lasna tx
  `0x97222dab1d906e2d6da17740c154584a0c1adef2e4ebe4ef7ad91677b6871f7c`
  (block 9550441). `resetRequestFlags(1)` — Lasna tx
  `0x08a65e06142230be88dfd6d9fe5b66f29ccca940ee7b09d7b2c7bad7a5064af9`.
  Arbiter re-voted true — Base Sepolia tx
  `0x08a95fb35e5d450aff36d9d9e8656df414a5a693509e0655f4ec58bd2684ef7d`
  (block 65247240).
- **Auto-settle SUCCEEDED: callback tx
  `0xca080f45cacecde834a0290bdd60fc32d98339a16c0c05617b91b00df8ff28b3`
  (block 65247243, 3 blocks / ~0.6s after the vote; from relayer
  `0xF9F61C1D3325e2d4aBb55dd9e0Db84F7A0D914B0` to the proxy; gasLimit
  0x7a120 = 500,000; gasUsed 105,694; status 1). Logs: MockUSDC Transfer of
  100,000,000 (100 USDC) escrow -> worker + `Settled(1, Released)`. No
  `CallbackFailure`.** Worker balance is now 100 MockUSDC; escrow #1 status
  Settled / outcome Released; watcher `tracked(1).settled=true`.
- Source default fixed to 500,000 in `src/ReactiveEscrowWatcher.sol`
  (+ doc comment); 3 tests asserting 200k updated; `forge test` 32/32 green.
  Commit `2a31d6f`. The on-chain watcher already runs at 500,000.

## 4. Escrow #1 full tx chain (for the submission)
- createEscrow #1: `0x80bba41640dffe4c5ecc5de9fe9436742d558f92cc38dff3990cb220915f3fc8` (block 65244068)
- submitDeliverable (worker): `0x03844bde37aa86b494ea4f84444de03ed6114babe3357dfe55766140463f43eb` (block 65244076)
- vote true (client): `0x948d0ad3e2f68363a276cc08729079c6f3c6cb39bd02dc0b952bb50d3e100dfe` (block 65244085)
- vote true (worker): `0x01adf47ed731fac924156a02ee214c5b5c8cf36f75521523ded24a631644f672` (block 65244093)
- first callback attempt (200k, FAILED): `0x15b0d3ac…` (block 65244098) — `CallbackFailure`
- set gas limit 500k: `0x97222dab…` (Lasna 9550441); reset flags: `0x08a65e06…` (Lasna 9550447)
- arbiter re-vote: `0x08a95fb35e5d450aff36d9d9e8656df414a5a693509e0655f4ec58bd2684ef7d` (block 65247240)
- **successful auto-settle callback: `0xca080f45cacecde834a0290bdd60fc32d98339a16c0c05617b91b00df8ff28b3` (block 65247243)**

## 5. Refund path (escrow #2) — ✅ PROVEN (auto-callback)
- Created: tx `0x54a622770b01050695c2bb0c8899fec05dec01230558e3361ca5c6023d46369b`
  (block 65247579), 100 MockUSDC, 1h deadline, NO deliver, NO vote.
  createdAt 1795971384 (2026-11-29 16:56:24 UTC / 23:56:24 WIB).
  Deadline: 1795974984 (2026-11-29 17:56:24 UTC / 2026-11-30 00:56:24 WIB).
- Timeline: decision flipped to Refund at 17:57:09 UTC (poll iter 30, ~40s
  after the deadline). Watcher Cron1000 sweep fired `RefundRequested(2)` —
  Lasna tx `0x2b25355e0eecf2519ec4e2e4e9b0b922ba677a75ef6079395cbaf08175cef169`
  (block 9554001, 17:59:29 UTC), callback requested with gasLimit 500,000
  and `refund` selector `0x410085df`.
- **Auto-refund SUCCEEDED: callback tx
  `0xc920b439af690f606c69666e30b2261e84ce1bf5cb53fbadef3e7b0f31d035e8`
  (block 65266514, ~18:00 UTC, ~5 min after the deadline; from relayer
  `0xF9F61C1D…` to the proxy; status 1; gasUsed 107,831). Logs: MockUSDC
  Transfer of 100,000,000 (100 USDC) escrow -> client + `Settled(2,
  Refunded)`. No `CallbackFailure`.** Client balance back to 800 USDC;
  escrow holds 0; watcher `tracked(2).refundRequested=true, settled=true`.

## 6. Final balances (29 Nov ~18:20 UTC, after both callbacks)
- Client (deployer) MockUSDC: 800 (900 - 100 paid to worker in #1; #2's 100 refunded)
- Worker MockUSDC: 100 (from #1 release)
- Escrow MockUSDC: 0 (all settled)
- Proxy reserves (escrow): ~0.004997 ETH (4 callback executions charged ~0.000003 ETH total)
- Watcher lREACT reserves: ~1.70 lREACT
- Deployer: Base Sepolia ~0.01098 ETH, Lasna ~0.8247 lREACT, Sepolia ~0.00244 ETH

## 7. Verdict
**Auto-settle WORKS on both paths.** Root cause of the #0 failure was the
200k callback gas limit (proxy withholds ~80k extraGas + payment budget;
release() needs ~71.5k). Fixed by raising the limit to 500k — no contract
redeploy needed (owner setter on the already-deployed watcher), and the
source default is now 500k. Both the release loop and the Cron refund sweep
are proven end-to-end on-chain with relayer-delivered callbacks.
