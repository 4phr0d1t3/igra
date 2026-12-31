import SwiftUI

/// The finished games, the latest first.
struct HistoryView: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav

    var body: some View {
        NavigationStack(path: nav.path(.history)) {
            List(store.past, id: \.index) { game in
                NavigationLink(value: Page.past(game.index)) {
                    Label {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(game.kind.title).font(.headline)
                            Text(verbatim: game.players.joined(separator: ", "))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Text(game.date, format: .dateTime.day().month().year())
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            if let winner = game.winner { WinnerLabel(name: game.name(winner)).font(.subheadline) }
                        }
                    } icon: {
                        game.kind.icon.foregroundStyle(store.accent)
                    }
                }
            }
            .overlay {
                if store.past.isEmpty {
                    ContentUnavailableView(
                        "No finished games",
                        systemImage: "clock",
                        description: Text("The games you finish wait here to look at them play by play."))
                }
            }
            .navigationTitle("History")
            .pages()
        }
    }
}

/// A finished game: the slider goes through its plays, and the table shows
/// how it stood after each one.
struct PastGamePage: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    let index: UInt32
    /// How many plays are done; all of them until the slider moves.
    @State private var step: Double?
    @State private var deleting = false

    var body: some View {
        if let game = store.game(index) {
            let plays = store.plays(index)
            let shown = min(Int(step ?? Double(plays.count)), plays.count)
            List {
                Section {
                    if let winner = game.winner { WinnerLabel(name: game.name(winner)) }
                    LabeledContent("Players") { Text(verbatim: game.players.joined(separator: ", ")) }
                    LabeledContent("Date") { Text(game.date, format: .dateTime.day().month().year().hour().minute()) }
                    LabeledContent("Length") {
                        Text(Duration.seconds(Int64(game.length)), format: .units(allowed: [.hours, .minutes], width: .abbreviated))
                    }
                    if !game.note.isEmpty { Text(verbatim: game.note) }
                }
                if !plays.isEmpty {
                    Section {
                        Slider(
                            value: Binding(get: { Double(shown) }, set: { step = $0 }),
                            in: 0...Double(plays.count), step: 1
                        ) {
                            Text("Play")
                        }
                        if shown > 0 {
                            PlayRow(game: game, play: plays[shown - 1])
                        }
                    } header: {
                        Text("Play \(shown) of \(plays.count)")
                    }
                }
                if game.kind == .detective {
                    CardRows(game: game, plays: UInt32(shown))
                } else {
                    Section {
                        let board = store.board(index, plays: UInt32(shown))
                        PlayerCards(
                            players: game.players, looks: Array(game.looks), has: board.has, resources: game.kind == .resources,
                            estate: store.estate(index, plays: UInt32(shown)),
                            villages: store.villages(index, plays: UInt32(shown)), out: Array(board.out))
                    }
                }
                Section {
                    Button("Edit note", systemImage: "note.text") { nav.sheet = .note(index) }
                    Button("Go on with this game", systemImage: "play") {
                        if store.resume(index) {
                            nav.close(.history)
                            nav.tab = .game
                        }
                    }
                    .disabled(store.current != nil || table.joined != nil)
                    Button("Delete game", systemImage: "trash", role: .destructive) { deleting = true }
                }
            }
            .navigationTitle(Text(game.kind.title))
            .alert("Delete this game?", isPresented: $deleting) {
                Button("Cancel", role: .cancel) {}
                Button("Delete game", role: .destructive) {
                    nav.back()
                    store.delete(index)
                }
            } message: {
                Text("All its plays are deleted. This can't be undone.")
            }
        }
    }
}

extension PlayInfo {
    /// What it was, to ask before taking it back. Not for a detective's.
    func text(_ game: GameInfo, _ names: [String]) -> String {
        switch detail {
        case .moves(let transfers, let why):
            let moves = transfers.map { t in
                let what = Thing.text(t.resource, t.amount, resources: game.kind == .resources, names: names)
                return "\(game.name(t.from)) → \(game.name(t.to)): \(what)"
            }
            return (moves + (why.map { [$0.text(names)] } ?? [])).joined(separator: "\n")
        case .out(let seat, _): return "\(game.name(seat)): \(String(localized: "Bankrupt"))"
        case .step(let seat, let step): return "\(game.name(seat)): \(String(localized: step.past))"
        case .steal(let from, let to):
            return "\(game.name(from)) → \(game.name(to)): \(String(localized: "One card"))"
        case .work(let seat, let places, let work, let amount):
            return "\(game.name(seat)): \(Site.text(Array(places), names))\n"
                + "\(String(localized: work.past)): \(work.pays ? "+" : "−")\(amount.formatted())"
        case .suggestion, .mark: return ""
        }
    }
}

/// A play, in one or a few lines.
struct PlayRow: View {
    @Environment(Store.self) private var store
    let game: GameInfo
    let play: PlayInfo

    var body: some View {
        switch play.detail {
        case .moves(let transfers, let why):
            VStack(alignment: .leading, spacing: 4) {
                moves(transfers)
                if let why { Text(verbatim: why.text(store.placeNames)).font(.subheadline).foregroundStyle(.secondary) }
            }
        case .out(let seat, let transfers):
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(verbatim: game.name(seat)).font(.headline)
                    Text("Bankrupt").foregroundStyle(.secondary)
                }
                moves(transfers)
            }
        case .step(let seat, let step):
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: game.name(seat))
                Text(step.past).font(.subheadline).foregroundStyle(.secondary)
            }
        case .steal(let from, let to):
            HStack {
                Text(verbatim: "\(game.name(from)) → \(game.name(to))")
                Spacer()
                Text("One card").fontWeight(.semibold)
            }
        case .work(let seat, let places, let work, let amount):
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: "\(game.name(seat)): \(Site.text(Array(places), store.placeNames))")
                    Text(work.past).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Text(verbatim: (work.pays ? "+" : "−") + amount.formatted()).monospacedDigit().fontWeight(.semibold)
            }
        case .suggestion(let number, let s):
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: game.name(s.asker)).font(.headline)
                Text(verbatim: [s.suspect, s.weapon, s.room].map(Card.name).joined(separator: ", "))
                HStack(spacing: 6) {
                    Image(systemName: "eye")
                    if let shower = s.shower {
                        Text(verbatim: game.name(shower) + (s.shown.map { ": " + Card.name($0) } ?? ""))
                        // Its number in their column.
                        if let number {
                            Text(number, format: .number).fontWeight(.semibold).foregroundStyle(.tint)
                        }
                    } else {
                        Text("Nobody")
                    }
                }
                .foregroundStyle(.secondary)
            }
        case .mark(let holder, let card, let mark):
            HStack {
                Text(verbatim: Card.name(card))
                Spacer()
                Text(verbatim: game.name(holder))
                MarkSquare(mark: mark, numbers: [], size: 28)
                    .frame(width: 28)
                    .background(Color(uiColor: .tertiarySystemFill))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private func moves(_ transfers: [Transfer]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(transfers.enumerated()), id: \.offset) { _, t in
                HStack {
                    Text(verbatim: "\(game.name(t.from)) → \(game.name(t.to))")
                    Spacer()
                    Text(verbatim: Thing.text(
                        t.resource, t.amount, resources: game.kind == .resources, names: store.placeNames))
                        .monospacedDigit()
                        .fontWeight(.semibold)
                }
            }
        }
    }
}
