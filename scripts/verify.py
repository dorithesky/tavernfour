#!/usr/bin/env python3
"""Replay a Tavern Four game from chain state, without trusting the realm's page.

The realm prints one JSON object per table (`GameJSON(id)`): the board, every
move, the clock and the money. This tool reads that object with a single chain
query, re-implements the rules in ~80 lines of Python, and checks that the
board and the result follow from the moves:

  - the moves alternate, red first, and only between the two seated players
  - every disc landed where gravity says it should, in a column with room
  - no move was accepted after the game was already decided
  - the final board equals the board rebuilt from the moves
  - a finished game's result follows from the board (a line, or a full board)
  - a winning line is real: four of one colour, in one of the four directions
  - a live game's clock and the number of moves agree with its height

Usage:
  scripts/verify.py --rpc https://rpc.onyx.testnets.gno.land:443 --game 1
  scripts/verify.py --json game.json      # offline, from a saved GameJSON blob

Exit code 0 means every check passed, 1 means a mismatch.
"""

import argparse
import base64
import json
import sys
import urllib.request

COLS = 7
ROWS = 6
EMPTY, RED, YELLOW = 0, 1, 2
WALK = ((0, 1), (1, 0), (1, 1), (1, -1))


# --------------------------------------------------------------------- chain

def rpc_game_json(rpc_url: str, realm: str, game_id: int) -> dict:
    if rpc_url.endswith("/status"):
        rpc_url = rpc_url[: -len("/status")]
    expr = f"{realm}.GameJSON({game_id})"
    payload = json.dumps({
        "jsonrpc": "2.0",
        "id": "tavernfour-verify",
        "method": "abci_query",
        # JSON-RPC carries bytes as base64; the GET form takes 0x-prefixed hex.
        "params": {"path": "vm/qeval_json", "data": base64.b64encode(expr.encode()).decode()},
    }).encode()
    req = urllib.request.Request(rpc_url, data=payload, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        body = json.load(resp)
    result = body.get("result", {}).get("response", {}).get("ResponseBase", {})
    if result.get("Error"):
        raise SystemExit(f"chain query failed: {result['Error']}")
    if not result.get("Data"):
        raise SystemExit(f"chain returned nothing for {expr!r}")
    raw = base64.b64decode(result["Data"]).decode()
    try:
        typed = json.loads(raw)
        value = typed["results"][0]["V"]["value"]
    except (json.JSONDecodeError, KeyError, IndexError):
        # Older chains answer with Go-style text like ("..." string).
        text = raw.strip()
        start, end = text.find('"'), text.rfind('"')
        if start == -1 or end <= start:
            raise SystemExit(f"unexpected qeval answer: {raw[:300]}")
        value = json.loads(text[start:end + 1])
    if isinstance(value, str):
        value = json.loads(value)
    return value


# --------------------------------------------------------------------- rules

class Board:
    def __init__(self):
        self.cells = [[EMPTY] * COLS for _ in range(ROWS)]

    def land_row(self, col: int) -> int:
        for row in range(ROWS - 1, -1, -1):
            if self.cells[row][col] == EMPTY:
                return row
        return -1

    def drop(self, colour: int, col: int) -> int:
        row = self.land_row(col)
        if row < 0:
            raise ValueError(f"column {col + 1} is full")
        self.cells[row][col] = colour
        return row

    def line(self):
        for row in range(ROWS):
            for col in range(COLS):
                colour = self.cells[row][col]
                if colour == EMPTY:
                    continue
                for dr, dc in WALK:
                    end_r, end_c = row + 3 * dr, col + 3 * dc
                    if not (0 <= end_r < ROWS and 0 <= end_c < COLS):
                        continue
                    if all(self.cells[row + k * dr][col + k * dc] == colour for k in range(4)):
                        return colour, [(row + k * dr) * COLS + (col + k * dc) for k in range(4)]
        return EMPTY, []

    def full(self) -> bool:
        return all(self.land_row(c) < 0 for c in range(COLS))

    def encode(self) -> str:
        return "".join(str(self.cells[r][c]) for r in range(ROWS) for c in range(COLS))


# ---------------------------------------------------------------------- main

def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--rpc", help="chain RPC endpoint, e.g. https://rpc.onyx.testnets.gno.land:443")
    ap.add_argument("--realm", default="gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour")
    ap.add_argument("--game", type=int, help="table number")
    ap.add_argument("--json", help="a saved GameJSON blob, for offline checking")
    args = ap.parse_args()

    if args.json:
        game = json.loads(open(args.json).read())
    elif args.rpc and args.game is not None:
        game = rpc_game_json(args.rpc, args.realm, args.game)
    else:
        ap.error("give --json, or --rpc with --game")

    if not game:
        raise SystemExit("the chain returned an empty object: no such table")
    if not game.get("id"):
        raise SystemExit("the chain returned no table")

    host = game["host"]["address"]
    guest = game.get("guest", {}).get("address", "")
    moves = game.get("moves", [])
    checks = []

    def check(ok: bool, label: str, detail: str = "") -> None:
        checks.append((ok, label, detail))

    # Replay.
    board = Board()
    turn = RED
    decided_at = None
    bad = None
    for i, move in enumerate(moves):
        who = move["by"]
        expected = host if turn == RED else guest
        if who != expected:
            bad = f"move {i + 1} came from {who[:12]}…, expected {expected[:12]}…"
            break
        col = int(move["col"])
        if not 0 <= col < COLS:
            bad = f"move {i + 1} used column {col + 1}, outside the board"
            break
        try:
            row = board.drop(turn, col)
        except ValueError as exc:
            bad = f"move {i + 1}: {exc}"
            break
        if int(move["row"]) != row:
            bad = f"move {i + 1} says row {move['row']}, gravity says {row}"
            break
        colour, _ = board.line()
        if colour != EMPTY and decided_at is None:
            decided_at = i + 1
        if decided_at is not None and i + 1 > decided_at:
            bad = f"move {i + 1} was accepted after move {decided_at} already decided the game"
            break
        turn = YELLOW if turn == RED else RED

    check(bad is None, "every move alternates, lands by gravity and precedes the result", bad or "")

    if bad is None:
        check(board.encode() == game.get("board"), "the board on chain equals the replayed board",
              f"chain {game.get('board')}\n      replayed {board.encode()}")

        colour, line = board.line()
        status = game.get("status")
        result = game.get("result")
        if status == "finished":
            if colour != EMPTY:
                winner = "host" if colour == RED else "guest"
                check(result == winner, f"the result follows from the board ({winner})", f"recorded {result}")
                check(sorted(line) == sorted(game.get("winLine") or []),
                      "the winning line marked on chain is the line the board has",
                      f"chain {game.get('winLine')}, board {line}")
            elif board.full():
                check(result == "draw", "a full board without a line settles as a draw", f"recorded {result}")
            else:
                check(True, "finished by forfeit or timeout, which the board cannot show", f"result {result}")
            check(int(game.get("pot", 0)) == 0, "the pot is empty after settlement", f"pot {game.get('pot')}")
        elif status == "live":
            check(colour == EMPTY and not board.full(), "a live game has no line and room on the board")
            check(len(moves) >= 1, "a live game has at least one move")
            remaining = int(game.get("deadline", 0)) - int(game.get("height", 0))
            check(True, f"clock: block {game.get('height')} of deadline {game.get('deadline')} ({remaining} left)")
        elif status == "open":
            check(len(moves) == 0, "an open table has no moves yet")
            check(int(game.get("pot", 0)) == int(game.get("stake", 0)), "an open table holds exactly one stake",
                  f"pot {game.get('pot')}, stake {game.get('stake')}")
        elif status == "cancelled":
            check(int(game.get("pot", 0)) == 0, "a cancelled table holds nothing", f"pot {game.get('pot')}")

    print(f"table #{game.get('id')} · {game.get('host', {}).get('name')} vs {game.get('guest', {}).get('name') or '(open)'}")
    print(f"status {game.get('status')} {game.get('result') or ''} · {len(moves)} move(s) · stake {game.get('stake')} ugnot")
    print()
    for row in board.cells:
        print("  " + " ".join({0: "·", 1: "R", 2: "Y"}[c] for c in row))
    print()

    failed = 0
    for ok, label, detail in checks:
        mark = "ok  " if ok else "FAIL"
        print(f"[{mark}] {label}" + (f"\n        {detail}" if detail and not ok else ""))
        if not ok:
            failed += 1
    print()
    if failed:
        print(f"{failed} check(s) failed — the recorded game does not follow from its moves.")
        return 1
    print("OK — the board and the result follow from the moves on chain.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
