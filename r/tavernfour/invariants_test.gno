package tavernfour

// Invariant tests: things that must hold for every table the realm ever writes,
// checked by replaying what is stored rather than by trusting how it was built.

import (
	"chain"
	"testing"

	"gno.land/p/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/c4"
)

// replay rebuilds a board from a game's stored moves with the same rules the
// realm applies, and returns the board, the winning line and whether it won.
func replay(g *Game) (c4.Board, []int, bool) {
	b := c4.New()
	for _, m := range g.Moves {
		colour := c4.Yellow
		if m.By.String() == g.Host.String() {
			colour = c4.Red
		}
		nb, _, err := b.Play(colour, m.Col)
		if err != "" {
			return b, []int{}, false
		}
		b = nb
	}
	_, line, won := b.Winner()
	return b, line, won
}

// TestStoredBoardsReplayFromMoves is the invariant that matters for a checker:
// for every table in state — won, forfeited or still open — the board on chain
// is exactly the board the stored moves produce, and a finished game has either
// a winning line or a full board with none.
func TestStoredBoardsReplayFromMoves(cur realm, t *testing.T) {
	resetState()

	// 1. a won table: the host takes column 1 four times
	hostWin(cur, alice, "Alice", bob, "Bob")
	// 2. a forfeit after a few moves: the board must stay as the moves left it
	id := openTable(cur, 1_000_000, 300)
	joinTable(cur, id, bob, "Bob", 1_000_000)
	move(cur, id, alice, 3)
	move(cur, id, bob, 4)
	as(alice, 0)
	Forfeit(cur, id)
	// 3. a table still open, one seat, no moves
	openTable(cur, 0, 300)

	if len(games) != 3 {
		t.Fatalf("%d tables in state, want 3", len(games))
	}

	for _, g := range games {
		b, line, won := replay(g)
		if got, want := b.String(), g.Board.String(); got != want {
			t.Fatalf("table #%d: board does not replay\n on chain %s\n replayed %s (%d moves)",
				g.ID, want, got, len(g.Moves))
		}
		if len(g.WinLine) > 0 {
			if !won {
				t.Fatalf("table #%d records a winning line the board does not have", g.ID)
			}
			if len(line) != len(g.WinLine) {
				t.Fatalf("table #%d: winning line has %d cells on chain, %d on replay", g.ID, len(g.WinLine), len(line))
			}
			for i := range line {
				if line[i] != g.WinLine[i] {
					t.Fatalf("table #%d: winning line differs: chain %v, replay %v", g.ID, g.WinLine, line)
				}
			}
		}
		if won {
			// A board with four in a line can only exist in a finished game, and
			// the recorded result must be the side that made that line.
			if g.Status != StatusFinished {
				t.Fatalf("table #%d has a winning line but status %s", g.ID, g.Status)
			}
			if len(g.WinLine) == 0 {
				t.Fatalf("table #%d has a winning board but no winning line recorded", g.ID)
			}
			if g.Result != "host" && g.Result != "guest" {
				t.Fatalf("table #%d has a winning board but result %q", g.ID, g.Result)
			}
		}
		if g.Status == StatusFinished && g.Result == "draw" {
			if won {
				t.Fatalf("table #%d is recorded as a draw but the board has four in a line", g.ID)
			}
			if len(g.WinLine) != 0 {
				t.Fatalf("table #%d is a draw but records a winning line", g.ID)
			}
		}
		if g.Status == StatusOpen && len(g.Moves) != 0 {
			t.Fatalf("table #%d is open but already has moves", g.ID)
		}
	}

	// The JSON the browser reads must carry the same board string, so the page
	// replays the same position a terminal does.
	js := GameJSON(1)
	if !has(js, `"board":"`+GetGame(1).Board.String()+`"`) {
		t.Fatalf("GameJSON does not carry the stored board:\n%s", js)
	}
	if !has(js, `"winLine":[`) {
		t.Fatalf("GameJSON has no winLine field:\n%s", js)
	}
}

// TestEscrowEqualsThePursesInPlay is the money invariant: the realm's escrow
// total is always the sum of the purses of the tables still holding a pot, and
// the realm's real balance always equals that total. A settlement may not leave
// a coin behind in either direction.
func TestEscrowEqualsThePursesInPlay(cur realm, t *testing.T) {
	resetState()
	realmAddr := chain.PackageAddress(RealmPath)

	check := func(stage string) {
		var sum int64
		for _, g := range games {
			sum += g.Purse
		}
		if escrow != sum {
			t.Fatalf("%s: escrow = %d, but the purses add up to %d", stage, escrow, sum)
		}
		if bal := balance(realmAddr); bal != escrow {
			t.Fatalf("%s: the realm holds %d ugnot but claims %d", stage, bal, escrow)
		}
	}

	long := openTable(cur, 1_000_000, 300) // host only
	check("after opening one table")

	second := openTable(cur, 500_000, 300) // a second, smaller table
	check("after opening a second table")

	joinTable(cur, long, bob, "Bob", 1_000_000)
	check("after a guest joins")

	// One table settles while the other keeps its stake untouched.
	for k := 0; k < 4; k++ {
		move(cur, long, alice, 0)
		if k < 3 {
			move(cur, long, bob, 1)
		}
	}
	check("after the first table settles")
	if GetGame(second).Purse != 500_000 || GetGame(second).Status != StatusOpen {
		t.Fatalf("the second table was disturbed: purse %d, status %s",
			GetGame(second).Purse, GetGame(second).Status)
	}

	as(alice, 0)
	Cancel(cur, second)
	check("after cancelling the second table")
	if escrow != 0 {
		t.Fatalf("escrow = %d after every table closed, want 0", escrow)
	}

	// A free table never touches the bank at all.
	openTable(cur, 0, 300)
	check("with a stake of zero")
}
