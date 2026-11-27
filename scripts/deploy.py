#!/usr/bin/env python3
"""Deploy Tavern Four to a gno.land chain with gnomcp.

The companion package goes first: the realm imports it, and a chain that
approves code (like Onyx, whose code-submission policy is `inert`) will only
enable a package whose imports are already live.

  scripts/deploy.py                  # deploy to the gnomcp `testnet` profile
  scripts/deploy.py --profile local  # deploy to a local gnodev
  scripts/deploy.py --dry-run        # print the payloads, sign nothing

The deploy path is the agent key's own-address namespace
(gno.land/p/<agent-address>/c4 and gno.land/r/<agent-address>/tavernfour),
which every account may deploy to without registering a name.
"""

import argparse
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
GNOMCP = os.environ.get("GNOMCP", "gnomcp")

PACKAGE_FILES = ["gnomod.toml", "board.gno"]
REALM_FILES = ["gnomod.toml", "tavernfour.gno", "render.gno"]


class MCPError(RuntimeError):
    pass


class MCP:
    """Just enough MCP over stdio to call gnomcp's tools."""

    def __init__(self, binary: str):
        self.proc = subprocess.Popen(
            [binary], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
            stderr=subprocess.PIPE, text=True, bufsize=1,
        )
        self.next_id = 0
        self.init()

    def _send(self, method, params=None, notify=False):
        msg = {"jsonrpc": "2.0", "method": method}
        if params is not None:
            msg["params"] = params
        if not notify:
            self.next_id += 1
            msg["id"] = self.next_id
        self.proc.stdin.write(json.dumps(msg) + "\n")
        self.proc.stdin.flush()
        if notify:
            return None
        while True:
            line = self.proc.stdout.readline()
            if not line:
                raise MCPError("gnomcp closed the connection: " + self.proc.stderr.read()[-2000:])
            line = line.strip()
            if not line:
                continue
            resp = json.loads(line)
            if resp.get("id") == self.next_id and ("result" in resp or "error" in resp):
                return resp
            if "id" in resp and "method" in resp:  # server -> client request
                self.proc.stdin.write(json.dumps({
                    "jsonrpc": "2.0", "id": resp["id"],
                    "error": {"code": -32601, "message": "unsupported"},
                }) + "\n")
                self.proc.stdin.flush()

    def init(self):
        self._send("initialize", {
            "protocolVersion": "2025-06-18",
            "capabilities": {},
            "clientInfo": {"name": "tavernfour-deploy", "version": "1.0"},
        })
        self._send("notifications/initialized", {}, notify=True)

    def call(self, tool, **args):
        resp = self._send("tools/call", {"name": tool, "arguments": args})
        if "error" in resp:
            raise MCPError(json.dumps(resp["error"]))
        result = resp.get("result", {})
        text = "\n".join(c.get("text", "") for c in result.get("content", []) if c.get("type") == "text")
        if result.get("isError"):
            raise MCPError(text or "tool reported an error")
        return text, result.get("structuredContent") or {}

    def close(self):
        try:
            self.proc.stdin.close()
            self.proc.terminate()
        except Exception:
            pass


def package_files(subdir, names):
    out = []
    for name in names:
        path = os.path.join(ROOT, subdir, name)
        with open(path) as fh:
            out.append({"name": name, "body": fh.read()})
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--profile", default="testnet")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--address", help="deploy under this address's namespace instead of the agent key's")
    args = ap.parse_args()

    client = MCP(GNOMCP)
    try:
        if args.address:
            address = args.address
        else:
            address = client.call("gno_key_address", profile=args.profile)[0].strip().splitlines()[-1].strip()
            if not address.startswith("g1"):
                raise MCPError("could not read the agent address: " + address)
        pkg_path = f"gno.land/p/{address}/c4"
        realm_path = f"gno.land/r/{address}/tavernfour"
        print(f"agent     {address}")
        print(f"package   {pkg_path}")
        print(f"realm     {realm_path}")

        deals = [
            ("package", pkg_path, package_files("p/c4", PACKAGE_FILES)),
            ("realm", realm_path, package_files("r/tavernfour", REALM_FILES)),
        ]

        if args.dry_run:
            for kind, path, files in deals:
                print(f"\n[{kind}] {path}")
                for f in files:
                    print(f"  {f['name']}: {len(f['body'])} bytes")
            return 0

        for kind, path, files in deals:
            print(f"\n== deploying {kind} {path}")
            text, structured = client.call(
                "gno_addpkg", profile=args.profile, deploy_path=path, files=files,
            )
            print(text.split("gnokey equivalent")[0].strip())
            status = structured.get("package_status")
            if status == "live":
                if args.profile == "testnet":
                    print(f"   live at https://onyx.testnets.gno.land/{path}")
                else:
                    print("   live")
            elif status in ("inert", "redeploy_parked"):
                print("   parked: the chain accepted the deploy and waits for a package approver.")
                print("   Ask in the Gno.land Discord (#gnome-tavern-hackathon) with this tx hash.")
            elif status is None:
                print("   deploy accepted (the chain does not park packages)")
    finally:
        client.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
