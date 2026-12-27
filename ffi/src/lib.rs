//! The Rust side of the iPhone app. Swift opens a [`Shelf`] on the app's
//! folder, asks it what each screen shows and tells it every change. Swift
//! does what Apple does best: the screens, the user's language and dates as
//! words.
//!
//! The Swift side is generated from this crate.

mod backup;
mod board;
mod detective;
mod error;
mod model;
mod plays;
mod preferences;
mod purses;
mod shelf;
mod villages;

pub use error::ShelfError;
pub use model::{
    Board, CardMark, CardSheet, DeedInfo, EstateInfo, GameInfo, GameKind, HandInfo, Holder,
    NewGame, Party, PlaceInfo, PlayDetail, PlayInfo, Reason, Square, StepKind, SuggestionInput,
    Transfer, VillageInfo, WorkKind,
};
pub use shelf::Shelf;

uniffi::setup_scaffolding!();
