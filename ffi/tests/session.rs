//! Whole games, with the API Swift sees.

use std::path::PathBuf;
use std::sync::Arc;

use igra_ffi::{
    CardMark, GameKind, NewGame, Party, PlayDetail, Shelf, ShelfError, SuggestionInput, Transfer,
};

const NOW: i64 = 1_798_000_000;

fn open(name: &str) -> (PathBuf, Arc<Shelf>) {
    let dir = std::env::temp_dir().join(format!("igra-{name}-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    let shelf = again(&dir);
    (dir, shelf)
}

fn again(dir: &std::path::Path) -> Arc<Shelf> {
    Shelf::open(dir.to_str().unwrap().to_owned()).unwrap()
}

fn new(kind: GameKind, players: &[&str], hand: &[u8]) -> NewGame {
    NewGame {
        kind,
        name: " Friday ".to_owned(),
        players: players.iter().map(|p| (*p).to_owned()).collect(),
        start: 1500,
        hand: hand.to_vec(),
    }
}

fn seat(seat: u8) -> Party {
    Party::Player { seat }
}

fn go(from: Party, to: Party, resource: u8, amount: u32) -> Transfer {
    Transfer {
        from,
        to,
        resource,
        amount,
    }
}

#[test]
fn a_game_with_money() {
    let (dir, shelf) = open("money");
    let game = shelf
        .add_game(new(GameKind::Money, &["Me", "Ana", "Luis"], &[]), NOW)
        .unwrap();
    assert_eq!(
        shelf.add_game(new(GameKind::Money, &["Me", "Ana"], &[]), NOW),
        Err(ShelfError::GameGoingOn)
    );

    shelf
        .transfer(game, vec![go(seat(0), seat(1), 0, 200)], NOW + 1)
        .unwrap();
    // Everyone pays the user: one play.
    let everyone = vec![go(seat(1), seat(0), 0, 50), go(seat(2), seat(0), 0, 50)];
    shelf.transfer(game, everyone, NOW + 2).unwrap();
    // The second one cannot pay: the first does not either.
    let too_much = vec![
        go(seat(1), Party::Bank, 0, 1),
        go(seat(2), seat(0), 0, 9999),
    ];
    assert_eq!(
        shelf.transfer(game, too_much, NOW + 3),
        Err(ShelfError::NotEnough)
    );

    let has = |plays| shelf.board(game, plays).unwrap().has;
    assert_eq!(has(None), [[1400], [1650], [1450]]);
    assert_eq!(has(Some(0)), [[1500], [1500], [1500]]);
    assert_eq!(has(Some(1)), [[1300], [1700], [1500]]);
    assert_eq!(shelf.plays(game).unwrap().len(), 2);

    assert!(shelf.undo(game).unwrap());
    assert_eq!(has(None), [[1300], [1700], [1500]]);

    shelf.set_note(game, "Good one".to_owned()).unwrap();
    shelf.finish_game(game, NOW + 3600).unwrap();
    assert_eq!(shelf.undo(game), Err(ShelfError::Finished));

    let info = again(&dir).games().remove(0);
    assert_eq!(
        (info.name.as_str(), info.note.as_str()),
        ("Friday", "Good one")
    );
    assert_eq!(info.players, ["Me", "Ana", "Luis"]);
    assert_eq!((info.finished, info.length), (true, 3600));

    shelf.resume_game(game).unwrap();
    assert!(shelf.undo(game).unwrap());
    assert!(!shelf.undo(game).unwrap());
    shelf.delete_game(game).unwrap();
    assert_eq!(shelf.games().len(), 0);
    assert!(!dir.join(format!("plays-{game}.igr")).exists());
    std::fs::remove_dir_all(&dir).unwrap();
}

#[test]
fn a_game_with_resources() {
    let (dir, shelf) = open("resources");
    let game = shelf
        .add_game(new(GameKind::Resources, &["Me", "Ana"], &[]), NOW)
        .unwrap();
    let bank = |to, resource, amount| go(Party::Bank, seat(to), resource, amount);
    shelf
        .transfer(game, vec![bank(0, 0, 2), bank(1, 4, 1)], NOW)
        .unwrap();
    // A trade: two of one for one of the other.
    let trade = vec![go(seat(0), seat(1), 0, 2), go(seat(1), seat(0), 4, 1)];
    shelf.transfer(game, trade, NOW).unwrap();
    assert_eq!(
        shelf.board(game, None).unwrap().has,
        [[0, 0, 0, 0, 1], [2, 0, 0, 0, 0]]
    );
    shelf.undo(game).unwrap();
    assert_eq!(
        shelf.board(game, None).unwrap().has,
        [[2, 0, 0, 0, 0], [0, 0, 0, 0, 1]]
    );
    assert_eq!(shelf.sheet(game, None), Err(ShelfError::NotFound));
    std::fs::remove_dir_all(&dir).unwrap();
}

#[test]
fn a_detectives_game() {
    let (dir, shelf) = open("detective");
    let players = ["Me", "Ana", "Luis"];
    assert_eq!(
        shelf.add_game(new(GameKind::Detective, &players, &[0, 1]), NOW),
        Err(ShelfError::InvalidHand)
    );
    let hand = [0, 1, 6, 7, 12, 13];
    let game = shelf
        .add_game(new(GameKind::Detective, &players, &hand), NOW)
        .unwrap();
    let ask = |asker, suspect, weapon, room, shower, shown| {
        let input = SuggestionInput {
            asker,
            suspect,
            weapon,
            room,
            shower,
            shown,
        };
        shelf.suggest(game, input, NOW)
    };
    ask(1, 2, 8, 14, Some(2), None).unwrap();
    assert_eq!(
        ask(1, 2, 8, 14, Some(1), None),
        Err(ShelfError::InvalidSuggestion)
    );

    // Number 1 on Luis's three cards.
    let sheet = shelf.sheet(game, None).unwrap();
    for card in [2, 8, 14] {
        assert_eq!(sheet.squares[card][2].numbers, [1]);
    }
    assert_eq!(sheet.squares[3][2].numbers.len(), 0);

    ask(1, 2, 6, 12, Some(0), Some(6)).unwrap();
    shelf.mark(game, Some(2), 8, CardMark::No, NOW).unwrap();
    let sheet = shelf.sheet(game, None).unwrap();
    assert_eq!(sheet.squares[14][2].mark, CardMark::Yes);
    assert_eq!(sheet.squares[14][2].numbers.len(), 0);
    assert_eq!(sheet.hidden[14], CardMark::No);
    assert!(!sheet.conflict);

    // As it was after the first play.
    let before = shelf.sheet(game, Some(1)).unwrap();
    assert_eq!(before.squares[14][2].mark, CardMark::Unknown);
    let plays = shelf.plays(game).unwrap();
    assert!(matches!(
        plays[1].detail,
        PlayDetail::Suggestion { number: 2, .. }
    ));
    assert!(matches!(
        plays[2].detail,
        PlayDetail::Mark { seat: Some(2), .. }
    ));
    std::fs::remove_dir_all(&dir).unwrap();
}

#[test]
fn back_up_and_restore() {
    let (dir, shelf) = open("backup");
    let game = shelf
        .add_game(new(GameKind::Money, &["Me", "Ana"], &[]), NOW)
        .unwrap();
    let pay = || shelf.transfer(game, vec![go(seat(0), seat(1), 0, 500)], NOW);
    pay().unwrap();
    shelf.set_accent(4).unwrap();
    let saved = shelf.backup().unwrap();

    pay().unwrap();
    shelf.finish_game(game, NOW).unwrap();
    shelf
        .add_game(new(GameKind::Money, &["Me", "Eva"], &[]), NOW)
        .unwrap();
    assert_eq!(
        shelf.restore(saved[..saved.len() - 1].to_vec()),
        Err(ShelfError::InvalidBackup)
    );
    assert_eq!(shelf.games().len(), 2);

    shelf.restore(saved).unwrap();
    assert_eq!(shelf.games().len(), 1);
    assert_eq!(shelf.board(game, None).unwrap().has, [[1000], [2000]]);
    assert_eq!(shelf.accent(), 4);
    assert_eq!(again(&dir).games(), shelf.games());
    std::fs::remove_dir_all(&dir).unwrap();
}
