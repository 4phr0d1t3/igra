//! What the user calls a place of the board (`places.igr`), the same in
//! every game. One without a slot goes by its color.
//!
//! | bytes  | field    | type                       |
//! |--------|----------|----------------------------|
//! | 0      | flags    | u8: 1 used                 |
//! | 1      | place    | u8: as in `estate::BOARD`  |
//! | 4..8   | name     | u32: id of its text        |
//! | rest   | reserved | zero                       |

use std::io;

use crate::estate::PLACES;
use crate::store::invalid;
use crate::table::{Slot, USED, field, put};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct PlaceName {
    pub place: u8,
    pub name: u32,
}

impl Slot for PlaceName {
    const MAGIC: [u8; 4] = *b"IGRB";
    const VERSION: u16 = 1;

    fn to_bytes(&self) -> [u8; 32] {
        let mut b = [0; 32];
        b[0] = USED;
        b[1] = self.place;
        put(&mut b, 4, self.name.to_le_bytes());
        b
    }

    fn from_bytes(b: &[u8; 32]) -> io::Result<Self> {
        if usize::from(b[1]) >= PLACES {
            return Err(invalid("a place out of the board"));
        }
        Ok(Self {
            place: b[1],
            name: u32::from_le_bytes(field(b, 4)),
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roundtrip() {
        let name = PlaceName { place: 27, name: 8 };
        let mut b = name.to_bytes();
        assert_eq!(PlaceName::from_bytes(&b).unwrap(), name);
        b[1] = 28;
        assert!(PlaceName::from_bytes(&b).is_err());
    }
}
