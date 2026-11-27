# Local run — captured output

Output of `scripts/demo-local.sh` on a throwaway local chain (gnodev, chain id `dev`), 2026-11-27.
The node and its keys are gone with the temp directory; every line below came from a real transaction.

```
== four local accounts (alice hosts, bob and carol play, dave watches)
0. alice (local) - addr: g1sry2ee5wukqjapcs9mt7s3e65er3l8m5jqy8mm 
1. bob (local) - addr: g1etsx0zss0ng8wv7r6merwtuufklxpwfsfm9z4j 
2. carol (local) - addr: g16c9hz52m60ra758pqa2p9jvxxukuv6djxgp46x 
3. dave (local) - addr: g1mfawzy7f0g4pfmkzuwekjhcscm97yg3dl0zvun 

== local node
   rpc http://127.0.0.1:26657 · gnoweb http://127.0.0.1:8888

== deploy (rules package, then the realm that imports it)
== deploying package gno.land/p/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/c4
Signed by: agent test1 (g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5)
AddPackage succeeded
TxHash:  15d2c50f667f3c06c007d8efdfe24ebf910dfacc96c2fb5cf92651c6d200b6d7
Height:  6
GasUsed: 9742114
Package: live
   live
== deploying realm gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour
Signed by: agent test1 (g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5)
AddPackage succeeded
TxHash:  f55b692ffe75e6bc5268b9a72cf9bf6b791a5436a1f883c6a01468d9a080e0ee
Height:  8
GasUsed: 60085456
Package: live
   live

== alice opens a 1 GNOT table with a 300-block clock
   alice  Open        ok  nla+CBXGJbyY+3myO06LUF9K6eAO03WYzy647xc5Qy8=
   the table page now says:
     1 GNOT held by the realm

== bob takes the other seat, matching the stake
   bob    Join        ok  Uf2ZU5RBxxG4PETM8YZ/wHRCi/BkKPIAdWdUXiBCwAw=

== the game: red (alice) down column 1, yellow (bob) answers in column 2
   alice  Drop        ok  4vwfh57w1n1psPAv1Cs+KVkB8wNkMgQlifQ3QZRm4iA=
   bob    Drop        ok  WbGPlCuRpOVypEOSAxA9jwb3O5FzTnH0BAr4fFpn2kc=
   alice  Drop        ok  Ilv6mYKN9Wm6faWImuzdFaAY8iV8K+UBUr68HHoSkdM=

== dave, who is not seated, tries to move for alice (refused)
   dave   Drop           refused: it is not your turn

   bob    Drop        ok  Eesto4IqF6chCrK3fec70VnoIj61SsCizBaEyUoHBRU=
   alice  Drop        ok  u8wsOVO7r+5+4leFGGeJP8i1/EkEMJPWRMAAOjZNrew=
   bob    Drop        ok  II/YxOz+G3fEER/8Y4eduWDNxh/U/RlPFlNdxEAeh0o=
   alice  Drop        ok  Q+Lm7axDU79O1zXHO3QEOP4dxJ82nhTHLhw19NOo1Ew=

   (the seventh move completes four in a row; the realm pays the pot in that same transaction)

== the purse after settlement
   realm escrow: (0 int64) ugnot
   alice 895136600 ugnot · bob 894625100 ugnot (each also paid gas for their own moves)

== a second table is cancelled and the stake walks back out
   carol  Open        ok  AsV1xypqsWCF7/qTgXup2p21BkA0JDJXyiozrt16xTc=
   carol  Cancel      ok  VLkWKrAzmXWi8P7VXdoDA9XzBdqwfpZ9B7BsEN09uC4=

== independent replay from chain state
table #1 · Gno Tavern vs Bob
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

== the pages
   200  http://127.0.0.1:8888/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour  (Tavern Four - gno.land)
   200  http://127.0.0.1:8888/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour:game/1  (tavernfour · realm by g1k6...f2yt - gno.land)
   200  http://127.0.0.1:8888/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour:ladder  (tavernfour · realm by g1k6...f2yt - gno.land)
   200  http://127.0.0.1:8888/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/tavernfour:how  (tavernfour · realm by g1k6...f2yt - gno.land)

== the game as JSON, straight from the realm
height: 0
data: ("{\"id\":1,\"status\":\"finished\",\"result\":\"host\",\"stake\":1000000,\"pot\":0,\"host\":{\"address\":\"g1sry2ee5wukqjapcs9mt7s3e65er3l8m5jqy8mm\",\"name\":\"Gno Tavern\"},\"guest\":{\"address\":\"g1etsx0zss0ng8wv7r6merwtuufklxpwfsfm9z4j\",\"name\":\"Bob\"},\"turn\":\"\",\"turnAddress\":\"\",\"board\":\"000000000000001000000120000012000001200000\",\"winLine\":[14,21,28,35],\"moves\":[{\"by\":\"g1sry2ee5wukqjapcs9mt7s3e65er3l8m5jqy8mm\",\"col\":0,\"row\":5,\"height\":14},{\"by\":\"g1etsx0zss0ng8wv7r6merwtuufklxpwfsfm9z4j\",\"col\":1,\"row\":5,\"height\":16},{\"by\":\"g1sry2ee5wukqjapcs9mt7s3e65er3l8m5jqy8mm\",\"col\":0,\"row\":4,\"height\":18},{\"by\":\"g1etsx0zss0ng8wv7r6

ok — the node and every key it used are gone with /tmp/tavernfour-demo
```
