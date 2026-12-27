import SwiftUI

/// The detective's sheet: a row per card and a column per player, plus one
/// for the hidden cards. Rust fills in what follows from the suggestions; a
/// square touched is marked by hand, and the names touched are what someone
/// asks for.
struct CardRows: View {
    /// The least Apple asks for what is touched.
    private static let square: CGFloat = 44

    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    let game: GameInfo
    let plays: UInt32?
    /// None in a finished game: there is nothing to write.
    var draft: Binding<SuggestionDraft>?

    /// Where there is room, the squares stand beside the card's name;
    /// elsewhere under it, sharing the whole width.
    private var width: CGFloat? { nav.wide ? (game.players.count > 4 ? Self.square : 60) : nil }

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
            if draft != nil && store.plays(game.index).isEmpty {
                Section {
                } footer: {
                    Text("Touch the names of the three cards someone asks for, and then who showed one. Touch a square to mark it.")
                }
            }
            ForEach(Card.groups, id: \.cards) { group in
                Section(group.title) {
                    names(sheet)
                    ForEach(group.cards, id: \.self) { row($0, sheet) }
                }
            }
        }
    }

    /// Whose each column is, over the squares, and how many of their cards
    /// are known.
    private func names(_ sheet: CardSheet) -> some View {
        HStack(alignment: .top, spacing: 4) {
            if width != nil { Spacer(minLength: 0) }
            ForEach(game.seats, id: \.self) { seat in
                VStack(spacing: 2) {
                    Text(verbatim: game.name(seat))
                    // The user knows their own.
                    if seat != 0 { Text(verbatim: sheet.hands[Int(seat)].text).monospacedDigit() }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityElement(children: .combine)
                .column(width)
            }
            Image(systemName: "questionmark")
                .accessibilityLabel("Hidden")
                .column(width)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.secondary)
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 4, trailing: 16))
    }

    private func row(_ card: UInt8, _ sheet: CardSheet) -> some View {
        let layout = width == nil
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 4))
        return layout {
            if let draft {
                let picked = draft.wrappedValue.has(card)
                Button { draft.wrappedValue.touch(card) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(picked ? store.accent : Color.secondary)
                        name(card, sheet)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(picked ? .isSelected : [])
            } else {
                name(card, sheet)
            }
            HStack(spacing: 4) {
                ForEach(game.seats, id: \.self) { seat in
                    cell(card, seat, sheet.squares[Int(card)][Int(seat)])
                }
                cell(card, nil, sheet.hidden[Int(card)])
            }
        }
        .listRowInsets(EdgeInsets(top: width == nil ? 0 : 6, leading: 16, bottom: 6, trailing: 16))
    }

    private func name(_ card: UInt8, _ sheet: CardSheet) -> some View {
        let out = sheet.hidden[Int(card)].mark == .no
        return Text(verbatim: Card.name(card))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .strikethrough(out)
            .foregroundStyle(out ? Color.secondary : Color.primary)
            .frame(maxWidth: .infinity, minHeight: Self.square, alignment: .leading)
    }

    /// A touch goes from a check to a cross, and to nothing. What is worked
    /// out, as the user's own column, is not touched.
    @ViewBuilder
    private func cell(_ card: UInt8, _ seat: UInt8?, _ known: Square) -> some View {
        let face = MarkSquare(mark: known.mark, numbers: known.numbers, seen: known.seen, width: width, height: Self.square)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: seat.map(game.name) ?? String(localized: "Hidden")))
            .accessibilityValue(value(known))
        if draft == nil || seat == 0 || (known.mark != .unknown && !known.own) {
            face
        } else {
            Button {
                let next: CardMark = switch known.mark {
                case .unknown: .yes
                case .yes: .no
                case .no: .unknown
                }
                store.mark(next, card: card, seat: seat, in: game.index)
            } label: {
                face.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func value(_ known: Square) -> Text {
        if known.seen { return Text("You showed them this card") }
        return switch known.mark {
        case .yes: Text("Has it")
        case .no: Text("Doesn't have it")
        case .unknown: Text(verbatim: known.numbers.map(String.init).joined(separator: ", "))
        }
    }
}

extension HandInfo {
    /// "2/6", or "2/4–5" if it is not known who has one more.
    var text: String { "\(known)/\(fewest)" + (fewest == most ? "" : "–\(most)") }
}

/// A check, a cross, the numbers of the suggestions, or nothing. An eye in
/// the place of the cross: the user showed them that card.
struct MarkSquare: View {
    let mark: CardMark
    let numbers: [UInt32]
    var seen = false
    /// All there is if none.
    let width: CGFloat?
    let height: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(mark == .yes ? Color.green : Color(uiColor: .tertiarySystemFill))
            switch mark {
            case .yes:
                Glyph(name: "checkmark", size: height)
                    .foregroundStyle(.white)
            case .no:
                Glyph(name: seen ? "eye.fill" : "xmark", size: height * (seen ? 1 : 0.8))
                    .foregroundStyle(seen ? Color.primary : Color.secondary)
            case .unknown:
                Text(verbatim: numbers.map(String.init).joined(separator: " "))
                    .font(numbers.count < 3 ? .title3.weight(.semibold) : .callout.weight(.semibold))
                    .foregroundStyle(.tint)
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                    .multilineTextAlignment(.center)
                    .padding(2)
            }
        }
        .column(width)
        .frame(height: height)
    }
}

