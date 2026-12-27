//! What each player has, worked out from the moves of the game.

use crate::game::MAX_PLAYERS;
use crate::play::{BANK, Move};

/// The most different things a player can have.
pub const MAX_RESOURCES: usize = 5;

/// What each player has of each resource. The bank never runs out.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Purses {
    players: u8,
    resources: u8,
    has: [[u32; MAX_RESOURCES]; MAX_PLAYERS],
}

/// Why a move cannot be made.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Refused {
    /// Nothing moves, or it goes nowhere.
    Empty,
    /// No player, or no resource, with that number.
    Unknown,
    /// The one who gives does not have it.
    NotEnough,
    /// More than can be counted.
    TooMuch,
    /// The rules of the board say no.
    NotAllowed,
}

impl Purses {
    /// Everyone with `start` of every resource.
    #[must_use]
    pub fn new(players: u8, resources: u8, start: u32) -> Self {
        Self {
            players,
            resources,
            has: [[start; MAX_RESOURCES]; MAX_PLAYERS],
        }
    }

    /// What the player in `seat` has, by resource.
    #[must_use]
    pub fn of(&self, seat: u8) -> &[u32] {
        &self.has[usize::from(seat)][..usize::from(self.resources)]
    }

    /// Makes one move.
    ///
    /// # Errors
    /// Why it cannot be made; nothing changes then.
    pub fn apply(&mut self, m: Move) -> Result<(), Refused> {
        let known = |seat| seat == BANK || seat < self.players;
        if !known(m.from) || !known(m.to) || m.resource >= self.resources {
            return Err(Refused::Unknown);
        }
        if m.amount == 0 || m.from == m.to {
            return Err(Refused::Empty);
        }
        let r = usize::from(m.resource);
        let get = |seat: u8| self.has.get(usize::from(seat)).map(|p| p[r]);
        let left = get(m.from)
            .map(|n| n.checked_sub(m.amount).ok_or(Refused::NotEnough))
            .transpose()?;
        let sum = get(m.to)
            .map(|n| n.checked_add(m.amount).ok_or(Refused::TooMuch))
            .transpose()?;
        if let Some(left) = left {
            self.has[usize::from(m.from)][r] = left;
        }
        if let Some(sum) = sum {
            self.has[usize::from(m.to)][r] = sum;
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn go(from: u8, to: u8, resource: u8, amount: u32) -> Move {
        Move {
            from,
            to,
            resource,
            amount,
        }
    }

    #[test]
    fn money_goes_around() {
        let mut p = Purses::new(3, 1, 1500);
        p.apply(go(0, 1, 0, 200)).unwrap();
        p.apply(go(BANK, 0, 0, 50)).unwrap();
        p.apply(go(2, BANK, 0, 1500)).unwrap();
        assert_eq!(
            (p.of(0), p.of(1), p.of(2)),
            (&[1350][..], &[1700][..], &[0][..])
        );
    }

    #[test]
    fn what_cannot_be_changes_nothing() {
        let mut p = Purses::new(2, 1, 10);
        let before = p.clone();
        for (m, why) in [
            (go(0, 1, 0, 11), Refused::NotEnough),
            (go(0, 1, 0, 0), Refused::Empty),
            (go(1, 1, 0, 1), Refused::Empty),
            (go(0, 2, 0, 1), Refused::Unknown),
            (go(0, 1, 1, 1), Refused::Unknown),
            (go(BANK, 0, 0, u32::MAX), Refused::TooMuch),
        ] {
            assert_eq!(p.apply(m), Err(why));
        }
        assert_eq!(p, before);
    }
}
