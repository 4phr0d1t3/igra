//! Games of deducing three hidden cards: the sheet, and what goes on it.

use igra_core::cards::{CARDS, HIDDEN};
use igra_core::play::Action;
use igra_core::{Game, Kind, Mark, Play, Sheet, Suggestion};

use crate::error::{Result, ShelfError};
use crate::model::{CardMark, CardSheet, Square, SuggestionInput};
use crate::shelf::{Shelf, State};

#[uniffi::export]
impl Shelf {
    /// The sheet after the first `plays`, or now.
    ///
    /// # Errors
    /// `NotFound`, or I/O failures.
    pub fn sheet(&self, game: u32, plays: Option<u32>) -> Result<CardSheet> {
        let mut s = self.lock();
        let g = s.game(game)?;
        detective(g)?;
        let players = s.player_count(game);
        let (said, by_hand) = s.written(game, plays)?;
        let sheet = Sheet::new(players, g.hand, &said, &by_hand);

        let open: Vec<(u32, Suggestion)> = (1u32..)
            .zip(said)
            .filter(|(_, s)| sheet.is_open(s))
            .collect();
        let square = |seat: u8, card: u8| {
            let mark = sheet.mark(seat, card);
            let numbers = open
                .iter()
                .filter(|(_, s)| {
                    mark == Mark::Unknown && s.shower == Some(seat) && s.cards.contains(&card)
                })
                .map(|(number, _)| *number)
                .collect();
            Square {
                mark: mark.into(),
                numbers,
            }
        };
        let cards = || (0u8..).take(CARDS);
        Ok(CardSheet {
            squares: cards()
                .map(|card| (0u8..).take(players).map(|p| square(p, card)).collect())
                .collect(),
            hidden: cards()
                .map(|card| sheet.mark(HIDDEN, card).into())
                .collect(),
            solution: sheet.solution().to_vec(),
            conflict: sheet.conflict,
        })
    }

    /// # Errors
    /// `NotFound`, `Finished`, `InvalidSuggestion`, or I/O failures.
    pub fn suggest(&self, game: u32, input: SuggestionInput, now: i64) -> Result<()> {
        let mut s = self.lock();
        detective(s.going_on(game)?)?;
        let suggestion = Suggestion {
            asker: input.asker,
            cards: [input.suspect, input.weapon, input.room],
            shower: input.shower,
            shown: input.shown,
        };
        if !suggestion.is_valid(s.player_count(game)) {
            return Err(ShelfError::InvalidSuggestion);
        }
        s.play(game, now, Action::Suggest(suggestion))
    }

    /// Marks a square by hand, or erases the user's own mark with
    /// `Unknown`. No seat is the hidden cards.
    ///
    /// # Errors
    /// `NotFound`, `Finished`, or I/O failures.
    pub fn mark(
        &self,
        game: u32,
        seat: Option<u8>,
        card: u8,
        mark: CardMark,
        now: i64,
    ) -> Result<()> {
        let mut s = self.lock();
        detective(s.going_on(game)?)?;
        let players = s.player_count(game);
        if usize::from(card) >= CARDS || seat.is_some_and(|p| usize::from(p) >= players) {
            return Err(ShelfError::NotFound);
        }
        let action = Action::Mark {
            holder: seat.unwrap_or(HIDDEN),
            card,
            mark: mark.into(),
        };
        s.play(game, now, action)
    }
}

type Written = (Vec<Suggestion>, Vec<(u8, u8, Mark)>);

impl State {
    fn play(&mut self, game: u32, time: i64, action: Action) -> Result<()> {
        self.plays(game)?.add(Play {
            time,
            joined: false,
            action,
        })?;
        Ok(())
    }

    /// The suggestions and the marks by hand of a game.
    fn written(&mut self, game: u32, plays: Option<u32>) -> Result<Written> {
        let mut said = Vec::new();
        let mut by_hand = Vec::new();
        for play in self.first_plays(game, plays)? {
            match play.action {
                Action::Suggest(s) => said.push(s),
                Action::Mark { holder, card, mark } => by_hand.push((holder, card, mark)),
                Action::Move(_) => {}
            }
        }
        Ok((said, by_hand))
    }
}

fn detective(game: Game) -> Result<()> {
    if game.kind == Kind::Detective {
        Ok(())
    } else {
        Err(ShelfError::NotFound)
    }
}
