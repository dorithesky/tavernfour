package tavernfour

// Lifecycle and adversarial tests for the Tavern Four realm: seating, turns,
// the clock, the purse, the ladder, the pages and the JSON the browser reads.
//
// The bank is real inside the test context. Every stake paid in is issued to
// the realm's address the way a MsgCall send would credit it, so a payout has
// real coins to move and the tests can assert that the realm's balance always
// equals what it says it holds.

import (
	"chain"
	"chain/banker"
	"strconv"
	"strings"
	"testing"

	"gno.land/p/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/c4"
)

var (
	alice = address("g1l9aypkr8xfvs82zeux486ddzec88ty69lue9de")
	bob   = address("g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj")
	carol = address("g1var589z07ppjsjd24ukm4uguzwdt0tw7g47cgm")
)

const fund int64 = 20_000_000 // 20 GNOT each, plenty for a test table

func resetState() {
	games = []*Game{}
	byID = map[uint64]*Game{}
	nextID = 0
	players = []*Player{}
	byAddr = map[string]*Player{}
	escrow = 0
	testing.SetHeight(1000)
	testing.SetOriginSend(chain.Coins{})
	testing.SetRealm(testing.NewUserRealm(alice))
	testing.IssueCoins(alice, chain.NewCoins(chain.NewCoin(Denom, fund)))
	testing.IssueCoins(bob, chain.NewCoins(chain.NewCoin(Denom, fund)))
	testing.IssueCoins(carol, chain.NewCoins(chain.NewCoin(Denom, fund)))
}

// as makes a call from a player, with the coins the message carries. The coins
// of a send are credited to the realm's address here, which is what the bank
// does for a MsgCall with -send.
func as(a address, send int64) {
	testing.SetRealm(testing.NewUserRealm(a))
	if send > 0 {
		coins := chain.NewCoins(chain.NewCoin(Denom, send))
		testing.SetOriginSend(coins)
		testing.IssueCoins(chain.PackageAddress(RealmPath), coins)
		return
	}
	testing.SetOriginSend(chain.Coins{})
}

func balance(a address) int64 {
	return banker.NewReadonlyBanker().GetCoin(a, Denom)
}

func expectPanic(t *testing.T, what string, fn func()) {
	t.Helper()
	defer func() {
		if r := recover(); r == nil {
			t.Fatalf("%s: expected a refusal, none happened", what)
		}
	}()
	fn()
}

func has(s, sub string) bool {
	return strings.Index(s, sub) >= 0
}

// open plays a table from alice's stool and returns its id.
func openTable(cur realm, stake int64, clock int64) uint64 {
	as(alice, stake)
	return Open(cur, stake, clock, "Alice")
}

func joinTable(cur realm, id uint64, who address, name string, stake int64) {
	as(who, stake)
	Join(cur, id, name)
}

func move(cur realm, id uint64, who address, col int) {
	as(who, 0)
	Drop(cur, id, col)
}

// hostWin plays a friendly game where the host (red) wins four down column 1
// while the guest answers in column 2.
func hostWin(cur realm, host address, hostName string, guest address, guestName string) {
	as(host, 0)
	id := Open(cur, 0, 300, hostName)
	as(guest, 0)
	Join(cur, id, guestName)
	for k := 0; k < 4; k++ {
		move(cur, id, host, 0)
		if k < 3 {
			move(cur, id, guest, 1)
		}
	}
}

// ---------------------------------------------------------------- the table

