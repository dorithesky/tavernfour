# Tavern Four

**Four in a row, for two, on gno.land — with a purse that settles itself.**

A gnome chalks a board on the tavern table and puts up a stake. Someone takes the other
stool by matching it. They drop discs by transaction, one at a time. The realm holds the
pot, refuses anything but the player-to-move's own disc, and pays the winner **in the same
transaction that completes the line** — no claim step, no keeper, no money resting between
moves that nobody accounts for.

```
package   gno.land/p/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/c4           (the rules)
realm     gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour   (the table)
testnet   onyx-1
```

Live on the Gno.land testnet:

| what | link |
|---|---|
| tavern (lobby, open tables, ladder) | <https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour> |
| a settled game | <https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour:game/1> |
| the ladder | <https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour:ladder> |
| rules, commands, where the money lives | <https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour:how> |

**Browser table (no install):** <https://dorithesky.github.io/tavernfour/> — one HTML file,
Adena signing, and `#1` deep-links the settled game above.

**Judge's path, in five minutes:** [JUDGES.md](JUDGES.md) · **threat model:** [SECURITY.md](SECURITY.md)

**Demo (77s, 1280×720):** <https://cdn.jsdelivr.net/gh/dorithesky/tavernfour@main/demo.mp4>
— the realm's own page, the browser table, a full game replayed from chain data, and
`scripts/verify.py` recomputing the result. The file is committed at the repository root
(`demo.mp4`, 0.6 MB), so it streams straight from the CDN.

