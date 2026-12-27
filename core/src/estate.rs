//! The places of the classic board, whose each one is and what is built on
//! them. Prices and rents are the board's; the names are the user's.
//!
//! In a game with the board, a move's resource 0 is money, 1 to 28 the
//! places in this order and 29 the cards to get out of jail.

use crate::game::MAX_PLAYERS;
use crate::play::{BANK, Move};
use crate::purse::Refused;

pub const PLACES: usize = 28;
/// The resource of the first place.
pub const FIRST: u8 = 1;
/// The resource of the cards to get out of jail.
pub const JAIL: u8 = 29;
/// How many of those cards there are.
const JAIL_CARDS: u8 = 2;
/// A hotel: the last level.
pub const HOTEL: u8 = 5;

const STATIONS: u8 = 8;
const UTILITIES: u8 = 9;

/// A place of the board.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Place {
    /// 0 to 7 the colors, 8 the stations, 9 the utilities.
    pub group: u8,
    pub price: u32,
    /// What each house costs, and the hotel; 0 where nothing is built.
    pub house: u32,
    /// By level, from the bare place to the hotel. For stations, by how many
    /// the owner has; for utilities too, times what the dice say.
    pub rents: [u32; 6],
}

const fn street(group: u8, price: u32, house: u32, rents: [u32; 6]) -> Place {
    Place {
        group,
        price,
        house,
        rents,
    }
}

const STATION: Place = street(STATIONS, 200, 0, [25, 50, 100, 200, 0, 0]);
const UTILITY: Place = street(UTILITIES, 150, 0, [4, 10, 0, 0, 0, 0]);

/// By group, and in the board's order inside each one.
pub const BOARD: [Place; PLACES] = [
    street(0, 60, 50, [2, 10, 30, 90, 160, 250]),
    street(0, 60, 50, [4, 20, 60, 180, 320, 450]),
    street(1, 100, 50, [6, 30, 90, 270, 400, 550]),
    street(1, 100, 50, [6, 30, 90, 270, 400, 550]),
    street(1, 120, 50, [8, 40, 100, 300, 450, 600]),
    street(2, 140, 100, [10, 50, 150, 450, 625, 750]),
    street(2, 140, 100, [10, 50, 150, 450, 625, 750]),
    street(2, 160, 100, [12, 60, 180, 500, 700, 900]),
    street(3, 180, 100, [14, 70, 200, 550, 750, 950]),
    street(3, 180, 100, [14, 70, 200, 550, 750, 950]),
    street(3, 200, 100, [16, 80, 220, 600, 800, 1000]),
    street(4, 220, 150, [18, 90, 250, 700, 875, 1050]),
    street(4, 220, 150, [18, 90, 250, 700, 875, 1050]),
    street(4, 240, 150, [20, 100, 300, 750, 925, 1100]),
    street(5, 260, 150, [22, 110, 330, 800, 975, 1150]),
    street(5, 260, 150, [22, 110, 330, 800, 975, 1150]),
    street(5, 280, 150, [24, 120, 360, 850, 1025, 1200]),
    street(6, 300, 200, [26, 130, 390, 900, 1100, 1275]),
    street(6, 300, 200, [26, 130, 390, 900, 1100, 1275]),
    street(6, 320, 200, [28, 150, 450, 1000, 1200, 1400]),
    street(7, 350, 200, [35, 175, 500, 1100, 1300, 1500]),
    street(7, 400, 200, [50, 200, 600, 1400, 1700, 2000]),
    STATION,
    STATION,
    STATION,
    STATION,
    UTILITY,
    UTILITY,
];

impl Place {
    /// What the bank gives for it.
    #[must_use]
    pub fn mortgage(&self) -> u32 {
        self.price / 2
    }

    /// What it costs to get it back: that and a tenth more, rounded up.
    #[must_use]
    pub fn redeem(&self) -> u32 {
        self.mortgage() + self.mortgage().div_ceil(10)
    }
}

/// What an owner does with a place and the bank.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Work {
    /// One more house, or the hotel after the fourth.
    Build = 0,
    /// One less, for half of what it cost.
    Sell = 1,
    Mortgage = 2,
    Redeem = 3,
}

impl Work {
    pub const ALL: [Self; 4] = [Self::Build, Self::Sell, Self::Mortgage, Self::Redeem];

