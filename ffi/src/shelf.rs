//! The user's games, open: adding, finishing and deleting them.

use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};

use igra_core::cards::{CARDS, left_over};
use igra_core::game::MAX_PLAYERS;
use igra_core::texts::NO_TEXT;
use igra_core::{Game, Kind, PlaceName, Play, Player, Settings, Table, Texts};

use crate::error::{Result, ShelfError};
use crate::model::{GameInfo, NewGame};

/// The user's data: every file of the app's folder, open.
#[derive(uniffi::Object)]
pub struct Shelf {
    state: Mutex<State>,
}

pub(crate) struct State {
    pub(crate) dir: PathBuf,
    pub(crate) texts: Texts,
    pub(crate) games: Table<Game>,
    pub(crate) players: Table<Player>,
    pub(crate) places: Table<PlaceName>,
    pub(crate) settings: Settings,
    /// The plays of the last game asked for, and which one it is.
    plays: Option<(u32, Table<Play>)>,
}

#[allow(clippy::needless_pass_by_value)] // UniFFI hands every argument over owned.
#[uniffi::export]
impl Shelf {
    /// Opens the data in `dir`, creating it on first launch.
    ///
    /// # Errors
    /// I/O failures, or files that are not Igra's or of this version.
    #[uniffi::constructor]
    pub fn open(dir: String) -> Result<Arc<Self>> {
        Ok(Arc::new(Self {
            state: Mutex::new(State::open(Path::new(&dir))?),
        }))
    }

    /// Every game, the latest first. The one going on, if any, is the one
    /// not finished.
    pub fn games(&self) -> Vec<GameInfo> {
        let s = self.lock();
        let mut games: Vec<_> = s.games.live().collect();
        games.sort_unstable_by_key(|(i, g)| std::cmp::Reverse((g.started, *i)));
        games
            .into_iter()
            .map(|(index, g)| GameInfo {
                index,
                kind: g.kind.into(),
                players: s.names(index),
                looks: s.looks(index),
                started: g.started,
                finished: g.finished,
                length: g.length,
                note: s.texts.get(g.note).to_owned(),
                board: g.board,
                winner: g.winner,
            })
            .collect()
    }

    /// Starts a game at `now` and returns its index.
    ///
    /// # Errors
    /// `GameGoingOn`, `EmptyName`, `Players`, `InvalidLook`, `NotFound` for a card that does
    /// not exist, `InvalidHand`, or I/O failures.
    pub fn add_game(&self, game: NewGame, now: i64) -> Result<u32> {
        let mut s = self.lock();
        s.nothing_going_on()?;
        let kind = Kind::from(game.kind);
        let count = game.players.len();
        let fewest = if kind == Kind::Detective { 3 } else { 2 };
        if count < fewest || count > most_players(kind) {
            return Err(ShelfError::Players);
        }
        let players: Vec<&str> = game.players.iter().map(|p| p.trim()).collect();
        if players.iter().any(|p| p.is_empty()) {
            return Err(ShelfError::EmptyName);
        }
        // Of a detective's cards, only if some are left over.
        let board = game.board && (kind != Kind::Detective || left_over(count) > 0);
        let (hand, extra) = if kind == Kind::Detective {
            let hand = hand(&game.hand, count, board)?;
            let others: &[u8] = if board { &[] } else { &game.extra };
            (hand, extra(others, hand, count)?)
        } else {
            (0, 0)
        };
        let looks = looks(&game.looks, kind, count)?;

        let ids = s.texts.add_all(&players)?;
        // The game goes last: until then nothing points to the rest.
        let index = s.games.next_index();
        let seats = (0u8..)
            .zip(ids.iter().zip(looks))
            .map(|(seat, (&name, look))| Player {
                game: index,
                seat,
                look,
                name,
            })
            .collect();
        // Seats a crash left behind before their game was saved.
        let lost: Vec<u32> = s.seats(index).map(|(i, _)| i).collect();
        s.players.remove_each(&lost)?;
        s.players.add_all(seats)?;
        s.games.add(Game {
            kind,
            name: NO_TEXT,
            hand,
            extra,
            started: now,
            finished: false,
            length: 0,
            note: NO_TEXT,
            start: if kind == Kind::Money { game.start } else { 0 },
            board,
            winner: None,
        })?;
        Ok(index)
    }

