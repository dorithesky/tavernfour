#!/usr/bin/env python3
"""Build the demo video for Tavern Four.

Every board state in the video is a real one: the game is table #1 on the
Gno.land testnet, and each disc is drawn from that table's GameJSON, with the
transaction hash and block of the move that placed it. The screenshots are of
the live realm and of the browser table reading the live chain.

  python3 scripts/make-demo.py                 # writes demo.mp4
  python3 scripts/make-demo.py --stills out/   # a few frames as PNGs
"""

import argparse
import json
import os
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFont, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

W, H = 1280, 720
FPS = 30

BG = (21, 16, 13)
PANEL = (33, 25, 19)
LINE = (58, 44, 34)
INK = (243, 232, 220)
DIM = (179, 156, 136)
AMBER = (224, 161, 60)
RED = (226, 86, 74)
YELLOW = (232, 192, 74)
GREEN = (111, 191, 115)

SANS = "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf"
SANS_B = "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"
MONO = "/usr/share/fonts/truetype/liberation/LiberationMono-Regular.ttf"

# table #1 on onyx-1: one tx per move, in order (sha256 of the tx bytes)
TX = [
    "da7be85ef8eb8523aa08d43f79057153b0414b31f64d73c0dcf3315c423b1f90",
    "6b2231632816969b227894f82cdb6d5fa7d35a3c653373810f0d5dd05770f6f3",
    "7871a234ce03dd3d2b9c17ad66397e0a7fdcc62243879de484863de30627cfe4",
    "ee68f8ba530a670729ebe2660c4d1845902839ef1a7a29bce8d087ef0421b403",
    "b2bc786f5daf7160fac6292da8b7d2f33d7928281090482f3b4a2815b4c12660",
    "224682a584549272435f09b7192a33873630ec064dc24e469a5fc1b5313f417d",
    "dde8fe043a927c1286c52725a012e7a262abf9ef613ddcb7c5f610db841509f3",
]

f = {}
def font(name, size):
    key = (name, size)
    if key not in f:
        f[key] = ImageFont.truetype(name, size)
    return f[key]


def ease(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def fade(draw, box, alpha):
    pass


def text(d, xy, s, name=SANS, size=22, fill=INK, anchor="la"):
    d.text(xy, s, font=font(name, size), fill=fill, anchor=anchor)


def bg_image():
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img)
    for y in range(0, 320):
        k = 1 - y / 320
        col = (int(BG[0] + 22 * k), int(BG[1] + 14 * k), int(BG[2] + 9 * k))
        d.line([(0, y), (W, y)], fill=col)
    return img


def disc(d, cx, cy, r, colour, dim=False):
    if dim:
        colour = tuple(int(c * 0.45) for c in colour)
    dark = tuple(int(c * 0.55) for c in colour)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=dark)
    d.ellipse([cx - r + 2, cy - r + 2, cx + r - 2, cy + r - 2], fill=colour)
    d.ellipse([cx - r * 0.55, cy - r * 0.62, cx + r * 0.1, cy - r * 0.12],
              fill=tuple(min(255, int(c * 1.35)) for c in colour))


