package c4

import (
	"strings"
	"testing"
)

// rows builds a board from strings, top row first: '0' empty, '1' red,
// '2' yellow. It is how every fixed position below is written down.
func rows(top ...string) Board {
	b, err := Parse(strings.Join(top, ""))
	if err != "" {
		panic(err)
	}
	return b
}

// ------------------------------------------------------------- drop physics

func TestEmptyBoard(t *testing.T) {
	b := New()
	if b.Full() {
		t.Fatal("a new board is not full")
	}
	if got := len(b.Legal()); got != Cols {
		t.Fatalf("legal columns = %d, want %d", got, Cols)
	}
	for col := 0; col < Cols; col++ {
		if got := b.LandRow(col); got != Rows-1 {
			t.Fatalf("land row in empty column %d = %d, want %d", col, got, Rows-1)
		}
	}
	if b.HasWinner() {
		t.Fatal("empty board has a winner")
	}
}

func TestDropStacksFromTheBottom(t *testing.T) {
	b := New()
	want := []int{5, 4, 3, 2, 1, 0}
	for i := 0; i < Rows; i++ {
		next, row, err := b.Play(Red, 3)
		if err != "" {
			t.Fatalf("drop %d refused: %s", i, err)
		}
		if row != want[i] {
			t.Fatalf("drop %d landed on row %d, want %d", i, row, want[i])
		}
		b = next
	}
	if b.LandRow(3) != -1 {
		t.Fatal("a column of six should be full")
	}
	if _, _, err := b.Play(Yellow, 3); err != "column is full" {
		t.Fatalf("seventh drop error = %q, want %q", err, "column is full")
	}
	if len(b.Legal()) != Cols-1 {
		t.Fatalf("legal columns = %d, want %d", len(b.Legal()), Cols-1)
	}
}

func TestPlayLeavesTheReceiverAlone(t *testing.T) {
	b := New()
	next, _, _ := b.Play(Red, 0)
	if b.At(Rows-1, 0) != Empty {
		t.Fatal("Play mutated the board it was given")
	}
	if next.At(Rows-1, 0) != Red {
		t.Fatal("Play did not place the disc on the returned board")
	}
}

func TestPlayRefusesBadInput(t *testing.T) {
	b := New()
	for _, col := range []int{-1, Cols, 99} {
		if _, _, err := b.Play(Red, col); err == "" {
			t.Fatalf("column %d was accepted", col)
		}
	}
	for _, cell := range []uint8{Empty, 3, 255} {
		if _, _, err := b.Play(cell, 0); err == "" {
			t.Fatalf("colour %d was accepted", cell)
		}
	}
	if len(b.Legal()) != Cols {
		t.Fatal("refused drops must not fill the board")
	}
}

func TestFullBoard(t *testing.T) {
	draw := rows(
		"1122112",
		"2211221",
		"1122112",
		"2211221",
		"1122112",
		"2211221",
	)
	if !draw.Full() {
		t.Fatal("a full board should report full")
	}
	if len(draw.Legal()) != 0 {
		t.Fatalf("legal columns on a full board = %d, want 0", len(draw.Legal()))
	}
	if draw.HasWinner() {
		t.Fatal("the checkerboard draw position has a line")
	}
}

// ------------------------------------------------------------------ winning

func TestHorizontalWin(t *testing.T) {
	b := rows(
		"0000000",
		"0000000",
		"0000000",
		"0000000",
		"0000000",
		"1111000",
	)
	cell, line, ok := b.Winner()
	if !ok || cell != Red {
		t.Fatalf("winner = %d/%v, want red", cell, ok)
	}
	if len(line) != WinLength {
		t.Fatalf("winning line has %d cells, want %d", len(line), WinLength)
	}
	if line[0] != 35 || line[3] != 38 {
		t.Fatalf("winning line = %v, want row 5 columns 0..3", line)
	}
}

func TestHorizontalWinAtTheRightEdge(t *testing.T) {
	b := rows(
		"0000000",
		"0000000",
		"0000000",
		"0000000",
		"0000000",
		"0002222",
	)
	cell, _, ok := b.Winner()
	if !ok || cell != Yellow {
		t.Fatal("four at the right edge should win")
	}
}

func TestHorizontalDoesNotWrapRows(t *testing.T) {
	// Three at the end of one row and one at the start of the next are not a
	// line; an index-arithmetic checker that forgets the row width says they
	// are.
	b := rows(
		"0000111",
		"1000000",
		"0000000",
		"0000000",
		"0000000",
		"0000000",
	)
	if b.HasWinner() {
		t.Fatal("row wrapping counted as a line")
	}
}

func TestVerticalWin(t *testing.T) {
	b := rows(
		"0000000",
		"0002000",
		"0002000",
		"0002000",
		"0002000",
		"0001000",
	)
	cell, line, ok := b.Winner()
	if !ok || cell != Yellow {
		t.Fatalf("winner = %d/%v, want yellow", cell, ok)
	}
	if line[0] != 1*Cols+3 || line[3] != 4*Cols+3 {
		t.Fatalf("winning line = %v, want column 3 rows 1..4", line)
	}
}

