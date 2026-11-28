# ReactiveEscrow — Reactive Omni Buildathon

Auto-settling escrow, powered by Reactive Network (Omni). Track: **Set It and Forget It**
($2,000 first prize). Submission deadline: **5 Dec 2026 20:00 UTC = 6 Dec 03:00 WIB**.

A client locks ERC20 (demo: MockUSDC) for a worker. The worker submits a deliverable;
client / worker / arbiter vote release-or-refund. A reactive contract on Lasna watches the
escrow on Base Sepolia and settles it automatically — release when 2-of-3 votes say release
after delivery, refund when the deadline passes without delivery. A permissionless manual
`settle()` is the fallback if the reactive path ever fails.

## Verified rules (from DoraHacks + dev.reactive.network, checked 28 Nov 2026)

| Item | Verified fact |
|---|---|
| Prize | **$5,500 in REACT total.** Every Second Counts $2,000 + $250 runner-up; Set It and Forget It $2,000 + $250 runner-up; Reactive Meets AI $1,000. Denominated in USD, paid in REACT. |
| Deadline | **5 Dec 2026 20:00 UTC = 6 Dec 03:00 WIB** (event 2026-11-04 → 2026-12-05). |
| Tracks | **THREE** (the brief named two): (1) Every Second Counts — time-sensitive DeFi on Unichain Sepolia and/or Base Sepolia, Lasna in the middle; (2) Set It and Forget It — personal automations, any chain Reactive supports; (3) Reactive Meets AI — a neural network must be part of the running system. |
| Submission | Public repo link + deployed contract addresses + a few tx hashes showing the full loop (origin event → callback) + demo video < 3 min. |
| Ground rules | Repos public + open-source by submission; everything built during the event (prior work only as a dependency, not the submission); **Base Sepolia has 200ms blocks → use timestamps, not block counts, for timers/deadlines.** |
| Judging | 1–5 on four equally weighted criteria: **Execution** (must show reactive txs + callbacks on-chain; entries without them are not scored further), Integration, Usefulness, Craft. Judged by the Reactive team. |
| Networks | Every Second Counts runs on **Lasna testnet**; the other two tracks may use Reactive mainnet or Lasna. Lasna chain ID **5318007**, RPC `https://lasna-omni-rpc.rnk.dev` (blog) / `https://lasna-rpc.rnk.dev` (docs) — verify at deploy. Reactive mainnet chain ID **1597**. |
| Registration | **DoraHacks account required** ("Register on DoraHacks and pick a track"). Exact login methods (email / Google / GitHub / wallet) NOT confirmed from static text — the detail page is JS-heavy; Facebook comments evidence email signup. No KYC / stake / fee is mentioned on the page. Solo: not explicitly stated on the page text. **Registration is the parent's job — see "To register" below.** |
| Faucet | Send ETH on Ethereum Sepolia or Base Sepolia to the Reactive faucet contract on that chain. **Max 5 ETH per tx → 500 REACT; do NOT send more than 5 ETH (excess is lost).** Sepolia faucet `0x9b9BB25f1A81078C544C829c5EB7822d747Cf434`; Base Sepolia faucet `0x2afaFD298b23b62760711756088F75B7409f5967`. |
| System contract | `0x8888888888888888888888888888888888888888` (both networks). Legacy contract (emits Cron events): `0x0000000000000000000000000000000000fffFfF`. |
| Callback gas | Minimum **100,000** (docs example 1,000,000). This project uses **200,000** (owner-adjustable). |
| Max reactive tx gas | 900,000. A contract cannot be both reactive and callback. |

## Design — why Set It and Forget It

Same $2,000 first prize as Every Second Counts, but usefulness beats speed, and "is this
something you'd actually leave running?" fits an auto-settling escrow exactly. The core
decision logic is reused from TapeEscrow (proven: 25/25 forge tests + exhaustive
1,048,576-combination circuit verification), so the new work is the reactive wiring —
the most realistic solo build in ~7 days. Every Second Counts would need a price feed /
DEX and latency numbers; the AI track needs a neural network in the running system.

### Architecture

```
Base Sepolia (84532)                     Lasna (5318007)
┌──────────────────────┐                  ┌──────────────────────────┐
│ ReactiveEscrow       │  events          │ ReactiveEscrowWatcher  │
│ (AbstractCallback)   │ ───────────────► │ (AbstractReactive)     │
│  createEscrow        │  EscrowCreated   │  tracks open escrows   │
│  submitDeliverable   │  Delivered       │  on Delivered/Voted:   │
│  vote                │  Voted           │    release if 2-of-3   │
│  release / refund    │  Settled         │    votes say release   │
│  settle (fallback)   │                  │  on Cron1000 (~17 min):│
│  decision (view)     │  ◄────────────── │    refund if overdue   │
│                      │  callback        │    & undelivered       │
└──────────────────────┘                  └──────────────────────────┘
```

