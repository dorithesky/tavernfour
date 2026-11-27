#!/usr/bin/env python3
"""One command that says whether the deployed Tavern Four is still healthy.

Reads the public chain only; nothing is signed and nothing is spent.

  1. the rules package and the realm are both `live`;
  2. the realm answers (GameCount);
  3. escrow equals the purses the realm says are still in play (a table that
     settled must not leave a coin behind);
  4. for every table, `verify.py` replays the moves and checks the board, the
     winning line and the settlement.

Exit 0 when every table verifies; 1 otherwise.

  scripts/live-check.py
"""

import argparse
import base64
import json
import os
import re
import subprocess
import sys
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
REALM = "gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour"
PKG = "gno.land/p/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/c4"


def abci(rpc: str, path: str, data: str) -> str:
    body = json.dumps({
        "jsonrpc": "2.0", "id": 1, "method": "abci_query",
        "params": {"path": path, "data": base64.b64encode(data.encode()).decode()},
    }).encode()
    req = urllib.request.Request(rpc, data=body, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        res = json.loads(r.read())["result"]["response"]["ResponseBase"]
    if res.get("Error"):
        raise RuntimeError(res["Error"])
    return base64.b64decode(res["Data"]).decode() if res.get("Data") else ""


def package_status(rpc: str, path: str) -> str:
    return json.loads(abci(rpc, "vm/qpkgmeta_json", path)).get("status", "?")


def eval_int(rpc: str, expr: str) -> int:
    txt = abci(rpc, "vm/qeval", REALM + "." + expr)
    m = re.search(r"\((-?\d+)\s+[A-Za-z0-9_]+\)", txt)   # "(0 int64)" — the type name has digits too
    if not m:
        raise RuntimeError(f"not an integer answer: {txt.strip()[:80]}")
    return int(m.group(1))


def game(rpc: str, gid: int) -> dict:
    raw = abci(rpc, "vm/qeval_json", f"{REALM}.GameJSON({gid})")
    return json.loads(json.loads(raw)["results"][0]["V"]["value"])


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rpc", default="https://rpc.onyx.testnets.gno.land:443")
    args = ap.parse_args()
    rpc, bad = args.rpc, 0

    print(f"Tavern Four live check against {rpc}\n")

    for label, path in (("rules ", PKG), ("realm ", REALM)):
        try:
            st = package_status(rpc, path)
        except Exception as e:                       # noqa: BLE001
            print(f"[!!] {label} {path}: {e}")
            bad += 1
            continue
        print(f"[{'ok' if st == 'live' else '!!'}] {label} {path}: {st}")
        if st != "live":
            bad += 1

    try:
        n = eval_int(rpc, "GameCount()")
        escrow = eval_int(rpc, "Escrow()")
    except Exception as e:                           # noqa: BLE001
        print(f"[!!] the realm does not answer: {e}")
        return 1
    print(f"[ok] GameCount() = {n} · Escrow() = {escrow} ugnot")

    purses = 0
    finished = open_tables = cancelled = 0
    for i in range(1, n + 1):
        try:
            g = game(rpc, i)
        except Exception as e:                       # noqa: BLE001
            print(f"[!!] table #{i}: GameJSON failed: {e}")
            bad += 1
            continue
        purses += int(g.get("pot") or 0)
        st = g.get("status")
        if st == "finished":
            finished += 1
        elif st == "cancelled":
            cancelled += 1
        else:
            open_tables += 1
        res = subprocess.run(
            [sys.executable, os.path.join(HERE, "verify.py"), "--rpc", rpc, "--game", str(i)],
            capture_output=True, text=True,
        )
        if res.returncode == 0:
            print(f"[ok] table #{i}: {g.get('status')} {g.get('result') or ''} — replayed and checked")
        else:
            print(f"[!!] table #{i}: replay FAILED\n{res.stdout}{res.stderr}")
            bad += 1

    if purses == escrow:
        print(f"[ok] escrow equals the pots still in play ({escrow} ugnot)")
    else:
        print(f"[!!] escrow is {escrow} ugnot but the tables hold {purses}")
        bad += 1

    print(f"\n{finished} finished, {open_tables} in play, {cancelled} cancelled, {bad} problem(s)")
    if bad:
        print("NOT OK")
        return 1
    print("OK — every package is live, every table replays, and the money adds up.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
