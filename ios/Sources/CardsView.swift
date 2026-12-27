import SwiftUI

/// The detective's sheet: a row per card and a column per each of the other
/// players, plus one for the hidden cards. The user has none: the names of
/// their cards are crossed out. Rust fills in what follows from the suggestions; a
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
    private var width: CGFloat? { nav.wide ? (others.count > 4 ? Self.square : 60) : nil }

    private var others: ArraySlice<UInt8> { game.seats.dropFirst() }

    var body: some View {
        if let sheet = store.sheet(game.index, plays: plays) {
            // While it is written, `SheetBar` says it: what came and went over
            // the sheet moved the squares under the finger.
            if draft == nil && sheet.conflict {
                Section {
                    Label("Something doesn't add up: check the last things you wrote.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }
            if draft == nil && sheet.solution.contains(where: { $0 != nil }) {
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
            ForEach(others, id: \.self) { seat in
                VStack(spacing: 2) {
                    Text(verbatim: game.name(seat))
                    Text(verbatim: sheet.hands[Int(seat)].text).monospacedDigit()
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
        let mine = isMine(card, sheet)
        return layout {
            title(card, sheet)
            if mine {
                eyes(sheet.squares[Int(card)])
            } else {
                HStack(spacing: 4) {
                    ForEach(others, id: \.self) { seat in
                        cell(card, seat, sheet.squares[Int(card)][Int(seat)])
                    }
                    cell(card, nil, sheet.hidden[Int(card)])
                }
            }
        }
        .listRowInsets(EdgeInsets(top: width == nil ? 0 : 6, leading: 16, bottom: width == nil && mine ? 0 : 6, trailing: 16))
    }

    private func isMine(_ card: UInt8, _ sheet: CardSheet) -> Bool { sheet.squares[Int(card)][0].mark == .yes }

    /// The card's name; while the game goes on, touching it is to ask for it.
    @ViewBuilder
    private func title(_ card: UInt8, _ sheet: CardSheet) -> some View {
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
    }

    /// In the row of a card of the user's, whom they showed it to. Nobody
    /// else can have it: there is nothing to mark.
    private func eyes(_ squares: [Square]) -> some View {
        HStack(spacing: 4) {
            ForEach(others, id: \.self) { seat in
                let seen = squares[Int(seat)].seen
                Image(systemName: "eye.fill")
                    .font(.footnote)
                    .opacity(seen ? 1 : 0)
                    .accessibilityLabel(Text(verbatim: game.name(seat)))
                    .accessibilityValue(Text("You showed them this card"))
                    .accessibilityHidden(!seen)
                    .column(width)
            }
            // The column of the hidden ones.
            Color.clear.frame(height: 1).column(width)
        }
        // Beside the name the line goes on, under the eyes. Under it, their
        // place is kept: the rows do not move when one comes.
        .offset(y: width == nil ? -4 : -12)
        .frame(height: width == nil ? 20 : Self.square)
        .overlay { if width != nil { line.padding(.leading, -4) } }
    }

    /// Crosses out a card of the user's.
    private var line: some View {
        Rectangle().fill(Color.secondary).frame(height: 1.5).allowsHitTesting(false)
    }

    private func name(_ card: UInt8, _ sheet: CardSheet) -> some View {
        let mine = isMine(card, sheet)
        let out = sheet.hidden[Int(card)].mark == .no
        return HStack(spacing: 6) {
            if mine { Image(systemName: "person.fill").font(.footnote).accessibilityHidden(true) }
            Text(verbatim: Card.name(card))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .strikethrough(out && !mine)
        }
        .foregroundStyle(out ? Color.secondary : Color.primary)
        .frame(maxWidth: .infinity, minHeight: Self.square, alignment: .leading)
        .overlay { if mine { line } }
        // Who has it, where its column can't say it.
        .accessibilityValue(mine ? Text("You") : Text(verbatim: ""))
    }

    /// A touch goes from a check to a cross, and to nothing. What is worked
    /// out is not touched.
    @ViewBuilder
    private func cell(_ card: UInt8, _ seat: UInt8?, _ known: Square) -> some View {
        // The hidden card found is what it is all for: never faint.
        let faint = !known.own && !(seat == nil && known.mark == .yes)
        let face = MarkSquare(mark: known.mark, numbers: known.numbers, faint: faint, width: width, height: Self.square)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: seat.map(game.name) ?? String(localized: "Hidden")))
            .accessibilityValue(value(known))
        if draft == nil || (known.mark != .unknown && !known.own) {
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
        switch known.mark {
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

/// A check, a cross, the numbers of the suggestions, or nothing. What was
/// worked out, and so is not touched, is fainter than the user's own marks.
struct MarkSquare: View {
    let mark: CardMark
    let numbers: [UInt32]
    var faint = false
    /// All there is if none.
    let width: CGFloat?
    let height: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(mark == .yes ? Color.green.opacity(faint ? 0.25 : 1) : Color(uiColor: .tertiarySystemFill))
            switch mark {
            case .yes:
                Glyph(name: "checkmark", size: height)
                    .foregroundStyle(faint ? Color.green : Color.white)
            case .no:
                Glyph(name: "xmark", size: height * 0.8)
                    .foregroundStyle(faint ? Color.secondary.opacity(0.5) : Color.primary)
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

/// Under the sheet, always there while nothing is asked: how to begin, that
/// something is wrong, or the hidden cards found so far.
struct SheetBar: View {
    @Environment(Store.self) private var store
    let game: GameInfo

    var body: some View {
        Group {
            if store.plays(game.index).isEmpty {
                Text("Touch the names of the three cards someone asks for, and then who showed one. Touch a square to mark it.")
                    .foregroundStyle(.secondary)
            } else if let sheet = store.sheet(game.index, plays: nil) {
                if sheet.conflict {
                    Label("Something doesn't add up: check the last things you wrote.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                } else {
                    solution(sheet.solution)
                }
            }
        }
        .font(.subheadline)
        .lineLimit(3)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(.bar)
    }

    private func solution(_ cards: [UInt8?]) -> some View {
        HStack(spacing: 12) {
            Label {
                Text("Solution")
            } icon: {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(cards.contains(nil) ? Color.secondary : Color.green)
            }
            Spacer(minLength: 0)
            // One of each group, in the sheet's order.
            Text(verbatim: cards.map { $0.map(Card.name) ?? "—" }.joined(separator: " · "))
                .fontWeight(.semibold)
                .lineLimit(1)
        }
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
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                names
                buttons
            }
            if nav.wide {
                // Side by side: an iPhone lying down has little height.
                HStack(alignment: .top, spacing: 16) { fields }
            } else {
                fields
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

    @ViewBuilder
    private var fields: some View {
        field("Who asks") {
            Picker("Who asks", selection: $draft.asker) {
                ForEach(game.seats, id: \.self) { Text(verbatim: game.name($0)).tag($0) }
            }
        }
        field("Who showed a card") {
            // None is picked until it is said.
            Picker("Who showed a card", selection: $draft.shower) {
                ForEach(game.seats.filter { $0 != draft.asker }, id: \.self) {
                    Text(verbatim: game.name($0)).tag(SuggestionDraft.Shower.seat($0))
                }
                Text("Nobody").tag(SuggestionDraft.Shower.nobody)
            }
        }
        if draft.seen {
            field("Card shown") {
                Picker("Card shown", selection: $draft.shown) {
                    ForEach(cards, id: \.self) { Text(verbatim: Card.name($0)).tag(UInt8?.some($0)) }
                }
            }
        }
    }

    private func field(_ title: LocalizedStringKey, @ViewBuilder picker: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            picker()
                .pickerStyle(.segmented)
                .labelsHidden()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
