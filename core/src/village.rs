//! What each player has built in a game of resources, and the points it
//! gives. Everyone starts with two settlements and two roads, as the game
//! does.

use crate::game::MAX_PLAYERS;
use crate::purse::Refused;

/// The points that win.
pub const GOAL: u8 = 10;
/// The pieces each player has.
const ROADS: u8 = 15;
const SETTLEMENTS: u8 = 5;
const CITIES: u8 = 4;
/// The cards of the whole deck.
const CARDS: u8 = 25;

/// What a player does with what they build. The first four are paid to the
/// bank.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Step {
    Road = 0,
    Settlement = 1,
    /// In the place of a settlement.
    City = 2,
    /// Buys a development card.
    Card = 3,
    /// Uses one of them.
    Play = 4,
    /// Shows that one of them is a point.
    Point = 5,
    /// Takes it from whoever has it, or gives it back.
    LongestRoad = 6,
    LargestArmy = 7,
}

impl Step {
    pub const ALL: [Self; 8] = [
        Self::Road,
        Self::Settlement,
        Self::City,
        Self::Card,
        Self::Play,
        Self::Point,
        Self::LongestRoad,
        Self::LargestArmy,
    ];
    /// The ones that cost something.
    pub const PAID: [Self; 4] = [Self::Road, Self::Settlement, Self::City, Self::Card];

    /// Wood, brick, wool, grain and ore.
    #[must_use]
    pub fn cost(self) -> [u32; 5] {
        match self {
            Self::Road => [1, 1, 0, 0, 0],
            Self::Settlement => [1, 1, 1, 1, 0],
            Self::City => [0, 0, 0, 2, 3],
            Self::Card => [0, 0, 1, 1, 1],
            Self::Play | Self::Point | Self::LongestRoad | Self::LargestArmy => [0; 5],
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Village {
    pub roads: u8,
    pub settlements: u8,
    pub cities: u8,
    /// Development cards not used yet.
    pub cards: u8,
    /// The ones shown to be a point.
    pub points: u8,
}

/// Everyone's.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Villages {
    players: u8,
    each: [Village; MAX_PLAYERS],
    road: Option<u8>,
    army: Option<u8>,
}

impl Villages {
    #[must_use]
    pub fn new(players: u8) -> Self {
        let start = Village {
            roads: 2,
            settlements: 2,
            cities: 0,
            cards: 0,
            points: 0,
        };
        Self {
            players,
            each: [start; MAX_PLAYERS],
            road: None,
            army: None,
        }
    }

    #[must_use]
    pub fn of(&self, seat: u8) -> &Village {
        &self.each[usize::from(seat)]
    }

    #[must_use]
    pub fn has_longest_road(&self, seat: u8) -> bool {
        self.road == Some(seat)
    }

    #[must_use]
    pub fn has_largest_army(&self, seat: u8) -> bool {
        self.army == Some(seat)
    }

    #[must_use]
    pub fn points(&self, seat: u8) -> u8 {
        let v = self.of(seat);
        let awards = u8::from(self.has_longest_road(seat)) + u8::from(self.has_largest_army(seat));
        v.settlements + 2 * v.cities + v.points + 2 * awards
    }

    /// Whether the player can do that, the cost aside.
    #[must_use]
    pub fn can(&self, seat: u8, step: Step) -> bool {
        let v = self.of(seat);
        match step {
            Step::Road => v.roads < ROADS,
            Step::Settlement => v.settlements < SETTLEMENTS,
            Step::City => v.settlements > 0 && v.cities < CITIES,
            Step::Card => v.cards + v.points < CARDS,
            Step::Play | Step::Point => v.cards > 0,
            Step::LongestRoad | Step::LargestArmy => true,
        }
    }

    /// Does it; the cost is paid apart.
    ///
    /// # Errors
    /// Why it cannot be done; nothing changes then.
    pub fn apply(&mut self, seat: u8, step: Step) -> Result<(), Refused> {
        if seat >= self.players {
            return Err(Refused::Unknown);
        }
        if !self.can(seat, step) {
            return Err(Refused::NotAllowed);
        }
        let v = &mut self.each[usize::from(seat)];
        let toggle = |holder: Option<u8>| (holder != Some(seat)).then_some(seat);
        match step {
            Step::Road => v.roads += 1,
            Step::Settlement => v.settlements += 1,
            Step::City => {
                v.settlements -= 1;
                v.cities += 1;
            }
            Step::Card => v.cards += 1,
            Step::Play => v.cards -= 1,
            Step::Point => {
                v.cards -= 1;
                v.points += 1;
            }
            Step::LongestRoad => self.road = toggle(self.road),
            Step::LargestArmy => self.army = toggle(self.army),
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn points_to_win() {
        let mut v = Villages::new(3);
        assert_eq!(v.points(0), 2);
        for step in [Step::City, Step::City, Step::Settlement, Step::Card] {
            v.apply(0, step).unwrap();
        }
        assert_eq!(v.points(0), 5);
        v.apply(0, Step::Point).unwrap();
        v.apply(0, Step::LongestRoad).unwrap();
        v.apply(0, Step::LargestArmy).unwrap();
        assert_eq!(v.points(0), GOAL);
        // Another one takes it, and then gives it back.
        v.apply(1, Step::LongestRoad).unwrap();
        assert_eq!((v.points(0), v.points(1)), (8, 4));
        v.apply(1, Step::LongestRoad).unwrap();
        assert_eq!(v.points(1), 2);
    }

    #[test]
    fn pieces_run_out() {
        let mut v = Villages::new(2);
        for _ in 0..3 {
            v.apply(0, Step::Settlement).unwrap();
        }
        assert_eq!(v.apply(0, Step::Settlement), Err(Refused::NotAllowed));
        // A city gives its settlement back.
        for _ in 0..4 {
            v.apply(0, Step::City).unwrap();
        }
        v.apply(0, Step::Settlement).unwrap();
        assert_eq!(v.apply(0, Step::City), Err(Refused::NotAllowed));
        assert_eq!(v.apply(0, Step::Play), Err(Refused::NotAllowed));
        assert_eq!(v.apply(2, Step::Road), Err(Refused::Unknown));
        for _ in 2..ROADS {
            v.apply(1, Step::Road).unwrap();
        }
        assert!(!v.can(1, Step::Road));
    }
}
