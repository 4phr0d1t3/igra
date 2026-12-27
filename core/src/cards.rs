//! The detective's sheet: what is known of each card, worked out from the
//! user's hand, the suggestions and what the user marks by hand.
//!
//! 21 cards: 6 suspects (0..6), 6 weapons (6..12) and 9 rooms (12..21). One
//! of each is hidden; the other 18 are dealt as evenly as they go. With 4
//! or 5 players some are left over: [`Spare`].
//!
//! It is the method of numbers: a suggestion someone answers without the
//! user seeing the card leaves its number on that player's three cards. Once
//! two of them are ruled out, the third one is theirs. And if their numbers
//! already need as many cards as they have left (two numbers with no card in
//! common, and two cards), they have nothing out of them.

use crate::game::MAX_PLAYERS;

pub const CARDS: usize = 21;
/// Where each kind of card starts and ends.
pub const GROUPS: [std::ops::Range<usize>; 3] = [0..6, 6..12, 12..21];
/// The hidden cards' place in a mark.
pub const HIDDEN: u8 = 255;
/// The place in a mark of the cards left on the table.
pub const TABLE: u8 = 254;
/// The hidden cards' column in a sheet.
const LAST: usize = MAX_PLAYERS;
/// The column of the cards on the table.
const ON_TABLE: usize = LAST + 1;
const COLUMNS: usize = ON_TABLE + 1;
const DEALT: usize = CARDS - GROUPS.len();

/// Where the cards are that are left once everyone has the same.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum Spare {
    /// Some of the players have them, it is not known who.
    #[default]
    Unknown,
    /// These seats have one more each, one bit for each seat.
    Seats(u8),
    /// In the rooms of the board: only who goes in sees them.
    Table,
}

/// How many are left over, among `players`.
#[must_use]
pub fn left_over(players: usize) -> usize {
    DEALT % players.max(1)
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum Mark {
    #[default]
    Unknown = 0,
    Yes = 1,
    No = 2,
}

/// Someone asks for a suspect, a weapon and a room, and the first of the
/// next players who has any of them shows one.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Suggestion {
    pub asker: u8,
    /// Suspect, weapon and room.
    pub cards: [u8; 3],
    /// Who showed a card; none if nobody could.
    pub shower: Option<u8>,
    /// Which one, if the user knows.
    pub shown: Option<u8>,
}

impl Suggestion {
    /// The card of the user's `hand` that was shown to the asker: also if it
    /// was not said, when it could only be one.
    #[must_use]
    pub fn given(&self, hand: u32) -> Option<u8> {
        if self.shower != Some(0) {
            return None;
        }
        let mut mine = self.cards.into_iter().filter(|&c| hand >> c & 1 == 1);
        self.shown
            .or_else(|| mine.next().filter(|_| mine.next().is_none()))
    }

    /// Whether it can happen among `players`.
    #[must_use]
    pub fn is_valid(&self, players: usize) -> bool {
        usize::from(self.asker) < players
            && self
                .cards
                .iter()
                .zip(GROUPS)
                .all(|(&c, group)| group.contains(&usize::from(c)))
            && self
                .shower
                .is_none_or(|s| usize::from(s) < players && s != self.asker)
            && self
                .shown
                .is_none_or(|c| self.shower.is_some() && self.cards.contains(&c))
    }
}

/// What is known, card by card.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Sheet {
    players: usize,
    /// By column (a seat, [`LAST`] for the hidden cards or [`ON_TABLE`]),
    /// then card.
    marks: [[Mark; CARDS]; COLUMNS],
    /// The fewest and the most cards each column can have.
    dealt: [(usize, usize); COLUMNS],
    /// Two things that cannot both be: something was written down wrong.
    pub conflict: bool,
}

