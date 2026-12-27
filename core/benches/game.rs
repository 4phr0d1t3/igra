//! `cargo bench -p igra-core`

use std::hint::black_box;

use criterion::{Criterion, criterion_group, criterion_main};
use igra_core::play::{Action, BANK};
use igra_core::{Move, Play, Purses, Sheet, Spare, Suggestion, Table};

fn money(c: &mut Criterion) {
    let path = std::env::temp_dir().join(format!("igra-bench-{}.igr", std::process::id()));
    let _ = std::fs::remove_file(&path);
    let moves: Vec<Move> = (0..1000u32)
        .map(|i| Move {
            from: BANK,
            to: u8::from(i % 2 == 0),
            resource: 0,
            amount: 200,
        })
        .collect();
    let plays: Vec<Play> = moves
        .iter()
        .map(|&m| Play {
            time: 0,
            joined: false,
            action: Action::Move(m),
        })
        .collect();
    let mut t = Table::open(&path).unwrap();
    t.add_all(plays.clone()).unwrap();
    drop(t);
    c.bench_function("open a game of 1000 plays", |b| {
        b.iter(|| black_box(Table::<Play>::open(&path).unwrap()));
    });
    c.bench_function("add up 1000 moves", |b| {
        b.iter(|| {
            let mut p = Purses::new(4, 1, 1500);
            for m in black_box(&moves) {
                p.apply(*m).unwrap();
            }
            p
        });
    });
    let mut t = Table::open(&path).unwrap();
    c.bench_function("save a play (with disk flush)", |b| {
        b.iter(|| t.add(black_box(plays[0])).unwrap());
    });
    drop(t);
    std::fs::remove_file(&path).unwrap();
}

fn sheet(c: &mut Criterion) {
    let said: Vec<Suggestion> = (0..60)
        .map(|i| Suggestion {
            asker: i % 6,
            cards: [i % 6, 6 + i / 6 % 6, 12 + i % 9],
            shower: Some((i + 1) % 6),
            shown: None,
        })
        .collect();
    c.bench_function("deduce a sheet from 60 suggestions", |b| {
        b.iter(|| Sheet::new(6, 0b111, Spare::Unknown, black_box(&said), &[]));
    });
}

criterion_group!(benches, money, sheet);
criterion_main!(benches);
