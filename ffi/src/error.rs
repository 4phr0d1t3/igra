//! What can go wrong, as Swift sees it: a Swift `Error`.

use std::io;

use igra_core::purse::Refused;

#[derive(Debug, PartialEq, Eq, uniffi::Error)]
pub enum ShelfError {
    /// Reading or writing the files failed.
    Io {
        message: String,
    },
    EmptyName,
    /// No game, player, resource or card with that number.
    NotFound,
    /// Too few or too many players for that kind of game.
    Players,
    /// There is a game going on: one at a time.
    GameGoingOn,
    /// The game is finished: it can be seen, not played.
    Finished,
    /// Nothing moves, or it goes to the one who gives it.
    NothingToMove,
    /// The one who pays or gives does not have it.
    NotEnough,
    /// More than can be counted.
    TooMuch,
    /// The rules of the board say no: a color with houses, for one.
    NotAllowed,
    /// A suggestion that cannot happen.
    InvalidSuggestion,
    /// The user's cards are more or fewer than a player can get.
    InvalidHand,
    /// A piece or color there is not, or two players with the same.
    InvalidLook,
    /// Not an Igra backup, or one from a newer version.
    InvalidBackup,
}

impl std::fmt::Display for ShelfError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(match self {
            Self::Io { message } => return write!(f, "could not save: {message}"),
            Self::EmptyName => "a name is empty",
            Self::NotFound => "not found",
            Self::Players => "not a number of players for that game",
            Self::GameGoingOn => "there is a game going on",
            Self::Finished => "the game is finished",
            Self::NothingToMove => "nothing to move",
            Self::NotEnough => "not enough to give",
            Self::TooMuch => "too much to count",
            Self::NotAllowed => "not allowed by the board's rules",
            Self::InvalidSuggestion => "a suggestion that cannot be",
            Self::InvalidHand => "not a number of cards a player can have",
            Self::InvalidLook => "not a piece or color each player can have",
            Self::InvalidBackup => "not an Igra backup",
        })
    }
}

impl std::error::Error for ShelfError {}

impl From<io::Error> for ShelfError {
    fn from(e: io::Error) -> Self {
        if e.kind() == io::ErrorKind::NotFound {
            Self::NotFound
        } else {
            Self::Io {
                message: e.to_string(),
            }
        }
    }
}

impl From<Refused> for ShelfError {
    fn from(why: Refused) -> Self {
        match why {
            Refused::Empty => Self::NothingToMove,
            Refused::Unknown => Self::NotFound,
            Refused::NotEnough => Self::NotEnough,
            Refused::TooMuch => Self::TooMuch,
            Refused::NotAllowed => Self::NotAllowed,
        }
    }
}

pub(crate) type Result<T> = std::result::Result<T, ShelfError>;