    /// Ends a game at `now`, with who won if anybody did: it can only be
    /// seen from here on.
    ///
    /// # Errors
    /// `NotFound`, `Finished`, or I/O failures.
    pub fn finish_game(&self, game: u32, winner: Option<u8>, now: i64) -> Result<()> {
        let mut s = self.lock();
        let old = s.going_on(game)?;
        if winner.is_some_and(|w| usize::from(w) >= s.player_count(game)) {
            return Err(ShelfError::NotFound);
        }
        let length = now.saturating_sub(old.started).max(0);
        s.games.set(
            game,
            Game {
                finished: true,
                winner,
                length: u32::try_from(length).unwrap_or(u32::MAX),
                ..old
            },
        )?;
        Ok(())
    }

    /// Goes on with a finished game.
    ///
    /// # Errors
    /// `NotFound`, `GameGoingOn` if there is another one, or I/O failures.
    pub fn resume_game(&self, game: u32) -> Result<()> {
        let mut s = self.lock();
        let old = s.game(game)?;
        s.nothing_going_on()?;
        s.games.set(
            game,
            Game {
                finished: false,
                winner: None,
                length: 0,
                ..old
            },
        )?;
        Ok(())
    }

    /// # Errors
    /// `NotFound`, or I/O failures.
    pub fn delete_game(&self, game: u32) -> Result<()> {
        let mut s = self.lock();
        let old = s.game(game)?;
        let (seats, mut texts): (Vec<u32>, Vec<u32>) =
            s.seats(game).map(|(i, p)| (i, p.name)).unzip();
        texts.extend([old.name, old.note]);
        // First the game: what is left behind by a crash is not seen.
        s.games.remove_each(&[game])?;
        s.players.remove_each(&seats)?;
        s.texts.remove_each(&texts)?;
        s.plays = None;
        match fs::remove_file(s.dir.join(plays_file(game))) {
            Err(e) if e.kind() != io::ErrorKind::NotFound => Err(e.into()),
            _ => Ok(()),
        }
    }

    /// Saves what the user writes about a game, going on or finished.
    ///
    /// # Errors
    /// `NotFound`, or I/O failures.
    pub fn set_note(&self, game: u32, note: String) -> Result<()> {
        let mut s = self.lock();
        let old = s.game(game)?;
        if old.note == NO_TEXT && note.is_empty() {
            return Ok(());
        }
        let id = s.texts.put(old.note, &note)?;
        if id != old.note {
            s.games.set(game, Game { note: id, ..old })?;
        }
        Ok(())
    }
}

impl Shelf {
    pub(crate) fn lock(&self) -> MutexGuard<'_, State> {
        // A panic elsewhere leaves the data as the last save did.
        self.state.lock().unwrap_or_else(PoisonError::into_inner)
    }
}

impl State {
    pub(crate) fn open(dir: &Path) -> Result<Self> {
        fs::create_dir_all(dir)?;
        Ok(Self {
            texts: Texts::open(dir.join("texts.igr"))?,
            games: Table::open(dir.join("games.igr"))?,
            players: Table::open(dir.join("players.igr"))?,
            places: Table::open(dir.join("places.igr"))?,
            settings: Settings::open(dir.join("settings.igr"))?,
            plays: None,
            dir: dir.to_owned(),
        })
    }

    pub(crate) fn game(&self, index: u32) -> Result<Game> {
        self.games.get(index).copied().ok_or(ShelfError::NotFound)
    }

