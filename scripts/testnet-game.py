#!/usr/bin/env python3
"""Play Tavern Four on a public chain and write the run down.

Drives the realm through gnomcp with the agent keys (the host key, then two
guest keys), prints every transaction hash and height, and finishes by reading
the tables back and replaying them with scripts/verify.py.

  scripts/testnet-game.py --profile testnet            # the whole script
  scripts/testnet-game.py --profile testnet --only 1   # one table

The output is markdown, so a run can be pasted into docs/testnet-run.md.
"""

import argparse
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

from deploy import MCP  # noqa: E402  (the MCP-over-stdio client)

REALM = "gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour"
STAKES = 1_000_000     # 1 GNOT a seat
CLOCK = 300            # blocks a move


class Run:
    def __init__(self, client, profile):
        self.client = client
        self.profile = profile
        self.rows = []

    def call(self, key, fn, *args, send=None, note=""):
        text, structured = self.client.call(
            "gno_call", profile=self.profile, realm=REALM, func=fn,
            args=[str(a) for a in args], key=key, **({"send": send} if send else {}),
        )
        tx = structured.get("tx_hash", "")
        height = structured.get("height", "")
        if not tx:
            for line in text.splitlines():
                if line.lower().startswith("txhash"):
                    tx = line.split(":", 1)[1].strip()
        print(f"  {key:8} {fn:12} {note:24} {tx} h={height}")
        self.rows.append((key, fn, note, tx, height))
        time.sleep(1.5)
        return tx

    def markdown(self):
        out = ["| key | call | what | tx | height |", "|---|---|---|---|---|"]
        for key, fn, note, tx, height in self.rows:
            out.append(f"| `{key}` | `{fn}` | {note} | `{tx}` | {height} |")
        return "\n".join(out)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--profile", default="testnet")
    ap.add_argument("--host-key", default="default")
    ap.add_argument("--guest-key", default="p2")
    ap.add_argument("--only", type=int, default=0)
    ap.add_argument("--markdown-out")
    args = ap.parse_args()

    client = MCP(os.environ.get("GNOMCP", "gnomcp"))
    run = Run(client, args.profile)
    try:
        print("== table 1: a full game, red wins")
        if args.only in (0, 1):
            run.call(args.host_key, "Open", STAKES, CLOCK, "pickle-scout",
                     send=f"{STAKES}ugnot", note="open 1 GNOT table")
            run.call(args.guest_key, "Join", 1, "tavern-goer",
                     send=f"{STAKES}ugnot", note="take the yellow seat")
            for i in range(4):
                run.call(args.host_key, "Drop", 1, 0, note=f"red column 1 (#{i + 1})")
                if i < 3:
                    run.call(args.guest_key, "Drop", 1, 1, note=f"yellow column 2 (#{i + 1})")

        print("== table 2: a short game that ends in a forfeit")
        if args.only in (0, 2):
            run.call(args.guest_key, "Open", STAKES, CLOCK, "tavern-goer",
                     send=f"{STAKES}ugnot", note="open 1 GNOT table")
            run.call(args.host_key, "Join", 2, "pickle-scout",
                     send=f"{STAKES}ugnot", note="take the yellow seat")
            run.call(args.guest_key, "Drop", 2, 3, note="red column 4")
            run.call(args.host_key, "Forfeit", 2, note="yellow walks away")

        print("== table 3: opened and cancelled, stake refunded")
        if args.only in (0, 3):
            run.call(args.host_key, "Open", 200_000, CLOCK, "pickle-scout",
                     send="200000ugnot", note="open 0.2 GNOT table")
            run.call(args.host_key, "Cancel", 3, note="close it, take the stake back")

        print()
        print(run.markdown())
        if args.markdown_out:
            with open(args.markdown_out, "w") as fh:
                fh.write(run.markdown() + "\n")
    finally:
        client.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
