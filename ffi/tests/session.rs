//! Whole games, with the API Swift sees.

use std::path::PathBuf;
use std::sync::Arc;

use igra_ffi::{
    CardMark, GameKind, Holder, NewGame, Party, PlayDetail, Reason, Shelf, ShelfError, StepKind,
    SuggestionInput, Transfer, WorkKind,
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
        players: players.iter().map(|p| (*p).to_owned()).collect(),
        looks: vec![],
        start: 1500,
        hand: hand.to_vec(),
        extra: vec![],
        board: false,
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
    shelf.finish_game(game, Some(1), NOW + 3600).unwrap();
    assert_eq!(shelf.undo(game), Err(ShelfError::Finished));

    let info = again(&dir).games().remove(0);
    assert_eq!(info.note, "Good one");
    assert_eq!(info.players, ["Me", "Ana", "Luis"]);
    assert_eq!((info.finished, info.length), (true, 3600));
    assert_eq!(info.winner, Some(1));

    shelf.resume_game(game).unwrap();
    assert_eq!(shelf.games()[0].winner, None);
    assert!(shelf.undo(game).unwrap());
    assert!(!shelf.undo(game).unwrap());
    shelf.delete_game(game).unwrap();
    assert_eq!(shelf.games().len(), 0);
    assert!(!dir.join(format!("plays-{game}.igr")).exists());
    std::fs::remove_dir_all(&dir).unwrap();
}

#[test]
fn a_game_on_the_board() {
    let (dir, shelf) = open("board");
    let game = NewGame {
        board: true,
        ..new(GameKind::Money, &["Me", "Ana"], &[])
    };
    let game = shelf.add_game(game, NOW).unwrap();
    assert!(shelf.games()[0].board);
    let estate = || shelf.estate(game, None).unwrap().unwrap();
    let money = || shelf.board(game, None).unwrap().has.concat();
    let buy = |to: u8, place: u8, amount: u32| {
        let deal = vec![
            go(seat(to), Party::Bank, 0, amount),
            go(Party::Bank, seat(to), 1 + place, 1),
        ];
        shelf.transfer(game, deal, NOW)
    };
    buy(0, 0, 60).unwrap();
    buy(0, 1, 45).unwrap();
    assert_eq!(buy(1, 1, 60), Err(ShelfError::NotEnough));
    assert_eq!(money(), [1395, 1500]);
    let deed = estate().deeds.remove(1);
    assert_eq!((deed.owner, deed.rent), (Some(0), 8));
    assert_eq!(deed.can, [WorkKind::Build, WorkKind::Mortgage]);

    shelf.work(game, 1, WorkKind::Build, NOW).unwrap();
    assert_eq!((estate().deeds[1].rent, money()[0]), (20, 1345));
    assert_eq!(
        shelf.work(game, 0, WorkKind::Mortgage, NOW),
        Err(ShelfError::NotAllowed)
    );
    let sell = vec![go(seat(0), seat(1), 1, 1)];
    assert_eq!(shelf.transfer(game, sell, NOW), Err(ShelfError::NotAllowed));
    assert_eq!(
        shelf.plays(game).unwrap()[2].detail,
        PlayDetail::Work {
            seat: 0,
            places: vec![1],
            work: WorkKind::Build,
            amount: 50
        }
    );
    // The house and what it cost, together.
    shelf.undo(game).unwrap();
    assert_eq!((estate().deeds[1].level, money()[0]), (0, 1395));

    // Several at once, paid and undone together.
    assert_eq!(
        shelf.build(game, 0, vec![0, 2], NOW),
        Err(ShelfError::NotAllowed)
    );
    shelf.build(game, 0, vec![1, 2], NOW).unwrap();
    let levels = || estate().deeds[..2].iter().map(|d| d.level).collect();
    let now: Vec<u8> = levels();
    assert_eq!((now, money()[0]), (vec![1, 2], 1395 - 150));
    assert_eq!(
        shelf.plays(game).unwrap()[2].detail,
        PlayDetail::Work {
            seat: 0,
            places: vec![0, 1, 1],
            work: WorkKind::Build,
            amount: 150
        }
    );
    shelf.undo(game).unwrap();
    assert_eq!((levels(), money()[0]), (vec![0, 0], 1395));

    shelf.work(game, 0, WorkKind::Mortgage, NOW).unwrap();
    shelf
        .transfer(game, vec![go(Party::Bank, seat(1), 29, 1)], NOW)
        .unwrap();
    // A place and money for the card.
    let trade = vec![
        go(seat(0), seat(1), 1, 1),
        go(seat(0), seat(1), 0, 10),
        go(seat(1), seat(0), 29, 1),
    ];
    shelf.transfer(game, trade, NOW).unwrap();
    let e = estate();
    assert_eq!((e.deeds[0].owner, e.deeds[0].mortgaged), (Some(1), true));
    assert_eq!(e.jail, [1, 0]);
    assert_eq!(money(), [1415, 1510]);
    let before = shelf.estate(game, Some(0)).unwrap().unwrap();
    assert!(before.deeds.iter().all(|d| d.owner.is_none()));

    shelf.name_place(0, " First street ".to_owned()).unwrap();
    shelf.name_place(0, "Main street".to_owned()).unwrap();
    shelf.name_place(3, "Third".to_owned()).unwrap();
    shelf.name_place(3, String::new()).unwrap();
    let saved = shelf.backup().unwrap();
    shelf.restore(saved).unwrap();
    let names = again(&dir).place_names();
    assert_eq!((names[0].as_str(), names[3].as_str()), ("Main street", ""));
    assert_eq!(estate(), e);
    std::fs::remove_dir_all(&dir).unwrap();
}

