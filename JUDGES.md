# Tavern Four — the five-minute path for a judge

Everything below is live on the public testnet and needs no setup. Times are what
each step takes if you read along.

## 0:00 — the realm is the app

<https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour>

The lobby renders from state: open tables with their stakes, the ladder of finished
games, and, on any table, the exact `gnokey` command for every action that table
accepts *right now* — drop, join, forfeit, claim a timeout, cancel. There is no
frontend to install and no indexer in between.

- a settled game — <https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour:game/1>
- the ladder — `…/tavernfour:ladder`
- rules, commands, where the money lives — `…/tavernfour:how`

`game/1` is seven moves by two real keys, settled in the transaction that made the
fourth in a row. The pot reads `0` afterwards, because it was paid out then, not
claimed later.

## 0:40 — the same table in a wallet, not a terminal

<https://dorithesky.github.io/tavernfour/>

One HTML file, no build step. It reads `GameJSON`, `RecentJSON` and `Escrow` over a
single public RPC query and signs `Drop`, `Join`, `Open`, `Forfeit`, `ClaimTimeout`
and `Cancel` with the visitor's own Adena wallet. Without the extension it prints
the exact `gnokey` command instead of failing. `#<table>` deep-links a table, so a
judge can open the finished game directly:
<https://dorithesky.github.io/tavernfour/#1>

## 1:20 — the rules are a package, the money is the realm

`p/c4` is 200 lines of pure rules: a board is a value, `Play` returns a new one and
never mutates its receiver, gravity and the four line directions are one function
each. That is why the rules can be tested against known positions — and why any
other realm could import them.

`r/tavernfour` owns what a package cannot: seats, turns, the block clock, and the
purse. The pot is paid **in the same transaction as the winning move**; there is no
claim step, no keeper, and no window in which the money waits for someone to collect
it. `Escrow()` is the sum the realm holds, and it is paid out of — so one table can
never spend another's stake.

## 2:20 — run the tests yourself

```sh
git clone https://github.com/dorithesky/tavernfour && cd tavernfour
scripts/test.sh          # lint + 47 tests + a path/gnomod consistency check
```

The suite pins the traps: a line does not wrap across rows (the classic
four-in-a-row bug), `Play` never mutates its receiver, a full draw refunds both
stakes, a claim before the deadline is refused, a passer-by cannot move, a table in
play cannot be joined, and **one table cannot spend another's pot** — a test plays
two tables at once and checks the second one's stake is untouched when the first
settles.

`scripts/demo-local.sh` runs the whole story on a throwaway chain: deploy, open,
join, seven moves, the payout, a refused spectator move, a cancelled table, and an
independent replay.

## 3:20 — check a game without trusting the page

```sh
scripts/verify.py --rpc https://rpc.onyx.testnets.gno.land:443 --game 1
```

It reads one game with a single `vm/qeval_json` query, re-implements the rules in
about eighty lines of Python, and checks that the board and the result follow from
the moves: alternation, gravity, nothing accepted after the game was decided, the
final board, the winning line, and the pot being empty after settlement.

## 4:00 — try to break it

| attempt | answer |
|---|---|
| move out of turn, or move twice | refused — the caller must be the seat to move |
| a passer-by drops a disc | refused — not a seat at this table |
| the host takes the guest seat | refused |
| join with a mismatched or missing stake | refused — the stake must match exactly, in ugnot |
| join a table already in play | refused |
| forfeit or claim a timeout against yourself, or before the deadline | refused |
| claim a timeout with a stranger's key | refused — only the two seated players |
| cancel after a guest has joined, or cancel someone else's table | refused |
| a name with a pipe, newline, tab, emoji or non-ASCII | refused at entry, so nothing typed can break a page or a JSON string |
| a realm calls `Drop` on a player's behalf | refused — every entry point requires a user-origin call |

## 4:40 — what it does not promise

One key is one seat: nothing stops a player from sitting on both sides with two
accounts (a production table would use an allowlist or a token balance). The clock
is enforced by whoever claims it, so a late player is only penalised if the other
seat acts. There is no odds, no house and no rake — the realm moves exactly the two
stakes. Names are ASCII-only on purpose. Not audited.

Contact for judging questions: the DoraHacks build message thread.
