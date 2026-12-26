//! Games with money or resources: what each one has, and moving it.

use igra_core::play::Action;
use igra_core::{Game, Move, Play, Purses};

use crate::error::{Result, ShelfError};
use crate::model::{Board, Transfer};
use crate::shelf::{Shelf, State};

#[allow(clippy::needless_pass_by_value)] // UniFFI hands every argument over owned.
#[uniffi::export]
impl Shelf {
    /// What each player has after the first `plays`, or now.
    ///
    /// # Errors
    /// `NotFound`, or I/O failures.
    pub fn board(&self, game: u32, plays: Option<u32>) -> Result<Board> {
        let mut s = self.lock();
        let g = s.game(game)?;
        let count = s.player_count(game);
        let purses = s.purses(game, g, plays)?;
        Ok(Board {
            has: (0u8..).take(count).map(|p| purses.of(p).to_vec()).collect(),
        })
    }

    /// Moves everything in `transfers`, in order, as one play. If one cannot
    /// be done, none is.
    ///
    /// # Errors
    /// `NotFound`, `Finished`, `NothingToMove`, `NotEnough`, `TooMuch`, or
    /// I/O failures.
    pub fn transfer(&self, game: u32, transfers: Vec<Transfer>, now: i64) -> Result<()> {
        let mut s = self.lock();
        let g = s.going_on(game)?;
        let count = s.player_count(game);
        if transfers.is_empty() {
            return Err(ShelfError::NothingToMove);
        }
        let mut purses = s.purses(game, g, None)?;
        let mut plays = Vec::with_capacity(transfers.len());
        for t in transfers {
            let m = Move {
                from: t.from.raw(count)?,
                to: t.to.raw(count)?,
                resource: t.resource,
                amount: t.amount,
            };
            purses.apply(m)?;
            plays.push(Play {
                time: now,
                joined: !plays.is_empty(),
                action: Action::Move(m),
            });
        }
        s.plays(game)?.add_all(plays)?;
        Ok(())
    }
}

impl State {
    fn purses(&mut self, index: u32, game: Game, plays: Option<u32>) -> Result<Purses> {
        let count = u8::try_from(self.player_count(index)).unwrap_or(u8::MAX);
        let mut purses = Purses::new(count, game.kind.resources(), game.start);
        for play in self.first_plays(index, plays)? {
            if let Action::Move(m) = play.action {
                purses.apply(m)?;
            }
        }
        Ok(purses)
    }
}
