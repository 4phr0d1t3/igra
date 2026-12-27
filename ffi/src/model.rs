//! The values Swift gives and gets.

use igra_core::cards::{HIDDEN, TABLE};
use igra_core::estate::{PLACES, Work};
use igra_core::play::{BANK, Why};
use igra_core::village::Step;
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
    /// In turn order, from the user.
    pub players: Vec<String>,
    /// Their pieces or colors, by seat (`NewGame::looks`).
    pub looks: Vec<u8>,
    /// Unix time.
    pub started: i64,
    pub finished: bool,
    /// Seconds it lasted; 0 until it is finished.
    pub length: u32,
    pub note: String,
    /// With the places of the classic board, with what each one builds, or
    /// with the cards left over in the rooms.
    pub board: bool,
    /// Who won, once finished.
    pub winner: Option<u8>,
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct NewGame {
    pub kind: GameKind,
    /// In turn order, from the user.
    pub players: Vec<String>,
    /// The piece of each one in a game of money, 1 to 12, or their color in
    /// a detective's, 1 to 6: by seat, 0 for none, each for one player only.
    /// It may be empty.
    pub looks: Vec<u8>,
    /// Money each one starts with.
    pub start: u32,
    /// The user's cards, for a detective's game.
    pub hand: Vec<u8>,
    /// The other seats that were dealt one card more than the rest, when 18
    /// does not divide evenly; empty if it is not known.
    pub extra: Vec<u8>,
    /// With the places of the classic board, for a game of money, or with
    /// what each one builds, for one of resources. In a detective's game,
    /// the cards left over are in the rooms, and nobody has one more.
    pub board: bool,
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

/// What a payment is for: the rent of a place, or what the board asks.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum Reason {
    Rent { place: u8 },
    Go,
    IncomeTax,
    LuxuryTax,
    Jail,
    Repairs,
}

impl Reason {
    pub(crate) fn raw(self) -> Result<Why> {
        Ok(match self {
            Self::Rent { place } if usize::from(place) >= PLACES => {
                return Err(ShelfError::NotFound);
            }
            Self::Rent { place } => Why::Rent(place),
            Self::Go => Why::Go,
            Self::IncomeTax => Why::IncomeTax,
            Self::LuxuryTax => Why::LuxuryTax,
            Self::Jail => Why::Jail,
            Self::Repairs => Why::Repairs,
        })
    }
}

impl From<Why> for Reason {
    fn from(w: Why) -> Self {
        match w {
            Why::Rent(place) => Self::Rent { place },
            Why::Go => Self::Go,
            Why::IncomeTax => Self::IncomeTax,
            Why::LuxuryTax => Self::LuxuryTax,
            Why::Jail => Self::Jail,
            Why::Repairs => Self::Repairs,
        }
    }
}

/// What each player has, by seat and then by resource.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct Board {
    pub has: Vec<Vec<u32>>,
    /// The seats of who is bankrupt.
    pub out: Vec<u8>,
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
    /// one among them, without it being known which; where they have it,
    /// also those that said so. Each player has their own numbers, from 1.
    pub numbers: Vec<u32>,
    /// Marked by the user's hand, and not only worked out.
    pub own: bool,
    /// The user showed this card of theirs to that player.
    pub seen: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum CardMark {
    Unknown,
    Yes,
    No,
}

/// Whose a column of the sheet is.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, uniffi::Enum)]
pub enum Holder {
    Player {
        seat: u8,
    },
    /// The cards left over, in the rooms of the board.
    Table,
    Hidden,
}

impl From<u8> for Holder {
    fn from(raw: u8) -> Self {
        match raw {
            TABLE => Self::Table,
            HIDDEN => Self::Hidden,
            seat => Self::Player { seat },
        }
    }
}

