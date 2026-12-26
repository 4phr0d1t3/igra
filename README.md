# Igra Helper

An iPhone companion for board games: the bank of a game with money, the resources of a trading game and the sheet of a detective's game. Finished games stay in the history, to see them again play by play. No account, no servers: your games stay on your iPhone.

*Igra* means "game" in several Slavic languages.

In development. [Privacy policy](PRIVACY.md).

## How it is built

- **Rust** for the data and the logic: `core/` stores everything in small binary files and works out balances and deductions, with no runtime dependencies; `ffi/` is what the app sees.
- **SwiftUI** for the app (`ios/`).
- **GitHub Actions** builds it on macOS, only by hand (`.github/workflows/ios.yml`).
- **[UniFFI](https://github.com/mozilla/uniffi-rs)** generates the Swift side of the Rust code.

## Commands

```
cargo test
cargo build --release
cargo bench -p igra-core
```

## License

[MIT](LICENSE)