    /// A game that can be played.
    pub(crate) fn going_on(&self, index: u32) -> Result<Game> {
        let game = self.game(index)?;
        if game.finished {
            return Err(ShelfError::Finished);
        }
        Ok(game)
    }

    fn nothing_going_on(&self) -> Result<()> {
        if self.games.live().any(|(_, g)| !g.finished) {
            return Err(ShelfError::GameGoingOn);
        }
        Ok(())
    }

    fn seats(&self, game: u32) -> impl Iterator<Item = (u32, &Player)> {
        self.players.live().filter(move |(_, p)| p.game == game)
    }

    pub(crate) fn player_count(&self, game: u32) -> usize {
        self.seats(game).count()
    }

    fn names(&self, game: u32) -> Vec<String> {
        let mut seats: Vec<_> = self.seats(game).map(|(_, p)| (p.seat, p.name)).collect();
        seats.sort_unstable();
        seats
            .into_iter()
            .map(|(_, name)| self.texts.get(name).to_owned())
            .collect()
    }

    fn looks(&self, game: u32) -> Vec<u8> {
        let mut seats: Vec<_> = self.seats(game).map(|(_, p)| (p.seat, p.look)).collect();
        seats.sort_unstable();
        seats.into_iter().map(|(_, look)| look).collect()
    }

    /// The plays of a game, open until another one is asked for.
    pub(crate) fn plays(&mut self, game: u32) -> Result<&mut Table<Play>> {
        let open = match self.plays.take() {
            Some((index, table)) if index == game => table,
            _ => Table::open(self.dir.join(plays_file(game)))?,
        };
        Ok(&mut self.plays.insert((game, open)).1)
    }
}

fn plays_file(game: u32) -> String {
    format!("plays-{game}.igr")
}

fn most_players(kind: Kind) -> usize {
    match kind {
        Kind::Money => MAX_PLAYERS,
        Kind::Resources | Kind::Detective => 6,
    }
}

/// The piece or color of each player, none for whoever has none.
fn looks(given: &[u8], kind: Kind, players: usize) -> Result<Vec<u8>> {
    let most = match kind {
        Kind::Money => 12,
        Kind::Resources => 0,
        Kind::Detective => 6,
    };
    let mut taken = 0u16;
    for &look in given.iter().filter(|&&look| look != 0) {
        if look > most || taken >> look & 1 == 1 {
            return Err(ShelfError::InvalidLook);
        }
        taken |= 1 << look;
    }
    if given.len() > players {
        return Err(ShelfError::InvalidLook);
    }
    let mut looks = given.to_vec();
    looks.resize(players, 0);
    Ok(looks)
}

/// The user's cards, one bit each: as many as a player can get, the same as
/// the rest if those left over are on the table.
fn hand(cards: &[u8], players: usize, table: bool) -> Result<u32> {
    let mut hand = 0u32;
    for &card in cards {
        if usize::from(card) >= CARDS {
            return Err(ShelfError::NotFound);
        }
        hand |= 1 << card;
    }
    let fewest = (CARDS - 3) / players;
    let most = fewest + usize::from(!table && left_over(players) > 0);
    if !(fewest..=most).contains(&(hand.count_ones() as usize)) {
        return Err(ShelfError::InvalidHand);
    }
    Ok(hand)
}

/// The seats with one card more, one bit each, the user's told by their
/// hand. 0 if it is not known, or if everyone has the same.
fn extra(others: &[u8], hand: u32, players: usize) -> Result<u8> {
    if others.is_empty() {
        return Ok(0);
    }
    let dealt = CARDS - 3;
    let mut extra = u8::from(hand.count_ones() as usize > dealt / players);
    for &seat in others {
        if seat == 0 || usize::from(seat) >= players {
            return Err(ShelfError::NotFound);
        }
        extra |= 1 << seat;
    }
    if extra.count_ones() as usize != dealt % players {
        return Err(ShelfError::InvalidHand);
    }
    Ok(extra)
}
