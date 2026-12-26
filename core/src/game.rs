//! A game (`games.igr`) and its players (`players.igr`).
//!
//! Game:
//!
//! | bytes  | field    | type                                             |
//! |--------|----------|--------------------------------------------------|
//! | 0      | flags    | u8: 1 used, 2 finished                           |
//! | 1      | kind     | u8: 0 money, 1 resources, 2 detective            |
//! | 4..8   | name     | u32: id of its text                              |
//! | 8..12  | hand     | u32: the user's cards, one bit each (detective)  |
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
//! | 4..8   | game     | u32: index of the game                           |
//! | 8..12  | name     | u32: id of its text, 0 none                      |
//! | rest   | reserved | zero                                             |

use std::io;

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
    pub hand: u32,
    pub started: i64,
    pub finished: bool,
    pub length: u32,
    pub note: u32,
    pub start: u32,
}

impl Slot for Game {
    const MAGIC: [u8; 4] = *b"IGRG";
    const VERSION: u16 = 1;

    fn to_bytes(&self) -> [u8; 32] {
        let mut b = [0; 32];
        b[0] = USED | if self.finished { FINISHED } else { 0 };
        b[1] = self.kind as u8;
        put(&mut b, 4, self.name.to_le_bytes());
        put(&mut b, 8, self.hand.to_le_bytes());
        put(&mut b, 12, self.started.to_le_bytes());
        put(&mut b, 20, self.length.to_le_bytes());
        put(&mut b, 24, self.note.to_le_bytes());
        put(&mut b, 28, self.start.to_le_bytes());
        b
    }

    fn from_bytes(b: &[u8; 32]) -> io::Result<Self> {
        Ok(Self {
            kind: match b[1] {
                0 => Kind::Money,
                1 => Kind::Resources,
                2 => Kind::Detective,
                _ => return Err(invalid("unknown kind of game")),
            },
            name: u32::from_le_bytes(field(b, 4)),
            hand: u32::from_le_bytes(field(b, 8)),
            started: i64::from_le_bytes(field(b, 12)),
            finished: b[0] & FINISHED != 0,
            length: u32::from_le_bytes(field(b, 20)),
            note: u32::from_le_bytes(field(b, 24)),
            start: u32::from_le_bytes(field(b, 28)),
        })
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Player {
    pub game: u32,
    pub seat: u8,
    pub name: u32,
}

impl Slot for Player {
    const MAGIC: [u8; 4] = *b"IGRP";
    const VERSION: u16 = 1;

    fn to_bytes(&self) -> [u8; 32] {
        let mut b = [0; 32];
        b[0] = USED;
        b[1] = self.seat;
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
                started: 1_798_000_000,
                finished: kind == Kind::Money,
                length: 5400,
                note: 9,
                start: 1500,
            };
            assert_eq!(Game::from_bytes(&game.to_bytes()).unwrap(), game);
        }
        let player = Player {
            game: 7,
            seat: 5,
            name: 12,
        };
        assert_eq!(Player::from_bytes(&player.to_bytes()).unwrap(), player);
    }
}