| | |
|---|---|
| ![the realm's page](docs/shot-gnoweb.png) | ![the browser table](docs/shot-webui.png) |

---

## 1. The game

Seven columns, six rows. A disc dropped into a column falls to the lowest free row. Four of
your colour in a line — across, down or either diagonal — wins; a full board with no line is
a draw. Red (the host) moves first.

| moment | who acts | what the realm does |
|---|---|---|
| open | host | takes the stake into escrow, seats red, starts the clock |
| join | guest | takes a matching stake, seats yellow, red to move |
| move | the player to move | drops the disc, checks the line, passes the turn, resets the clock |
| win / draw | the move that ends it | pays the pot and writes the ladder row, in that transaction |
| timeout | the waiting seat | after the block clock runs out, takes the pot |
| forfeit | a seated player | hands the pot to the other seat |
| cancel | host, before a guest arrives | returns the stake |

A stake of `0` opens a friendly table: the realm then never touches the bank.

### The clock is blocks, not a server's opinion

`TurnBlocks` is how many blocks the player to move has before the other seat may claim the
game (`ClaimTimeout`). A move simply happening does not extend anyone else's clock, and
nothing in the realm reads a wall clock to decide whether a game is over — `runtime.ChainHeight()`
is the only clock, so every player and every spectator sees the same deadline.

## 2. Where the money lives

Stakes are paid into the realm's own account — the address of `tavernfour` itself. The realm
keeps a running `escrow` total and **pays only out of it**, so one table can never spend
another's pot; a settlement of one table while another is open leaves the second one's stake
untouched (there is a test for exactly this). Settlement happens in the same transaction as
the winning move: there is no window in which the pot waits for someone to collect it.

`Escrow()` returns the number, and anyone can compare it with the realm account's balance on
the bank. After the three tables on `onyx-1` finished, it reads `0`.

## 3. Repository layout

```
gno-tavern-2/
├─ gnowork.toml                  workspace file so `gno test` resolves p/c4 from r/tavernfour
├─ p/c4/                         the rules: 7x6 board, gravity, four line directions, draw
│  ├─ board.gno                  Board is a value; Play returns a new one and never mutates
│  └─ board_test.gno             19 tests, including the row-wrap trap and a full-board draw
├─ r/tavernfour/                 the table: seats, turns, clock, purse, ladder, pages
│  ├─ tavernfour.gno             state machine, escrow, ladder, GameJSON/LadderJSON
│  ├─ render.gno                 gnoweb pages: lobby, game, ladder, how
│  ├─ tavernfour_test.gno        22 lifecycle + adversarial tests on a real test bank
│  └─ invariants_test.gno        every stored board replays; escrow always equals the purses in play
├─ web/index.html                a single-file browser table (reads the same JSON, signs with Adena)
├─ demo.mp4                      77s walkthrough (CDN-friendly, 0.6 MB)
├─ scripts/
│  ├─ test.sh                    lint + tests + a check that paths match gnomod.toml
│  ├─ make-demo.py               builds demo.mp4 from the chain's own game data
│  ├─ demo-local.sh              the whole story on a throwaway local chain
│  ├─ deploy.py                  deploy the package, then the realm, with gnomcp
│  ├─ verify.py                  replay a game from chain state, trusting nothing
│  └─ testnet-game.py            play the tables on a public chain and print every tx
└─ docs/
   ├─ local-demo.md              captured output of demo-local.sh
   └─ testnet-run.md             the onyx-1 run: every transaction, the result, the verification
```

About 1,510 lines of Gno (implementation) and 1,230 lines of tests, plus the browser table.

## 4. Run it

Requirements: the gno toolchain (`gno`, `gnodev`, `gnokey`) and `gnomcp` for deploys.

```sh
# lint, 43 tests, and a check that every path in the code matches gnomod.toml
scripts/test.sh

# the whole story on a throwaway local chain: deploy, open, join, seven moves,
# the payout, a refused spectator move, a cancelled table, and an independent replay
scripts/demo-local.sh

# deploy to a chain (gnomcp profile names: testnet | local)
scripts/deploy.py --profile testnet
```

A single move, by hand, on the testnet:

```sh
REALM=gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour

# open a 1 GNOT table with a 300-block clock (send the stake with the call)
gnokey maketx call -pkgpath $REALM -func Open \
  -args 1000000 -args 300 -args "pickle-scout" -send 1000000ugnot \
  -gas-fee 2000000ugnot -gas-wanted 10000000 -broadcast \
  -chainid onyx-1 -remote https://rpc.onyx.testnets.gno.land:443 YOUR_KEY

# take the other seat (same stake)
gnokey maketx call -pkgpath $REALM -func Join -args 1 -args "tavern-goer" \
  -send 1000000ugnot ... YOUR_KEY

# drop a disc into column 1 (columns are 1-7 on the pages, 0-6 in the call)
gnokey maketx call -pkgpath $REALM -func Drop -args 1 -args 0 ... YOUR_KEY
```

### The browser table

`web/index.html` is one file with no build step. It reads `GameJSON`, `RecentJSON` and
`Escrow` over a single `vm/qeval_json` query and signs `Drop`, `Join`, `Open`, `Forfeit`,
`ClaimTimeout` and `Cancel` with the visitor's own [Adena](https://adena.app) wallet; a
visitor without the extension gets the exact `gnokey` command for the action instead. The
same file is on the `gh-pages` branch, so enabling Pages for that branch serves it at
`https://dorithesky.github.io/tavernfour/`. `#<table>` in the URL opens a table directly.

## 5. Check a game without trusting the page

`scripts/verify.py` reads one game with a single `vm/qeval_json` query, re-implements the rules
in about eighty lines of Python, and checks that the board and the result follow from the
moves: alternation, gravity, nothing accepted after the game was decided, the final board, the
winning line, and the pot being empty after settlement.

```
$ scripts/verify.py --rpc https://rpc.onyx.testnets.gno.land:443 --game 1
table #1 · pickle-scout vs tavern-goer
status finished host · 7 move(s) · stake 1000000 ugnot

  · · · · · · ·
  · · · · · · ·
  R · · · · · ·
  R Y · · · · ·
  R Y · · · · ·
  R Y · · · · ·

[ok  ] every move alternates, lands by gravity and precedes the result
[ok  ] the board on chain equals the replayed board
[ok  ] the result follows from the board (host)
[ok  ] the winning line marked on chain is the line the board has
[ok  ] the pot is empty after settlement

OK — the board and the result follow from the moves on chain.
```

The board in `GameJSON` is 42 characters — `0` empty, `1` red, `2` yellow, top row first — which
is the whole interface a checker needs.

## 6. Tests

`scripts/test.sh` runs `gno lint` and 43 tests (19 in the rules package, 24 in the realm). What
they pin down:

| area | tests |
|---|---|
| physics | discs stack from the bottom, a full column refuses a seventh disc, out-of-range columns and colours refused, `Play` never mutates its receiver |
| lines | horizontal (both edges), vertical, both diagonals, three-in-a-row and gap positions do not win, an opponent disc breaks a line, **a line does not wrap across rows** |
| board format | `String`/`Parse` round trip, junk refused, a full draw position with no line |
| seating | the host cannot take the guest seat, joining with a mismatched or missing stake is refused, a table in play cannot be joined |
| turns | the guest cannot move first, a passer-by cannot move, a player cannot move twice, a refused drop is not recorded |
| purse | the host's and guest's win both pay `2×stake` to the winner, a draw refunds both stakes, a forfeit pays the other seat, a cancel refunds the host, **one table cannot spend another's pot**, a friendly table never touches the bank |
| clock | a claim before the deadline is refused, a player cannot claim against themselves, a claim after the deadline pays the claimant |
| naming | names trimmed, capped, and refused if they carry a pipe, newline, tab, non-ASCII or emoji (nothing that needs escaping reaches a page) |
| pages | the lobby, a game page in every status, the winning line bolded, unknown paths 404, columns numbered from 1 |
| JSON | the shape the browser reads, an unknown table answering `{}`, the board replaying to the same position |

## 7. Design notes

- **The rules are a package.** `p/c4` has no state and no wallet: a board is a value, `Play`
  returns a new one. The realm owns seats, turns, the clock and the money, which is why the
  rules can be tested against known positions and reused by anyone else's table.
- **Turns are checked against the seat, not the address that happens to call.** `Drop` reads
  the caller, maps it to a seat, and refuses unless that seat is to move.
- **Calls must come from a user account.** Every entry point refuses a call whose immediate
  caller is another realm: a game action is a person at the table, not a contract playing on
  their behalf, because the stake and the turn would otherwise be spent by someone the player
  never authorised.
- **Only ugnot is accepted, and the amount must match exactly.** A stake paid in another denom
  is refused rather than counted as free.
- **No empty address in state.** The yellow seat is stored as an address *string* (empty until
  someone sits down) and the turn as a seat name. Storing a zero address made the VM refuse to
  persist the realm on the next transaction (`unexpected node with location …:0:0`); the local
  demo is what caught it, which is the reason it exists.
- **Every page is rendered from state.** No indexer, no cache, no separate database: the same
  URL renders the same board for every visitor at the same height.

## 8. Limits, stated honestly

- **One key is one seat.** A player with two accounts can sit on both sides of their own table.
  Nothing in the realm forbids it, and on a testnet it would be noise rather than fraud; a
  production table would take an allowlist or a token balance as weight, the way any identity
  layer does.
- **The clock is enforced by whoever claims.** If the player to move is late and nobody claims,
  the game waits. The claim is permissionless only to the two seated players, so a stranger
  cannot take a game by watching it idle.
- **A stake is a stake, not a wager market.** There is no odds, no house, no rake; the realm
  moves exactly the two stakes and nothing else.
- **Text is ASCII-only.** Table names are a whitelist so that nothing a player types can break
  a markdown table or a JSON string; Korean nicknames would need an escaping pass first.

## 9. Roadmap

- rematches (a table that re-seats both players with colours swapped, one transaction);
- a tournament bracket over finished tables, with the ladder as seeding;
- a move clock measured in seconds for human-speed tables, alongside the block clock;
- unicode names with a proper markdown/JSON escaper;
- a spectator mode that streams a game as it is played (the JSON already carries every move).

### Automated check

`.github/workflows/daily-verify.yml` runs `scripts/live-check.py` every day (and on
every push): the packages must still be `live`, every stored table must replay
through `verify.py`, and escrow must equal the pots still in play. It is read-only —
it signs nothing and spends nothing — so a green run means the deployment a judge
opens today is the one that still verifies.

MIT licensed — see `LICENSE`.