extension View {
    /// As wide as `width`, or an equal part of what there is.
    @ViewBuilder
    fileprivate func column(_ width: CGFloat?) -> some View {
        if let width {
            frame(width: width)
        } else {
            frame(maxWidth: .infinity)
        }
    }
}

/// The suggestion being written on the sheet: its cards, one of each kind,
/// who asks and who showed one.
struct SuggestionDraft {
    enum Shower: Hashable {
        /// Not said yet: it is not the same as nobody.
        case unsaid
        case nobody
        case seat(UInt8)
    }

    /// Suspect, weapon and room.
    private(set) var cards: [UInt8?] = [nil, nil, nil]
    var asker: UInt8 = 0 {
        didSet {
            if shower == .seat(asker) { shower = .unsaid }
            if !seen { shown = nil }
        }
    }
    var shower = Shower.unsaid { didSet { shown = nil } }
    /// Which one, if the user knows.
    var shown: UInt8?

    var isEmpty: Bool { cards.allSatisfy { $0 == nil } }

    /// The user sees the card only if they asked or showed it.
    var seen: Bool {
        if case .seat(let seat) = shower { asker == 0 || seat == 0 } else { false }
    }

    func has(_ card: UInt8) -> Bool { cards.contains(card) }

    /// Picks a card in the place of the other of its kind, or lets it go.
    mutating func touch(_ card: UInt8) {
        guard let kind = Card.groups.firstIndex(where: { $0.cards.contains(card) }) else { return }
        cards[kind] = cards[kind] == card ? nil : card
        shown = nil
    }

    /// None until it is all said.
    var input: SuggestionInput? {
        guard let suspect = cards[0], let weapon = cards[1], let room = cards[2] else { return nil }
        let who: UInt8?
        switch shower {
        case .unsaid: return nil
        case .nobody: who = nil
        case .seat(let seat): who = seat
        }
        return SuggestionInput(asker: asker, suspect: suspect, weapon: weapon, room: room, shower: who, shown: shown)
    }
}

/// Under the sheet while a suggestion is written: who asks, who showed a
/// card and which one.
struct SuggestionBar: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    let game: GameInfo
    @Binding var draft: SuggestionDraft

    private var cards: [UInt8] { draft.cards.compactMap { $0 } }

    var body: some View {
        Group {
            if nav.wide {
                // In one line: an iPhone lying down has little height.
                HStack(spacing: 12) {
                    names
                    fields.layoutPriority(1)
                    buttons
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        names
                        buttons
                    }
                    fields
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var names: some View {
        Text(verbatim: cards.map(Card.name).joined(separator: ", "))
            .font(.headline)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .frame(minWidth: 90, maxWidth: .infinity, alignment: .leading)
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            RoundButton(systemImage: "xmark", label: "Cancel") { draft = SuggestionDraft() }
            RoundButton(systemImage: "checkmark", label: "Save", tint: .green) {
                if let input = draft.input, store.suggest(input, in: game.index) { draft = SuggestionDraft() }
            }
            .disabled(draft.input == nil)
            .opacity(draft.input == nil ? 0.4 : 1)
        }
    }

    private var fields: some View {
        HStack(alignment: .top, spacing: 8) {
            field("Who asks") {
                Picker("Who asks", selection: $draft.asker) {
                    ForEach(game.seats, id: \.self) { Text(verbatim: game.name($0)).tag($0) }
                }
            }
            field("Who showed a card") {
                Picker("Who showed a card", selection: $draft.shower) {
                    if draft.shower == .unsaid { Text("Choose").tag(SuggestionDraft.Shower.unsaid) }
                    ForEach(game.seats.filter { $0 != draft.asker }, id: \.self) {
                        Text(verbatim: game.name($0)).tag(SuggestionDraft.Shower.seat($0))
                    }
                    Text("Nobody").tag(SuggestionDraft.Shower.nobody)
                }
            }
            if draft.seen {
                field("Card shown") {
                    Picker("Card shown", selection: $draft.shown) {
                        Text("Not chosen").tag(UInt8?.none)
                        ForEach(cards, id: \.self) { Text(verbatim: Card.name($0)).tag(UInt8?.some($0)) }
                    }
                }
            }
        }
    }

    private func field(_ title: LocalizedStringKey, @ViewBuilder picker: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            picker()
                .pickerStyle(.menu)
                .labelsHidden()
                .lineLimit(1)
                .frame(minHeight: 44)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
