import SwiftUI
import UIKit

/// The user's games as the screens see them: `Shelf` (Rust) keeps them, and
/// this reads them again after every change.
@Observable
final class Store {
    /// Said once for the whole app (`ErrorAlert`).
    var error: String?

    /// The latest first.
    private(set) var games: [GameInfo] = []
    /// Goes up with every change. What a screen shows of a game is read when
    /// it is drawn, after this: so it is drawn again when something changes.
    private var changes = 0

    /// The app's color: 0 the system's, `n` the list's `n - 1`, 255 the
    /// user's own.
    private(set) var accentIndex: UInt8 = 0
    /// The user's own color, red, green and blue (Rust's Vec<u8> arrives as
    /// Data).
    private var accentRGB = Data([0, 0, 0])
    /// Asks for Face ID, Touch ID or the passcode when the app opens.
    private(set) var locked = false

    @ObservationIgnored private let shelf: Shelf

    init() throws {
        let dir = URL.applicationSupportDirectory.appending(path: "Igra", directoryHint: .isDirectory)
        shelf = try Shelf.open(dir: dir.path(percentEncoded: false))
        reload()
        readPreferences()
    }

    // MARK: Reading

    private func reload() {
        games = shelf.games()
        changes += 1
    }

    /// `empty` if it cannot be read: a game deleted while its page is open.
    /// Nothing is said, since this runs while a screen is drawn.
    private func read<T>(_ empty: T, _ get: (Shelf) throws -> T) -> T {
        _ = changes
        return (try? get(shelf)) ?? empty
    }

    /// The game going on: there is one at most.
    var current: GameInfo? { games.first { !$0.finished } }
    var past: [GameInfo] { games.filter(\.finished) }

    func game(_ index: UInt32) -> GameInfo? { games.first { $0.index == index } }

    /// The first one first.
    func plays(_ game: UInt32) -> [PlayInfo] {
        read([]) { try $0.plays(game: game) }
    }

    /// What each player has after the first `plays`, or now.
    func board(_ game: UInt32, plays: UInt32? = nil) -> Board {
        read(Board(has: [])) { try $0.board(game: game, plays: plays) }
    }

    func sheet(_ game: UInt32, plays: UInt32? = nil) -> CardSheet? {
        read(nil) { try $0.sheet(game: game, plays: plays) }
    }

    // MARK: Changes. False if it could not be saved.

    private var now: Int64 { Int64(Date.now.timeIntervalSince1970) }

    func add(_ game: NewGame) -> Bool {
        run { _ = try $0.addGame(game: game, now: now) }
    }

    func finish(_ game: UInt32) { run { try $0.finishGame(game: game, now: now) } }
    func resume(_ game: UInt32) -> Bool { run { try $0.resumeGame(game: game) } }
    func delete(_ game: UInt32) { run { try $0.deleteGame(game: game) } }
    func undo(_ game: UInt32) { run { _ = try $0.undo(game: game) } }

    func setNote(_ note: String, of game: UInt32) -> Bool {
        run { try $0.setNote(game: game, note: note) }
    }

    func transfer(_ transfers: [Transfer], in game: UInt32) -> Bool {
        run { try $0.transfer(game: game, transfers: transfers, now: now) }
    }

    func suggest(_ input: SuggestionInput, in game: UInt32) -> Bool {
        run { try $0.suggest(game: game, input: input, now: now) }
    }

    /// No seat is the hidden cards.
    func mark(_ mark: CardMark, card: UInt8, seat: UInt8?, in game: UInt32) {
        run { try $0.mark(game: game, seat: seat, card: card, mark: mark, now: now) }
    }

    // MARK: Backup

    func backup() throws -> Data { try shelf.backup() }

    /// Puts a backup in the place of everything. What went wrong, or nil.
    func restore(_ data: Data) -> String? {
        defer {
            reload()
            readPreferences()
        }
        do {
            try shelf.restore(data: data)
            return nil
        } catch {
            return Self.text(for: error)
        }
    }

    // MARK: Preferences

    var accent: Color {
        switch accentIndex {
        case Self.ownAccent where accentRGB.count == 3:
            Color(red: Double(accentRGB[0]) / 255, green: Double(accentRGB[1]) / 255, blue: Double(accentRGB[2]) / 255)
        case let n where n > 0 && Int(n) <= Look.colors.count:
            Color(hex: Look.colors[Int(n) - 1])
        // The system's blue itself: `.accentColor` follows the tint, which
        // is this very color.
        default: Color(uiColor: .systemBlue)
        }
    }
    static let ownAccent: UInt8 = 255

    private func readPreferences() {
        accentIndex = shelf.accent()
        accentRGB = shelf.accentRgb()
        locked = shelf.locked()
    }

    func setAccent(_ index: UInt8) {
        run { try $0.setAccent(accent: index) }
        readPreferences()
    }

    /// Makes `color` the app's own accent.
    func setAccent(_ color: Color) {
        var (r, g, b): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
        guard UIColor(color).getRed(&r, green: &g, blue: &b, alpha: nil) else { return }
        // The picker's colors can be outside sRGB.
        func byte(_ x: CGFloat) -> UInt8 { UInt8((min(max(x, 0), 1) * 255).rounded()) }
        run { try $0.setAccentRgb(red: byte(r), green: byte(g), blue: byte(b)) }
        readPreferences()
    }

    func setLocked(_ on: Bool) {
        run { try $0.setLocked(locked: on) }
        readPreferences()
    }

    // MARK: Errors

    /// Makes a change and reads everything again. False if it failed, which
    /// the user is told.
    @discardableResult
    private func run(_ change: (Shelf) throws -> Void) -> Bool {
        defer { reload() }
        do {
            try change(shelf)
            return true
        } catch {
            self.error = Self.text(for: error)
            return false
        }
    }

    static func text(for error: Error) -> String {
        switch error as? ShelfError {
        case .EmptyName: String(localized: "Every player needs a name.")
        case .Players: String(localized: "That game needs another number of players.")
        case .GameGoingOn: String(localized: "Finish the current game first.")
        case .NotEnough: String(localized: "There is not enough to pay that.")
        case .InvalidHand: String(localized: "Check how many cards you marked as yours.")
        case .InvalidBackup: String(localized: "This is not an Igra backup, or it is from a newer version.")
        case .Io(let message): message
        case .NotFound, .Finished, .NothingToMove, .TooMuch, .InvalidSuggestion, nil: "\(error)"
        }
    }
}
