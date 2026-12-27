//! A game (`games.igr`) and its players (`players.igr`).
//!
//! Game:
//!
//! | bytes  | field    | type                                             |
//! |--------|----------|--------------------------------------------------|
//! | 0      | flags    | u8: 1 used, 2 finished                           |
//! | 1      | kind     | u8: 0 money, 1 resources, 2 detective            |
//! | 2      | board    | u8: 1 with the classic board (money), or with    |
//! |        |          | what each one builds (resources), or with the    |
//! |        |          | cards left over in the rooms (detective)         |
//! | 3      | winner   | u8: their seat and 1 more; 0 nobody              |
//! | 4..8   | name     | u32: id of its text, 0 none: since build 5, none |
//! | 8..11  | hand     | u24: the user's cards, one bit each (detective)  |
//! | 11     | extra    | u8: the seats with one card more, one bit each;  |
//! |        |          | 0 if it is not known (detective)                 |
//! | 12..20 | started  | i64: Unix time                                   |
//! | 20..24 | length   | u32: seconds it lasted, 0 until it is finished   |
//! | 24..28 | note     | u32: id of its text, 0 none                      |
//! | 28..32 | start    | u32: money each player starts with (money)       |
//! | rest   | reserved | zero                                             |
//!
//! Player:
//!
//! | bytes  | field    | type                                             |
//! |--------|----------|--------------------------------------------------|
//! | 0      | flags    | u8: 1 used                                       |
//! | 1      | seat     | u8: turn order, from 0 (the user)                |
//! | 2      | look     | u8: their piece (money) or color (detective),    |
//! |        |          | from 1; 0 none                                   |
//! | 4..8   | game     | u32: index of the game                           |
//! | 8..12  | name     | u32: id of its text, 0 none                      |
//! | rest   | reserved | zero                                             |

use std::io;

use crate::cards::Spare;
use crate::store::invalid;
use crate::table::{Slot, USED, field, put};

const FINISHED: u8 = 2;

/// The most players in a game: a seat number is always below this.
pub const MAX_PLAYERS: usize = 8;

/// What the app does for a game.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Kind {
    /// The bank of a game with money.
    Money = 0,
    /// Several resources that players get, spend and trade.
    Resources = 1,
    /// The sheet of a game of deducing three hidden cards.
    Detective = 2,
}

impl Kind {
    /// How many different things its players can have.
    #[must_use]
    pub fn resources(self) -> u8 {
        match self {
            Self::Money => 1,
            Self::Resources => 5,
            Self::Detective => 0,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Game {
    pub kind: Kind,
    pub name: u32,
    /// The user's cards, one bit each: 24 at most.
    pub hand: u32,
    /// The seats that were dealt one card more than the rest, one bit each.
    pub extra: u8,
    pub started: i64,
    pub finished: bool,
    pub length: u32,
    pub note: u32,
    pub start: u32,
    /// With the places of the classic board, with what each one builds, or
    /// with the cards left over in the rooms.
    pub board: bool,
    /// The seat of who won, once finished.
    pub winner: Option<u8>,
}

impl Game {
    /// The places of the classic board (`estate`).
    #[must_use]
    pub fn has_places(&self) -> bool {
        self.board && self.kind == Kind::Money
    }

    /// What each one builds with their resources (`village`).
    #[must_use]
    pub fn has_villages(&self) -> bool {
        self.board && self.kind == Kind::Resources
    }

    /// Where the cards are that are left once everyone has the same.
    #[must_use]
    pub fn spare(&self) -> Spare {
        match (self.board, self.extra) {
            (true, _) => Spare::Table,
            (false, 0) => Spare::Unknown,
            (false, seats) => Spare::Seats(seats),
        }
    }
}

impl Slot for Game {
    const MAGIC: [u8; 4] = *b"IGRG";
    const VERSION: u16 = 1;

    fn to_bytes(&self) -> [u8; 32] {
        let mut b = [0; 32];
        b[0] = USED | if self.finished { FINISHED } else { 0 };
        b[1] = self.kind as u8;
        b[2] = u8::from(self.board);
        b[3] = self.winner.map_or(0, |seat| seat + 1);
        put(&mut b, 4, self.name.to_le_bytes());
        put(&mut b, 8, self.hand.to_le_bytes());
        b[11] = self.extra;
        put(&mut b, 12, self.started.to_le_bytes());
        put(&mut b, 20, self.length.to_le_bytes());
        put(&mut b, 24, self.note.to_le_bytes());
        put(&mut b, 28, self.start.to_le_bytes());
        b
    }

    fn from_bytes(b: &[u8; 32]) -> io::Result<Self> {
        if usize::from(b[3]) > MAX_PLAYERS {
            return Err(invalid("an unknown winner"));
        }
        Ok(Self {
            kind: match b[1] {
                0 => Kind::Money,
                1 => Kind::Resources,
                2 => Kind::Detective,
                _ => return Err(invalid("unknown kind of game")),
            },
            name: u32::from_le_bytes(field(b, 4)),
            hand: u32::from_le_bytes([b[8], b[9], b[10], 0]),
            extra: b[11],
            started: i64::from_le_bytes(field(b, 12)),
            finished: b[0] & FINISHED != 0,
            length: u32::from_le_bytes(field(b, 20)),
            note: u32::from_le_bytes(field(b, 24)),
            start: u32::from_le_bytes(field(b, 28)),
            board: b[2] != 0,
            winner: b[3].checked_sub(1),
        })
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Player {
    pub game: u32,
    pub seat: u8,
    /// Their piece in a game of money, or their color in a detective's, from
    /// 1; 0 if they have none, as before there were any.
    pub look: u8,
    pub name: u32,
}

impl Slot for Player {
    const MAGIC: [u8; 4] = *b"IGRP";
    const VERSION: u16 = 1;

    fn to_bytes(&self) -> [u8; 32] {
        let mut b = [0; 32];
        b[0] = USED;
        b[1] = self.seat;
        b[2] = self.look;
        put(&mut b, 4, self.game.to_le_bytes());
        put(&mut b, 8, self.name.to_le_bytes());
        b
    }

    fn from_bytes(b: &[u8; 32]) -> io::Result<Self> {
        if usize::from(b[1]) >= MAX_PLAYERS {
            return Err(invalid("a seat past the last one"));
        }
        Ok(Self {
            game: u32::from_le_bytes(field(b, 4)),
            seat: b[1],
            look: b[2],
            name: u32::from_le_bytes(field(b, 8)),
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roundtrip() {
        for kind in [Kind::Money, Kind::Resources, Kind::Detective] {
            let game = Game {
                kind,
                name: 3,
                hand: 0x001F_0003,
                extra: 0b1010,
                started: 1_798_000_000,
                finished: kind == Kind::Money,
                length: 5400,
                note: 9,
                start: 1500,
                board: kind == Kind::Money,
                winner: (kind == Kind::Resources).then_some(0),
            };
            assert_eq!(Game::from_bytes(&game.to_bytes()).unwrap(), game);
        }
        let player = Player {
            game: 7,
            seat: 5,
            look: 3,
            name: 12,
        };
        assert_eq!(Player::from_bytes(&player.to_bytes()).unwrap(), player);
    }
}
