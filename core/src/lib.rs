//! Igra core: games, their players and their plays, and how they are stored.
//! No UI and no runtime dependencies, so it can be reused with any interface
//! or platform.
//!
//! A game is only its plays, in order: who has what, and what is known of
//! each card, is worked out from them. That is what lets a finished game be
//! seen again play by play, and a play be undone.

pub mod backup;
pub mod cards;
pub mod estate;
pub mod game;
pub mod place;
pub mod play;
pub mod purse;
pub mod settings;
mod store;
pub mod table;
pub mod texts;
pub mod village;

pub use cards::{Mark, Sheet, Spare, Suggestion};
pub use estate::Estate;
pub use game::{Game, Kind, Player};
pub use place::PlaceName;
pub use play::{Move, Play};
pub use purse::Purses;
pub use settings::Settings;
pub use table::{Slot, Table};
pub use texts::Texts;
pub use village::Villages;