#[test]
fn bankruptcy() {
    let (dir, shelf) = open("bankrupt");
    let game = NewGame {
        board: true,
        ..new(GameKind::Money, &["Me", "Ana", "Luis"], &[])
    };
    let game = shelf.add_game(game, NOW).unwrap();
    // Ana has the two of a color, with three buildings, and a card.
    let buy = vec![
        go(seat(1), Party::Bank, 0, 120),
        go(Party::Bank, seat(1), 1, 1),
        go(Party::Bank, seat(1), 2, 1),
        go(Party::Bank, seat(1), 29, 1),
    ];
    shelf.transfer(game, buy, NOW).unwrap();
    for place in [0, 1, 0] {
        shelf.work(game, place, WorkKind::Build, NOW).unwrap();
    }
    shelf.bankrupt(game, 1, seat(2), NOW).unwrap();
    // 1500 - 120 - 150, and 75 back for the houses.
    let board = shelf.board(game, None).unwrap();
    assert_eq!(board.has, [[1500], [0], [1500 + 1305]]);
    assert_eq!(board.out, [1]);
    let e = shelf.estate(game, None).unwrap().unwrap();
    assert!(
        e.deeds[..2]
            .iter()
            .all(|d| d.owner == Some(2) && d.level == 0)
    );
    assert_eq!(e.jail, [0, 0, 1]);
    let plays = shelf.plays(game).unwrap();
    assert_eq!(plays.len(), 5);
    assert!(matches!(
        plays[4].detail,
        PlayDetail::Out { seat: 1, ref transfers } if transfers.len() == 7
    ));

    let pay = vec![go(seat(0), seat(1), 0, 1)];
    assert_eq!(shelf.transfer(game, pay, NOW), Err(ShelfError::NotAllowed));
    assert_eq!(
        shelf.bankrupt(game, 1, Party::Bank, NOW),
        Err(ShelfError::NotAllowed)
    );
    shelf.bankrupt(game, 2, Party::Bank, NOW).unwrap();
    assert_eq!(
        shelf.bankrupt(game, 0, Party::Bank, NOW),
        Err(ShelfError::NotAllowed),
        "the one left won"
    );
    let e = shelf.estate(game, None).unwrap().unwrap();
    assert!(e.deeds.iter().all(|d| d.owner.is_none()));
    shelf.undo(game).unwrap();
    shelf.undo(game).unwrap();
    assert_eq!(shelf.estate(game, None).unwrap().unwrap().deeds[0].level, 2);
    std::fs::remove_dir_all(&dir).unwrap();
}