func TestOpenHoldsTheStake(cur realm, t *testing.T) {
	resetState()

	id := openTable(cur, 1_000_000, 300)
	if id != 1 {
		t.Fatalf("first table id = %d, want 1", id)
	}
	g := GetGame(id)
	if g == nil {
		t.Fatal("table not stored")
	}
	if g.Status != StatusOpen || g.Host != alice || g.Guest != "" {
		t.Fatalf("table state = %s/%s/%s", g.Status, g.Host, g.Guest)
	}
	if g.Purse != 1_000_000 {
		t.Fatalf("purse = %d, want the host's stake", g.Purse)
	}
	if escrow != 1_000_000 || balance(chain.PackageAddress(RealmPath)) != escrow {
		t.Fatalf("escrow = %d, realm balance = %d", escrow, balance(chain.PackageAddress(RealmPath)))
	}
	if PlayerOf(alice.String()) == nil {
		t.Fatal("the host should have a ladder row from the moment they sit down")
	}
}

func TestOpenRefusesBadStakesAndClocks(cur realm, t *testing.T) {
	resetState()

	expectPanic(t, "stake not sent", func() { as(alice, 0); Open(cur, 1_000_000, 300, "A") })
	expectPanic(t, "half the stake sent", func() { as(alice, 500_000); Open(cur, 1_000_000, 300, "A") })
	expectPanic(t, "twice the stake sent", func() { as(alice, 2_000_000); Open(cur, 1_000_000, 300, "A") })
	expectPanic(t, "coins on a free table", func() { as(alice, 1_000_000); Open(cur, 0, 300, "A") })
	expectPanic(t, "negative stake", func() { as(alice, 0); Open(cur, -1, 300, "A") })
	expectPanic(t, "stake over the cap", func() { as(alice, MaxStake+1); Open(cur, MaxStake+1, 300, "A") })
	expectPanic(t, "clock too short", func() { as(alice, 0); Open(cur, 0, MinTurnBlocks-1, "A") })
	expectPanic(t, "clock too long", func() { as(alice, 0); Open(cur, 0, MaxTurnBlocks+1, "A") })
	expectPanic(t, "a pipe in the name", func() { as(alice, 0); Open(cur, 0, 300, "a|b") })
	expectPanic(t, "a newline in the name", func() { as(alice, 0); Open(cur, 0, 300, "a\nb") })

	if GameCount() != 0 || escrow != 0 {
		t.Fatalf("refused opens left %d table(s), escrow %d", GameCount(), escrow)
	}
}

func TestOpenRefusesOtherDenominations(cur realm, t *testing.T) {
	resetState()
	testing.SetRealm(testing.NewUserRealm(alice))
	testing.SetOriginSend(chain.NewCoins(chain.NewCoin("uatom", 5)))
	expectPanic(t, "a stake paid in another denom", func() { Open(cur, 5, 300, "A") })
}

func TestJoinStartsTheGame(cur realm, t *testing.T) {
	resetState()
	id := openTable(cur, 1_000_000, 300)

	expectPanic(t, "the host taking the guest seat", func() { joinTable(cur, id, alice, "Alice again", 1_000_000) })
	expectPanic(t, "joining with half the stake", func() { joinTable(cur, id, bob, "Bob", 500_000) })
	expectPanic(t, "joining with no stake", func() { joinTable(cur, id, bob, "Bob", 0) })

	joinTable(cur, id, bob, "Bob", 1_000_000)
	g := GetGame(id)
	if g.Status != StatusLive {
		t.Fatalf("status after join = %s, want live", g.Status)
	}
	if g.Guest != bob.String() || g.GuestName != "Bob" {
		t.Fatalf("guest = %s/%s", g.Guest, g.GuestName)
	}
	if g.Turn != SeatHost {
		t.Fatal("red (the host) should move first")
	}
	if g.Purse != 2_000_000 || escrow != 2_000_000 {
		t.Fatalf("pot = %d, escrow = %d", g.Purse, escrow)
	}

	expectPanic(t, "joining a game in play", func() { joinTable(cur, id, carol, "Carol", 1_000_000) })
	expectPanic(t, "a table that does not exist", func() { joinTable(cur, 999, bob, "Bob", 0) })
}

