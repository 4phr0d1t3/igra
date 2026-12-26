import SwiftUI

/// The detective's sheet: a row per card and a column per player, plus one
/// for the hidden cards. Rust fills in what follows from the suggestions; a
/// square touched is marked by hand.
struct CardRows: View {
    @Environment(Store.self) private var store
    let game: GameInfo
    let plays: UInt32?

    /// Smaller with many players, so the cards' names fit on an iPhone.
    private var square: CGFloat { game.players.count > 4 ? 28 : 34 }

    var body: some View {
        if let sheet = store.sheet(game.index, plays: plays) {
            if sheet.conflict {
                Section {
                    Label("Something doesn't add up: check the last things you wrote.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }
            if sheet.solution.contains(where: { $0 != nil }) {
                Section("Solution") {
                    ForEach(sheet.solution.compactMap { $0 }, id: \.self) { card in
                        Label {
                            Text(verbatim: Card.name(card)).font(.headline)
                        } icon: {
                            Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                        }
                    }
                }
            }
            ForEach(Card.groups, id: \.cards) { group in
                Section {
                    ForEach(group.cards, id: \.self) { row($0, sheet) }
                } header: {
                    HStack(spacing: 4) {
                        Text(group.title)
                        Spacer(minLength: 0)
                        ForEach(game.seats, id: \.self) { seat in
                            Text(verbatim: String(game.name(seat).prefix(3)))
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .frame(width: square)
                        }
                        Image(systemName: "questionmark")
                            .frame(width: square)
                            .accessibilityLabel("Hidden")
                    }
                    .textCase(nil)
                }
            }
        }
    }

    private func row(_ card: UInt8, _ sheet: CardSheet) -> some View {
        HStack(spacing: 4) {
            Text(verbatim: Card.name(card))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .strikethrough(sheet.hidden[Int(card)] == .no)
                .foregroundStyle(sheet.hidden[Int(card)] == .no ? Color.secondary : Color.primary)
            Spacer(minLength: 0)
            ForEach(game.seats, id: \.self) { seat in
                let known = sheet.squares[Int(card)][Int(seat)]
                cell(card, seat, known.mark, known.numbers)
            }
            cell(card, nil, sheet.hidden[Int(card)], [])
        }
        .listRowInsets(EdgeInsets(top: 3, leading: 16, bottom: 3, trailing: 16))
    }

    /// The user's own column comes from their cards: nothing to mark there.
    @ViewBuilder
    private func cell(_ card: UInt8, _ seat: UInt8?, _ mark: CardMark, _ numbers: [UInt32]) -> some View {
        let face = MarkSquare(mark: mark, numbers: numbers, size: square)
        if plays != nil || seat == 0 {
            face
        } else {
            Menu {
                Button("Has it", systemImage: "checkmark") { store.mark(.yes, card: card, seat: seat, in: game.index) }
                Button("Doesn't have it", systemImage: "xmark") { store.mark(.no, card: card, seat: seat, in: game.index) }
                Button("Erase my mark", systemImage: "eraser") { store.mark(.unknown, card: card, seat: seat, in: game.index) }
            } label: {
                face
            }
        }
    }
}

/// A check, a cross, the numbers of the suggestions, or nothing.
struct MarkSquare: View {
    let mark: CardMark
    let numbers: [UInt32]
    let size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(mark == .yes ? Color.green : Color(uiColor: .tertiarySystemFill))
            switch mark {
            case .yes:
                Glyph(name: "checkmark", size: size)
                    .foregroundStyle(.white)
            case .no:
                Glyph(name: "xmark", size: size * 0.8)
                    .foregroundStyle(.secondary)
            case .unknown:
                Text(verbatim: numbers.map(String.init).joined(separator: " "))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tint)
                    .minimumScaleFactor(0.5)
                    .multilineTextAlignment(.center)
                    .padding(2)
            }
        }
        .frame(width: size, height: size)
    }
}

/// What someone asked, and who showed a card.
struct SuggestionForm: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let index: UInt32

    @State private var asker: UInt8 = 0
    @State private var suspect = Card.suspects[0]
    @State private var weapon = Card.weapons[0]
    @State private var room = Card.rooms[0]
    @State private var shower: UInt8?
    @State private var shown: UInt8?

    /// The user sees the card only if they asked or showed it.
    private var seen: Bool { shower != nil && (asker == 0 || shower == 0) }

    var body: some View {
        Form {
            if let game = store.game(index) {
                Section {
                    Picker("Who asks", selection: $asker) {
                        ForEach(game.seats, id: \.self) { Text(verbatim: game.name($0)).tag($0) }
                    }
                }
                Section {
                    cards("Suspect", $suspect, Card.suspects)
                    cards("Weapon", $weapon, Card.weapons)
                    cards("Room", $room, Card.rooms)
                }
                Section {
                    Picker("Who showed a card", selection: $shower) {
                        Text("Nobody").tag(UInt8?.none)
                        ForEach(game.seats.filter { $0 != asker }, id: \.self) {
                            Text(verbatim: game.name($0)).tag(UInt8?.some($0))
                        }
                    }
                    if seen {
                        Picker("Card shown", selection: $shown) {
                            Text("Not chosen").tag(UInt8?.none)
                            ForEach([suspect, weapon, room], id: \.self) {
                                Text(verbatim: Card.name($0)).tag(UInt8?.some($0))
                            }
                        }
                    }
                } footer: {
                    Text("Whoever sits between them and showed nothing is marked as not having any of the three.")
                }
            }
        }
        .onChange(of: asker) { _, now in if shower == now { shower = nil } }
        .onChange(of: [suspect, weapon, room]) { shown = nil }
        .onChange(of: seen) { shown = nil }
        .onChange(of: shower) { shown = nil }
        .navigationTitle("New suggestion")
        .formButtons(save: "Save", ready: true) {
            let input = SuggestionInput(
                asker: asker, suspect: suspect, weapon: weapon, room: room, shower: shower, shown: shown)
            if store.suggest(input, in: index) { dismiss() }
        }
    }

    private func cards(_ title: LocalizedStringKey, _ card: Binding<UInt8>, _ all: [UInt8]) -> some View {
        Picker(title, selection: card) {
            ForEach(all, id: \.self) { Text(verbatim: Card.name($0)).tag($0) }
        }
    }
}
