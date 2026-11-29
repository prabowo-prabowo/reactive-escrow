# Demo video narration script — ReactiveEscrow (~150 seconds)

Video: `demo.mp4` (150 s, 1280×720, 25 fps, silent — narrate this script over it,
or read it as the caption track). Slide timings match the video.

## [0:00–0:12] Slide 1 — Title
"ReactiveEscrow. An escrow that settles itself. The client locks the funds, the
worker delivers the work, and a two-of-three vote decides the outcome. Then the
Reactive watcher on Lasna sees the vote — and the relayer executes the settlement
on Base Sepolia. Nobody clicks settle."

## [0:12–0:30] Slide 2 — How it works
"Here is the flow. One: the client locks one hundred mock USDC in the escrow on
Base Sepolia, with a twenty-four hour deadline. Two: the worker delivers. Three:
client, worker and arbiter vote — majority decides. Four: the Lasna watcher
detects the votes and requests a callback. Five: the relayer delivers that
callback to the proxy on Base Sepolia, which executes release or refund. Six:
settled — automatically. The last three steps happen with no human in the loop."

## [0:30–0:45] Slide 3 — Deployed contracts
"Everything is deployed and funded. The watcher runs on Lasna at the address on
screen. The escrow and the mock USDC token live on Base Sepolia, behind the
Reactive callback proxy. The callback gas limit is five hundred thousand, all
thirty-two Foundry tests pass, and both contracts are funded — the watcher with
two lREACT, the escrow with zero-point-zero-zero-five ETH."

## [0:45–1:03] Slide 4 — Escrow #1, the loop
"Escrow number one. One hundred mock USDC, twenty-four hour deadline. It was
created, the worker submitted the deliverable, the client voted release, the
worker voted release, and the arbiter re-voted — every step on Base Sepolia,
every transaction hash on screen. The decision is Release, and the watcher
tracked it: delivered, three votes, release requested."

## [1:03–1:25] Slide 5 — Auto-RELEASE proof
"And here is the proof. Three blocks — about zero-point-six seconds — after the
final vote, the relayer delivered the callback. Transaction 0xca080f45, block
65,247,243, status success. The logs show a transfer of one hundred mock USDC
from the escrow to the worker, and Settled, one, Released. No CallbackFailure.
The worker's balance is now one hundred mock USDC. Nobody clicked settle — the
worker was paid automatically."

## [1:25–1:40] Slide 6 — Escrow #2
"Escrow number two tests the other path. Same amount, one-hour deadline — but
the worker never delivered, and nobody voted. When the deadline passed, the
watcher's Cron sweep fired a RefundRequested on Lasna."

## [1:40–2:00] Slide 7 — Auto-REFUND proof
"About five minutes after the deadline, the refund callback executed.
Transaction 0xc920b439, block 65,266,514, status success. The logs show a
transfer of one hundred mock USDC from the escrow back to the client, and
Settled, two, Refunded. The client's balance is back to eight hundred mock
USDC, and the escrow holds zero."

## [2:00–2:14] Slide 8 — The gas fix
"Why does it work now? The first attempts failed — not on logic, but on gas.
The callback gas limit was two hundred thousand, but the proxy withholds eighty
thousand gas for its own accounting, and release alone needs about seventy-one
thousand. The fix was simple: raise the limit to five hundred thousand, with no
redeploy — just an owner setter on the live watcher. After that, both callbacks
succeeded."

## [2:14–2:30] Slide 9 — Close
"So: auto-release proven, auto-refund proven, thirty-two out of thirty-two
tests green. ReactiveEscrow settles itself. Set it — and forget it."