func TestTurnsAreEnforced(cur realm, t *testing.T) {
	resetState()
	id := openTable(cur, 1_000_000, 300)

	expectPanic(t, "a move before anyone joined", func() { move(cur, id, alice, 3) })
	joinTable(cur, id, bob, "Bob", 1_000_000)

	expectPanic(t, "yellow moving first", func() { move(cur, id, bob, 3) })
	expectPanic(t, "a passer-by moving", func() { move(cur, id, carol, 3) })

	move(cur, id, alice, 3)
	g := GetGame(id)
	if g.Turn != SeatGuest {
		t.Fatal("the turn did not pass to yellow")
	}
	expectPanic(t, "red moving twice", func() { move(cur, id, alice, 4) })
	move(cur, id, bob, 4)
	if GetGame(id).Turn != SeatHost {
		t.Fatal("the turn did not pass back to red")
	}
}

func TestDropRefusesBadColumns(cur realm, t *testing.T) {
	resetState()
	id := openTable(cur, 0, 300)
	joinTable(cur, id, bob, "Bob", 0)

	expectPanic(t, "column 0", func() { move(cur, id, alice, -1) })
	expectPanic(t, "column 8", func() { move(cur, id, alice, c4.Cols) })

	// Fill column 3: red, yellow, red, yellow, red, yellow.
	for i := 0; i < 6; i++ {
		who := alice
		if i%2 == 1 {
			who = bob
		}
		move(cur, id, who, 3)
	}
	expectPanic(t, "dropping into a full column", func() { move(cur, id, alice, 3) })
	if len(GetGame(id).Moves) != 6 {
		t.Fatal("a refused drop was recorded")
	}
}

// --------------------------------------------------------------- settlement

func TestHostWinsAndThePotIsPaid(cur realm, t *testing.T) {
	resetState()
	id := openTable(cur, 1_000_000, 300)
	joinTable(cur, id, bob, "Bob", 1_000_000)

	aliceBefore := balance(alice)
	bobBefore := balance(bob)

	for i := 0; i < 4; i++ {
		move(cur, id, alice, 0)
		if i < 3 {
			move(cur, id, bob, 1)
		}
	}

	g := GetGame(id)
	if g.Status != StatusFinished || g.Result != ResultHost {
		t.Fatalf("status/result = %s/%s, want finished/host", g.Status, g.Result)
	}
	if len(g.WinLine) != 4 {
		t.Fatalf("winning line = %v, want four cells", g.WinLine)
	}
	if g.Purse != 0 || escrow != 0 {
		t.Fatalf("purse = %d, escrow = %d, want both zero", g.Purse, escrow)
	}
	if balance(alice) != aliceBefore+2_000_000 {
		t.Fatalf("host balance = %d, want %d", balance(alice), aliceBefore+2_000_000)
	}
	if balance(bob) != bobBefore {
		t.Fatalf("guest balance = %d, want %d (a loss costs only the stake already paid)", balance(bob), bobBefore)
	}
	if balance(chain.PackageAddress(RealmPath)) != escrow {
		t.Fatal("the realm holds coins it does not account for")
	}
	if has(GameJSON(id), "\"status\":\"finished\"") == false || !has(GameJSON(id), "\"result\":\"host\"") {
		t.Fatalf("GameJSON does not report the result: %s", GameJSON(id))
	}
	p := PlayerOf(alice.String())
	if p.Wins != 1 || p.Points != 3 || p.Streak != 1 || p.Won != 2_000_000 {
		t.Fatalf("host ladder row = %+v", p)
	}
	loser := PlayerOf(bob.String())
	if loser.Losses != 1 || loser.Points != 0 || loser.Streak != 0 {
		t.Fatalf("guest ladder row = %+v", loser)
	}
}

