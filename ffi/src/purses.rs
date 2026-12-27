//! Games with money or resources: what each one has, and moving it.

use igra_core::estate::{Estate, FIRST};
use igra_core::game::MAX_PLAYERS;
use igra_core::play::Action;
use igra_core::purse::Refused;
use igra_core::{Game, Move, Play, Purses, Villages};

use crate::error::{Result, ShelfError};
use crate::model::{Board, Reason, Transfer};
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
        let standing = s.standing(game, g, plays)?;
        let seats = || (0u8..).take(count);
        Ok(Board {
            has: seats().map(|p| standing.purses.of(p).to_vec()).collect(),
            out: seats().filter(|&p| standing.is_out(p)).collect(),
        })
    }

    /// Moves everything in `transfers`, in order, as one play. If one cannot
    /// be done, none is. On the classic board, resource 0 is money, 1 to 28
    /// its places and 29 the cards to get out of jail.
    ///
    /// # Errors
    /// `NotFound`, `Finished`, `NothingToMove`, `NotEnough`, `NotAllowed`,
    /// `TooMuch`, or I/O failures.
    pub fn transfer(&self, game: u32, transfers: Vec<Transfer>, now: i64) -> Result<()> {
        self.lock().transfer(game, &transfers, None, now)
    }

    /// As `transfer`, for one payment that says what it is for.
    ///
    /// # Errors
    /// The same.
    pub fn pay(&self, game: u32, transfer: Transfer, why: Reason, now: i64) -> Result<()> {
        self.lock().transfer(game, &[transfer], Some(why), now)
    }
}

/// Who has what: money or resources, and the board if there is one.
pub(crate) struct Standing {
    pub(crate) purses: Purses,
    /// Everything in the bank in a game without the board.
    pub(crate) estate: Estate,
    /// Two settlements each in a game that does not keep them.
    pub(crate) villages: Villages,
    /// Who is bankrupt.
    pub(crate) out: [bool; MAX_PLAYERS],
    has_places: bool,
}

impl Standing {
    /// Not the bank.
    pub(crate) fn is_out(&self, seat: u8) -> bool {
        self.out.get(usize::from(seat)).is_some_and(|&out| out)
    }

    pub(crate) fn apply(&mut self, m: Move) -> std::result::Result<(), Refused> {
        if self.has_places && m.resource >= FIRST {
            self.estate.apply(m)
        } else {
            self.purses.apply(m)
        }
    }
}

impl State {
    /// Moves it all as one play, or nothing.
    fn transfer(
        &mut self,
        game: u32,
        transfers: &[Transfer],
        why: Option<Reason>,
        now: i64,
    ) -> Result<()> {
        let g = self.going_on(game)?;
        let count = self.player_count(game);
        if transfers.is_empty() {
            return Err(ShelfError::NothingToMove);
        }
        let why = why.map(Reason::raw).transpose()?;
        let mut standing = self.standing(game, g, None)?;
        let mut plays = Vec::with_capacity(transfers.len());
        for t in transfers {
            let m = Move {
                from: t.from.raw(count)?,
                to: t.to.raw(count)?,
                resource: t.resource,
                amount: t.amount,
            };
            if standing.is_out(m.from) || standing.is_out(m.to) {
                return Err(ShelfError::NotAllowed);
            }
            standing.apply(m)?;
            plays.push(Play {
                time: now,
                joined: !plays.is_empty(),
                action: why.map_or(Action::Move(m), |why| Action::Pay(m, why)),
            });
        }
        self.plays(game)?.add_all(plays)?;
        Ok(())
    }

    pub(crate) fn standing(
        &mut self,
        index: u32,
        game: Game,
        plays: Option<u32>,
    ) -> Result<Standing> {
        let count = u8::try_from(self.player_count(index)).unwrap_or(u8::MAX);
        let mut standing = Standing {
            purses: Purses::new(count, game.kind.resources(), game.start),
            estate: Estate::new(count),
            villages: Villages::new(count),
            out: [false; MAX_PLAYERS],
            has_places: game.has_places(),
        };
        for play in self.first_plays(index, plays)? {
            match play.action {
                Action::Move(m) | Action::Pay(m, _) => standing.apply(m)?,
                Action::Work { place, work } => standing.estate.work(place, work)?,
                Action::Out { seat } => standing.out[usize::from(seat)] = true,
                Action::Step { seat, step } => standing.villages.apply(seat, step)?,
                Action::Steal { from, to, resource } => standing.apply(Move {
                    from,
                    to,
                    resource,
                    amount: 1,
                })?,
                Action::Suggest(_) | Action::Mark { .. } => {}
            }
        }
        Ok(standing)
    }
}
