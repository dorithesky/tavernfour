# Tavern Four — threat model

The realm holds other people's GNOT while a game is in play, so the question is
narrow and answerable: **can anyone but the two players move the money, and can
either player move it outside the rules?** This file states what is defended, how,
what is not, and where each claim lives in code and in a test.

## What is at stake

| asset | held by | at risk from |
|---|---|---|
| the two stakes, while a table is open | the realm account (`tavernfour` itself) | the other player, a passer-by, a wrapper realm, the host |
| the correctness of the board and the result | nobody — both are functions of the moves | a modified front-end, an indexer |
| storage deposits | whoever sends the transaction that grows state | an opener who makes strangers pay for their table |

## Adversaries and the answers

### A1 — the opponent wants the pot without winning

Only the seat to move may `Drop`, and the seat is derived from the **caller's
address**, not from anything the call carries (`Drop` in `r/tavernfour/tavernfour.gno`).
A forfeit hands the pot to the *other* seat; a timeout claim belongs to the seat that
is waiting, and only after `runtime.ChainHeight()` passes the deadline. Neither can be
called against oneself, and neither can be called by a third party.

### A2 — a passer-by wants to move, join or cancel

Every entry point maps the caller to a seat and refuses if there is none. `Join`
requires the exact stake in `ugnot` sent with the call (a different denom is refused
rather than counted as free, and the equal-stake rule is checked before the seat is
filled). `Cancel` is the host's, and only before a guest has sat down.

### A3 — one table wants another table's money

Stakes are paid into the realm's own account; the realm keeps a running `escrow`
total and **pays only out of it**. A settlement therefore cannot reach into a stake
that belongs to another open table. Pinned by a test that plays two tables at once
and checks the second one's stake is untouched when the first settles.

### A4 — the payout is delayed or stranded

There is no claim step to forget. The winning move pays the pot in the same
transaction that ends the game, and the ladder row is written at that height. The
shortest path between "the game is decided" and "the money has moved" is one block.
`Escrow()` is a public read, so anyone can compare the realm's account balance with
the sum it owes; after three finished tables on `onyx-1` it reads `0`.

### A5 — a front-end lies about the board

Every page is rendered from state at the requested height, and `GameJSON(id)` gives a
checker the whole table in one call — 42 characters of board, every move with the
address that made it and the height it landed at, the win line index, the pot and the
deadline. `scripts/verify.py` replays that independently, and the browser table
replays it too, so the same game is checked by three implementations.

### A6 — a contract plays on a player's behalf

Every entry point starts with `runtime.AssertOriginCall()`: a call whose immediate
caller is another realm is refused. Without that, a wrapper realm could take a
player's turn (or their stake) as if the player had acted.

### A7 — what a player types breaks a page or a JSON string

Table names pass `cleanName`: trimmed, length-capped, and refused if they carry a
pipe, newline, tab, non-ASCII byte or emoji. Nothing a player types is ever printed
into a markdown table or a JSON string unescaped, which is why the pages need no
escaper and the JSON needs no library.

## Deliberate limits

- **One key is one seat.** Nothing stops a player from sitting on both sides with two
  accounts; on a testnet that is noise, in production it needs an identity layer.
- **The clock is enforced by whoever claims.** A late player is only penalised if the
  other seat sends the claim. The realm is not a keeper and does not wake up on its
  own — a scheduled keeper (a Lamplighter-style runner) would be the production answer.
- **Blocks, not seconds.** `TurnBlocks` is the only clock the realm reads, so every
  player and spectator sees the same deadline, but its wall-clock length depends on
  block time.
- **No market.** No odds, no house, no rake: exactly the two stakes move. This is a
  game with a stake, not a wager market, and nothing in the realm can be used to bet
  on someone else's game.
- **Storage deposits are the opener's.** Opening a table grows realm state and the
  opener pays for it. A game that runs long grows the move log, which is also paid by
  the players sending the transactions — no stranger is charged for someone else's game.
- **Not audited.** Small, tested, and read against the Gno VM's semantics, but no
  third party has reviewed it.

## Where to look

| claim | code | test |
|---|---|---|
| only the seat to move may drop | `Drop` | turn tests |
| gravity, no wrap, immutability | `p/c4/board.gno` `Play`/`Win` | `TestPlayLeavesTheReceiverAlone`, `TestHorizontalDoesNotWrapRows` |
| a draw refunds, a win pays 2×stake | `settle` | purse tests |
| one table cannot spend another's pot | `escrow` | `TestOneTableCannotSpendAnothersPot` |
| a claim before the deadline is refused | `ClaimTimeout` | clock tests |
| names cannot inject | `cleanName` | `TestNames` |
| pages 404 on unknown paths, columns numbered from 1 | `render.gno` | `TestPagesRenderOnChainState` |

## Reporting

Open an issue at <https://github.com/dorithesky/tavernfour/issues>. The realm holds
only testnet GNOT; issues are public on purpose.
