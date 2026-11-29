# Demo video plan — ReactiveEscrow (< 3 min)

Target: under 180 seconds, screen recording of the real frontend + on-chain txs.
Record after deployment (needs funded deployer + deployed contracts).

## Setup
- Serve the frontend: `cd frontend && python3 -m http.server 8000` (or host as a static artifact).
- Browser: MetaMask on Base Sepolia, deployer key imported (testnet only).
- Screen-record with ffmpeg + Xvfb + headless Chromium, or via a browser task.
- Keep the BaseScan + Lasna explorer tabs open for the tx links.

## Script (aim ~150 s, narrate or caption)
1. (0:00–0:20) Intro: what ReactiveEscrow is — client locks mUSDC, worker delivers,
   2-of-3 vote, Lasna watcher settles automatically. Show the frontend + watcher status box
   (Lasna address, lREACT balance, Cron1000 subscribed).
2. (0:20–0:50) Create escrow #0: mint 1,000 mUSDC → create (100 mUSDC, 24h deadline).
   Show the EscrowCreated tx on BaseScan.
3. (0:50–1:20) Deliver + vote: worker submits deliverable, client + worker vote release.
   Show the Delivered/Voted txs.
4. (1:20–2:10) Auto-release: the Lasna watcher fires (ReleaseRequested event on Lasna
   explorer) → callback tx on Base Sepolia → escrow Settled/Released, worker paid.
   Show the callback tx hash + the worker's mUSDC balance increase. This is the money shot:
   origin event → reactive tx → callback, all on-chain.
5. (2:10–2:40) Refund path: escrow #1, 1h deadline, no delivery → Cron1000 sweep (or manual
   settle() fallback) → refunded to client. Show the refund tx.
6. (2:40–2:55) Close: deployed addresses on screen (Lasna watcher, Base Sepolia escrow),
   repo link, "Set It and Forget It".

## Evidence to capture (also paste into the DoraHacks submission)
- Watcher deploy tx (Lasna) + address
- Escrow + MockUSDC deploy txs (Base Sepolia) + addresses
- EscrowCreated / Delivered / Voted tx hashes (Base Sepolia)
- Reactive tx hash on Lasna (watcher requesting the callback)
- Callback tx hash on Base Sepolia (release executed) + Settled event
- Refund callback tx hash (or manual settle tx)
