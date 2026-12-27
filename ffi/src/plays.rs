//! The plays of a game: saving them, undoing the last one and listing them.
//!
//! The user counts as one play what is done together (the two sides of a
//! trade), and that is how Swift counts them.

use igra_core::cards::HIDDEN;
use igra_core::play::{Action, BANK};
use igra_core::{Play, Suggestion};

use crate::detective::numbers;
use crate::error::Result;
use crate::model::{PlayDetail, PlayInfo, Reason, SuggestionInput, Transfer};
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
        let all = s.first_plays(game, None)?;
        let said: Vec<Suggestion> = all
            .iter()
            .filter_map(|p| match p.action {
                Action::Suggest(s) => Some(s),
                _ => None,
            })
            .collect();
        let mut numbers = numbers(&said).into_iter();
        for play in all {
            let detail = match play.action {
                Action::Move(m) | Action::Pay(m, _) => {
                    let transfer = Transfer {
                        from: m.from.into(),
                        to: m.to.into(),
                        resource: m.resource,
                        amount: m.amount,
                    };
                    // The cost of what was built, and what a bankrupt left.
                    if play.joined
                        && let Some(PlayInfo { detail, .. }) = plays.last_mut()
                    {
                        match detail {
                            PlayDetail::Step { .. } => continue,
                            PlayDetail::Out { transfers, .. } => {
                                transfers.push(transfer);
                                continue;
                            }
                            _ => {}
                        }
                    }
                    // The payment of what was done with a place.
                    if play.joined
                        && let Some(PlayInfo {
                            detail: PlayDetail::Work { seat, amount, .. },
                            ..
                        }) = plays.last_mut()
                    {
                        *seat = if m.from == BANK { m.to } else { m.from };
                        *amount = m.amount;
                        continue;
                    }
                    if play.joined
                        && let Some(PlayInfo {
                            detail: PlayDetail::Moves { transfers, .. },
                            ..
                        }) = plays.last_mut()
                    {
                        transfers.push(transfer);
                        continue;
                    }
                    PlayDetail::Moves {
                        transfers: vec![transfer],
                        why: why(play.action),
                    }
                }
                Action::Suggest(s) => PlayDetail::Suggestion {
                    number: numbers.next().flatten(),
                    input: input(s),
                },
                Action::Mark { holder, card, mark } => PlayDetail::Mark {
                    seat: (holder != HIDDEN).then_some(holder),
                    card,
                    mark: mark.into(),
                },
                // One more of those built at once, or a building sold because
                // of a bankruptcy.
                Action::Work { place, .. } if play.joined => {
                    if let Some(PlayInfo {
                        detail: PlayDetail::Work { places, .. },
                        ..
                    }) = plays.last_mut()
                    {
                        places.push(place);
                    }
                    continue;
                }
                Action::Work { place, work } => PlayDetail::Work {
                    seat: 0,
                    places: vec![place],
                    work: work.into(),
                    amount: 0,
                },
                Action::Out { seat } => PlayDetail::Out {
                    seat,
                    transfers: Vec::new(),
                },
                Action::Step { seat, step } => PlayDetail::Step {
                    seat,
                    step: step.into(),
                },
                Action::Steal { from, to, .. } => PlayDetail::Steal { from, to },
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

/// What a payment was for, if it was said.
fn why(action: Action) -> Option<Reason> {
    match action {
        Action::Pay(_, why) => Some(why.into()),
        _ => None,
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