#[test]
fn building_with_resources() {
    let (dir, shelf) = open("villages");
    let game = NewGame {
        board: true,
        ..new(GameKind::Resources, &["Me", "Ana"], &[])
    };
    let game = shelf.add_game(game, NOW).unwrap();
    assert_eq!(shelf.estate(game, None).unwrap(), None);
    let of = |s: usize| shelf.villages(game, None).unwrap().unwrap().remove(s);
    assert_eq!((of(1).points, of(1).roads), (2, 2));
    assert_eq!(
        shelf.step(game, 1, StepKind::City, NOW),
        Err(ShelfError::NotEnough)
    );
    let got = vec![
        go(Party::Bank, seat(1), 3, 3),
        go(Party::Bank, seat(1), 4, 4),
        go(Party::Bank, seat(1), 2, 1),
    ];
    shelf.transfer(game, got, NOW).unwrap();
    shelf.step(game, 1, StepKind::City, NOW).unwrap();
    shelf.step(game, 1, StepKind::Card, NOW).unwrap();
    assert_eq!(shelf.board(game, None).unwrap().has[1], [0; 5]);
    shelf.step(game, 1, StepKind::Point, NOW).unwrap();
    shelf.step(game, 1, StepKind::LongestRoad, NOW).unwrap();
    assert_eq!(of(1).points, 6);
    assert_eq!(
        shelf.step(game, 1, StepKind::Play, NOW),
        Err(ShelfError::NotAllowed)
    );
    let plays = shelf.plays(game).unwrap();
    assert_eq!(plays.len(), 5);
    assert_eq!(
        plays[1].detail,
        PlayDetail::Step {
            seat: 1,
            step: StepKind::City
        }
    );
    for _ in 0..4 {
        shelf.undo(game).unwrap();
    }
    assert_eq!(shelf.board(game, None).unwrap().has[1], [0, 0, 1, 3, 4]);
    assert_eq!(of(1).points, 2);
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
    shelf
        .mark(game, Holder::Player { seat: 2 }, 8, CardMark::No, NOW)
        .unwrap();
    let sheet = shelf.sheet(game, None).unwrap();
    assert_eq!(sheet.squares[14][2].mark, CardMark::Yes);
    // The number stays where it was the card, and leaves the others.
    assert_eq!(sheet.squares[14][2].numbers, [1]);
    assert_eq!(sheet.squares[8][2].numbers.len(), 0);
    assert_eq!(sheet.hidden[14].mark, CardMark::No);
    assert!(!sheet.conflict);
    // One of Luis's six, and Ana has seen card 6.
    let known: Vec<_> = sheet.hands.iter().map(|h| (h.known, h.most)).collect();
    assert_eq!(known, [(6, 6), (0, 6), (1, 6)]);
    assert!(sheet.squares[6][1].seen);
    let seen = sheet.squares.iter().flatten().filter(|s| s.seen).count();
    assert_eq!(seen, 1);

    // As it was after the first play.
    let before = shelf.sheet(game, Some(1)).unwrap();
    assert_eq!(before.squares[14][2].mark, CardMark::Unknown);
    let plays = shelf.plays(game).unwrap();
    assert!(matches!(
        plays[1].detail,
        PlayDetail::Suggestion { number: None, .. }
    ));
    assert!(matches!(
        plays[2].detail,
        PlayDetail::Mark {
            holder: Holder::Player { seat: 2 },
            ..
        }
    ));

    // Numbers go by player: Ana's first one is a 1 too.
    ask(2, 3, 9, 15, Some(1), None).unwrap();
    ask(1, 4, 10, 16, Some(2), None).unwrap();
    let sheet = shelf.sheet(game, None).unwrap();
    assert_eq!(sheet.squares[3][1].numbers, [1]);
    assert_eq!(sheet.squares[4][2].numbers, [2]);
    // Ruled out, the number is still on the other two.
    shelf
        .mark(game, Holder::Player { seat: 2 }, 4, CardMark::No, NOW)
        .unwrap();
    let sheet = shelf.sheet(game, None).unwrap();
    assert_eq!(sheet.squares[4][2].mark, CardMark::No);
    for card in [4, 10, 16] {
        assert_eq!(sheet.squares[card][2].numbers, [2]);
    }
    shelf.undo(game).unwrap();

    // Touching a square again and again is one play, or none.
    let count = || shelf.plays(game).unwrap().len();
    let mark = |mark| {
        shelf
            .mark(game, Holder::Player { seat: 1 }, 20, mark, NOW)
            .unwrap();
        let square = shelf.sheet(game, None).unwrap().squares[20].remove(1);
        (square.mark, square.own, count())
    };
    assert_eq!(count(), 5);
    assert_eq!(mark(CardMark::Yes), (CardMark::Yes, true, 6));
    assert_eq!(mark(CardMark::No), (CardMark::No, true, 6));
    assert_eq!(mark(CardMark::Unknown), (CardMark::Unknown, false, 5));
    let known = shelf.sheet(game, None).unwrap().squares[14].remove(2);
    assert_eq!((known.mark, known.own), (CardMark::Yes, false));

    std::fs::remove_dir_all(&dir).unwrap();
}