func TestGuestWinsAndThePotIsPaid(cur realm, t *testing.T) {
	resetState()
	id := openTable(cur, 500_000, 300)
	joinTable(cur, id, bob, "Bob", 500_000)
	bobBefore := balance(bob)

	// Bob drops four into column 3 while Alice spreads hers across the even
	// columns, so red never completes a line first.
	hostCols := []int{0, 2, 4, 6}
	for i := 0; i < 4; i++ {
		move(cur, id, alice, hostCols[i])
		move(cur, id, bob, 3)
	}

	g := GetGame(id)
	if g.Result != ResultGuest {
		t.Fatalf("result = %s, want guest", g.Result)
	}
	if balance(bob) != bobBefore+1_000_000 {
		t.Fatalf("guest balance = %d, want %d", balance(bob), bobBefore+1_000_000)
	}
	if escrow != 0 {
		t.Fatalf("escrow = %d after settlement", escrow)
	}
}

// drawColumns is a 42-move sequence that fills the board without any four in a
// line; each entry is a 1-based column, in turn order, red first.
var drawColumns = []int{
	3, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 4, 4, 4,
	4, 4, 4, 7, 5, 5, 5, 5, 5, 5, 6, 6, 6, 6, 6, 6, 7, 7, 7, 7, 7,
}

func TestDrawRefundsBothStakes(cur realm, t *testing.T) {
	resetState()
	id := openTable(cur, 300_000, 300)
	joinTable(cur, id, bob, "Bob", 300_000)
	aliceBefore := balance(alice)
	bobBefore := balance(bob)

	for i, col := range drawColumns {
		who := alice
		if i%2 == 1 {
			who = bob
		}
		move(cur, id, who, col-1)
	}

	g := GetGame(id)
	if g.Status != StatusFinished || g.Result != ResultDraw {
		t.Fatalf("status/result = %s/%s, want finished/draw", g.Status, g.Result)
	}
	if !g.Board.Full() {
		t.Fatal("a draw must end on a full board")
	}
	if balance(alice) != aliceBefore+300_000 || balance(bob) != bobBefore+300_000 {
		t.Fatalf("draw refunds: alice %d (want %d), bob %d (want %d)",
			balance(alice), aliceBefore+300_000, balance(bob), bobBefore+300_000)
	}
	if escrow != 0 || g.Purse != 0 {
		t.Fatalf("escrow = %d, purse = %d after a draw", escrow, g.Purse)
	}
	if p := PlayerOf(alice.String()); p.Draws != 1 || p.Points != 1 {
		t.Fatalf("draw ladder row = %+v", p)
	}
}

func TestForfeitPaysTheOtherSeat(cur realm, t *testing.T) {
	resetState()
	id := openTable(cur, 400_000, 300)
	joinTable(cur, id, bob, "Bob", 400_000)
	move(cur, id, alice, 3)
	bobBefore := balance(bob)

	as(bob, 0)
	Forfeit(cur, id)

	g := GetGame(id)
	if g.Result != ResultHost {
		t.Fatalf("result = %s, want host after the guest forfeits", g.Result)
	}
	if balance(bob) != bobBefore {
		t.Fatal("a forfeiting guest should not be paid")
	}
	if escrow != 0 {
		t.Fatalf("escrow = %d", escrow)
	}
	expectPanic(t, "forfeiting twice", func() { as(alice, 0); Forfeit(cur, id) })
	expectPanic(t, "a passer-by forfeiting", func() { as(carol, 0); Forfeit(cur, id) })
}

func TestClaimTimeout(cur realm, t *testing.T) {
	resetState()
	id := openTable(cur, 700_000, MinTurnBlocks)
	joinTable(cur, id, bob, "Bob", 700_000)

	// Bob's turn to answer Alice; Bob stalls.
	move(cur, id, alice, 2)
	testing.SetHeight(1000 + MinTurnBlocks) // exactly at the deadline: not yet

	expectPanic(t, "claiming before the clock runs out", func() { as(alice, 0); ClaimTimeout(cur, id) })
	expectPanic(t, "the player to move claiming against themselves", func() { as(bob, 0); ClaimTimeout(cur, id) })

	testing.SetHeight(1000 + MinTurnBlocks + 1)
	aliceBefore := balance(alice)
	as(alice, 0)
	ClaimTimeout(cur, id)

	g := GetGame(id)
	if g.Status != StatusFinished || g.Result != ResultHost || g.EndedAt == 0 {
		t.Fatalf("status/result = %s/%s", g.Status, g.Result)
	}
	if balance(alice) != aliceBefore+1_400_000 {
		t.Fatalf("claimant balance = %d, want %d", balance(alice), aliceBefore+1_400_000)
	}
	if escrow != 0 {
		t.Fatalf("escrow = %d", escrow)
	}
}