def board(img, placed, win_line=(), last=None, size=58, gap=14, origin=None, ring_alpha=0):
    """Draw the 7x6 board; `placed` is the list of (row, col, colour) already played."""
    d = ImageDraw.Draw(img, "RGBA")
    cell = size * 2 + gap
    bw = 7 * cell + gap * 2
    bh = 6 * cell + gap * 2
    ox, oy = origin or ((W - bw) // 2 - 170, 150)
    d.rounded_rectangle([ox, oy, ox + bw, oy + bh], radius=18, fill=(42, 32, 24), outline=LINE, width=2)
    grid = {}
    for row, col, colour in placed:
        grid[(row, col)] = colour
    win = set(win_line)
    for row in range(6):
        for col in range(7):
            cx = ox + gap + size + col * cell
            cy = oy + gap + size + row * cell
            idx = row * 7 + col
            if (row, col) in grid:
                disc(d, cx, cy, size, RED if grid[(row, col)] == 1 else YELLOW)
                if idx in win:
                    d.ellipse([cx - size - 3, cy - size - 3, cx + size + 3, cy + size + 3],
                              outline=(255, 255, 255, 200), width=3)
                if last and last == (row, col):
                    d.ellipse([cx - size - 7, cy - size - 7, cx + size + 7, cy + size + 7],
                              outline=(255, 255, 255, ring_alpha), width=2)
            else:
                d.ellipse([cx - size, cy - size, cx + size, cy + size], fill=(17, 12, 9), outline=(52, 40, 31), width=2)
    return (ox, oy, bw, bh)


def scene_title(t):
    img = bg_image()
    d = ImageDraw.Draw(img, "RGBA")
    a = ease(t / 0.6)
    disc(d, W // 2 - 92, 322, 18, RED)
    disc(d, W // 2 - 44, 322, 18, YELLOW)
    disc(d, W // 2 + 4, 322, 18, RED)
    disc(d, W // 2 + 52, 322, 18, YELLOW)
    text(d, (W // 2, 250), "Tavern Four", SANS_B, 64, INK, "mm")
    text(d, (W // 2, 388), "four in a row, for two, on gno.land", SANS, 26, DIM, "mm")
    text(d, (W // 2, 438), "— with a purse that settles itself —", SANS, 20, AMBER, "mm")
    if t > 2.2:
        text(d, (W // 2, 560), "live on the Gno.land testnet · onyx-1", MONO, 18, DIM, "mm")
    return img


def scene_pitch(t):
    img = bg_image()
    d = ImageDraw.Draw(img, "RGBA")
    text(d, (90, 92), "The table", SANS_B, 30, AMBER)
    lines = [
        ("A host chalks a board and puts up a stake.", 0.2),
        ("A guest takes the other stool by matching it.", 2.4),
        ("They drop discs by transaction, one at a time.", 4.6),
    ]
    y = 190
    for s, at in lines:
        if t >= at:
            a = ease((t - at) / 0.5)
            text(d, (90, y), s, SANS, 30, tuple(int(c * a + BG[i] * (1 - a)) for i, c in enumerate(INK)))
        y += 62
    if t > 7.0:
        a = ease((t - 7.0) / 0.6)
        col = tuple(int(c * a + BG[i] * (1 - a)) for i, c in enumerate(AMBER))
        text(d, (90, 400), "The realm holds the pot — and pays it the moment", SANS_B, 30, col)
        text(d, (90, 446), "the fourth disc lands.", SANS_B, 30, col)
    if t > 8.6:
        text(d, (90, 540), "no claim step · no keeper · nothing in between", MONO, 18, DIM)
    return img


def scene_replay(t, game):
    """t is local to the scene. Seven moves, then the settlement."""
    img = bg_image()
    d = ImageDraw.Draw(img, "RGBA")
    moves = game["moves"]
    host, guest = game["host"], game["guest"]

    intro = 1.4
    per_move = 4.0
    n = 0 if t < intro else min(7, 1 + int((t - intro) // per_move))
    settled = t >= intro + per_move * 7

    placed = []
    for m in moves[:n]:
        placed.append((m["row"], m["col"], 1 if m["by"] == host["address"] else 2))
    win_line = game["winLine"] if settled else []
    last = (moves[n - 1]["row"], moves[n - 1]["col"]) if n else None
    board(img, placed, win_line, last, size=27, gap=9, origin=(100, 150))

    # header
    text(d, (100, 62), "Table #1 · onyx-1", SANS_B, 32, INK)
    text(d, (100, 108), "1 GNOT a seat · 300 blocks a move", MONO, 17, DIM)

    # seats + purse panel
    px = 640
    d.rounded_rectangle([px, 150, px + 540, 420], radius=16, fill=PANEL, outline=LINE, width=2)
    disc(d, px + 34, 196, 12, RED)
    text(d, (px + 58, 182), "pickle-scout", SANS_B, 20, INK)
    text(d, (px + 58, 208), host["address"][:10] + "…" + host["address"][-4:], MONO, 13, DIM)
    disc(d, px + 34, 262, 12, YELLOW)
    text(d, (px + 58, 248), "tavern-goer", SANS_B, 20, INK)
    text(d, (px + 58, 274), guest["address"][:10] + "…" + guest["address"][-4:], MONO, 13, DIM)
    d.line([px + 24, 312, px + 516, 312], fill=LINE)
    pot = 2000000 if not settled else 0
    text(d, (px + 28, 332), "pot", MONO, 16, DIM)
    text(d, (px + 512, 330), ("%d GNOT" % (pot // 1000000)) if pot else "paid — 0", MONO, 26, AMBER if not settled else GREEN, "ra")
    text(d, (px + 28, 378), "escrow", MONO, 16, DIM)
    text(d, (px + 512, 378), "0 after settlement" if settled else "held by the realm", MONO, 15, DIM, "ra")

    # move caption
    if settled:
        text(d, (100, 600), "Settled — four in a row. The pot was paid in the transaction", SANS_B, 24, INK)
        text(d, (100, 634), "that ended the game: no claim step.", SANS_B, 24, INK)
        text(d, (100, 676), "tx " + TX[6][:16] + "… · block 1449158 · 7 moves", MONO, 15, DIM)
    elif n == 0:
        text(d, (100, 610), "Two keys have already sat down. Here is the game, move by move.", SANS, 22, DIM)
        text(d, (100, 650), "every board below is the realm's state at that block", SANS, 18, DIM)
    else:
        m = moves[n - 1]
        colour = RED if m["by"] == host["address"] else YELLOW
        who = "pickle-scout" if m["by"] == host["address"] else "tavern-goer"
        disc(d, 118, 616, 13, colour)
        text(d, (144, 600), "Drop %d of 7 — %s, column %d" % (n, who, m["col"] + 1), SANS_B, 26, INK)
        text(d, (144, 638), "tx %s…  ·  block %d" % (TX[n - 1][:16], m["height"]), MONO, 16, DIM)
        # progress pips
        for i in range(7):
            x = 144 + i * 24
            d.ellipse([x, 676, x + 14, 690], fill=(RED if i < n and moves[i]["by"] == host["address"] else YELLOW) if i < n else LINE)
    return img


def scene_shot(t, path, caption, sub, crop=None):
    img = bg_image()
    shot = Image.open(path).convert("RGB")
    if crop:
        shot = shot.crop(crop)
    # fit inside the frame
    max_w, max_h = W - 120, H - 190
    k = min(max_w / shot.width, max_h / shot.height)
    sw, sh = int(shot.width * k), int(shot.height * k)
    shot = shot.resize((sw, sh), Image.LANCZOS)
    x, y = (W - sw) // 2, 120
    img.paste(shot, (x, y))
    d = ImageDraw.Draw(img, "RGBA")
    d.rectangle([x, y, x + sw, y + sh], outline=LINE, width=2)
    a = ease(t / 0.5)
    text(d, (60, 56), caption, SANS_B, 28, tuple(int(c * a + BG[i] * (1 - a)) for i, c in enumerate(INK)))
    text(d, (60, H - 58), sub, MONO, 16, DIM)
    return img


def scene_verify(t, lines):
    img = bg_image()
    d = ImageDraw.Draw(img, "RGBA")
    text(d, (90, 66), "Check it without trusting the page", SANS_B, 28, INK)
    text(d, (90, 104), "scripts/verify.py --rpc https://rpc.onyx.testnets.gno.land:443 --game 1", MONO, 15, DIM)
    d.rounded_rectangle([90, 140, W - 90, H - 90], radius=14, fill=(14, 10, 8), outline=LINE, width=2)
    shown = int(max(0.0, t - 0.4) * 2.6) + 1
    y = 160
    for i, line in enumerate(lines[:shown]):
        col = GREEN if line.startswith("[ok") else (INK if line.strip() else DIM)
        if line.startswith("OK"):
            col = AMBER
        text(d, (112, y), line, MONO, 14, col)
        y += 21
        if y > H - 110:
            break
    return img


def scene_close(t):
    img = bg_image()
    d = ImageDraw.Draw(img, "RGBA")
    text(d, (W // 2, 180), "Tavern Four", SANS_B, 56, INK, "mm")
    text(d, (W // 2, 240), "live on Gno.land testnet onyx-1", SANS, 22, DIM, "mm")
    rows = [
        ("realm", "onyx.testnets.gno.land/r/g1k6…f2yt/tavernfour"),
        ("code", "github.com/dorithesky/tavernfour"),
        ("tests", "41 passing · lint clean"),
        ("proven", "3 tables, 14 transactions, escrow back to 0"),
    ]
    y = 340
    for k, v in rows:
        text(d, (W // 2 - 250, y), k, MONO, 16, AMBER, "la")
        text(d, (W // 2 - 130, y), v, MONO, 17, INK, "la")
        y += 46
    return img


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(ROOT, "demo.mp4"))
    ap.add_argument("--game", default=os.path.join(ROOT, "tmp", "game1.json"))
    ap.add_argument("--verify", default=os.path.join(ROOT, "tmp", "verify.txt"))
    ap.add_argument("--stills", help="write a few frames as PNGs to this directory instead")
    ap.add_argument("--gnoweb", default=None, help="screenshot of the realm page")
    ap.add_argument("--webui", default=None, help="screenshot of the browser table")
    args = ap.parse_args()

    game = json.load(open(args.game))
    verify_lines = [l.rstrip("\n") for l in open(args.verify).read().splitlines()]

    gnoweb = args.gnoweb or os.path.join(ROOT, "docs", "shot-gnoweb.png")
    webui = args.webui or os.path.join(ROOT, "docs", "shot-webui.png")

    # scene lengths in seconds
    plan = [
        ("title", 5.5),
        ("pitch", 9.5),
        ("replay", 1.4 + 4.0 * 7 + 4.0),
        ("gnoweb", 8.0),
        ("webui", 7.0),
        ("verify", 8.0),
        ("close", 5.5),
    ]

    def frame_at(gt):
        acc = 0.0
        for name, dur in plan:
            if gt < acc + dur:
                local = gt - acc
                if name == "title":
                    return scene_title(local)
                if name == "pitch":
                    return scene_pitch(local)
                if name == "replay":
                    return scene_replay(local, game)
                if name == "gnoweb":
                    return scene_shot(local, gnoweb, "The realm renders its own board",
                                      "onyx.testnets.gno.land/r/…/tavernfour:game/1 — no frontend needed",
                                      crop=(150, 120, 1560, 880))
                if name == "webui":
                    return scene_shot(local, webui, "The same table in a browser",
                                      "reads GameJSON over one chain query; signs Drop with the visitor's wallet",
                                      crop=(190, 0, 1590, 636))
                if name == "verify":
                    return scene_verify(local, verify_lines)
                if name == "close":
                    return scene_close(local)
            acc += dur
        return scene_close(plan[-1][1])

    total = sum(d for _, d in plan)

    if args.stills:
        os.makedirs(args.stills, exist_ok=True)
        for i, gt in enumerate([1.5, 9.0, 12.0, 22.0, 40.0, 52.0, 60.0, 68.0, 74.0]):
            frame_at(gt).save(os.path.join(args.stills, "frame-%02d.png" % i))
        print("stills written to", args.stills, "· total seconds", total)
        return 0

    import imageio_ffmpeg
    ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
    proc = subprocess.Popen(
        [ffmpeg, "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
         "-i", "-", "-an", "-c:v", "libx264", "-preset", "medium", "-crf", "23",
         "-pix_fmt", "yuv420p", "-movflags", "+faststart", args.out],
        stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
    )
    frames = int(total * FPS)
    for i in range(frames):
        img = frame_at(i / FPS)
        proc.stdin.write(img.tobytes())
        if i % 150 == 0:
            print("  frame", i, "/", frames, flush=True)
    proc.stdin.close()
    proc.wait()
    size = os.path.getsize(args.out)
    print(f"wrote {args.out} · {total:.1f}s · {size/1e6:.1f} MB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
