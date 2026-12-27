//! Games of deducing three hidden cards: the sheet, and what goes on it.

use igra_core::cards::{CARDS, HIDDEN, TABLE};
use igra_core::game::MAX_PLAYERS;
use igra_core::play::Action;
use igra_core::{Game, Kind, Mark, Play, Sheet, Suggestion};

use crate::error::{Result, ShelfError};
use crate::model::{CardMark, CardSheet, HandInfo, Holder, Square, SuggestionInput};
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
        let given: Vec<(u8, u8)> = said
            .iter()
            .filter_map(|s| Some((s.asker, s.given(g.hand)?)))
            .collect();
        let sheet = Sheet::new(players, g.hand, g.spare(), &said, &by_hand);

        let numbered: Vec<(u32, Suggestion)> = numbers(&said)
            .into_iter()
            .zip(said)
            .filter_map(|(number, s)| Some((number?, s)))
            .collect();
        // The last one of a square is the one that counts.
        let own = |holder: u8, card: u8| {
            by_hand
                .iter()
                .rfind(|m| m.0 == holder && m.1 == card)
                .is_some_and(|m| m.2 != Mark::Unknown)
        };
        let square = |seat: u8, card: u8| {
            let mark = sheet.mark(seat, card);
            let numbers = numbered
                .iter()
                .filter(|(_, s)| {
                    s.shower == Some(seat)
                        && s.cards.contains(&card)
                        && (mark == Mark::Yes || sheet.is_open(s))
                })
                .map(|(number, _)| *number)
                .collect();
            Square {
                mark: mark.into(),
                numbers,
                own: own(seat, card),
                seen: given.contains(&(seat, card)),
            }
        };
        let count = |n: usize| u8::try_from(n).unwrap_or(u8::MAX);
        let hand = |seat: u8| {
            let (known, fewest, most) = sheet.hand(seat);
            HandInfo {
                known: count(known),
                fewest: count(fewest),
                most: count(most),
            }
        };
        let cards = || (0u8..).take(CARDS);
        // What nobody has: no numbers, and nobody was shown it.
        let apart = |holder: u8| -> Vec<Square> {
            cards()
                .map(|card| Square {
                    mark: sheet.mark(holder, card).into(),
                    numbers: Vec::new(),
                    own: own(holder, card),
                    seen: false,
                })
                .collect()
        };
        Ok(CardSheet {
            squares: cards()
                .map(|card| (0u8..).take(players).map(|p| square(p, card)).collect())
                .collect(),
            hidden: apart(HIDDEN),
            table: if g.board { apart(TABLE) } else { Vec::new() },
            hands: (0u8..).take(players).map(hand).collect(),
            left: hand(TABLE),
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
    /// `Unknown`. Marking again the square just marked is the same play.
    ///
    /// # Errors
    /// `NotFound`, `Finished`, or I/O failures.
    pub fn mark(
        &self,
        game: u32,
        holder: Holder,
        card: u8,
        mark: CardMark,
        now: i64,
    ) -> Result<()> {
        let mut s = self.lock();
        let g = s.going_on(game)?;
        detective(g)?;
        let there = match holder {
            Holder::Player { seat } => usize::from(seat) < s.player_count(game),
            Holder::Table => g.board,
            Holder::Hidden => true,
        };
        if usize::from(card) >= CARDS || !there {
            return Err(ShelfError::NotFound);
        }
        let holder = u8::from(holder);
        let play = Play {
            time: now,
            joined: false,
            action: Action::Mark {
                holder,
                card,
                mark: mark.into(),
            },
        };
        let here = |p: &Play| matches!(p.action, Action::Mark { holder: h, card: c, .. } if (h, c) == (holder, card));
        let plays = s.plays(game)?;
        let last = plays.live().last().filter(|(_, p)| here(p)).map(|l| l.0);
        let before = plays.live().filter(|(_, p)| here(p)).count();
        match last {
            // Back to how it was before touching it.
            Some(last) if mark == CardMark::Unknown && before == 1 => plays.remove_each(&[last])?,
            Some(last) => plays.set(last, play)?,
            None => {
                plays.add(play)?;
            }
        }
        Ok(())
    }
}

/// The number each suggestion leaves in the column of who showed a card:
/// 1, 2, 3... for each player. None if the card is known, or nobody had any.
pub(crate) fn numbers(said: &[Suggestion]) -> Vec<Option<u32>> {
    let mut count = [0u32; MAX_PLAYERS];
    said.iter()
        .map(|s| {
            let shower = s.shower.filter(|_| s.shown.is_none())?;
            let number = &mut count[usize::from(shower)];
            *number += 1;
            Some(*number)
        })
        .collect()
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
                Action::Move(_)
                | Action::Pay(..)
                | Action::Work { .. }
                | Action::Out { .. }
                | Action::Step { .. }
                | Action::Steal { .. } => {}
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