func TestCancelReturnsTheStake(cur realm, t *testing.T) {
	resetState()
	id := openTable(cur, 900_000, 300)
	aliceBefore := balance(alice)

	expectPanic(t, "a stranger cancelling", func() { as(bob, 0); Cancel(cur, id) })

	as(alice, 0)
	Cancel(cur, id)
	if GetGame(id).Status != StatusCancelled {
		t.Fatal("table was not cancelled")
	}
	if balance(alice) != aliceBefore+900_000 {
		t.Fatalf("host balance = %d, want the stake back (%d)", balance(alice), aliceBefore+900_000)
	}
	if escrow != 0 {
		t.Fatalf("escrow = %d after a cancel", escrow)
	}
	expectPanic(t, "cancelling twice", func() { as(alice, 0); Cancel(cur, id) })
}

func TestOneTableCannotSpendAnothersPot(cur realm, t *testing.T) {
	resetState()
	first := openTable(cur, 1_000_000, 300)
	second := openTable(cur, 2_000_000, 300)

	joinTable(cur, first, bob, "Bob", 1_000_000)
	for i := 0; i < 4; i++ {
		move(cur, first, alice, 6)
		if i < 3 {
			move(cur, first, bob, 5)
		}
	}

	if escrow != 2_000_000 {
		t.Fatalf("escrow = %d, want the second table's stake untouched", escrow)
	}
	if GetGame(second).Purse != 2_000_000 {
		t.Fatal("the second table's purse changed")
	}
	if balance(chain.PackageAddress(RealmPath)) != escrow {
		t.Fatalf("realm balance = %d, escrow = %d", balance(chain.PackageAddress(RealmPath)), escrow)
	}
}

func TestFreeTableMovesNoCoins(cur realm, t *testing.T) {
	resetState()
	id := openTable(cur, 0, 300)
	joinTable(cur, id, bob, "Bob", 0)
	for i := 0; i < 4; i++ {
		move(cur, id, alice, 0)
		if i < 3 {
			move(cur, id, bob, 1)
		}
	}
	g := GetGame(id)
	if g.Status != StatusFinished || g.Result != ResultHost {
		t.Fatalf("status/result = %s/%s", g.Status, g.Result)
	}
	if escrow != 0 || balance(chain.PackageAddress(RealmPath)) != 0 {
		t.Fatal("a friendly table touched the bank")
	}
}

func TestLadderOrdering(cur realm, t *testing.T) {
	resetState()

	// Alice hosts and beats Bob twice; Bob hosts and beats Carol once.
	hostWin(cur, alice, "Alice", bob, "Bob")
	hostWin(cur, alice, "Alice", bob, "Bob")
	hostWin(cur, bob, "Bob", carol, "Carol")

	rows := Ladder()
	if len(rows) != 3 {
		t.Fatalf("ladder has %d rows, want 3", len(rows))
	}
	if rows[0].Address != alice.String() {
		t.Fatalf("ladder top = %s, want alice", rows[0].Address)
	}
	if rows[0].Points != 6 || rows[1].Points != 3 || rows[2].Points != 0 {
		t.Fatalf("ladder points = %d/%d/%d, want 6/3/0", rows[0].Points, rows[1].Points, rows[2].Points)
	}
	for i := 1; i < len(rows); i++ {
		if rows[i].Points > rows[i-1].Points {
			t.Fatalf("ladder is not ordered by points at %d", i)
		}
	}
	if p := PlayerOf(bob.String()); p.Wins != 1 || p.Losses != 2 {
		t.Fatalf("bob's row = %+v", p)
	}
}

