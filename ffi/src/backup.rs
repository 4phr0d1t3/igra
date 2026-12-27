//! Backing the data up into one file, and bringing it back.

use std::collections::HashSet;
use std::fs;
use std::path::Path;

use igra_core::{Play, Table, backup};

use crate::error::{Result, ShelfError};
use crate::shelf::{Shelf, State};

/// Every file but the plays.
const FILES: [&str; 5] = [
    "texts.igr",
    "games.igr",
    "players.igr",
    "places.igr",
    "settings.igr",
];

#[allow(clippy::needless_pass_by_value)] // UniFFI hands every argument over owned.
#[uniffi::export]
impl Shelf {
    /// Every file of the app's folder in one, to save elsewhere.
    ///
    /// # Errors
    /// I/O failures.
    pub fn backup(&self) -> Result<Vec<u8>> {
        // Held while reading, so no change lands halfway.
        let s = self.lock();
        let plays = plays(&s.dir)?;
        let names = FILES
            .into_iter()
            .chain(plays.iter().map(String::as_str))
            .filter(|n| s.dir.join(n).exists());
        let mut files = Vec::new();
        for name in names {
            files.push((name, fs::read(s.dir.join(name))?));
        }
        Ok(backup::pack(&files))
    }

    /// Replaces all the data with a backup's. The backup is checked whole
    /// first: if anything in it is wrong, nothing changes.
    ///
    /// # Errors
    /// `InvalidBackup` for a file that is not a Igra backup (or one from a
    /// newer version), or I/O failures.
    pub fn restore(&self, data: Vec<u8>) -> Result<()> {
        let files = backup::unpack(&data).map_err(|_| ShelfError::InvalidBackup)?;
        let mut names = HashSet::new();
        let fine = files
            .iter()
            .all(|(n, _)| (FILES.contains(&n.as_str()) || is_plays(n)) && names.insert(n.as_str()));
        if !fine || !names.contains("games.igr") {
            return Err(ShelfError::InvalidBackup);
        }

        let mut s = self.lock();
        let dir = s.dir.clone();
        let tmp = dir.join("restoring");
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(&tmp)?;
        for (name, bytes) in &files {
            fs::write(tmp.join(name), bytes)?;
        }
        // Opening reads every file as the app will; what the backup lacks
        // starts empty, as on a first launch.
        if check(&tmp).is_err() {
            let _ = fs::remove_dir_all(&tmp);
            return Err(ShelfError::InvalidBackup);
        }
        // The games' indices are the backup's from here on: no plays of
        // another game may stay under one of them.
        for old in plays(&dir)? {
            fs::remove_file(dir.join(old))?;
        }
        for name in FILES
            .into_iter()
            .chain(names.into_iter().filter(|n| is_plays(n)))
        {
            fs::rename(tmp.join(name), dir.join(name))?;
        }
        let _ = fs::remove_dir_all(&tmp);
        *s = State::open(&dir)?;
        Ok(())
    }
}

fn check(dir: &Path) -> Result<()> {
    State::open(dir)?;
    for name in plays(dir)? {
        Table::<Play>::open(dir.join(name))?;
    }
    Ok(())
}

/// `plays-<game>.igr`, and nothing that could be a path.
fn is_plays(name: &str) -> bool {
    name.strip_prefix("plays-")
        .and_then(|n| n.strip_suffix(".igr"))
        .is_some_and(|n| n.parse::<u32>().is_ok_and(|i| i.to_string() == n))
}

fn plays(dir: &Path) -> Result<Vec<String>> {
    let mut found = Vec::new();
    for entry in fs::read_dir(dir)? {
        if let Ok(name) = entry?.file_name().into_string()
            && is_plays(&name)
        {
            found.push(name);
        }
    }
    found.sort_unstable();
    Ok(found)
}