impl Sheet {
    /// The sheet of a game of `players`, the user in seat 0 with the cards
    /// in `hand` (one bit each).
    ///
    /// `spare` says where the cards left over are, when 18 does not divide
    /// evenly.
    /// `by_hand` are the user's own marks, as (holder, card, mark), the last
    /// one of each square being the one that counts.
    #[must_use]
    pub fn new(
        players: usize,
        hand: u32,
        spare: Spare,
        suggestions: &[Suggestion],
        by_hand: &[(u8, u8, Mark)],
    ) -> Self {
        let players = players.clamp(1, MAX_PLAYERS);
        let (fewest, most) = (DEALT / players, DEALT.div_ceil(players));
        let mut dealt = [(fewest, most); COLUMNS];
        dealt[ON_TABLE] = (0, 0);
        match spare {
            Spare::Unknown => {}
            Spare::Seats(extra) => {
                for (seat, dealt) in dealt.iter_mut().take(players).enumerate() {
                    let count = if extra >> seat & 1 == 1 { most } else { fewest };
                    *dealt = (count, count);
                }
            }
            Spare::Table => {
                let left = left_over(players);
                dealt = [(fewest, fewest); COLUMNS];
                dealt[ON_TABLE] = (left, left);
            }
        }
        let mut sheet = Self {
            players,
            marks: [[Mark::Unknown; CARDS]; COLUMNS],
            dealt,
            conflict: false,
        };
        for card in 0..CARDS {
            let mine = hand >> card & 1 == 1;
            sheet.set(0, card, if mine { Mark::Yes } else { Mark::No });
        }
        let mut own = [[Mark::Unknown; CARDS]; COLUMNS];
        for &(holder, card, mark) in by_hand {
            own[column(holder)][usize::from(card)] = mark;
        }
        for (column, cards) in own.iter().enumerate() {
            for (card, &mark) in cards.iter().enumerate() {
                sheet.set(column, card, mark);
            }
        }
        for s in suggestions {
            sheet.hear(*s);
        }
        while sheet.deduce(suggestions) {}
        sheet
    }

    /// What is known of `card` for a seat, or for [`HIDDEN`] or [`TABLE`].
    #[must_use]
    pub fn mark(&self, holder: u8, card: u8) -> Mark {
        self.marks[column(holder)][usize::from(card)]
    }

    /// How many cards of a seat, or of [`TABLE`], are known, and the fewest
    /// and the most they can have.
    #[must_use]
    pub fn hand(&self, holder: u8) -> (usize, usize, usize) {
        let column = column(holder);
        let known = self.marks[column].iter().filter(|&&m| m == Mark::Yes);
        (known.count(), self.dealt[column].0, self.dealt[column].1)
    }

    /// The hidden suspect, weapon and room, those already known.
    #[must_use]
    pub fn solution(&self) -> [Option<u8>; 3] {
        GROUPS.map(|mut group| {
            group
                .find(|&c| self.marks[LAST][c] == Mark::Yes)
                .and_then(|c| u8::try_from(c).ok())
        })
    }

    /// Whether the number of `s` is still on the shower's cards: they have
    /// one of the three, but which one is not known.
    #[must_use]
    pub fn is_open(&self, s: &Suggestion) -> bool {
        s.shower
            .is_some_and(|shower| s.cards.iter().all(|&c| self.mark(shower, c) != Mark::Yes))
    }

    /// What a suggestion says right away: whoever passed has none of the
    /// three, and the card seen is the shower's.
    fn hear(&mut self, s: Suggestion) {
        let asker = usize::from(s.asker);
        for step in 1..self.players {
            let seat = (asker + step) % self.players;
            if s.shower.is_some_and(|w| usize::from(w) == seat) {
                break;
            }
            for card in s.cards {
                self.set(seat, usize::from(card), Mark::No);
            }
        }
        if let (Some(shower), Some(shown)) = (s.shower, s.shown) {
            self.set(usize::from(shower), usize::from(shown), Mark::Yes);
        }
    }