#[test]
fn some_were_dealt_one_card_more() {
    let (dir, shelf) = open("extra");
    // Two of the four.
    let four = |extra: &[u8]| {
        let game = NewGame {
            extra: extra.to_vec(),
            ..new(
                GameKind::Detective,
                &["Me", "Ana", "Luis", "Eva"],
                &[0, 1, 6, 7],
            )
        };
        shelf.add_game(game, NOW)
    };
    assert_eq!(four(&[1]), Err(ShelfError::InvalidHand));
    assert_eq!(four(&[1, 4]), Err(ShelfError::NotFound));
    let game = four(&[1, 3]).unwrap();
    for card in [2, 3, 8, 9] {
        shelf
            .mark(game, Holder::Player { seat: 2 }, card, CardMark::Yes, NOW)
            .unwrap();
    }
    let sheet = shelf.sheet(game, None).unwrap();
    assert_eq!(sheet.squares[20][2].mark, CardMark::No);
    std::fs::remove_dir_all(&dir).unwrap();
}

#[test]
fn the_cards_left_over_are_in_the_rooms() {
    let (dir, shelf) = open("rooms");
    let with = |players: &[&str], hand: &[u8]| NewGame {
        board: true,
        ..new(GameKind::Detective, players, hand)
    };
    let four = ["Me", "Ana", "Luis", "Eva"];
    // Nobody has one more.
    assert_eq!(
        shelf.add_game(with(&four, &[0, 1, 6, 7, 12]), NOW),
        Err(ShelfError::InvalidHand)
    );
    let game = shelf.add_game(with(&four, &[0, 1, 6, 7]), NOW).unwrap();
    for seat in 1..4 {
        let holder = Holder::Player { seat };
        shelf.mark(game, holder, 14, CardMark::No, NOW).unwrap();
    }
    let sheet = shelf.sheet(game, None).unwrap();
    assert_eq!(
        (sheet.left.known, sheet.left.fewest, sheet.left.most),
        (0, 2, 2)
    );
    assert_eq!(sheet.hidden[14].mark, CardMark::Unknown);

    // The user goes in, and sees it.
    shelf
        .mark(game, Holder::Table, 14, CardMark::Yes, NOW)
        .unwrap();
    let shelf = {
        drop(shelf);
        again(&dir)
    };
    let sheet = shelf.sheet(game, None).unwrap();
    assert!(sheet.table[14].own && sheet.table[14].mark == CardMark::Yes);
    assert_eq!(sheet.hidden[14].mark, CardMark::No);
    assert_eq!(sheet.left.known, 1);
    let last = shelf.plays(game).unwrap().pop().unwrap();
    assert!(matches!(
        last.detail,
        PlayDetail::Mark {
            holder: Holder::Table,
            card: 14,
            ..
        }
    ));

    // None is left over among three.
    shelf.finish_game(game, None, NOW).unwrap();
    let game = shelf
        .add_game(with(&four[..3], &[0, 1, 6, 7, 12, 13]), NOW)
        .unwrap();
    assert!(!shelf.games().iter().any(|g| g.index == game && g.board));
    assert_eq!(shelf.sheet(game, None).unwrap().table.len(), 0);
    assert_eq!(
        shelf.mark(game, Holder::Table, 14, CardMark::Yes, NOW),
        Err(ShelfError::NotFound)
    );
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
    shelf.finish_game(game, None, NOW).unwrap();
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

#[test]
fn the_robber_takes_a_card() {
    let (dir, shelf) = open("robber");
    let game = NewGame {
        board: true,
        ..new(GameKind::Resources, &["Me", "Ana"], &[])
    };
    let game = shelf.add_game(game, NOW).unwrap();
    let has = |s: usize| shelf.board(game, None).unwrap().has.remove(s);
    let got = vec![
        go(Party::Bank, seat(1), 0, 2),
        go(Party::Bank, seat(1), 4, 1),
    ];
    shelf.transfer(game, got, NOW).unwrap();
    // Two of wood and one of ore: the third one is the ore.
    shelf.steal(game, 1, 0, 5, NOW).unwrap();
    assert_eq!((has(1), has(0)), (vec![2, 0, 0, 0, 0], vec![0, 0, 0, 0, 1]));
    shelf.steal(game, 1, 0, u32::MAX, NOW).unwrap();
    shelf.steal(game, 1, 0, 0, NOW).unwrap();
    assert_eq!(shelf.steal(game, 1, 0, 0, NOW), Err(ShelfError::NotEnough));
    assert_eq!(shelf.steal(game, 2, 0, 0, NOW), Err(ShelfError::NotFound));
    let plays = shelf.plays(game).unwrap();
    assert_eq!(plays.len(), 4);
    assert_eq!(plays[3].detail, PlayDetail::Steal { from: 1, to: 0 });
    shelf.undo(game).unwrap();
    assert_eq!(has(1), [1, 0, 0, 0, 0]);
    std::fs::remove_dir_all(&dir).unwrap();
}

#[test]
fn a_payment_says_what_it_is_for() {
    let (dir, shelf) = open("reasons");
    let game = shelf
        .add_game(new(GameKind::Money, &["Yo", "Ana"], &[]), NOW)
        .unwrap();
    let rent = Reason::Rent { place: 21 };
    shelf
        .pay(game, go(seat(1), seat(0), 0, 50), rent, NOW)
        .unwrap();
    let tax = go(seat(1), Party::Bank, 0, 100);
    shelf.pay(game, tax, Reason::LuxuryTax, NOW).unwrap();
    shelf.transfer(game, vec![tax], NOW).unwrap();
    let said: Vec<Option<Reason>> = shelf
        .plays(game)
        .unwrap()
        .into_iter()
        .map(|p| match p.detail {
            PlayDetail::Moves { why, .. } => why,
            _ => panic!("only payments"),
        })
        .collect();
    assert_eq!(said, [Some(rent), Some(Reason::LuxuryTax), None]);
    assert_eq!(shelf.board(game, None).unwrap().has, [[1550], [1250]]);
    let nowhere = Reason::Rent { place: 28 };
    assert_eq!(
        shelf.pay(game, tax, nowhere, NOW),
        Err(ShelfError::NotFound)
    );
    std::fs::remove_dir_all(dir).unwrap();
}

#[test]
fn each_player_has_their_own_piece() {
    let (dir, shelf) = open("looks");
    let with = |kind, looks: &[u8], hand: &[u8]| NewGame {
        looks: looks.to_vec(),
        ..new(kind, &["Me", "Ana", "Luis"], hand)
    };
    for looks in [&[1, 1][..], &[13], &[1, 2, 3, 4]] {
        assert_eq!(
            shelf.add_game(with(GameKind::Money, looks, &[]), NOW),
            Err(ShelfError::InvalidLook)
        );
    }
    assert_eq!(
        shelf.add_game(with(GameKind::Resources, &[1], &[]), NOW),
        Err(ShelfError::InvalidLook)
    );
    let hand = [0, 1, 6, 7, 12, 13];
    assert_eq!(
        shelf.add_game(with(GameKind::Detective, &[7], &hand), NOW),
        Err(ShelfError::InvalidLook)
    );

    let game = shelf
        .add_game(with(GameKind::Money, &[12, 0, 3], &[]), NOW)
        .unwrap();
    drop(shelf);
    let shelf = again(&dir);
    assert_eq!(shelf.games()[0].looks, [12, 0, 3]);
    shelf.finish_game(game, None, NOW).unwrap();
    // Without them, as in the games from before.
    shelf
        .add_game(with(GameKind::Detective, &[], &hand), NOW + 1)
        .unwrap();
    assert_eq!(shelf.games()[0].looks, [0, 0, 0]);
}
