#!/bin/sh
# Run the whole Tavern Four story on a throwaway local chain: deploy, open a
# table, take the other seat, play a game to a win, watch the pot pay itself,
# then check the result from chain state with an independent replay.
#
#   scripts/demo-local.sh
#
# Needs `gno`, `gnodev`, `gnokey` and `gnomcp` on PATH (the gno toolchain in
# /workspace/toolchain/bin has all four). Everything it creates lives in a temp
# directory that is thrown away when the node stops.
set -eu
cd "$(dirname "$0")/.."
ROOT=$(pwd)

WORK=${WORK:-/tmp/tavernfour-demo}
RPC=http://127.0.0.1:26657
WEB=http://127.0.0.1:8888
ADDR=g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt
REALM=gno.land/r/$ADDR/tavernfour
PW="$WORK/pw"
LOG="$WORK/gnodev.log"

rm -rf "$WORK"
mkdir -p "$WORK/keys" "$WORK/ws"
: > "$WORK/ws/gnowork.toml"
printf '\n' > "$PW"

echo "== four local accounts (alice hosts, bob and carol play, dave watches)"
for k in alice bob carol dave; do
  gnokey add -home "$WORK/keys" -insecure-password-stdin -nobackup "$k" < "$PW" > /dev/null 2>&1
done
gnokey list -home "$WORK/keys" -insecure-password-stdin < "$PW" | sed 's/pub: .*//'

echo
echo "== local node"
gnodev local -C "$WORK/ws" -home "$WORK/keys" -no-examples -empty-blocks=true \
  -add-account alice=900000000ugnot -add-account bob=900000000ugnot \
  -add-account carol=900000000ugnot -add-account dave=900000000ugnot \
  > "$LOG" 2>&1 &
NODE=$!
trap 'kill $NODE 2>/dev/null || true' EXIT
for _ in $(seq 1 40); do
  grep -q "node is ready" "$LOG" 2>/dev/null && break
  sleep 1
done
sleep 2
curl -s --max-time 3 "$RPC/status" > /dev/null || { echo "node failed to start"; tail -20 "$LOG"; exit 1; }
echo "   rpc $RPC · gnoweb $WEB"

addr_of() { gnokey list -home "$WORK/keys" -insecure-password-stdin < "$PW" | sed -n "s/.*$1 (local) *- addr: \(g1[a-z0-9]*\).*/\1/p"; }
ALICE=$(addr_of alice); BOB=$(addr_of bob); CAROL=$(addr_of carol); DAVE=$(addr_of dave)

echo
echo "== deploy (rules package, then the realm that imports it)"
# Not piped through `head`: closing the pipe early would kill the deploy
# half-way through and leave the realm undeployed.
python3 scripts/deploy.py --profile local --address "$ADDR" > "$WORK/deploy.log" 2>&1 || {
  echo "deploy failed:"; cat "$WORK/deploy.log"; exit 1; }
sed -n '/== deploying package/,$p' "$WORK/deploy.log" | sed '/^\s*$/d' | head -20

call() {
  key=$1; fn=$2; shift 2
  printf '   %-6s %-11s ' "$key" "$fn"
  out=$(gnokey maketx call -home "$WORK/keys" -insecure-password-stdin \
    -pkgpath "$REALM" -func "$fn" "$@" \
    -gas-fee 1000000ugnot -gas-wanted 20000000 -broadcast \
    -chainid dev -remote "$RPC" "$key" < "$PW" 2>&1) || true
  hash=$(echo "$out" | sed -n 's/^TX HASH: *//p' | head -1)
  if [ -n "$hash" ]; then
    echo "ok  $hash"
  else
    echo "refused: $(echo "$out" | sed -n 's/^Data: //p' | head -1)"
  fi
}

qeval() {
  gnokey query vm/qeval -data "$1" -remote "$RPC" -home "$WORK/keys" -insecure-password-stdin < "$PW" 2>/dev/null \
    | sed -n 's/^data: //p' | head -1
}

balance() {
  gnokey query "bank/balances/$1" -remote "$RPC" -home "$WORK/keys" -insecure-password-stdin < "$PW" 2>/dev/null \
    | sed -n 's/^data: "\([0-9]*\)ugnot"/\1/p' | head -1
}

echo
echo "== alice opens a 1 GNOT table with a 300-block clock"
call alice Open -args 1000000 -args 300 -args "Gno Tavern" -send 1000000ugnot
echo "   the table page now says:"
curl -s --max-time 10 "$WEB/r/${REALM#gno.land/r/}:game/1" | grep -o '1 GNOT held by the realm' | head -1 | sed 's/^/     /'

echo
echo "== bob takes the other seat, matching the stake"
call bob Join -args 1 -args Bob -send 1000000ugnot

echo
echo "== the game: red (alice) down column 1, yellow (bob) answers in column 2"
call alice Drop -args 1 -args 0
call bob Drop -args 1 -args 1
call alice Drop -args 1 -args 0
echo
echo "== dave, who is not seated, tries to move for alice (refused)"
printf '   dave   %-11s ' Drop
gnokey maketx call -home "$WORK/keys" -insecure-password-stdin -pkgpath "$REALM" -func Drop \
  -args 1 -args 4 -gas-fee 1000000ugnot -gas-wanted 5000000 -broadcast \
  -chainid dev -remote "$RPC" dave < "$PW" 2>&1 | sed -n 's/^Data: /   refused: /p' | head -1
echo
call bob Drop -args 1 -args 1
call alice Drop -args 1 -args 0
call bob Drop -args 1 -args 1
call alice Drop -args 1 -args 0
echo
echo "   (the seventh move completes four in a row; the realm pays the pot in that same transaction)"

echo
echo "== the purse after settlement"
echo "   realm escrow: $(qeval "$REALM.Escrow()") ugnot"
echo "   alice $(balance "$ALICE") ugnot · bob $(balance "$BOB") ugnot (each also paid gas for their own moves)"


echo
echo "== a second table is cancelled and the stake walks back out"
call carol Open -args 500000 -args 50 -args Carol-table -send 500000ugnot
call carol Cancel -args 2

echo
echo "== independent replay from chain state"
python3 scripts/verify.py --rpc "$RPC" --realm "$REALM" --game 1

echo
echo "== the pages"
for path in "" ":game/1" ":ladder" ":how"; do
  url="$WEB/r/${REALM#gno.land/r/}$path"
  code=$(curl -s -o "$WORK/page.html" -w '%{http_code}' --max-time 10 "$url")
  title=$(grep -o '<title>[^<]*' "$WORK/page.html" | head -1 | cut -c8-)
  echo "   $code  $url  ($title)"
done

echo
echo "== the game as JSON, straight from the realm"
gnokey query vm/qeval -data "$REALM.GameJSON(1)" -remote "$RPC" -home "$WORK/keys" -insecure-password-stdin < "$PW" | head -c 700
echo

kill $NODE 2>/dev/null || true
wait $NODE 2>/dev/null || true
echo
echo "ok — the node and every key it used are gone with $WORK"