// ------------------------------------------------------------------ naming

func TestNames(cur realm, t *testing.T) {
	resetState()
	if got := cleanName("  Gno Tavern  "); got != "Gno Tavern" {
		t.Fatalf("trim/keep = %q", got)
	}
	if got := cleanName(""); got != "guest" {
		t.Fatalf("empty name = %q, want the default", got)
	}
	long := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
	if got := cleanName(long); len(got) != MaxNameLen {
		t.Fatalf("long name kept %d bytes, want %d", len(got), MaxNameLen)
	}
	for _, bad := range []string{"a|b", "a\nb", "a\tb", "café", "🔴"} {
		expectPanic(t, "name "+bad, func() { cleanName(bad) })
	}

	// A name that needs escaping never reaches a page.
	id := openTable(cur, 0, 300)
	if GetGame(id).HostName != "Alice" {
		t.Fatalf("host name = %q", GetGame(id).HostName)
	}
}

// ------------------------------------------------------------------ pages

func TestPagesRenderOnChainState(cur realm, t *testing.T) {
	resetState()

	home := Render("")
	if !has(home, "Tavern Four") || !has(home, "No game is in play right now") {
		t.Fatal("empty home page is wrong")
	}

	id := openTable(cur, 1_000_000, 300)
	home = Render("")
	if !has(home, "Open tables") || !has(home, "Alice") || !has(home, "1 GNOT") {
		t.Fatalf("home does not list the open table:\n%s", home)
	}

	page := Render("game/" + uitoa(id))
	if !has(page, "Table #1") || !has(page, "Waiting for a guest") {
		t.Fatalf("open table page is wrong:\n%s", page)
	}
	if !has(page, "func Join") || !has(page, "func Cancel") {
		t.Fatal("open table page does not offer join/cancel")
	}
	if !has(page, "⚪") {
		t.Fatal("the board did not render")
	}

	joinTable(cur, id, bob, "Bob", 1_000_000)
	move(cur, id, alice, 3)
	page = Render("game/" + uitoa(id))
	if !has(page, "In play") || !has(page, "🟡 yellow to move") {
		t.Fatalf("live page is wrong:\n%s", page)
	}
	if !has(page, "func Drop") || !has(page, "func Forfeit") || !has(page, "func ClaimTimeout") {
		t.Fatal("live page does not offer the live actions")
	}
	if !has(page, "🔴") || !has(page, "column 4") {
		t.Fatal("the board or the last move did not render")
	}
	if !has(page, "2 GNOT") {
		t.Fatal("the pot is not shown")
	}

	if !has(Render("ladder"), "The tavern ladder") {
		t.Fatal("ladder page is missing")
	}
	if !has(Render("how"), "Where the money lives") {
		t.Fatal("how page is missing")
	}
	if !has(Render("game/99"), "Not found") || !has(Render("nope"), "Not found") {
		t.Fatal("unknown paths should 404")
	}
}

func TestWinningBoardIsMarked(cur realm, t *testing.T) {
	resetState()
	id := openTable(cur, 0, 300)
	joinTable(cur, id, bob, "Bob", 0)
	for i := 0; i < 4; i++ {
		move(cur, id, alice, 0)
		if i < 3 {
			move(cur, id, bob, 1)
		}
	}
	page := Render("game/" + uitoa(id))
	if !has(page, "**🔴**") {
		t.Fatal("the winning line is not bolded on the page")
	}
	if !has(page, "Settled") || !has(page, "Alice wins") {
		t.Fatal("the result is not on the page")
	}
}

// ------------------------------------------------------------------- JSON