    /// One pass over every rule. True if it learned something.
    fn deduce(&mut self, suggestions: &[Suggestion]) -> bool {
        let before = self.marks;
        let (on_table, _) = self.dealt[ON_TABLE];
        let table = (on_table > 0).then_some(ON_TABLE);
        let columns: Vec<usize> = (0..self.players).chain([LAST]).chain(table).collect();

        // A card is in one place only, and it is somewhere.
        for card in 0..CARDS {
            self.settle(columns.iter().map(|&c| (c, card)), 1, 1);
        }
        // One of each kind is hidden.
        for group in GROUPS {
            self.settle(group.map(|card| (LAST, card)), 1, 1);
        }
        // Nobody has more cards than were dealt, nor fewer.
        for seat in 1..self.players {
            let (fewest, most) = self.dealt[seat];
            self.settle((0..CARDS).map(|card| (seat, card)), fewest, most);
            self.fit_numbers(seat, suggestions);
        }
        self.settle((0..CARDS).map(|c| (ON_TABLE, c)), on_table, on_table);
        // Whoever showed a card has one of the three.
        for s in suggestions {
            if let Some(shower) = s.shower {
                let cards = s.cards.map(|c| (usize::from(shower), usize::from(c)));
                self.settle(cards.into_iter(), 1, 3);
            }
        }
        self.marks != before
    }

    /// Rules out the cards that would leave one of a seat's numbers without
    /// room among the cards they have left.
    fn fit_numbers(&mut self, seat: usize, suggestions: &[Suggestion]) {
        let marks = &self.marks[seat];
        let bits = |mark| {
            (0..CARDS)
                .filter(|&c| marks[c] == mark)
                .fold(0u32, |all, c| all | 1 << c)
        };
        let (yes, unknown) = (bits(Mark::Yes), bits(Mark::Unknown));
        let left = self.dealt[seat].1.saturating_sub(yes.count_ones() as usize);
        // The cards each number can still be.
        let open: Vec<u32> = suggestions
            .iter()
            .filter(|s| s.shower.is_some_and(|w| usize::from(w) == seat))
            .map(|s| s.cards.iter().fold(0, |all, &c| all | 1u32 << c))
            .filter(|cards| cards & yes == 0)
            .map(|cards| cards & unknown)
            .collect();
        if open.is_empty() {
            return;
        }
        if !cover(&open, 0, left) {
            self.conflict = true;
            return;
        }
        for (card, mark) in self.marks[seat].iter_mut().enumerate() {
            if *mark == Mark::Unknown && !cover(&open, 1 << card, left - 1) {
                *mark = Mark::No;
            }
        }
    }

    /// Of these squares, at least `fewest` and at most `most` are a yes.
    fn settle(
        &mut self,
        squares: impl Iterator<Item = (usize, usize)> + Clone,
        fewest: usize,
        most: usize,
    ) {
        let count = |mark| {
            squares
                .clone()
                .filter(|&(column, card)| self.marks[column][card] == mark)
                .count()
        };
        let (yes, unknown) = (count(Mark::Yes), count(Mark::Unknown));
        if yes > most || yes + unknown < fewest {
            self.conflict = true;
            return;
        }
        let rest = if yes == most {
            Mark::No
        } else if yes + unknown == fewest {
            Mark::Yes
        } else {
            return;
        };
        for (column, card) in squares {
            if self.marks[column][card] == Mark::Unknown {
                self.marks[column][card] = rest;
            }
        }
    }

    /// Writes a mark; one that says the opposite of what is there is a
    /// conflict, and the first one stays.
    fn set(&mut self, column: usize, card: usize, mark: Mark) {
        let square = &mut self.marks[column][card];
        if mark == Mark::Unknown || *square == mark {
            return;
        }
        if *square == Mark::Unknown {
            *square = mark;
        } else {
            self.conflict = true;
        }
    }
}

/// Whether every number has one of its cards among `had` and `left` more.
fn cover(numbers: &[u32], had: u32, left: usize) -> bool {
    let Some(next) = numbers.iter().find(|&&cards| cards & had == 0) else {
        return true;
    };
    left > 0
        && (0..CARDS)
            .map(|card| 1 << card)
            .any(|bit| next & bit != 0 && cover(numbers, had | bit, left - 1))
}