    /// How the owner's money moves.
    #[must_use]
    pub fn payment(self, place: u8, owner: u8) -> Move {
        let p = &BOARD[usize::from(place)];
        let (from, to, amount) = match self {
            Self::Build => (owner, BANK, p.house),
            Self::Sell => (BANK, owner, p.house / 2),
            Self::Mortgage => (BANK, owner, p.mortgage()),
            Self::Redeem => (owner, BANK, p.redeem()),
        };
        Move {
            from,
            to,
            resource: 0,
            amount,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Deed {
    /// A seat, or [`BANK`] while it is for sale.
    pub owner: u8,
    /// Houses, or [`HOTEL`].
    pub level: u8,
    pub mortgaged: bool,
}

/// Whose every place is.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Estate {
    players: u8,
    deeds: [Deed; PLACES],
    jail: [u8; MAX_PLAYERS],
}

impl Estate {
    /// Everything in the bank.
    #[must_use]
    pub fn new(players: u8) -> Self {
        let deed = Deed {
            owner: BANK,
            level: 0,
            mortgaged: false,
        };
        Self {
            players,
            deeds: [deed; PLACES],
            jail: [0; MAX_PLAYERS],
        }
    }

    #[must_use]
    pub fn deeds(&self) -> &[Deed; PLACES] {
        &self.deeds
    }

    /// How many cards to get out of jail a player has.
    #[must_use]
    pub fn jail(&self, seat: u8) -> u8 {
        self.jail[usize::from(seat)]
    }

    fn group(&self, place: u8) -> impl Iterator<Item = &Deed> {
        let group = BOARD[usize::from(place)].group;
        self.deeds
            .iter()
            .zip(&BOARD)
            .filter(move |(_, p)| p.group == group)
            .map(|(d, _)| d)
    }

    /// Whether its color has houses: none of it can change hands then, nor
    /// be mortgaged.
    #[must_use]
    pub fn is_built(&self, place: u8) -> bool {
        self.group(place).any(|d| d.level > 0)
    }

    /// What whoever lands there pays; for a utility, times the dice. 0 in the
    /// bank's and in a mortgaged one.
    #[must_use]
    pub fn rent(&self, place: u8) -> u32 {
        let p = &BOARD[usize::from(place)];
        let d = self.deeds[usize::from(place)];
        if d.owner == BANK || d.mortgaged {
            return 0;
        }
        let mine = self.group(place).filter(|o| o.owner == d.owner).count();
        if p.house == 0 {
            return p.rents[mine - 1];
        }
        // The whole color, still bare: double.
        let whole = d.level == 0 && mine == self.group(place).count();
        p.rents[usize::from(d.level)] * if whole { 2 } else { 1 }
    }

    /// Whether the owner can do that, money aside.
    #[must_use]
    pub fn can(&self, place: u8, work: Work) -> bool {
        let d = self.deeds[usize::from(place)];
        if d.owner == BANK {
            return false;
        }
        match work {
            // Evenly: no place goes two over another of its color.
            Work::Build => {
                BOARD[usize::from(place)].house > 0
                    && d.level < HOTEL
                    && self
                        .group(place)
                        .all(|o| o.owner == d.owner && !o.mortgaged && o.level >= d.level)
            }
            Work::Sell => d.level > 0 && self.group(place).all(|o| o.level <= d.level),
            Work::Mortgage => !d.mortgaged && !self.is_built(place),
            Work::Redeem => d.mortgaged,
        }
    }

    /// Does it; the money moves apart.
    ///
    /// # Errors
    /// Why it cannot be done; nothing changes then.
    pub fn work(&mut self, place: u8, work: Work) -> Result<(), Refused> {
        if usize::from(place) >= PLACES {
            return Err(Refused::Unknown);
        }
        if !self.can(place, work) {
            return Err(Refused::NotAllowed);
        }
        let d = &mut self.deeds[usize::from(place)];
        match work {
            Work::Build => d.level += 1,
            Work::Sell => d.level -= 1,
            Work::Mortgage => d.mortgaged = true,
            Work::Redeem => d.mortgaged = false,
        }
        Ok(())
    }

    /// Builds at once on the places of the color of `place`: `houses` says
    /// how many more on each one, in the board's order. Returns the place of
    /// each building, in the order they go up.
    ///
    /// # Errors
    /// Why it cannot be done; nothing changes then.
    pub fn build(&mut self, place: u8, houses: &[u8]) -> Result<Vec<u8>, Refused> {
        let group = BOARD.get(usize::from(place)).ok_or(Refused::Unknown)?.group;
        let mut left: Vec<(u8, u8)> = (0u8..)
            .zip(&BOARD)
            .filter(|(_, p)| p.group == group)
            .map(|(place, _)| place)
            .zip(houses.iter().copied())
            .collect();
        let size = BOARD.iter().filter(|p| p.group == group).count();
        if houses.len() != size || houses.iter().all(|&n| n == 0) {
            return Err(Refused::NotAllowed);
        }
        let mut after = self.clone();
        let mut built = Vec::new();
        while left.iter().any(|&(_, n)| n > 0) {
            // The lowest first: if none can go up, they are not even.
            let (place, n) = left
                .iter_mut()
                .find(|(place, n)| *n > 0 && after.can(*place, Work::Build))
                .ok_or(Refused::NotAllowed)?;
            after.work(*place, Work::Build)?;
            built.push(*place);
            *n -= 1;
        }
        *self = after;
        Ok(built)
    }

    /// Moves a place or cards to get out of jail.
    ///
    /// # Errors
    /// Why it cannot be done; nothing changes then.
    pub fn apply(&mut self, m: Move) -> Result<(), Refused> {
        let known = |seat| seat == BANK || seat < self.players;
        if !known(m.from) || !known(m.to) || !(FIRST..=JAIL).contains(&m.resource) {
            return Err(Refused::Unknown);
        }
        if m.amount == 0 || m.from == m.to {
            return Err(Refused::Empty);
        }
        if m.resource == JAIL {
            return self.move_jail(m);
        }
        let place = m.resource - FIRST;
        let deed = self.deeds[usize::from(place)];
        if deed.owner != m.from || m.amount != 1 {
            return Err(Refused::NotEnough);
        }
        if self.is_built(place) {
            return Err(Refused::NotAllowed);
        }
        self.deeds[usize::from(place)] = Deed {
            owner: m.to,
            // The bank sells it clean again.
            mortgaged: deed.mortgaged && m.to != BANK,
            ..deed
        };
        Ok(())
    }

    fn move_jail(&mut self, m: Move) -> Result<(), Refused> {
        let out: u8 = self.jail.iter().sum();
        let has = if m.from == BANK {
            JAIL_CARDS - out
        } else {
            self.jail(m.from)
        };
        let n = u8::try_from(m.amount)
            .ok()
            .filter(|&n| n <= has)
            .ok_or(Refused::NotEnough)?;
        if m.from != BANK {
            self.jail[usize::from(m.from)] -= n;
        }
        if m.to != BANK {
            self.jail[usize::from(m.to)] += n;
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn give(e: &mut Estate, from: u8, to: u8, place: u8) -> Result<(), Refused> {
        e.apply(Move {
            from,
            to,
            resource: FIRST + place,
            amount: 1,
        })
    }

    #[test]
    fn the_board_is_whole() {
        let of = |g| BOARD.iter().filter(|p| p.group == g).count();
        assert_eq!(
            (0..10).map(of).collect::<Vec<_>>(),
            [2, 3, 3, 3, 3, 3, 3, 2, 4, 2]
        );
        assert_eq!(BOARD.iter().map(|p| p.price).sum::<u32>(), 5690);
        for p in BOARD.iter().filter(|p| p.house > 0) {
            assert!(p.rents.windows(2).all(|r| r[0] < r[1]));
        }
        // 60: 30 and 3 more. 150: 75 and 7.5 more, rounded up.
        assert_eq!((BOARD[0].mortgage(), BOARD[0].redeem()), (30, 33));
        assert_eq!((BOARD[26].mortgage(), BOARD[26].redeem()), (75, 83));
    }

    #[test]
    fn rents() {
        let mut e = Estate::new(3);
        assert_eq!(e.rent(20), 0);
        give(&mut e, BANK, 1, 20).unwrap();
        assert_eq!(e.rent(20), 35);
        give(&mut e, BANK, 1, 21).unwrap();
        assert_eq!((e.rent(20), e.rent(21)), (70, 100));
        for (n, rent) in [25, 50, 100, 200].into_iter().enumerate() {
            give(&mut e, BANK, 2, 22 + u8::try_from(n).unwrap()).unwrap();
            assert_eq!(e.rent(22), rent);
        }
        give(&mut e, BANK, 0, 26).unwrap();
        assert_eq!(e.rent(26), 4);
        give(&mut e, BANK, 0, 27).unwrap();
        assert_eq!(e.rent(26), 10);
        // A mortgaged station pays nothing, but still counts for the rest.
        e.work(22, Work::Mortgage).unwrap();
        assert_eq!((e.rent(22), e.rent(23)), (0, 200));
    }

    #[test]
    fn building_goes_evenly() {
        let mut e = Estate::new(2);
        give(&mut e, BANK, 0, 0).unwrap();
        assert!(!e.can(0, Work::Build), "half a color");
        give(&mut e, BANK, 0, 1).unwrap();
        e.work(0, Work::Build).unwrap();
        assert_eq!(e.work(0, Work::Build), Err(Refused::NotAllowed));
        assert_eq!((e.rent(0), e.rent(1)), (10, 8));
        assert_eq!(give(&mut e, 0, 1, 1), Err(Refused::NotAllowed));
        assert!(!e.can(1, Work::Mortgage));
        for _ in 0..4 {
            e.work(1, Work::Build).unwrap();
            e.work(0, Work::Build).unwrap();
        }
        e.work(1, Work::Build).unwrap();
        assert_eq!((e.rent(0), e.rent(1)), (250, 450));
        assert!(!e.can(0, Work::Build) && !e.can(1, Work::Build));
        e.work(0, Work::Sell).unwrap();
        assert!(!e.can(0, Work::Sell) && e.can(1, Work::Sell));
        assert!(!e.can(22, Work::Build) && !e.can(5, Work::Mortgage));
    }

    #[test]
    fn many_buildings_at_once() {
        let mut e = Estate::new(2);
        for place in 2..5 {
            give(&mut e, BANK, 0, place).unwrap();
        }
        let before = e.clone();
        for wrong in [&[2, 0, 0][..], &[0, 0, 0], &[1, 1], &[6, 6, 6]] {
            assert_eq!(e.build(3, wrong), Err(Refused::NotAllowed));
        }
        assert_eq!(e.build(200, &[1]), Err(Refused::Unknown));
        assert_eq!(e, before);
        assert_eq!(e.build(3, &[1, 1, 2]), Ok(vec![2, 3, 4, 4]));
        assert_eq!(e.build(2, &[4, 4, 3]).unwrap().len(), 11);
        assert!(e.deeds()[2..5].iter().all(|d| d.level == HOTEL));
        assert_eq!(e.build(2, &[1, 0, 0]), Err(Refused::NotAllowed));
        // Stations have no houses.
        for place in 22..26 {
            give(&mut e, BANK, 0, place).unwrap();
        }
        assert_eq!(e.build(22, &[1, 0, 0, 0]), Err(Refused::NotAllowed));
    }

    #[test]
    fn places_and_cards_change_hands() {
        let mut e = Estate::new(2);
        give(&mut e, BANK, 0, 9).unwrap();
        assert_eq!(give(&mut e, BANK, 1, 9), Err(Refused::NotEnough));
        e.work(9, Work::Mortgage).unwrap();
        assert!(!e.can(9, Work::Mortgage) && e.can(9, Work::Redeem));
        give(&mut e, 0, 1, 9).unwrap();
        assert!(e.deeds()[9].mortgaged);
        give(&mut e, 1, BANK, 9).unwrap();
        assert!(!e.deeds()[9].mortgaged);

        let jail = |from, to, amount| Move {
            from,
            to,
            resource: JAIL,
            amount,
        };
        e.apply(jail(BANK, 0, 2)).unwrap();
        assert_eq!(e.apply(jail(BANK, 1, 1)), Err(Refused::NotEnough));
        e.apply(jail(0, 1, 1)).unwrap();
        e.apply(jail(1, BANK, 1)).unwrap();
        assert_eq!((e.jail(0), e.jail(1)), (1, 0));
        assert_eq!(e.apply(jail(0, 5, 1)), Err(Refused::Unknown));
    }
}
