//! What the app remembers (`settings.igr`), in one slot.
//!
//! | bytes  | field     | type                                          |
//! |--------|-----------|-----------------------------------------------|
//! | 0      | flags     | u8: 1 used, 4 locked                          |
//! | 2      | accent    | u8: 0 the system's, n the list's n - 1, 255 the user's own |
//! | 8..11  | own color | red, green, blue                              |
//! | rest   | reserved  | zero                                          |

use std::io;
use std::path::Path;

use crate::table::{Slot, Table, USED, field, put};

const LOCKED: u8 = 4;
/// The accent that means the user's own color.
pub const OWN_ACCENT: u8 = 255;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub struct Values {
    /// Asks for Face ID, Touch ID or the passcode when the app opens.
    pub locked: bool,
    pub accent: u8,
    pub own_color: [u8; 3],
}

impl Slot for Values {
    const MAGIC: [u8; 4] = *b"IGRC";
    const VERSION: u16 = 1;

    fn to_bytes(&self) -> [u8; 32] {
        let mut b = [0; 32];
        b[0] = USED;
        if self.locked {
            b[0] |= LOCKED;
        }
        b[2] = self.accent;
        put(&mut b, 8, self.own_color);
        b
    }

    fn from_bytes(b: &[u8; 32]) -> io::Result<Self> {
        Ok(Self {
            locked: b[0] & LOCKED != 0,
            accent: b[2],
            own_color: field(b, 8),
        })
    }
}

pub struct Settings(Table<Values>);

impl Settings {
    /// Opens the file at `path`, creating it if it does not exist.
    ///
    /// # Errors
    /// I/O failures, or a file that is not this one or of this version.
    pub fn open(path: impl AsRef<Path>) -> io::Result<Self> {
        Table::open(path).map(Self)
    }

    #[must_use]
    pub fn get(&self) -> Values {
        self.0.get(0).copied().unwrap_or_default()
    }

    /// # Errors
    /// I/O failures; on error nothing changes in memory.
    pub fn set(&mut self, values: Values) -> io::Result<()> {
        if self.0.get(0).is_none() {
            return self.0.add(values).map(|_| ());
        }
        self.0.set(0, values)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn survive_reopening() {
        let path = crate::texts::tests::file("settings");
        let mut s = Settings::open(&path).unwrap();
        assert_eq!(s.get(), Values::default());
        for locked in [true, false] {
            let values = Values {
                locked,
                accent: 7,
                own_color: [1, 2, 3],
            };
            s.set(values).unwrap();
            assert_eq!(Settings::open(&path).unwrap().get(), values);
        }
        std::fs::remove_file(&path).unwrap();
    }
}
