//! A play, in its game's own file (`plays-<game>.igr`): only the game on
//! screen is read, and deleting it gives its space back.
//!
//! | bytes  | field    | type                                             |
//! |--------|----------|--------------------------------------------------|
//! | 0      | flags    | u8: 1 used, 2 done together with the one before  |
//! | 1      | kind     | u8: 0 move, 1 suggestion, 2 mark, 3 work,        |
//! |        |          | 4 out, 5 step, 6 steal                           |
//! | 2..8   | seats    | see below                                        |
//! | 8..16  | time     | i64: Unix time                                   |
//! | 16..20 | amount   | u32: how much moves (move)                       |
//! | rest   | reserved | zero                                             |
//!
//! | kind       | 2      | 3       | 4        | 5      | 6      | 7     |
//! |------------|--------|---------|----------|--------|--------|-------|
//! | move       | from   | to      | resource | why    |        |       |
//! | suggestion | asker  | suspect | weapon   | room   | shower | shown |
//! | mark       | holder | card    | mark     |        |        |       |
//! | work       | place  | what    |          |        |        |       |
//! | out        | seat   |         |          |        |        |       |
//! | step       | seat   | what    |          |        |        |       |
//! | steal      | from   | to      | resource |        |        |       |
//!
//! Why a move is paid: 0 not said, 1 to 28 the rent of that place, 29 to 33
//! as in [`Why`].
//!
//! 255 is the bank in a move, nobody or an unknown card in a suggestion, and
//! the hidden cards in a mark; 254, there, the cards on the table.

use std::io;

use crate::cards::{CARDS, HIDDEN, Mark, Suggestion, TABLE};
use crate::estate::{PLACES, Work};
use crate::game::MAX_PLAYERS;
use crate::purse::MAX_RESOURCES;
use crate::store::invalid;
use crate::table::{Slot, USED, field, put};
use crate::village::Step;

const JOINED: u8 = 2;
/// The bank's place in a move.
pub const BANK: u8 = 255;
const NONE: u8 = 255;

/// Something that goes from one player to another, or to or from the bank.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Move {
    pub from: u8,
    pub to: u8,
    pub resource: u8,
    pub amount: u32,
}

/// What a payment is for, to say it later: it changes nothing.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Why {
    /// Of that place.
    Rent(u8),
    Go,
    IncomeTax,
    LuxuryTax,
    Jail,
    Repairs,
}

impl Why {
    /// The ones after the places, in order.
    const REST: [Self; 5] = [
        Self::Go,
        Self::IncomeTax,
        Self::LuxuryTax,
        Self::Jail,
        Self::Repairs,
    ];
    const AFTER_PLACES: u8 = 29;

    fn to_byte(self) -> u8 {
        match self {
            Self::Rent(place) => place + 1,
            Self::Go => Self::AFTER_PLACES,
            Self::IncomeTax => Self::AFTER_PLACES + 1,
            Self::LuxuryTax => Self::AFTER_PLACES + 2,
            Self::Jail => Self::AFTER_PLACES + 3,
            Self::Repairs => Self::AFTER_PLACES + 4,
        }
    }

