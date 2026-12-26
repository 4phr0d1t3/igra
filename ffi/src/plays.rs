//! The plays of a game: saving them, undoing the last one and listing them.
//!
//! The user counts as one play what is done together (the two sides of a
//! trade), and that is how Swift counts them.

use igra_core::cards::HIDDEN;
use igra_core::play::Action;
use igra_core::{Play, Suggestion};

use crate::error::Result;
use crate::model::{PlayDetail, PlayInfo, SuggestionInput, Transfer};
use crate::shelf::{Shelf, State};

#[uniffi::export]
impl Shelf {
    /// Every play of a game, the first one first.
    ///
    /// # Errors
    /// `NotFound`, or I/O failures.
    pub fn plays(&self, game: u32) -> Result<Vec<PlayInfo>> {
        let mut s = self.lock();
        s.game(game)?;
        let mut plays: Vec<PlayInfo> = Vec::new();
        let mut number = 0;
        for play in s.first_plays(game, None)? {
            let detail = match play.action {
                Action::Move(m) => {
                    let transfer = Transfer {
                        from: m.from.into(),
                        to: m.to.into(),
                        resource: m.resource,
                        amount: m.amount,
                    };
                    if play.joined
                        && let Some(PlayInfo {
                            detail: PlayDetail::Moves { transfers },
                            ..
                        }) = plays.last_mut()
                    {
                        transfers.push(transfer);
                        continue;
                    }
                    PlayDetail::Moves {
                        transfers: vec![transfer],
                    }
                }
                Action::Suggest(s) => {
                    number += 1;
                    PlayDetail::Suggestion {
                        number,
                        input: input(s),
                    }
                }
                Action::Mark { holder, card, mark } => PlayDetail::Mark {
                    seat: (holder != HIDDEN).then_some(holder),
                    card,
                    mark: mark.into(),
                },
            };
            plays.push(PlayInfo {
                time: play.time,
                detail,
            });
        }
        Ok(plays)
    }

    /// Undoes the last play. False if there was none.
    ///
    /// # Errors
    /// `NotFound`, `Finished`, or I/O failures.
    pub fn undo(&self, game: u32) -> Result<bool> {
        let mut s = self.lock();
        s.going_on(game)?;
        let table = s.plays(game)?;
        let mut last = Vec::new();
        let all: Vec<(u32, bool)> = table.live().map(|(i, p)| (i, p.joined)).collect();
        for (index, joined) in all.into_iter().rev() {
            last.push(index);
            if !joined {
                break;
            }
        }
        table.remove_each(&last)?;
        Ok(!last.is_empty())
    }
}

impl State {
    /// The first `count` plays of a game, as the user counts them, or all.
    pub(crate) fn first_plays(&mut self, game: u32, count: Option<u32>) -> Result<Vec<Play>> {
        let mut left = count;
        let mut plays = Vec::new();
        for (_, &play) in self.plays(game)?.live() {
            if !play.joined
                && let Some(left) = &mut left
            {
                if *left == 0 {
                    break;
                }
                *left -= 1;
            }
            plays.push(play);
        }
        Ok(plays)
    }
}

fn input(s: Suggestion) -> SuggestionInput {
    let [suspect, weapon, room] = s.cards;
    SuggestionInput {
        asker: s.asker,
        suspect,
        weapon,
        room,
        shower: s.shower,
        shown: s.shown,
    }
}
