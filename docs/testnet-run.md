# Onyx testnet run — three tables, end to end

Every transaction below is on the public Gno.land testnet `onyx-1` and stays there.
The deploy and the tables ran 2026-11-27 10:46–10:52 UTC (19:48–19:52 KST) by two of the
project's own keys, through `gnomcp` (the `default` key is the deployer,
`g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt`; `p2` is a second key funded from the
faucet). Nothing below was simulated.

## 1. Deployment

| package | path | status | deploy tx | height |
|---|---|---|---|---|
| rules | `gno.land/p/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/c4` | **live** | `8fffa7a7fa5b818a4aa7905a53edc8addd4966c87cb073129ce4f3360c04919f` | 1449117 (10:46:16 UTC) |
| table | `gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour` | **live** | `ca224f8518aa99b20fbb849fe81b37530022f3c2f528279443ed6d33ed28b925` | 1449126 (10:46:51 UTC) |

The realm deployed `inert` (Onyx runs `vm:p:code_submission_policy = inert`, so a package
waits for an approver) and a package approver enabled it; it has been reading and writing
since. No source changed between deploy and approval.

- both hashes above are `sha256(tx bytes)` of the transactions in those blocks; the realm's
  block also carried an unrelated 340-byte transaction, which is why it has two.

## 2. Table #1 — a full game, red wins, the pot pays itself

Host `default` (`g1k6cl2…`) as red, guest `p2` (`g1stakw7…`) as yellow. Stake 1 GNOT a seat,
clock 300 blocks a move.

| # | key | call | what | tx | height |
|---|---|---|---|---|---|
| 1 | default | `Open` | open a 1 GNOT table, 300-block clock | `f29acb93482753f9edcdc048157749a1eada1d780dec47a03e798b6367c54b1b` | 1449150 |
| 2 | p2 | `Join` | take the yellow seat, matching the stake | `3c9855f267ecf0723164ee6f0c126676e4cfe767ef97f7439d18cdb887091df7` | 1449151 |
| 3 | default | `Drop` | red, column 1 | `da7be85ef8eb8523aa08d43f79057153b0414b31f64d73c0dcf3315c423b1f90` | 1449152 |
| 4 | p2 | `Drop` | yellow, column 2 | `6b2231632816969b227894f82cdb6d5fa7d35a3c653373810f0d5dd05770f6f3` | 1449153 |
| 5 | default | `Drop` | red, column 1 | `7871a234ce03dd3d2b9c17ad66397e0a7fdcc62243879de484863de30627cfe4` | 1449154 |
| 6 | p2 | `Drop` | yellow, column 2 | `ee68f8ba530a670729ebe2660c4d1845902839ef1a7a29bce8d087ef0421b403` | 1449155 |
| 7 | default | `Drop` | red, column 1 | `b2bc786f5daf7160fac6292da8b7d2f33d7928281090482f3b4a2815b4c12660` | 1449156 |
| 8 | p2 | `Drop` | yellow, column 2 | `224682a584549272435f09b7192a33873630ec064dc24e469a5fc1b5313f417d` | 1449157 |
| 9 | default | `Drop` | red, column 1 — **four in a row, pot paid here** | `dde8fe043a927c1286c52725a012e7a262abf9ef613ddcb7c5f610db841509f3` | 1449158 |

The board this leaves, and the winning line `[14, 21, 28, 35]` (column 1, rows 3–6):

```
· · · · · · ·
· · · · · · ·
R · · · · · ·
R Y · · · · ·
R Y · · · · ·
R Y · · · · ·
```

`GameJSON(1)` after the last move reports `"status":"finished"`, `"result":"host"`,
`"pot":0` — the 2 GNOT pot left the realm in transaction 9. `Escrow()` reads `0`.

## 3. Table #2 — a forfeit

| # | key | call | what | tx | height |
|---|---|---|---|---|---|
| 1 | p2 | `Open` | open a second 1 GNOT table | `94245cdfcd1b081957ea7b335af6423760b89fe2c9e7d4651784f8526ff60cf5` | 1449164 |
| 2 | default | `Join` | take the yellow seat | `166e48a302c1aaa1002f2d6868d9fd8faa1eef6de5b854500da498836895b864` | 1449166 |
| 3 | p2 | `Drop` | red, column 4 | `f51d76666a0ba98aa2a15f5b789abf163fa0d4787c12d76d2927603f4e0e5732` | 1449167 |
| 4 | default | `Forfeit` | yellow walks away; red takes the pot | `9fcd854aa5b7a0843d0f83b5b2eec5c8252066d50b90a57b008557bea71161cb` | 1449168 |

## 4. Table #3 — opened and cancelled, the stake walks back out

| # | key | call | what | tx | height |
|---|---|---|---|---|---|
| 1 | default | `Open` | open a 0.2 GNOT table | `589e8a4df83d4f47d7fe6e245bf7b43ddfd11183ce11a8d67293570a77825e66` | 1449169 |
| 2 | default | `Cancel` | close it; the stake returns to the host | `d7256eda4d3cc4e7317555ac0013c6dd02229e1b5d8cab0a48869f7dec34e9a5` | 1449170 |

## 5. Verification

`scripts/verify.py` replays each table from chain state and checks the board and the result
against the moves:

```
$ scripts/verify.py --rpc https://rpc.onyx.testnets.gno.land:443 --game 1
[ok] every move alternates, lands by gravity and precedes the result
[ok] the board on chain equals the replayed board
[ok] the result follows from the board (host)
[ok] the winning line marked on chain is the line the board has
[ok] the pot is empty after settlement
OK — the board and the result follow from the moves on chain.
```

Games 2 and 3 pass the same checks (game 2 is settled by a forfeit, which the board cannot
show, and game 3 is a cancelled table that holds nothing).

`LadderJSON()` afterwards:

```json
[{"address":"g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt","name":"pickle-scout","games":2,"wins":1,"losses":1,"draws":0,"points":3,"streak":0,"won":2000000},
 {"address":"g1stakw7kwl9q7ks78h3ve90urkh07eqzagmcr0p","name":"tavern-goer","games":2,"wins":1,"losses":1,"draws":0,"points":3,"streak":1,"won":2000000}]
```

## 6. The pages

| page | url |
|---|---|
| lobby | <https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour> |
| table #1 | <https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour:game/1> |
| table #2 | <https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour:game/2> |
| ladder | <https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour:ladder> |
| how it works | <https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour:how> |
