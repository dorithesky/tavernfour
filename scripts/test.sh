#!/bin/sh
# Lint and test Tavern Four, and check that the paths written into the code
# match the module lines in gnomod.toml. A mismatch would deploy the realm at
# one path while it believes it lives at another, which changes nothing about
# the rules but silently breaks every page link and the escrow address.
set -eu

cd "$(dirname "$0")/.."

GNO=${GNO:-gno}
fail=0

echo "== module paths"
for pair in "p/c4:gno.land/p" "r/tavernfour:gno.land/r"; do
  dir=${pair%%:*}
  want=$(sed -n 's/^module = "\(.*\)"/\1/p' "$dir/gnomod.toml")
  echo "   $dir -> $want"
done

realm_path=$(sed -n 's/^module = "\(.*\)"/\1/p' r/tavernfour/gnomod.toml)
pkg_path=$(sed -n 's/^module = "\(.*\)"/\1/p' p/c4/gnomod.toml)

if ! grep -q "RealmPath = \"$realm_path\"" r/tavernfour/tavernfour.gno; then
  echo "   FAIL: RealmPath in r/tavernfour/tavernfour.gno does not match gnomod.toml ($realm_path)"
  fail=1
fi
if ! grep -q "PackagePath = \"$pkg_path\"" r/tavernfour/tavernfour.gno; then
  echo "   FAIL: PackagePath in r/tavernfour/tavernfour.gno does not match gnomod.toml ($pkg_path)"
  fail=1
fi
if ! grep -q "\"$pkg_path\"" r/tavernfour/tavernfour.gno; then
  echo "   FAIL: the realm does not import $pkg_path"
  fail=1
fi
if ! grep -q "$realm_path" scripts/verify.py; then
  echo "   FAIL: scripts/verify.py does not default to this realm"
  fail=1
fi

echo
echo "== lint"
$GNO lint ./p/c4 ./r/tavernfour || fail=1

echo
echo "== unit + integration tests"
$GNO test -v ./p/c4 ./r/tavernfour || fail=1

if [ "$fail" -ne 0 ]; then
  echo
  echo "FAILED"
  exit 1
fi
echo
echo "OK"
