//! The Rust side of the iPhone app. Swift opens a [`Shelf`] on the app's
//! folder, asks it what each screen shows and tells it every change. Swift
//! does what Apple does best: the screens, the user's language and dates as
//! words.
//!
//! The Swift side is generated from this crate.

mod backup;
mod detective;
mod error;
mod model;
mod plays;
mod preferences;
mod purses;
mod shelf;

pub use error::ShelfError;
pub use model::{
    Board, CardMark, CardSheet, GameInfo, GameKind, NewGame, Party, PlayDetail, PlayInfo, Square,
    SuggestionInput, Transfer,
};
pub use shelf::Shelf;

uniffi::setup_scaffolding!();