    fn from_byte(b: u8) -> Option<Self> {
        match b {
            0 => None,
            1..Self::AFTER_PLACES => Some(Self::Rent(b - 1)),
            _ => Self::REST.get(usize::from(b - Self::AFTER_PLACES)).copied(),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Action {
    Move(Move),
    /// A move that says what it is for.
    Pay(Move, Why),
    Suggest(Suggestion),
    /// What the user writes by hand on the sheet.
    Mark {
        holder: u8,
        card: u8,
        mark: Mark,
    },
    /// Building on a place of the board, or mortgaging it.
    Work {
        place: u8,
        work: Work,
    },
    /// A player is bankrupt: the ones joined to it give all they had away.
    Out {
        seat: u8,
    },
    /// Building with resources.
    Step {
        seat: u8,
        step: Step,
    },
    /// One card because of the robber, which only the two of them know.
    Steal {
        from: u8,
        to: u8,
        resource: u8,
    },
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Play {
    pub time: i64,
    /// Done together with the one before (the two sides of a trade): they
    /// are undone together too.
    pub joined: bool,
    pub action: Action,
}

impl Slot for Play {
    const MAGIC: [u8; 4] = *b"IGRL";
    const VERSION: u16 = 1;

    fn to_bytes(&self) -> [u8; 32] {
        let mut b = [0; 32];
        b[0] = USED | if self.joined { JOINED } else { 0 };
        put(&mut b, 8, self.time.to_le_bytes());
        match self.action {
            Action::Move(m) => {
                put(&mut b, 2, [m.from, m.to, m.resource]);
                put(&mut b, 16, m.amount.to_le_bytes());
            }
            Action::Pay(m, why) => {
                put(&mut b, 2, [m.from, m.to, m.resource, why.to_byte()]);
                put(&mut b, 16, m.amount.to_le_bytes());
            }
            Action::Suggest(s) => {
                b[1] = 1;
                b[2] = s.asker;
                put(&mut b, 3, s.cards);
                b[6] = s.shower.unwrap_or(NONE);
                b[7] = s.shown.unwrap_or(NONE);
            }
            Action::Mark { holder, card, mark } => {
                b[1] = 2;
                put(&mut b, 2, [holder, card, mark as u8]);
            }
            Action::Work { place, work } => {
                b[1] = 3;
                put(&mut b, 2, [place, work as u8]);
            }
            Action::Out { seat } => {
                b[1] = 4;
                b[2] = seat;
            }
            Action::Step { seat, step } => {
                b[1] = 5;
                put(&mut b, 2, [seat, step as u8]);
            }
            Action::Steal { from, to, resource } => {
                b[1] = 6;
                put(&mut b, 2, [from, to, resource]);
            }
        }
        b
    }

    fn from_bytes(b: &[u8; 32]) -> io::Result<Self> {
        let seat = |s: u8| usize::from(s) < MAX_PLAYERS;
        let card = |c: u8| usize::from(c) < CARDS;
        let some = |n: u8| (n != NONE).then_some(n);
        let action = match b[1] {
            0 => {
                let [from, to, resource, why] = field(b, 2);
                if !(seat(from) || from == BANK) || !(seat(to) || to == BANK) {
                    return Err(invalid("a move between unknown players"));
                }
                let m = Move {
                    from,
                    to,
                    resource,
                    amount: u32::from_le_bytes(field(b, 16)),
                };
                match Why::from_byte(why) {
                    Some(why) => Action::Pay(m, why),
                    None if why == 0 => Action::Move(m),
                    None => return Err(invalid("a payment for something unknown")),
                }
            }
            1 => {
                let s = Suggestion {
                    asker: b[2],
                    cards: field(b, 3),
                    shower: some(b[6]),
                    shown: some(b[7]),
                };
                if !s.is_valid(MAX_PLAYERS) {
                    return Err(invalid("a suggestion that cannot be"));
                }
                Action::Suggest(s)
            }
            2 => {
                let [holder, c, mark] = field(b, 2);
                if !(seat(holder) || holder == HIDDEN || holder == TABLE) || !card(c) {
                    return Err(invalid("a mark out of the sheet"));
                }
                let mark = match mark {
                    0 => Mark::Unknown,
                    1 => Mark::Yes,
                    2 => Mark::No,
                    _ => return Err(invalid("unknown mark")),
                };
                Action::Mark {
                    holder,
                    card: c,
                    mark,
                }
            }
            3 => {
                let [place, what] = field(b, 2);
                let work = Work::ALL.get(usize::from(what));
                let Some(&work) = work.filter(|_| usize::from(place) < PLACES) else {
                    return Err(invalid("unknown work on the board"));
                };
                Action::Work { place, work }
            }
            4 if seat(b[2]) => Action::Out { seat: b[2] },
            5 => {
                let [who, what] = field(b, 2);
                let step = Step::ALL.get(usize::from(what));
                let Some(&step) = step.filter(|_| seat(who)) else {
                    return Err(invalid("an unknown step"));
                };
                Action::Step { seat: who, step }
            }
            6 if seat(b[2]) && seat(b[3]) && usize::from(b[4]) < MAX_RESOURCES => Action::Steal {
                from: b[2],
                to: b[3],
                resource: b[4],
            },
            _ => return Err(invalid("unknown play")),
        };
        Ok(Self {
            time: i64::from_le_bytes(field(b, 8)),
            joined: b[0] & JOINED != 0,
            action,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roundtrip() {
        let actions = [
            Action::Move(Move {
                from: BANK,
                to: 3,
                resource: 0,
                amount: 200,
            }),
            Action::Suggest(Suggestion {
                asker: 2,
                cards: [0, 6, 20],
                shower: Some(1),
                shown: None,
            }),
            Action::Suggest(Suggestion {
                asker: 0,
                cards: [5, 11, 12],
                shower: None,
                shown: None,
            }),
            Action::Mark {
                holder: HIDDEN,
                card: 20,
                mark: Mark::No,
            },
            Action::Work {
                place: 27,
                work: Work::Redeem,
            },
            Action::Out { seat: 7 },
            Action::Step {
                seat: 5,
                step: Step::LargestArmy,
            },
            Action::Steal {
                from: 3,
                to: 0,
                resource: 4,
            },
        ];
        for (joined, action) in actions.into_iter().enumerate() {
            let play = Play {
                time: 1_798_000_000,
                joined: joined % 2 == 1,
                action,
            };
            assert_eq!(Play::from_bytes(&play.to_bytes()).unwrap(), play);
        }
    }

    #[test]
    fn every_reason_survives() {
        let places = u8::try_from(PLACES).unwrap();
        assert_eq!(places + 1, Why::AFTER_PLACES);
        let m = Move {
            from: 1,
            to: BANK,
            resource: 0,
            amount: 100,
        };
        for why in (0..places).map(Why::Rent).chain(Why::REST) {
            let play = Play {
                time: 5,
                joined: false,
                action: Action::Pay(m, why),
            };
            let mut b = play.to_bytes();
            assert_eq!(Play::from_bytes(&b).unwrap(), play);
            b[5] = 34;
            assert!(Play::from_bytes(&b).is_err());
        }
    }

    #[test]
    fn rejects_what_it_never_writes() {
        let play = Play {
            time: 0,
            joined: false,
            action: Action::Suggest(Suggestion {
                asker: 0,
                cards: [0, 6, 12],
                shower: Some(1),
                shown: Some(6),
            }),
        };
        for (at, value) in [(1, 9), (2, 8), (3, 6), (4, 12), (5, 21), (6, 0), (7, 7)] {
            let mut b = play.to_bytes();
            b[at] = value;
            assert!(Play::from_bytes(&b).is_err(), "byte {at}");
        }
        let work = Play {
            time: 0,
            joined: false,
            action: Action::Work {
                place: 0,
                work: Work::Build,
            },
        };
        for (kind, seat, what) in [
            (3, 28, 0),
            (3, 0, 4),
            (4, 8, 0),
            (5, 8, 0),
            (5, 0, 8),
            (6, 8, 0),
            (6, 0, 8),
        ] {
            let mut b = work.to_bytes();
            put(&mut b, 1, [kind, seat, what]);
            assert!(Play::from_bytes(&b).is_err(), "kind {kind}");
        }
    }
}
