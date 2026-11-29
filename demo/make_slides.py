#!/usr/bin/env python3
"""Generate demo-video slides for ReactiveEscrow (1280x720 PNGs)."""
import os
from PIL import Image, ImageDraw, ImageFont

OUT = os.path.expanduser("~/workspace/makefun/reactive-omni/demo/slides")
os.makedirs(OUT, exist_ok=True)

W, H = 1280, 720
BG = (11, 18, 32)
PANEL = (17, 28, 51)
PANEL2 = (21, 34, 62)
TEXT = (226, 232, 240)
MUTED = (148, 163, 184)
CYAN = (34, 211, 238)
GREEN = (74, 222, 128)
AMBER = (251, 191, 36)
RED = (248, 113, 113)
MONO_C = (165, 243, 252)
CAP_BG = (13, 22, 40)

FDIR = "/usr/share/fonts/truetype/dejavu"
def font(name, size):
    return ImageFont.truetype(os.path.join(FDIR, name), size)

F_TITLE = lambda s: font("DejaVuSans-Bold.ttf", s)
F_BODY = lambda s: font("DejaVuSans.ttf", s)
F_BOLD = lambda s: font("DejaVuSans-Bold.ttf", s)
F_MONO = lambda s: font("DejaVuSansMono.ttf", s)
F_MONO_B = lambda s: font("DejaVuSansMono-Bold.ttf", s)

def wrap(draw, text, fnt, max_w):
    words = text.split()
    lines, cur = [], ""
    for w in words:
        t = (cur + " " + w).strip()
        if draw.textlength(t, font=fnt) <= max_w:
            cur = t
        else:
            if cur:
                lines.append(cur)
            cur = w
    if cur:
        lines.append(cur)
    return lines

def base(idx, total, title, title_color=TEXT):
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, W, 6], fill=CYAN)
    d.text((48, 22), "ReactiveEscrow", font=F_BOLD(20), fill=CYAN)
    _hdr = "Reactive Omni Buildathon  ·  Set It and Forget It"
    _hx = W - 48 - d.textlength(_hdr, font=F_BODY(18))
    d.text((_hx, 24), _hdr, font=F_BODY(18), fill=MUTED)
    d.text((48, 62), title, font=F_TITLE(40), fill=title_color)
    d.text((W - 60, H - 34), f"{idx}/{total}", font=F_BODY(16), fill=MUTED)
    return img, d

def caption(img, d, text):
    d.rectangle([0, 648, W, H], fill=CAP_BG)
    d.rectangle([0, 648, W, 650], fill=(30, 41, 59))
    lines = wrap(d, text, F_BODY(21), W - 96)
    y = 660
    for ln in lines[:2]:
        d.text((48, y), ln, font=F_BODY(21), fill=(203, 213, 225))
        y += 28

def bullet(d, x, y, text, fnt, color=TEXT, bullet_color=CYAN):
    d.text((x, y), "▸", font=F_BOLD(24), fill=bullet_color)
    d.text((x + 28, y + 1), text, font=fnt, fill=color)

def mono_line(d, x, y, text, size=20, color=MONO_C):
    d.text((x, y), text, font=F_MONO(size), fill=color)

def save(img, name):
    p = os.path.join(OUT, name)
    img.save(p)
    print("wrote", p)

TOTAL = 9

# ---------- Slide 1: Title ----------
img, d = base(1, TOTAL, "")
d.text((48, 190), "ReactiveEscrow", font=F_TITLE(84), fill=TEXT)
d.text((48, 300), "An escrow that settles itself.", font=F_TITLE(38), fill=CYAN)
d.text((48, 380), "Client locks funds. Worker delivers. A 2-of-3 vote decides.",
       font=F_BODY(26), fill=TEXT)
d.text((48, 420), "The Reactive watcher on Lasna sees the vote — and the relayer",
       font=F_BODY(26), fill=TEXT)
d.text((48, 460), "executes the settlement on Base Sepolia. No one clicks settle.",
       font=F_BODY(26), fill=TEXT)
d.text((48, 540), "Track: Set It and Forget It  ·  Reactive Omni Buildathon",
       font=F_BOLD(22), fill=AMBER)
caption(img, d, "ReactiveEscrow is an escrow that settles itself. Lock the funds, deliver the work, vote — and the watcher plus the relayer do the rest.")
save(img, "slide_01.png")