func TestGameJSONShape(cur realm, t *testing.T) {
	resetState()
	id := openTable(cur, 1_000_000, 300)
	joinTable(cur, id, bob, "Bob", 1_000_000)
	move(cur, id, alice, 0)

	js := GameJSON(id)
	for _, want := range []string{
		"\"id\":1", "\"status\":\"live\"", "\"stake\":1000000", "\"pot\":2000000",
		"\"host\":{\"address\":\"" + alice.String() + "\",\"name\":\"Alice\"}",
		"\"guest\":{\"address\":\"" + bob.String() + "\",\"name\":\"Bob\"}",
		"\"turn\":\"guest\"", "\"moves\":[{\"by\":\"" + alice.String() + "\",\"col\":0,\"row\":5",
		"\"winLine\":[]", "\"turnBlocks\":300",
	} {
		if !has(js, want) {
			t.Fatalf("GameJSON is missing %s:\n%s", want, js)
		}
	}
	if len(js) < 200 {
		t.Fatalf("GameJSON looks empty: %s", js)
	}
	if GameJSON(404) != "{}" {
		t.Fatal("an unknown table should answer with an empty object")
	}

	// The board in the JSON replays to the same position.
	boardStr := ""
	for i := 0; i+2 < len(js); i++ {
		if js[i:i+9] == "\"board\":\"" {
			boardStr = js[i+9 : i+9+42]
			break
		}
	}
	if len(boardStr) != 42 {
		t.Fatalf("board string missing from GameJSON: %s", js)
	}
	board, err := c4.Parse(boardStr)
	if err != "" {
		t.Fatalf("board does not parse: %s", err)
	}
	if board.At(5, 0) != c4.Red || len(GetGame(id).Moves) != 1 {
		t.Fatal("the JSON board does not match the move list")
	}
}

func TestLadderAndRecentJSON(cur realm, t *testing.T) {
	resetState()
	if LadderJSON() != "[]" || RecentJSON(5) != "[]" {
		t.Fatal("empty lists should be empty arrays")
	}
	id := openTable(cur, 0, 300)
	joinTable(cur, id, bob, "Bob", 0)
	js := LadderJSON()
	if !has(js, "\"name\":\"Alice\"") || !has(js, "\"points\":0") {
		t.Fatalf("ladder JSON = %s", js)
	}
	recent := RecentJSON(10)
	if !has(recent, "\"id\":1") || !has(recent, "\"status\":\"live\"") {
		t.Fatalf("recent JSON = %s", recent)
	}
	if has(RecentJSON(0), "\"id\":0") {
		t.Fatal("a zero limit must still answer with real rows")
	}
}

func TestGameCountAndDeadline(cur realm, t *testing.T) {
	resetState()
	id := openTable(cur, 0, 100)
	g := GetGame(id)
	if g.Deadline() != g.OpenedHeight+100 {
		t.Fatalf("open table deadline = %d", g.Deadline())
	}
	joinTable(cur, id, bob, "Bob", 0)
	if g.Deadline() != g.StartedAt*0+g.LastMoveHeight+100 {
		t.Fatalf("deadline after join = %d, last move height %d", g.Deadline(), g.LastMoveHeight)
	}
	if GameCount() != 1 {
		t.Fatalf("GameCount = %d", GameCount())
	}
	if PlayerOf("g1nobody") != nil {
		t.Fatal("an address that never played has a ladder row")
	}
	if GetGame(77) != nil {
		t.Fatal("GetGame on a missing id should be nil")
	}
}

func TestMoveNumbersAreOneBasedOnPages(cur realm, t *testing.T) {
	resetState()
	id := openTable(cur, 0, 300)
	joinTable(cur, id, bob, "Bob", 0)
	move(cur, id, alice, 0)
	page := Render("game/" + uitoa(id))
	if !has(page, "column 1") {
		t.Fatal("the page should number columns from 1")
	}
	if has(page, "column 0") {
		t.Fatal("the page leaked a zero-based column")
	}
	if strconv.Itoa(len(GetGame(id).Moves)) != "1" {
		t.Fatal("move was not recorded")
	}
}