impl From<Holder> for u8 {
    fn from(h: Holder) -> Self {
        match h {
            Holder::Player { seat } => seat,
            Holder::Table => TABLE,
            Holder::Hidden => HIDDEN,
        }
    }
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

/// How many cards of a player are known, of those they were dealt: between
/// `fewest` and `most`, if it is not known who has one more.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Record)]
pub struct HandInfo {
    pub known: u8,
    pub fewest: u8,
    pub most: u8,
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct CardSheet {
    /// By card (0 to 20), then by seat.
    pub squares: Vec<Vec<Square>>,
    /// Whether each card is one of the hidden ones.
    pub hidden: Vec<Square>,
    /// Whether each card is one of those left on the table; empty if none is.
    pub table: Vec<Square>,
    /// By seat.
    pub hands: Vec<HandInfo>,
    /// Those on the table.
    pub left: HandInfo,
    /// The hidden suspect, weapon and room, those already known.
    pub solution: Vec<Option<u8>>,
    /// Something written down cannot be.
    pub conflict: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Enum)]
pub enum PlayDetail {
    /// One or more things that moved together, and what for if it was said.
    Moves {
        transfers: Vec<Transfer>,
        why: Option<Reason>,
    },
    Suggestion {
        /// The one it left in the column of who showed a card, if any.
        number: Option<u32>,
        input: SuggestionInput,
    },
    /// A mark by hand.
    Mark {
        holder: Holder,
        card: u8,
        mark: CardMark,
    },
    /// What an owner did with a place and the bank, and what they paid or
    /// got for it.
    Work {
        seat: u8,
        /// Several if they were built at once, one for each building.
        places: Vec<u8>,
        work: WorkKind,
        amount: u32,
    },
    /// A player is bankrupt, and what moved then.
    Out { seat: u8, transfers: Vec<Transfer> },
    /// What a player built, with its cost paid.
    Step { seat: u8, step: StepKind },
    /// A card, without saying which: only the two of them know.
    Steal { from: u8, to: u8 },
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct PlayInfo {
    /// Unix time.
    pub time: i64,
    pub detail: PlayDetail,
}

/// A place of the board, as it is printed on it.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct PlaceInfo {
    /// 0 to 7 the colors, 8 the stations, 9 the utilities.
    pub group: u8,
    pub price: u32,
    /// What each house costs; 0 where nothing is built.
    pub house: u32,
    /// By houses, the last one the hotel. For stations and utilities, by how
    /// many the owner has; a utility's is times what the dice say.
    pub rents: Vec<u32>,
    pub mortgage: u32,
    pub redeem: u32,
}

/// What an owner does with a place and the bank.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum WorkKind {
    Build,
    Sell,
    Mortgage,
    Redeem,
}

impl From<Work> for WorkKind {
    fn from(w: Work) -> Self {
        match w {
            Work::Build => Self::Build,
            Work::Sell => Self::Sell,
            Work::Mortgage => Self::Mortgage,
            Work::Redeem => Self::Redeem,
        }
    }
}

impl From<WorkKind> for Work {
    fn from(w: WorkKind) -> Self {
        match w {
            WorkKind::Build => Self::Build,
            WorkKind::Sell => Self::Sell,
            WorkKind::Mortgage => Self::Mortgage,
            WorkKind::Redeem => Self::Redeem,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct DeedInfo {
    /// None while the bank sells it.
    pub owner: Option<u8>,
    /// Houses; 5 is the hotel.
    pub level: u8,
    pub mortgaged: bool,
    /// What whoever lands there pays now (a utility: times the dice).
    pub rent: u32,
    /// What its owner can do with it, money aside.
    pub can: Vec<WorkKind>,
    /// Its color has houses: it cannot change hands.
    pub built: bool,
}

/// The board during a game.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct EstateInfo {
    pub deeds: Vec<DeedInfo>,
    /// Cards to get out of jail, by seat. There are two.
    pub jail: Vec<u8>,
}

/// What a player does with what they build with resources.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum StepKind {
    Road,
    Settlement,
    City,
    /// Buys a development card.
    Card,
    /// Uses one of them.
    Play,
    /// Shows that one of them is a point.
    Point,
    /// Takes it from whoever has it, or gives it back.
    LongestRoad,
    LargestArmy,
}

impl From<Step> for StepKind {
    fn from(s: Step) -> Self {
        match s {
            Step::Road => Self::Road,
            Step::Settlement => Self::Settlement,
            Step::City => Self::City,
            Step::Card => Self::Card,
            Step::Play => Self::Play,
            Step::Point => Self::Point,
            Step::LongestRoad => Self::LongestRoad,
            Step::LargestArmy => Self::LargestArmy,
        }
    }
}

impl From<StepKind> for Step {
    fn from(s: StepKind) -> Self {
        match s {
            StepKind::Road => Self::Road,
            StepKind::Settlement => Self::Settlement,
            StepKind::City => Self::City,
            StepKind::Card => Self::Card,
            StepKind::Play => Self::Play,
            StepKind::Point => Self::Point,
            StepKind::LongestRoad => Self::LongestRoad,
            StepKind::LargestArmy => Self::LargestArmy,
        }
    }
}

/// What a player has built with resources.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct VillageInfo {
    pub roads: u8,
    pub settlements: u8,
    pub cities: u8,
    /// Development cards not used yet.
    pub cards: u8,
    /// The ones shown to be a point.
    pub point_cards: u8,
    pub longest_road: bool,
    pub largest_army: bool,
    pub points: u8,
    /// What they can do, the cost aside.
    pub can: Vec<StepKind>,
}