- **Origin / destination: Base Sepolia (84532).** Escrow is an `AbstractCallback`:
  `release(address sender, uint256 id)` / `refund(address sender, uint256 id)` are guarded
  by `onlyServiceProvider` (the callback proxy) + `onlyCallbackSender(sender)` (the watcher
  address, delivered in the payload's first slot). Funded in Base Sepolia ETH via the
  callback proxy's `depositTo()`.
- **Watcher: Lasna.** Subscribes to `EscrowCreated` / `Delivered` / `Voted` / `Settled`
  from the escrow, plus `Cron1000` from the legacy contract. On a decision it calls
  `SYSTEM.requestCallbackV_1_0({chainId: 84532, recipient: escrow, gasLimit: 200_000,
  payload: abi.encodeWithSelector(release/refund.selector, address(0), id)})` — the
  first arg slot is `address(0)`; Reactive overwrites it with the watcher's address.
- **Decision rule** (same as TapeEscrow): `RELEASE = majority(votes) AND delivered`;
  `REFUND = elapsedHours >= deadlineHours AND NOT delivered`; else `PENDING`. Deadlines
  are **hours from creation (timestamps)**, 1–255 h. Un-cast votes count as refund, so
  release needs 2 explicit release votes. A delivered escrow with a disputed majority
  stays pending until the arbiter's vote breaks the tie.
- **Cron billing:** Cron1000 ticks every ~17 min and bills on every tick whether or not
  `react()` does anything. The watcher exposes `unsubscribeCron()` / `subscribeCron()`
  (owner-only) to switch the billing off, plus `setPaused()` to stop reacting.
- **Safety nets:** `settle()` is permissionless — anyone can settle once the rule says
  so, so the escrow is usable even if the reactive path is down. `resetRequestFlags(id)`
  lets the owner retry a failed callback. `registerEscrow(...)` backfills an escrow whose
  `EscrowCreated` event was missed.

## Why no reactive-lib (important)

`forge install Reactive-Network/reactive-lib` installs **v0.2.0, the LEGACY (pre-Omni)
library**: its system contract is the old `0xfffFfF`, its `AbstractReactive` has the old
`vm` / `detectVm()` RVM logic, its `AbstractCallback` takes one constructor arg, and it
has **no `requestCallbackV_1_0`**. The companion `reactive-test-lib` ships **synthetic
cron topics** (same 4-byte prefix as the real ones, wrong suffix) and the legacy system
address — it cannot test the Omni callback flow. The docs' import path
`@reactive/src/base/AbstractReactive.sol` does not even match v0.2.0's layout
(`src/abstract-base/`). Using those libs would produce wrong Omni code.

So this repo is **self-contained**: the Omni interfaces (`src/reactive/`) are our own
minimal versions written from the official docs, with every constant independently
verified:

- Cron topic0s are `keccak256("CronN(uint256)")` — verified with `cast keccak`
  (e.g. `Cron1000(uint256)` = `0xe20b31294d84…`, exact match with the docs).
- `REACTIVE_IGNORE = 0xa65f96fc…` — confirmed identically in both libraries.
- Escrow event topic0s + `release`/`refund` selectors — verified with `cast keccak` / `cast sig`.
- The `LogRecord` field order matches the on-chain struct (positional ABI encoding).

The two libraries were installed, read as plain text to extract the verified constants,
then **removed** from the repo (they are legacy and flagged). If the official Omni
library is published later and its use is authorized, restore with
`forge install Reactive-Network/reactive-lib` — but verify it is an Omni version first
(system contract `0x8888…`, `requestCallbackV_1_0` present).

## Tests (local, no deploy)

```
forge test
```

**32 tests pass, 0 fail** (Foundry 1.10.1, solc 0.8.24, via-IR):

| Suite | Tests | Covers |
|---|---|---|
| `ReactiveEscrow.t.sol` | 13 | create / deliver / vote / decision fuzz (2,000 runs) / release+refund via callback (auth rejections) / manual settle (release, refund, reverts when pending) / elapsedHours / coverDebt / pay |
| `ReactiveEscrowWatcher.t.sol` | 16 | constructor Cron1000 subscription / setEscrow subscriptions / react onlySystem / onCreated tracking / release on 2-of-3 after delivery (no duplicates) / no release without delivery / cron sweep refunds overdue (no re-request) / sweep skips delivered + settled / pause / unsubscribe+resubscribe cron / gas-limit floor / registerEscrow backfill / resetRequestFlags / unknown events ignored |
| `ReactiveEscrow.integration.t.sol` | 3 | **Full loop release** (create → deliver → vote → callback requested → proxy executes → worker paid → Settled observed) · **full loop refund** (no delivery → warp past deadline → Cron1000 → refund) · **manual settle fallback** without the watcher |

Mocks in `test/mocks/` stand in for the real system contract and callback proxy; the
integration test simulates Reactive's payload overwrite (first arg slot `address(0)` →
watcher address) explicitly.

