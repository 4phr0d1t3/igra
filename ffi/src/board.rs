//! The classic board, in games of money played on it: whose each place is,
//! what is built, and what the user calls them.

use igra_core::estate::{BOARD, FIRST, JAIL, PLACES, Work};
use igra_core::play::{Action, BANK};
use igra_core::{Kind, Move, PlaceName, Play};

use crate::error::{Result, ShelfError};
use crate::model::{DeedInfo, EstateInfo, Party, PlaceInfo, WorkKind};
use crate::shelf::Shelf;

#[allow(clippy::needless_pass_by_value)] // UniFFI hands every argument over owned.
#[uniffi::export]
impl Shelf {
    /// The places of the board, as they are printed on it.
    pub fn places(&self) -> Vec<PlaceInfo> {
        BOARD
            .iter()
            .map(|p| PlaceInfo {
                group: p.group,
                price: p.price,
                house: p.house,
                rents: p.rents.to_vec(),
                mortgage: p.mortgage(),
                redeem: p.redeem(),
            })
            .collect()
    }

    /// What the user calls each place; empty for those without a name.
    pub fn place_names(&self) -> Vec<String> {
        let s = self.lock();
        let mut names = vec![String::new(); PLACES];
        for (_, n) in s.places.live() {
            s.texts
                .get(n.name)
                .clone_into(&mut names[usize::from(n.place)]);
        }
        names
    }

    /// Names a place, in every game; an empty name takes it away.
    ///
    /// # Errors
    /// `NotFound`, or I/O failures.
    pub fn name_place(&self, place: u8, name: String) -> Result<()> {
        if usize::from(place) >= PLACES {
            return Err(ShelfError::NotFound);
        }
        let mut s = self.lock();
        let name = name.trim();
        let old = s
            .places
            .live()
            .find(|(_, n)| n.place == place)
            .map(|(i, n)| (i, n.name));
        match old {
            Some((slot, text)) if name.is_empty() => {
                s.places.remove_each(&[slot])?;
                s.texts.remove_each(&[text])?;
            }
            Some((slot, text)) => {
                let id = s.texts.put(text, name)?;
                if id != text {
                    s.places.set(slot, PlaceName { place, name: id })?;
                }
            }
            None if name.is_empty() => {}
            None => {
                let id = s.texts.add_all(&[name])?[0];
                s.places.add(PlaceName { place, name: id })?;
            }
        }
        Ok(())
    }

    /// Whose everything is after the first `plays`, or now. None in a game
    /// without the board.
    ///
    /// # Errors
    /// `NotFound`, or I/O failures.
    pub fn estate(&self, game: u32, plays: Option<u32>) -> Result<Option<EstateInfo>> {
        let mut s = self.lock();
        let g = s.game(game)?;
        if !g.has_places() {
            return Ok(None);
        }
        let count = s.player_count(game);
        let estate = s.standing(game, g, plays)?.estate;
        Ok(Some(EstateInfo {
            deeds: (0u8..)
                .zip(estate.deeds())
                .map(|(place, d)| DeedInfo {
                    owner: (d.owner != BANK).then_some(d.owner),
                    level: d.level,
                    mortgaged: d.mortgaged,
                    rent: estate.rent(place),
                    can: Work::ALL
                        .into_iter()
                        .filter(|&w| estate.can(place, w))
                        .map(WorkKind::from)
                        .collect(),
                    built: estate.is_built(place),
                })
                .collect(),
            jail: (0u8..).take(count).map(|p| estate.jail(p)).collect(),
        }))
    }

    /// Builds, sells what is built, mortgages or redeems, with its payment,
    /// as one play.
    ///
    /// # Errors
    /// `NotFound`, `Finished`, `NotAllowed`, `NotEnough`, `TooMuch`, or I/O
    /// failures.
    pub fn work(&self, game: u32, place: u8, work: WorkKind, now: i64) -> Result<()> {
        let mut s = self.lock();
        let g = s.going_on(game)?;
        if !g.has_places() || usize::from(place) >= PLACES {
            return Err(ShelfError::NotFound);
        }
        let work = Work::from(work);
        let mut standing = s.standing(game, g, None)?;
        let owner = standing.estate.deeds()[usize::from(place)].owner;
        standing.estate.work(place, work)?;
        let payment = work.payment(place, owner);
        standing.purses.apply(payment)?;
        s.plays(game)?.add_all(vec![
            Play {
                time: now,
                joined: false,
                action: Action::Work { place, work },
            },
            Play {
                time: now,
                joined: true,
                action: Action::Move(payment),
            },
        ])?;
        Ok(())
    }

