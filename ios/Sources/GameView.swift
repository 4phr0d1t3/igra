import SwiftUI

/// The first tab: the game going on, or how to start one.
struct GameView: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @State private var finishing = false

    var body: some View {
        NavigationStack(path: nav.path(.game)) {
            Group {
                if let game = store.current {
                    TableView(game: game, plays: nil)
                        .navigationTitle(Text(verbatim: game.name))
                        .toolbar { tools(game) }
                        .confirmationDialog("Finish this game?", isPresented: $finishing, titleVisibility: .visible) {
                            Button("Finish game") { store.finish(game.index) }
                        } message: {
                            Text("It goes to History, where you can see it play by play.")
                        }
                } else {
                    ContentUnavailableView {
                        Label("No game going on", systemImage: "dice")
                    } description: {
                        Text("Igra keeps the money, the resources or the notes of your board game.")
                    } actions: {
                        Button("New game") { nav.sheet = .newGame }
                            .buttonStyle(.borderedProminent)
                    }
                    .navigationTitle("Game")
                }
            }
            .pages()
        }
    }

    @ToolbarContentBuilder
    private func tools(_ game: GameInfo) -> some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Menu("More", systemImage: "ellipsis") {
                Button("Note", systemImage: "note.text") { nav.sheet = .note(game.index) }
                Button("Finish game", systemImage: "flag.checkered") { finishing = true }
            }
        }
        // On the Duo these are in the column.
        if !nav.rail {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Undo", systemImage: "arrow.uturn.backward") { store.undo(game.index) }
                    .disabled(store.plays(game.index).isEmpty)
                Button(game.kind.action, systemImage: "plus") { nav.sheet = game.actionSheet }
            }
        }
    }
}

/// How a game stands, now or after its first `plays` (a finished one, which
/// cannot be touched).
struct TableView: View {
    let game: GameInfo
    let plays: UInt32?

    var body: some View {
        switch game.kind {
        case .money: List { MoneyRows(game: game, plays: plays) }
        case .resources: List { ResourceRows(game: game, plays: plays) }
        case .detective: List { CardRows(game: game, plays: plays) }
        }
    }
}

/// Each player's money. Touching one pays from it.
struct MoneyRows: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    let game: GameInfo
    let plays: UInt32?

    var body: some View {
        let has = store.board(game.index, plays: plays).has
        Section {
            ForEach(Array(has.enumerated()), id: \.offset) { seat, amounts in
                Button {
                    nav.sheet = .transfer(game.index, UInt8(seat))
                } label: {
                    LabeledContent {
                        Text(amounts.first ?? 0, format: .number)
                            .font(.title2.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(Color.primary)
                            .contentTransition(.numericText())
                    } label: {
                        Text(verbatim: game.name(UInt8(seat)))
                            .foregroundStyle(Color.primary)
                    }
                    .padding(.vertical, 6)
                }
                .disabled(plays != nil)
            }
        } footer: {
            if plays == nil { Text("Touch who pays.") }
        }
        .animation(.default, value: has)
    }
}

/// Each player's resources, under their names.
struct ResourceRows: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    let game: GameInfo
    let plays: UInt32?

    var body: some View {
        let has = store.board(game.index, plays: plays).has
        ForEach(Array(has.enumerated()), id: \.offset) { seat, amounts in
            Section {
                Button {
                    nav.sheet = .transfer(game.index, UInt8(seat))
                } label: {
                    HStack {
                        ForEach(Array(amounts.enumerated()), id: \.offset) { resource, amount in
                            VStack(spacing: 6) {
                                Glyph(name: Resource.icons[resource], size: 48)
                                    .foregroundStyle(Resource.colors[resource])
                                Text(amount, format: .number)
                                    .font(.headline)
                                    .monospacedDigit()
                                    .foregroundStyle(amount == 0 ? Color.secondary : Color.primary)
                                    .contentTransition(.numericText())
                            }
                            .frame(maxWidth: .infinity)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(Resource.names[resource]))
                            .accessibilityValue(Text(amount, format: .number))
                        }
                    }
                }
                .disabled(plays != nil)
            } header: {
                Text(verbatim: game.name(UInt8(seat)))
            }
            .animation(.default, value: amounts)
        }
    }
}