## To deploy (testnet only — parent's job, no keys in this repo)

1. **Get testnet ETH** (Base Sepolia or Ethereum Sepolia faucet) for gas.
2. **Get testnet REACT:** send ≤ 5 Base Sepolia ETH to the faucet contract
   `0x2afaFD298b23b62760711756088F75B7409f5967` → 500 REACT. (Or ≤ 5 Sepolia ETH to
   `0x9b9BB25f1A81078C544C829c5EB7822d747Cf434`.)
3. **Base Sepolia callback proxy address** — read it from dev.reactive.network's
   **Origins & Destinations** page at deploy time (it was not in the pages fetched for
   scoping). It goes in as `CALLBACK_PROXY` env var.
4. Deploy the watcher on Lasna, then MockUSDC + the escrow on Base Sepolia, then
   `setEscrow` on Lasna:
   ```
   forge script script/Deploy.s.sol:DeployWatcher   --rpc-url <lasna-rpc> --broadcast --private-key <key>
   forge script script/Deploy.s.sol:DeployMockUSDC  --rpc-url <base-sepolia-rpc> --broadcast --private-key <key>
   CALLBACK_PROXY=<proxy> WATCHER=<watcher> TOKEN=<mockUSDC> \
     forge script script/Deploy.s.sol:DeployEscrow  --rpc-url <base-sepolia-rpc> --broadcast --private-key <key>
   WATCHER=<watcher> ESCROW=<escrow> \
     forge script script/Deploy.s.sol:SetEscrow     --rpc-url <lasna-rpc> --broadcast --private-key <key>
   ```
   Verify the Lasna RPC + explorer URLs at deploy (docs list `https://lasna-rpc.rnk.dev`
   and `https://lasna.reactscan.net`; the blog lists `https://lasna-omni-rpc.rnk.dev` and
   `https://lasna-omni.reactscan.net`).
5. **Fund:** send testnet REACT to the watcher (it pays for its reactive txs), and fund
   the escrow via the callback proxy's `depositTo()` with Base Sepolia ETH (it pays for
   the callbacks). Keep an eye on the watcher's REACT balance — a contract in debt
   receives nothing.
6. **Verify the loop on-chain:** create an escrow → deliver → vote → watch for the
   reactive tx + callback tx on the explorers, and collect the tx hashes for the submission.

## To register (parent's job)

1. Create / sign in to a **DoraHacks** account at
   https://dorahacks.io/hackathon/reactive-omni-buildathon/detail
   (exact login methods — email / Google / GitHub / wallet — were not confirmable from
   static text; email signup is evidenced).
2. Pick the **Set It and Forget It** track.
3. Submit before **6 Dec 03:00 WIB**: public repo link + deployed contract addresses +
   tx hashes of the full loop + demo video < 3 min.

## Still to do

- [ ] Deploy to Lasna + Base Sepolia (needs: Base Sepolia callback proxy address, testnet ETH → REACT via faucet, a deployer key — parent's job)
- [ ] Minimal frontend (create → fund → deliver → vote → status, read-only demo + live contract wiring)
- [ ] Demo video < 3 min (real frontend + on-chain tx hashes)
- [ ] Verify the `pay()` / fee flow against the Lasna economy docs at deploy time (the
      payer pattern mirrors the documented IPayer interface; the exact fee collection
      path is the one assumption not yet exercised against the live system contract)
- [ ] Register on DoraHacks + submit (parent's job)

## Project layout

```
src/
  ReactiveEscrow.sol            destination escrow (Base Sepolia)
  ReactiveEscrowWatcher.sol     reactive watcher (Lasna)
  MockUSDC.sol                  demo token (6 decimals, open mint)
  IERC20.sol                    minimal ERC20 interface
  reactive/
    ISystemContract.sol         Omni system contract interface (own minimal version)
    IReactive.sol               LogRecord + react()
    ReactiveConstants.sol       verified addresses / chain IDs / cron topics / faucet
    AbstractPayer.sol           IPayer pattern (pay / coverDebt / receive / withdraw)
    AbstractReactive.sol        base for the watcher (onlySystem)
    AbstractCallback.sol        base for the escrow (onlyServiceProvider + onlyCallbackSender)
test/
  ReactiveEscrow.t.sol          escrow unit tests (+ decision fuzz, 2,000 runs)
  ReactiveEscrowWatcher.t.sol   watcher unit tests
  ReactiveEscrow.integration.t.sol   full loop with mocks
  mocks/                        MockSystemContract, MockCallbackProxy
script/Deploy.s.sol             DeployWatcher / DeployMockUSDC / DeployEscrow / SetEscrow
```
