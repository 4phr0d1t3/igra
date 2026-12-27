//! What is built in a game of resources, and the points of each one.

use igra_core::play::{Action, BANK};
use igra_core::village::{GOAL, Step};
use igra_core::{Move, Play};

use crate::error::{Result, ShelfError};
use crate::model::{StepKind, VillageInfo};
use crate::shelf::Shelf;

#[uniffi::export]
impl Shelf {
    /// What each thing costs, wood, brick, wool, grain and ore: a road, a
    /// settlement, a city and a card.
    pub fn costs(&self) -> Vec<Vec<u32>> {
        Step::PAID.into_iter().map(|s| s.cost().to_vec()).collect()
    }

    /// The points that win a game of resources.
    pub fn goal(&self) -> u8 {
        GOAL
    }

    /// What each player has built after the first `plays`, or now. None in a
    /// game that does not keep it.
    ///
    /// # Errors
    /// `NotFound`, or I/O failures.
    pub fn villages(&self, game: u32, plays: Option<u32>) -> Result<Option<Vec<VillageInfo>>> {
        let mut s = self.lock();
        let g = s.game(game)?;
        if !g.has_villages() {
            return Ok(None);
        }
        let count = s.player_count(game);
        let villages = s.standing(game, g, plays)?.villages;
        let info = |seat: u8| {
            let v = villages.of(seat);
            VillageInfo {
                roads: v.roads,
                settlements: v.settlements,
                cities: v.cities,
                cards: v.cards,
                point_cards: v.points,
                longest_road: villages.has_longest_road(seat),
                largest_army: villages.has_largest_army(seat),
                points: villages.points(seat),
                can: Step::ALL
                    .into_iter()
                    .filter(|&step| villages.can(seat, step))
                    .map(StepKind::from)
                    .collect(),
            }
        };
        Ok(Some((0u8..).take(count).map(info).collect()))
    }

    /// A player builds, or does something with their cards or awards, paying
    /// what it costs, as one play.
    ///
    /// # Errors
    /// `NotFound`, `Finished`, `NotAllowed`, `NotEnough`, or I/O failures.
    pub fn step(&self, game: u32, seat: u8, step: StepKind, now: i64) -> Result<()> {
        let mut s = self.lock();
        let g = s.going_on(game)?;
        if !g.has_villages() {
            return Err(ShelfError::NotFound);
        }
        let step = Step::from(step);
        let mut standing = s.standing(game, g, None)?;
        standing.villages.apply(seat, step)?;
        let mut plays = vec![Play {
            time: now,
            joined: false,
            action: Action::Step { seat, step },
        }];
        for (resource, amount) in (0u8..).zip(step.cost()).filter(|(_, n)| *n > 0) {
            let m = Move {
                from: seat,
                to: BANK,
                resource,
                amount,
            };
            standing.purses.apply(m)?;
            plays.push(Play {
                time: now,
                joined: true,
                action: Action::Move(m),
            });
        }
        s.plays(game)?.add_all(plays)?;
        Ok(())
    }

    /// Takes one card of `from` for `to`, because of the robber. `pick` is
    /// any number by chance: it says which one.
    ///
    /// # Errors
    /// `NotFound`, `Finished`, `NotEnough` if there are none, or I/O
    /// failures.
    pub fn steal(&self, game: u32, from: u8, to: u8, pick: u32, now: i64) -> Result<()> {
        let mut s = self.lock();
        let g = s.going_on(game)?;
        let count = s.player_count(game);
        if !g.has_villages() || usize::from(from) >= count || usize::from(to) >= count {
            return Err(ShelfError::NotFound);
        }
        let mut standing = s.standing(game, g, None)?;
        let has = standing.purses.of(from);
        let cards: u32 = has.iter().sum();
        let mut left = pick.checked_rem(cards).ok_or(ShelfError::NotEnough)?;
        let mut resource = 0;
        for &n in has {
            if left < n {
                break;
            }
            left -= n;
            resource += 1;
        }
        standing.purses.apply(Move {
            from,
            to,
            resource,
            amount: 1,
        })?;
        s.plays(game)?.add_all(vec![Play {
            time: now,
            joined: false,
            action: Action::Steal { from, to, resource },
        }])?;
        Ok(())
    }
}