    /// Builds at once on the color of `place`, with one payment, as one play:
    /// `houses` says how many more on each of its places, in the board's
    /// order.
    ///
    /// # Errors
    /// `NotFound`, `Finished`, `NotAllowed`, `NotEnough`, or I/O failures.
    pub fn build(&self, game: u32, place: u8, houses: Vec<u8>, now: i64) -> Result<()> {
        let mut s = self.lock();
        let g = s.going_on(game)?;
        if !g.has_places() || usize::from(place) >= PLACES {
            return Err(ShelfError::NotFound);
        }
        let mut standing = s.standing(game, g, None)?;
        let owner = standing.estate.deeds()[usize::from(place)].owner;
        let built = standing.estate.build(place, &houses)?;
        let mut payment = Work::Build.payment(place, owner);
        payment.amount *= u32::try_from(built.len()).unwrap_or(u32::MAX);
        standing.purses.apply(payment)?;
        let work = Work::Build;
        let actions = built.into_iter().map(|place| Action::Work { place, work });
        let plays = actions
            .chain([Action::Move(payment)])
            .enumerate()
            .map(|(i, action)| Play {
                time: now,
                joined: i > 0,
                action,
            })
            .collect();
        s.plays(game)?.add_all(plays)?;
        Ok(())
    }

    /// A player is out of a game of money: their buildings go back to the
    /// bank for half, and all they have to whom they owe, as one play.
    ///
    /// # Errors
    /// `NotFound`, `Finished`, `NotAllowed` if they or the other one are out
    /// already or nobody else is left, `TooMuch`, or I/O failures.
    pub fn bankrupt(&self, game: u32, seat: u8, to: Party, now: i64) -> Result<()> {
        let mut s = self.lock();
        let g = s.going_on(game)?;
        let count = s.player_count(game);
        let to = to.raw(count)?;
        if g.kind != Kind::Money || usize::from(seat) >= count {
            return Err(ShelfError::NotFound);
        }
        let mut standing = s.standing(game, g, None)?;
        let left = count - standing.out.iter().filter(|&&out| out).count();
        if left < 2 || to == seat || standing.is_out(seat) || standing.is_out(to) {
            return Err(ShelfError::NotAllowed);
        }

        let mut actions = vec![Action::Out { seat }];
        // As evenly as they were built.
        while let Some((place, _)) = (0u8..)
            .zip(standing.estate.deeds())
            .find(|&(p, d)| d.owner == seat && standing.estate.can(p, Work::Sell))
        {
            let work = Work::Sell;
            standing.estate.work(place, work)?;
            let payment = work.payment(place, seat);
            standing.apply(payment)?;
            actions.extend([Action::Work { place, work }, Action::Move(payment)]);
        }
        let places = (FIRST..)
            .zip(standing.estate.deeds())
            .filter(|(_, d)| d.owner == seat)
            .map(|(resource, _)| (resource, 1));
        let all: Vec<(u8, u32)> = std::iter::once((0, standing.purses.of(seat)[0]))
            .chain(places)
            .chain([(JAIL, u32::from(standing.estate.jail(seat)))])
            .filter(|(_, amount)| *amount > 0)
            .collect();
        for (resource, amount) in all {
            let m = Move {
                from: seat,
                to,
                resource,
                amount,
            };
            standing.apply(m)?;
            actions.push(Action::Move(m));
        }
        let plays = actions
            .into_iter()
            .enumerate()
            .map(|(i, action)| Play {
                time: now,
                joined: i > 0,
                action,
            })
            .collect();
        s.plays(game)?.add_all(plays)?;
        Ok(())
    }
}