# ---------- Slide 2: Flow ----------
img, d = base(2, TOTAL, "How it works")
steps = [
    ("1", "Client locks 100 mUSDC", "in the escrow on Base Sepolia, 24-hour deadline."),
    ("2", "Worker delivers", "submitDeliverable() marks the work done on-chain."),
    ("3", "2-of-3 vote to release", "client, worker and arbiter vote; majority decides."),
    ("4", "Lasna watcher detects it", "the reactive contract sees the votes and requests a callback."),
    ("5", "Relayer delivers the callback", "the proxy on Base Sepolia executes release() or refund()."),
    ("6", "Settled — automatically", "worker paid, or client refunded. No manual settle call."),
]
y = 128
for num, head, desc in steps:
    d.ellipse([48, y, 92, y + 44], fill=CYAN)
    d.text((48 + 22 - d.textlength(num, font=F_BOLD(22)) // 2, y + 9), num, font=F_BOLD(22), fill=(11, 18, 32))
    d.text((112, y + 2), head, font=F_BOLD(25), fill=TEXT)
    d.text((112, y + 33), desc, font=F_BODY(21), fill=MUTED)
    y += 82
caption(img, d, "Six steps. The last three happen with no human in the loop — the watcher and the relayer do them.")
save(img, "slide_02.png")

# ---------- Slide 3: Deployed contracts ----------
img, d = base(3, TOTAL, "Deployed — live on testnet")
rows = [
    ("Watcher", "Lasna  ·  chain 5318007", "0xEeC160Aba2037a762C8E29C231EE85828777bFFe"),
    ("Escrow", "Base Sepolia  ·  chain 84532", "0x5FF543fFd9B7a9482E4733Bc76eA6A9709433EE4"),
    ("MockUSDC", "Base Sepolia  ·  6 decimals", "0x458fdCaAE9B36F498baDB4E5A271bbfAc18b9454"),
    ("Callback proxy", "Base Sepolia", "0x476F44b11F5C942c58f4c8E3d0300E5710743585"),
]
y = 132
for name, chain, addr in rows:
    d.rounded_rectangle([48, y, W - 48, y + 96], radius=10, fill=PANEL)
    d.text((72, y + 12), name, font=F_BOLD(24), fill=TEXT)
    d.text((72, y + 48), chain, font=F_BODY(20), fill=MUTED)
    d.text((W - 48 - d.textlength(addr, font=F_MONO(19)), y + 34), addr, font=F_MONO(19), fill=MONO_C)
    y += 112
d.text((48, 596), "callbackGasLimit = 500,000   ·   forge test 32/32 green   ·   watcher funded 2 lREACT, escrow 0.005 ETH",
       font=F_BOLD(21), fill=GREEN)
caption(img, d, "Everything is deployed and funded. The watcher runs on Lasna; the escrow and the token live on Base Sepolia.")
save(img, "slide_03.png")

# ---------- Slide 4: Escrow #1 loop ----------
img, d = base(4, TOTAL, "Escrow #1 — the full loop, on-chain")
d.text((48, 124), "100 mUSDC  ·  24-hour deadline  ·  client 0x67b4367a…  worker 0xe6a1Fc49…  arbiter 0x48Ad1047…",
       font=F_BODY(21), fill=MUTED)
txs = [
    ("createEscrow #1", "0x80bba416…", "block 65244068"),
    ("submitDeliverable (worker)", "0x03844bde…", "block 65244076"),
    ("vote release (client)", "0x948d0ad3…", "block 65244085"),
    ("vote release (worker)", "0x01adf47e…", "block 65244093"),
    ("arbiter re-vote", "0x08a95fb3…", "block 65247240"),
]
y = 176
for label, h, blk in txs:
    d.text((48, y), "✓", font=F_BOLD(24), fill=GREEN)
    d.text((84, y + 1), label, font=F_BOLD(24), fill=TEXT)
    d.text((560, y + 3), h, font=F_MONO(22), fill=MONO_C)
    d.text((W - 48 - d.textlength(blk, font=F_BODY(20)), y + 3), blk, font=F_BODY(20), fill=MUTED)
    y += 56
d.text((48, 500), "decision(1) = Release  ·  watcher tracked(1): delivered, 3 votes, releaseRequested",
       font=F_BOLD(21), fill=TEXT)
d.text((48, 540), "First callback attempt at 200,000 gas FAILED (CallbackFailure) — fixed before the retry.",
       font=F_BODY(21), fill=AMBER)
caption(img, d, "Escrow #1: one hundred mUSDC, 24-hour deadline. Created, delivered and voted — all on Base Sepolia.")
save(img, "slide_04.png")

# ---------- Slide 5: Auto-RELEASE proof ----------
img, d = base(5, TOTAL, "Auto-RELEASE — proven on-chain  ✓", title_color=GREEN)
d.text((48, 128), "Callback transaction (relayer → callback proxy):", font=F_BOLD(24), fill=TEXT)
mono_line(d, 48, 168, "0xca080f45cacecde834a0290bdd60fc32d98339a16c0c05617b91b00df8ff28b3", size=20)
d.text((48, 214), "Block 65247243  ·  Status: Success  ·  gasUsed 105,694  ·  3 blocks (~0.6 s) after the final vote",
       font=F_BODY(22), fill=MUTED)
d.text((48, 252), "From relayer  0xF9F61C1D3325e2d4aBb55dd9e0Db84F7A0D914B0", font=F_MONO(19), fill=MONO_C)
d.text((48, 282), "To callback proxy  0x476F44b11F5C942c58f4c8E3d0300E5710743585", font=F_MONO(19), fill=MONO_C)
d.rounded_rectangle([48, 330, W - 48, 330 + 150], radius=10, fill=PANEL)
d.text((72, 348), "Logs:", font=F_BOLD(22), fill=TEXT)
d.text((72, 384), "Transfer  100,000,000 MockUSDC   escrow  →  worker  (0xe6a1Fc49…)", font=F_MONO(20), fill=GREEN)
d.text((72, 420), "Settled(1, Released)   —   no CallbackFailure", font=F_MONO(20), fill=GREEN)
d.text((48, 512), "Worker balance now: 100 mUSDC   ·   Escrow #1: Settled / Released",
       font=F_BOLD(21), fill=TEXT)
d.text((48, 546), "watcher tracked(1).settled = true",
       font=F_BOLD(21), fill=TEXT)
caption(img, d, "Three blocks after the final vote, the relayer delivered the callback. Nobody clicked settle — the worker was paid automatically.")
save(img, "slide_05.png")

# ---------- Slide 6: Escrow #2 refund setup ----------
img, d = base(6, TOTAL, "Escrow #2 — the refund path")
rows = [
    ("Created", "0x54a62277…  ·  block 65247579", "100 mUSDC  ·  1-hour deadline"),
    ("Delivered?", "No — the worker never delivered.", ""),
    ("Votes?", "None. No one voted.", ""),
    ("Deadline", "Passed at 00:56:24 WIB (30 Nov).", ""),
    ("Watcher", "Cron1000 sweep fired RefundRequested.", "Lasna tx 0x2b25355e…  ·  block 9554001"),
]
y = 136
for label, a, b in rows:
    d.text((48, y), label, font=F_BOLD(24), fill=CYAN)
    d.text((260, y + 1), a, font=F_BODY(23), fill=TEXT)
    if b:
        d.text((260, y + 34), b, font=F_MONO(20), fill=MONO_C)
    y += 78
caption(img, d, "Escrow #2 was left undelivered on purpose. When the deadline passed, the watcher's Cron sweep requested a refund.")
save(img, "slide_06.png")

# ---------- Slide 7: Auto-REFUND proof ----------
img, d = base(7, TOTAL, "Auto-REFUND — proven on-chain  ✓", title_color=GREEN)
d.text((48, 128), "Callback transaction (relayer → callback proxy):", font=F_BOLD(24), fill=TEXT)
mono_line(d, 48, 168, "0xc920b439af690f606c69666e30b2261e84ce1bf5cb53fbadef3e7b0f31d035e8", size=20)
d.text((48, 214), "Block 65266514  ·  Status: Success  ·  gasUsed 107,831  ·  ~5 min after the deadline",
       font=F_BODY(22), fill=MUTED)
d.text((48, 252), "From relayer  0xF9F61C1D3325e2d4aBb55dd9e0Db84F7A0D914B0", font=F_MONO(19), fill=MONO_C)
d.text((48, 282), "To callback proxy  0x476F44b11F5C942c58f4c8E3d0300E5710743585", font=F_MONO(19), fill=MONO_C)
d.rounded_rectangle([48, 330, W - 48, 330 + 150], radius=10, fill=PANEL)
d.text((72, 348), "Logs:", font=F_BOLD(22), fill=TEXT)
d.text((72, 384), "Transfer  100,000,000 MockUSDC   escrow  →  client  (0x67b4367a…)", font=F_MONO(20), fill=GREEN)
d.text((72, 420), "Settled(2, Refunded)   —   no CallbackFailure", font=F_MONO(20), fill=GREEN)
d.text((48, 512), "Client balance back to 800 mUSDC   ·   Escrow #2: Settled / Refunded   ·   escrow holds 0",
       font=F_BOLD(21), fill=TEXT)
caption(img, d, "About five minutes after the deadline, the refund callback executed. The client got the full 100 mUSDC back — automatically.")
save(img, "slide_07.png")

# ---------- Slide 8: The fix ----------
img, d = base(8, TOTAL, "Why it works now — the gas fix")
d.rounded_rectangle([48, 128, W - 48, 128 + 110], radius=10, fill=(46, 16, 20))
d.text((72, 146), "✗  First attempts FAILED — callback gas limit 200,000 → CallbackFailure",
       font=F_BOLD(22), fill=RED)
d.text((72, 184), "The escrow stayed Open; the proxy still charged the fee.",
       font=F_BODY(21), fill=MUTED)
bullets = [
    ("The proxy withholds 80,000 gas (_extraGas) for its own accounting", ""),
    ("release() alone needs ~71,464 gas — 200,000 left too little.", ""),
    ("Fix: setCallbackGasLimit(500,000) — Lasna tx 0x97222dab…", ""),
    ("No redeploy needed — an owner setter on the live watcher.", ""),
]
y = 268
for head, _ in bullets:
    bullet(d, 48, y, head, F_BODY(23))
    y += 48
d.text((48, 480), "Then both callbacks succeeded — release (105,694 gas) and refund (107,831 gas).",
       font=F_BOLD(22), fill=GREEN)
d.text((48, 520), "Source default is now 500,000; forge test 32/32 green.",
       font=F_BODY(22), fill=TEXT)
caption(img, d, "The first auto-settle attempts failed on gas, not logic. Raising the callback gas limit to 500,000 fixed it — with no redeploy.")
save(img, "slide_08.png")

# ---------- Slide 9: Close ----------
img, d = base(9, TOTAL, "")
d.text((48, 150), "Set It and Forget It.", font=F_TITLE(56), fill=TEXT)
d.text((48, 230), "✓  Auto-release proven  —  0xca080f45…  (block 65247243)", font=F_BOLD(24), fill=GREEN)
d.text((48, 272), "✓  Auto-refund proven  —  0xc920b439…  (block 65266514)", font=F_BOLD(24), fill=GREEN)
d.text((48, 314), "✓  32/32 Foundry tests  ·  watcher callback gas 500,000", font=F_BOLD(24), fill=GREEN)
d.text((48, 390), "Watcher (Lasna):  0xEeC160Aba2037a762C8E29C231EE85828777bFFe", font=F_MONO(19), fill=MONO_C)
d.text((48, 424), "Escrow (Base Sepolia):  0x5FF543fFd9B7a9482E4733Bc76eA6A9709433EE4", font=F_MONO(19), fill=MONO_C)
d.text((48, 458), "MockUSDC (Base Sepolia):  0x458fdCaAE9B36F498baDB4E5A271bbfAc18b9454", font=F_MONO(19), fill=MONO_C)
d.text((48, 530), "Source code: public GitHub repository — link in the DoraHacks submission.",
       font=F_BODY(22), fill=MUTED)
d.text((48, 566), "ReactiveEscrow  ·  Reactive Omni Buildathon  ·  Track: Set It and Forget It",
       font=F_BOLD(22), fill=CYAN)
caption(img, d, "ReactiveEscrow settles itself — release and refund, both proven end-to-end on-chain.")
save(img, "slide_09.png")

print("done", len(os.listdir(OUT)), "slides")