fn column(holder: u8) -> usize {
    match holder {
        TABLE => ON_TABLE,
        _ => usize::from(holder).min(LAST),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Cards 0, 1, 6, 7, 12 and 13: six, as in a game of three.
    const HAND: u32 = 1 | 1 << 1 | 1 << 6 | 1 << 7 | 1 << 12 | 1 << 13;

    fn ask(asker: u8, cards: [u8; 3], shower: Option<u8>, shown: Option<u8>) -> Suggestion {
        let s = Suggestion {
            asker,
            cards,
            shower,
            shown,
        };
        assert!(s.is_valid(3));
        s
    }

    #[test]
    fn the_hand_is_nobody_elses() {
        let sheet = Sheet::new(3, HAND, Spare::Unknown, &[], &[]);
        assert_eq!(sheet.mark(0, 0), Mark::Yes);
        assert_eq!(sheet.mark(0, 2), Mark::No);
        assert_eq!(sheet.mark(1, 0), Mark::No);
        assert_eq!(sheet.mark(HIDDEN, 0), Mark::No);
        assert_eq!(sheet.mark(1, 2), Mark::Unknown);
        assert_eq!(sheet.solution(), [None; 3]);
        assert!(!sheet.conflict);
    }

    #[test]
    fn what_the_user_showed() {
        assert_eq!(ask(1, [0, 6, 14], Some(0), Some(6)).given(HAND), Some(6));
        // Two could be, and then only one.
        assert_eq!(ask(1, [0, 6, 14], Some(0), None).given(HAND), None);
        assert_eq!(ask(1, [0, 8, 14], Some(0), None).given(HAND), Some(0));
        assert_eq!(ask(0, [0, 6, 14], Some(1), Some(14)).given(HAND), None);
    }

    #[test]
    fn a_number_becomes_a_card_when_the_other_two_are_out() {
        // 1 asks, 2 shows one of 2, 8 and 14 without the user seeing it.
        let first = ask(1, [2, 8, 14], Some(2), None);
        let sheet = Sheet::new(3, HAND, Spare::Unknown, &[first], &[]);
        assert!(sheet.is_open(&first));
        assert_eq!(sheet.mark(2, 2), Mark::Unknown);

        // 2 passes on 2 and on 8: it was 14.
        let more = [
            first,
            ask(1, [2, 6, 12], Some(0), Some(6)),
            ask(1, [0, 8, 13], Some(0), Some(0)),
        ];
        let sheet = Sheet::new(3, HAND, Spare::Unknown, &more, &[]);
        assert_eq!(sheet.mark(2, 2), Mark::No);
        assert_eq!(sheet.mark(2, 14), Mark::Yes);
        assert_eq!(sheet.mark(1, 14), Mark::No);
        assert_eq!(sheet.mark(HIDDEN, 14), Mark::No);
        assert!(!sheet.is_open(&first));
        assert!(!sheet.conflict);
    }

    #[test]
    fn what_nobody_shows_is_hidden() {
        // The user asks for one card that is not theirs.
        let sheet = Sheet::new(
            3,
            HAND,
            Spare::Unknown,
            &[ask(0, [3, 6, 12], None, None)],
            &[],
        );
        assert_eq!(sheet.solution(), [Some(3), None, None]);
        assert_eq!(sheet.mark(HIDDEN, 4), Mark::No);
    }

    #[test]
    fn the_last_one_left_is_the_hidden_one() {
        // The user has 0 and 1: of the other suspects, only 5 is left.
        let two = [(1, 2, Mark::Yes), (1, 3, Mark::Yes)];
        let sheet = Sheet::new(3, HAND, Spare::Unknown, &[], &two);
        assert_eq!(sheet.solution(), [None; 3]);
        let three = [two[0], two[1], (2, 4, Mark::Yes)];
        let sheet = Sheet::new(3, HAND, Spare::Unknown, &[], &three);
        assert_eq!(sheet.solution(), [Some(5), None, None]);
        assert_eq!(sheet.mark(1, 5), Mark::No);
        assert!(!sheet.conflict);
    }

    #[test]
    fn a_full_hand_has_nothing_else() {
        let by_hand: Vec<_> = [2, 3, 8, 9, 14, 15].map(|c| (1, c, Mark::Yes)).into();
        let sheet = Sheet::new(3, HAND, Spare::Unknown, &[], &by_hand);
        assert_eq!(sheet.mark(1, 20), Mark::No);
        assert_eq!(sheet.mark(2, 20), Mark::Unknown);
        assert!(!sheet.conflict);
    }

    /// Six players, three cards each: the user has 0, 6 and 12.
    #[test]
    fn numbers_with_nothing_in_common_fill_the_hand() {
        let ask = |asker, cards| Suggestion {
            asker,
            cards,
            shower: Some(1),
            shown: None,
        };
        let said = [ask(0, [1, 7, 13]), ask(5, [2, 8, 14])];
        let hand = 1 | 1 << 6 | 1 << 12;
        // Three cards and two numbers: room for one more.
        let sheet = Sheet::new(6, hand, Spare::Unknown, &said, &[]);
        assert_eq!(sheet.mark(1, 20), Mark::Unknown);
        // One of the three known, two numbers for the other two.
        let seen = [(1, 19, Mark::Yes)];
        let sheet = Sheet::new(6, hand, Spare::Unknown, &said, &seen);
        assert_eq!(sheet.mark(1, 20), Mark::No);
        assert_eq!(sheet.mark(1, 3), Mark::No);
        assert_eq!(sheet.mark(1, 13), Mark::Unknown);
        assert!(!sheet.conflict);
        // Two of the three known: the card left is in both, and there is none.
        let wrong = [(1, 19, Mark::Yes), (1, 20, Mark::Yes)];
        assert!(Sheet::new(6, hand, Spare::Unknown, &said, &wrong).conflict);
    }

    #[test]
    fn who_has_one_card_more() {
        // Four players: 5, 5, 4 and 4. The user has 0, 1, 6, 7 and 12.
        let hand = 1 | 1 << 1 | 1 << 6 | 1 << 7 | 1 << 12;
        let four: Vec<_> = [2, 3, 8, 9].map(|c| (2, c, Mark::Yes)).into();
        let sheet = Sheet::new(4, hand, Spare::Unknown, &[], &four);
        assert_eq!(sheet.mark(2, 20), Mark::Unknown);
        let sheet = Sheet::new(4, hand, Spare::Seats(0b0011), &[], &four);
        assert_eq!(sheet.mark(2, 20), Mark::No);
        assert_eq!((sheet.hand(2), sheet.hand(1)), ((4, 4, 4), (0, 5, 5)));
        assert_eq!(
            Sheet::new(4, hand, Spare::Unknown, &[], &[]).hand(1),
            (0, 4, 5)
        );
    }

    #[test]
    fn the_last_mark_counts_and_opposites_are_told() {
        let erased = [(1, 2, Mark::Yes), (1, 2, Mark::Unknown)];
        assert_eq!(
            Sheet::new(3, HAND, Spare::Unknown, &[], &erased).mark(1, 2),
            Mark::Unknown
        );

        let wrong = [(1, 0, Mark::Yes)];
        assert!(Sheet::new(3, HAND, Spare::Unknown, &[], &wrong).conflict);
    }

    #[test]
    fn the_cards_left_over_can_be_on_the_table() {
        // Four each, and two on the table.
        let hand = 1 | 1 << 1 | 1 << 6 | 1 << 7;
        let sheet = |by_hand: &[_]| Sheet::new(4, hand, Spare::Table, &[], by_hand);
        assert_eq!(sheet(&[]).hand(TABLE), (0, 2, 2));
        assert_eq!(sheet(&[]).hand(1), (0, 4, 4));

        // Nobody has it: it is hidden, or on the table.
        let nobody = [1, 2, 3].map(|seat| (seat, 14, Mark::No));
        assert_eq!(sheet(&nobody).mark(HIDDEN, 14), Mark::Unknown);
        let old = Sheet::new(4, hand, Spare::Unknown, &[], &nobody);
        assert_eq!(old.mark(HIDDEN, 14), Mark::Yes);

        // The two of the table seen, no other is there.
        let seen = [(TABLE, 14, Mark::Yes), (TABLE, 15, Mark::Yes)];
        let sheet = sheet(&seen);
        assert_eq!(sheet.mark(HIDDEN, 14), Mark::No);
        assert_eq!(sheet.mark(1, 14), Mark::No);
        assert_eq!(sheet.mark(TABLE, 16), Mark::No);
        assert!(!sheet.conflict);
    }

    /// Whole games dealt at random: the sheet never says something false.
    #[test]
    fn it_is_never_wrong() {
        let mut seed = 0x9E37_79B9_7F4A_7C15_u64;
        let mut random = move |n: usize| {
            seed ^= seed << 13;
            seed ^= seed >> 7;
            seed ^= seed << 17;
            usize::try_from(seed % n as u64).unwrap()
        };
        let mut solved = 0;
        for round in 0..300 {
            let players = 3 + round % 4;
            let on_table = round % 12 >= 8 && left_over(players) > 0;
            // Where each card is.
            let mut at = [LAST; CARDS];
            let hidden = GROUPS.map(|g| g.start + random(g.len()));
            let mut deck: Vec<usize> = (0..CARDS).filter(|c| !hidden.contains(c)).collect();
            let mut seat = 0;
            if on_table {
                for _ in 0..left_over(players) {
                    at[deck.swap_remove(random(deck.len()))] = ON_TABLE;
                }
            }
            while !deck.is_empty() {
                at[deck.swap_remove(random(deck.len()))] = seat;
                seat = (seat + 1) % players;
            }
            let hand = (0..CARDS)
                .filter(|&c| at[c] == 0)
                .fold(0, |h, c| h | 1 << c);

            let mut said = Vec::new();
            for turn in 0..40 {
                let asker = turn % players;
                let cards = GROUPS.map(|g| u8::try_from(g.start + random(g.len())).unwrap());
                let shower = (1..players)
                    .map(|step| (asker + step) % players)
                    .find(|&s| cards.iter().any(|&c| at[usize::from(c)] == s));
                let has: Vec<u8> = cards
                    .into_iter()
                    .filter(|&c| Some(at[usize::from(c)]) == shower)
                    .collect();
                let user = asker == 0 || shower == Some(0);
                said.push(Suggestion {
                    asker: u8::try_from(asker).unwrap(),
                    cards,
                    shower: shower.map(|s| u8::try_from(s).unwrap()),
                    shown: (user && !has.is_empty()).then(|| has[random(has.len())]),
                });
            }

            // On the table, or knowing who has one more, or not.
            let spare = if on_table {
                Spare::Table
            } else if round % 12 < 4 {
                Spare::Seats((0..left_over(players)).fold(0, |e, seat| e | 1 << seat))
            } else {
                Spare::Unknown
            };
            let sheet = Sheet::new(players, hand, spare, &said, &[]);
            assert!(!sheet.conflict);
            for holder in (0..players).chain([LAST, ON_TABLE]) {
                for (card, &place) in at.iter().enumerate() {
                    match sheet.marks[holder][card] {
                        Mark::Yes => assert_eq!(place, holder),
                        Mark::No => assert_ne!(place, holder),
                        Mark::Unknown => {}
                    }
                }
            }
            solved += usize::from(sheet.solution().iter().all(Option::is_some));
        }
        // And it is useful, even with everyone asking at random for 40 turns.
        assert!(solved > 100, "only {solved} of 300");
    }
}