func TestVerticalWinAtTheBottom(t *testing.T) {
	b := rows(
		"0000000",
		"0000000",
		"0000000",
		"1000000",
		"1000000",
		"1000000",
	)
	if b.HasWinner() {
		t.Fatal("three high is not four")
	}
	next, _, _ := b.Play(Red, 0)
	if !next.HasWinner() {
		t.Fatal("the fourth disc down should win")
	}
}

func TestDiagonalDownRight(t *testing.T) {
	b := rows(
		"0000000",
		"0000000",
		"1000000",
		"0100000",
		"0010000",
		"0001000",
	)
	cell, _, ok := b.Winner()
	if !ok || cell != Red {
		t.Fatal("a down-right diagonal should win")
	}
}

func TestDiagonalUpRight(t *testing.T) {
	b := rows(
		"0000000",
		"0000000",
		"0001000",
		"0010000",
		"0100000",
		"1000000",
	)
	cell, _, ok := b.Winner()
	if !ok || cell != Red {
		t.Fatal("an up-right diagonal should win")
	}
}

func TestThreeIsNotFour(t *testing.T) {
	b := rows(
		"0000000",
		"0000000",
		"0000000",
		"0000000",
		"0000000",
		"1110000",
	)
	if b.HasWinner() {
		t.Fatal("three in a row is not a win")
	}
	// A gap does not count either.
	gap := rows(
		"0000000",
		"0000000",
		"0000000",
		"0000000",
		"0000000",
		"1101100",
	)
	if gap.HasWinner() {
		t.Fatal("two and two with a gap is not a win")
	}
}

func TestOppositeDiscBreaksTheLine(t *testing.T) {
	b := rows(
		"0000000",
		"0000000",
		"0000000",
		"0000000",
		"0000000",
		"1121100",
	)
	if b.HasWinner() {
		t.Fatal("an opponent disc did not break the line")
	}
}

// A whole game: red builds the fourth row of column 0 while yellow answers
// beside it. The win must land exactly on the last move.
func TestPlayedGame(t *testing.T) {
	b := New()
	moves := []struct {
		cell uint8
		col  int
	}{
		{Red, 0}, {Yellow, 1},
		{Red, 0}, {Yellow, 1},
		{Red, 0}, {Yellow, 1},
		{Red, 0},
	}
	for i, m := range moves {
		next, _, err := b.Play(m.cell, m.col)
		if err != "" {
			t.Fatalf("move %d refused: %s", i, err)
		}
		b = next
		wantWin := i == len(moves)-1
		if b.HasWinner() != wantWin {
			t.Fatalf("after move %d winner = %v, want %v", i, b.HasWinner(), wantWin)
		}
	}
}

// -------------------------------------------------------------- board format

func TestStringAndParseRoundTrip(t *testing.T) {
	b := rows(
		"0000000",
		"0000000",
		"0010000",
		"0020000",
		"0120000",
		"1212000",
	)
	back, err := Parse(b.String())
	if err != "" {
		t.Fatalf("parse refused our own string: %s", err)
	}
	if back.String() != b.String() {
		t.Fatalf("round trip changed the board: %s != %s", back.String(), b.String())
	}
	if len(b.String()) != Rows*Cols {
		t.Fatalf("string length = %d, want %d", len(b.String()), Rows*Cols)
	}
}

func TestParseRefusesJunk(t *testing.T) {
	for _, s := range []string{"", "0000", strings.Repeat("0", 43), strings.Repeat("0", 41) + "x"} {
		if _, err := Parse(s); err == "" {
			t.Fatalf("%q was accepted", s)
		}
	}
}

func TestColourHelpers(t *testing.T) {
	if Other(Red) != Yellow || Other(Yellow) != Red {
		t.Fatal("Other must swap the two colours")
	}
	if Name(Red) != "red" || Name(Yellow) != "yellow" || Name(Empty) != "empty" {
		t.Fatal("Name is wrong")
	}
	if ValidColour(Empty) || !ValidColour(Red) || !ValidColour(Yellow) || ValidColour(3) {
		t.Fatal("ValidColour is wrong")
	}
}

// A long deterministic sequence of drops must never place a disc twice in the
// same cell, and must fill the board in 42 moves.
func TestDropsFillTheBoardWithoutOverlap(t *testing.T) {
	b := New()
	cols := []int{3, 3, 2, 4, 2, 4, 1, 5, 1, 5, 0, 6, 0, 6, 3, 3, 2, 4, 2, 4, 1, 5, 1, 5, 0, 6, 0, 6, 3, 3, 2, 4, 2, 4, 1, 5, 1, 5, 0, 6, 0, 6}
	seen := map[int]bool{}
	for i, col := range cols {
		next, row, err := b.Play(Red, col)
		if err != "" {
			t.Fatalf("move %d into column %d refused after %d moves: %s", i, col, i, err)
		}
		idx := row*Cols + col
		if seen[idx] {
			t.Fatalf("cell %d was filled twice", idx)
		}
		seen[idx] = true
		b = next
	}
	if !b.Full() {
		t.Fatal("42 drops did not fill the board")
	}
	if len(seen) != Rows*Cols {
		t.Fatalf("filled %d cells, want %d", len(seen), Rows*Cols)
	}
}
