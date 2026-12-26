//! The values Swift gives and gets.

use igra_core::play::BANK;
use igra_core::{Kind, Mark};

use crate::error::{Result, ShelfError};

/// What the app does for a game.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum GameKind {
    /// The bank of a game with money.
    Money,
    /// Five resources to get, spend and trade.
    Resources,
    /// The sheet of a game of deducing three hidden cards.
    Detective,
}

impl From<Kind> for GameKind {
    fn from(k: Kind) -> Self {
        match k {
            Kind::Money => Self::Money,
            Kind::Resources => Self::Resources,
            Kind::Detective => Self::Detective,
        }
    }
}

impl From<GameKind> for Kind {
    fn from(k: GameKind) -> Self {
        match k {
            GameKind::Money => Self::Money,
            GameKind::Resources => Self::Resources,
            GameKind::Detective => Self::Detective,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct GameInfo {
    pub index: u32,
    pub kind: GameKind,
    pub name: String,
    /// In turn order, from the user.
    pub players: Vec<String>,
    /// Unix time.
    pub started: i64,
    pub finished: bool,
    /// Seconds it lasted; 0 until it is finished.
    pub length: u32,
    pub note: String,
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct NewGame {
    pub kind: GameKind,
    pub name: String,
    /// In turn order, from the user.
    pub players: Vec<String>,
    /// Money each one starts with.
    pub start: u32,
    /// The user's cards, for a detective's game.
    pub hand: Vec<u8>,
}

/// One end of a move.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, uniffi::Enum)]
pub enum Party {
    Bank,
    Player { seat: u8 },
}

impl From<u8> for Party {
    fn from(raw: u8) -> Self {
        if raw == BANK {
            Self::Bank
        } else {
            Self::Player { seat: raw }
        }
    }
}

impl Party {
    pub(crate) fn raw(self, players: usize) -> Result<u8> {
        match self {
            Self::Bank => Ok(BANK),
            Self::Player { seat } if usize::from(seat) < players => Ok(seat),
            Self::Player { .. } => Err(ShelfError::NotFound),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Record)]
pub struct Transfer {
    pub from: Party,
    pub to: Party,
    pub resource: u8,
    pub amount: u32,
}

/// What each player has, by seat and then by resource.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct Board {
    pub has: Vec<Vec<u32>>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Record)]
pub struct SuggestionInput {
    pub asker: u8,
    /// 0 to 5.
    pub suspect: u8,
    /// 6 to 11.
    pub weapon: u8,
    /// 12 to 20.
    pub room: u8,
    /// Who showed a card; none if nobody could.
    pub shower: Option<u8>,
    /// Which one, if the user saw it.
    pub shown: Option<u8>,
}

/// A square of the sheet: what is known of a card for one player.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct Square {
    pub mark: CardMark,
    /// The suggestions this player answered with one of three cards, this
    /// one among them, without it being known which.
    pub numbers: Vec<u32>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum CardMark {
    Unknown,
    Yes,
    No,
}

impl From<Mark> for CardMark {
    fn from(m: Mark) -> Self {
        match m {
            Mark::Unknown => Self::Unknown,
            Mark::Yes => Self::Yes,
            Mark::No => Self::No,
        }
    }
}

impl From<CardMark> for Mark {
    fn from(m: CardMark) -> Self {
        match m {
            CardMark::Unknown => Self::Unknown,
            CardMark::Yes => Self::Yes,
            CardMark::No => Self::No,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct CardSheet {
    /// By card (0 to 20), then by seat.
    pub squares: Vec<Vec<Square>>,
    /// Whether each card is one of the hidden ones.
    pub hidden: Vec<CardMark>,
    /// The hidden suspect, weapon and room, those already known.
    pub solution: Vec<Option<u8>>,
    /// Something written down cannot be.
    pub conflict: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Enum)]
pub enum PlayDetail {
    /// One or more things that moved together.
    Moves {
        transfers: Vec<Transfer>,
    },
    Suggestion {
        number: u32,
        input: SuggestionInput,
    },
    /// A mark by hand; no seat for the hidden cards.
    Mark {
        seat: Option<u8>,
        card: u8,
        mark: CardMark,
    },
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct PlayInfo {
    /// Unix time.
    pub time: i64,
    pub detail: PlayDetail,
}
