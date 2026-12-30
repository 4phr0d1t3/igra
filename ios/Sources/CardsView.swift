import SwiftUI

/// The detective's sheet, ruled as the paper one: a row per card and a column
/// per each of the other players, plus one for those left on the table, if
/// that is how they were dealt, and one for the hidden cards. The user has
/// none: the names of their cards are crossed out. Rust fills in what follows
/// from the suggestions, written in `RumorForm`; a square touched is marked by
/// hand.
struct CardRows: View {
    /// The least Apple asks for what is touched.
    private static let square: CGFloat = 44

    @Environment(Store.self) private var store
    let game: GameInfo
    let plays: UInt32?
    /// Not in a finished game: there is nothing to write.
    var writing = false

    private var others: ArraySlice<UInt8> { game.seats.dropFirst() }

    /// What the longest name of a card takes: its column is no wider, and
    /// the squares share the rest.
    private func room(_ sheet: CardSheet) -> CGFloat {
        let font = UIFont.preferredFont(forTextStyle: .body)
        let names = (0..<UInt8(21)).map { card in
            (Card.name(card) as NSString).size(withAttributes: [.font: font]).width + (isMine(card, sheet) ? 20 : 0)
        }
        return ceil(names.max() ?? 0) + 13
    }

    private func tint(_ seat: UInt8) -> Color? {
        game.looks.count > Int(seat) ? Shade.column(Array(game.looks)[Int(seat)]) : nil
    }

    var body: some View {
        if let sheet = store.sheet(game.index, plays: plays) {
            // While it is written, `SheetBar` says it: what came and went over
            // the sheet moved the squares under the finger.
            if !writing && sheet.conflict {
                Section {
                    Label("Something doesn't add up: check the last things you wrote.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Look.orange)
                }
            }
            if !writing && sheet.solution.contains(where: { $0 != nil }) {
                Section("Solution") {
                    ForEach(sheet.solution.compactMap { $0 }, id: \.self) { card in
                        Label {
                            Text(verbatim: Card.name(card)).font(.headline)
                        } icon: {
                            Image(systemName: "checkmark.seal.fill").foregroundStyle(Look.green)
                        }
                    }
                }
            }
            let room = room(sheet)
            Section {
                ForEach(Card.groups, id: \.cards) { group in
                    band(group.title, sheet, room)
                    ForEach(group.cards, id: \.self) { row($0, sheet, room) }
                }
            }
        }
    }

    /// Over each kind of card, its name, whose each column is and how many
    /// of their cards are known.
    private func band(_ title: LocalizedStringKey, _ sheet: CardSheet, _ room: CGFloat) -> some View {
        let short = initials(others.map(game.name))
        return ruled(room) {
            // Not to be taken for the name of a card.
            Text(title)
                .font(.caption.weight(.heavy))
                .textCase(.uppercase)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
        } squares: {
            ForEach(others, id: \.self) { seat in
                SeatHead(name: game.name(seat), short: Text(verbatim: short[Int(seat) - 1]), hand: sheet.hands[Int(seat)].text)
                    .square(tint(seat), 0.35)
            }
            if !sheet.table.isEmpty {
                SeatHead(name: game.name(.table), short: Text(Image(systemName: "table.furniture")), hand: sheet.left.text)
                    .square(nil)
            }
            Image(systemName: "questionmark")
                .font(.headline)
                .accessibilityLabel("Hidden")
                .square(nil)
        }
        .background(Color(uiColor: .systemGray4))
    }

    private func row(_ card: UInt8, _ sheet: CardSheet, _ room: CGFloat) -> some View {
        let mine = isMine(card, sheet)
        let squares = sheet.squares[Int(card)]
        return ruled(room) {
            name(card, sheet)
        } squares: {
            ForEach(others, id: \.self) { seat in
                Group {
                    if mine {
                        eye(seat, squares[Int(seat)].seen)
                    } else {
                        cell(card, .player(seat: seat), squares[Int(seat)])
                    }
                }
                .square(tint(seat), 0.14)
            }
            if !sheet.table.isEmpty { apart(card, mine, .table, sheet.table) }
            apart(card, mine, .hidden, sheet.hidden)
        }
        // Crosses out a card of the user's, all along.
        .overlay {
            if mine { Rectangle().fill(Color.secondary).frame(height: 1.5).allowsHitTesting(false) }
        }
    }

    /// What no player has.
    private func apart(_ card: UInt8, _ mine: Bool, _ holder: Holder, _ squares: [Square]) -> some View {
        Group {
            if mine {
                Color.clear
            } else {
                cell(card, holder, squares[Int(card)])
            }
        }
        .square(nil)
    }

    /// A row of the sheet, with its line under it.
    private func ruled(_ room: CGFloat, @ViewBuilder _ name: () -> some View, @ViewBuilder squares: () -> some View) -> some View {
        RuledRow(room: room) {
            name()
                .padding(.leading, 8)
                .padding(.trailing, 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            squares()
        }
        .overlay(alignment: .bottom) { Color(uiColor: .separator).frame(height: 1) }
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
    }

    private func isMine(_ card: UInt8, _ sheet: CardSheet) -> Bool { sheet.squares[Int(card)][0].mark == .yes }

    /// In the row of a card of the user's, whether they showed it to that
    /// player. Nobody else can have it: there is nothing to mark.
    private func eye(_ seat: UInt8, _ seen: Bool) -> some View {
        Image(systemName: "eye.fill")
            .font(.footnote)
            .opacity(seen ? 1 : 0)
            // Over the line.
            .offset(y: -12)
            .accessibilityLabel(Text(verbatim: game.name(seat)))
            .accessibilityValue(Text("You showed them this card"))
            .accessibilityHidden(!seen)
    }

    private func name(_ card: UInt8, _ sheet: CardSheet) -> some View {
        let mine = isMine(card, sheet)
        let out = sheet.hidden[Int(card)].mark == .no
        let title = CardName(card: card).strikethrough(out && !mine)
        // With six players on an iPhone held upright there is only room for
        // the name: the line across says it is the user's.
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                if mine { Image(systemName: "person.fill").font(.footnote).accessibilityHidden(true) }
                title
            }
            title
        }
        .foregroundStyle(out ? Color.secondary : Color.primary)
        // Who has it, where its column can't say it.
        .accessibilityValue(mine ? Text("You") : Text(verbatim: ""))
    }

    /// A touch goes from nothing to a cross, to a check and to nothing: who
    /// doesn't have a card is known far more often than who does. What is
    /// worked out is not touched.
    @ViewBuilder
    private func cell(_ card: UInt8, _ holder: Holder, _ known: Square) -> some View {
        // The hidden card found is what it is all for: never faint.
        let faint = !known.own && !(holder == .hidden && known.mark == .yes)
        let face = MarkSquare(mark: known.mark, numbers: known.numbers, faint: faint)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: game.name(holder)))
            .accessibilityValue(value(known))
        if !writing || (known.mark != .unknown && !known.own) {
            face
        } else {
            Button {
                let next: CardMark = switch known.mark {
                case .unknown: .no
                case .no: .yes
                case .yes: .unknown
                }
                store.mark(next, card: card, of: holder, in: game.index)
            } label: {
                face.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func value(_ known: Square) -> Text {
        let mark: [String] = switch known.mark {
        case .yes: [String(localized: "Has it")]
        case .no: [String(localized: "Doesn't have it")]
        case .unknown: []
        }
        return Text(verbatim: (mark + known.numbers.map(String.init)).joined(separator: ", "))
    }
}

extension HandInfo {
    /// "2/6", or "2/4–5" if it is not known who has one more.
    var text: String { "\(known)/\(fewest)" + (fewest == most ? "" : "–\(most)") }
}

/// One row while it is short, or two as even as they can be: "1 2" over
/// "3 4", and "1 2 3" over "4 5".
func evenRows(_ numbers: [UInt32]) -> String {
    let words = numbers.map(String.init)
    let line = words.joined(separator: " ")
    guard line.count > 5 else { return line }
    let half = (words.count + 1) / 2
    return words.prefix(half).joined(separator: " ") + "\n"
        + words.dropFirst(half).joined(separator: " ")
}

/// A check or a cross, with the numbers of the suggestions in its corner;
/// only the numbers, or nothing. What was worked out, and so is not touched,
/// is fainter than the user's own marks.
struct MarkSquare: View {
    let mark: CardMark
    let numbers: [UInt32]
    var faint = false
    /// Its height, and what its icon goes with.
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            // All of the square, up to its lines.
            if mark == .yes { Look.green.opacity(faint ? 0.2 : 1) }
            switch mark {
            case .yes:
                Glyph(name: "checkmark", size: size)
                    .foregroundStyle(faint ? Look.green : Look.green.ink)
                    .offset(y: numbers.isEmpty ? 0 : -2)
            case .no:
                Glyph(name: "xmark", size: size * 0.8)
                    .foregroundStyle(faint ? Color.secondary : Color.primary)
                    .offset(y: numbers.isEmpty ? 0 : -2)
            case .unknown:
                Text(verbatim: evenRows(numbers))
                    .font(numbers.count < 3 ? .title3.weight(.semibold) : .callout.weight(.semibold))
                    .foregroundStyle(.tint)
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                    .multilineTextAlignment(.center)
                    .padding(2)
            }
        }
        .frame(maxWidth: .infinity, minHeight: size, maxHeight: .infinity)
        .overlay(alignment: .bottomLeading) {
            // Where the mark came from, or what it leaves for the others:
            // the next ones go to the right.
            if mark != .unknown && !numbers.isEmpty {
                Text(verbatim: numbers.map(String.init).joined(separator: " "))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(mark == .yes && !faint ? Look.green.ink : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    // Larger, they would cover the mark.
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    .padding(.horizontal, 4)
            }
        }
    }
}

extension View {
    /// A square of the sheet: its player's color behind it, and the line at
    /// its left.
    fileprivate func square(_ color: Color?, _ strength: Double = 0) -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .background((color ?? .clear).opacity(color == nil ? 0 : strength))
            .overlay(alignment: .leading) { Color(uiColor: .separator).frame(width: 1) }
    }
}

/// A row of the sheet: the card's name, no wider than `room`, and its
/// squares, which share the rest. Where it is tight the names give way, so
/// that the squares keep the least Apple asks for; and at last the squares.
private struct RuledRow: Layout {
    private static let square: CGFloat = 44
    private static let fewest: CGFloat = 84

    let room: CGFloat

    private func widths(_ total: CGFloat, _ count: Int) -> (name: CGFloat, square: CGFloat) {
        let squares = CGFloat(max(count - 1, 1))
        let name = min(room, max(Self.fewest, total - Self.square * squares))
        return (name, max(total - name, 0) / squares)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let total = proposal.replacingUnspecifiedDimensions().width
        let widths = widths(total, subviews.count)
        let heights = subviews.indices.map { i in
            subviews[i].sizeThatFits(ProposedViewSize(width: i == 0 ? widths.name : widths.square, height: nil)).height
        }
        return CGSize(width: total, height: max(heights.max() ?? 0, Self.square))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = widths(bounds.width, subviews.count)
        var x = bounds.minX
        for i in subviews.indices {
            let width = i == 0 ? widths.name : widths.square
            subviews[i].place(
                at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width
        }
    }
}

/// The name of a card, whole: in two rows where one is not enough, or smaller
/// if it is a single word.
private struct CardName: View {
    let card: UInt8

    var body: some View {
        let name = Card.name(card)
        Text(verbatim: name)
            .lineLimit(name.contains(" ") ? 2 : 1)
            .minimumScaleFactor(0.5)
    }
}

/// Whose a column is, by their initial or a symbol, and how many of their cards are
/// known. Held, it says the whole name.
private struct SeatHead: View {
    let name: String
    let short: Text
    let hand: String
    @State private var named = false

    var body: some View {
        VStack(spacing: 0) {
            short.font(.headline)
            Text(verbatim: hand).font(.caption2).monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.3) { named = true }
        .popover(isPresented: $named) {
            Text(verbatim: name)
                .font(.headline)
                .padding(16)
                .presentationCompactAdaptation(.popover)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(Text(verbatim: hand))
    }
}

/// The suggestion being written: its cards, one of each kind,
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

/// Under the sheet, always there: how to begin, that something is wrong, or the hidden cards found so far.
struct SheetBar: View {
    @Environment(Store.self) private var store
    let game: GameInfo

    var body: some View {
        Group {
            if store.plays(game.index).isEmpty {
                Text("Touch the bubble with a question mark when someone asks for three cards. Touch a square to mark it. Hold an initial to see the name.")
                    .foregroundStyle(.secondary)
            } else if let sheet = store.sheet(game.index, plays: nil) {
                if sheet.conflict {
                    Label("Something doesn't add up: check the last things you wrote.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Look.orange)
                } else {
                    solution(sheet.solution)
                }
            }
        }
        .font(.subheadline)
        .lineLimit(4)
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
                    .foregroundStyle(cards.contains(nil) ? Color.secondary : Look.green)
            }
            Spacer(minLength: 0)
            // One of each group, in the sheet's order.
            Text(verbatim: cards.map { $0.map(Card.name) ?? "—" }.joined(separator: " · "))
                .fontWeight(.semibold)
                .lineLimit(1)
        }
    }
}

/// What someone asks for: who asks, the three cards, who showed one and, if
/// the user saw it, which. Everything in sight, one touch each.
struct RumorForm: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let index: UInt32
    @State private var draft = SuggestionDraft()

    private var changed: Bool { draft.cards.contains { $0 != nil } }

    var body: some View {
        Form {
            if let game = store.game(index) {
                choices("Who asks") {
                    ForEach(game.seats, id: \.self) { seat in
                        choice(game.name(seat), draft.asker == seat) { draft.asker = seat }
                    }
                }
                ForEach(Card.groups, id: \.cards) { group in
                    choices(group.title) {
                        ForEach(group.cards, id: \.self) { card in
                            choice(Card.name(card), draft.has(card)) { draft.touch(card) }
                        }
                    }
                }
                choices("Who showed a card") {
                    ForEach(game.seats.filter { $0 != draft.asker }, id: \.self) { seat in
                        choice(game.name(seat), draft.shower == .seat(seat)) { draft.shower = .seat(seat) }
                    }
                    choice(String(localized: "Nobody"), draft.shower == .nobody) { draft.shower = .nobody }
                }
                // The last one: nothing moves when it comes.
                let asked = draft.cards.compactMap { $0 }
                if draft.seen && !asked.isEmpty {
                    choices("Card shown") {
                        ForEach(asked, id: \.self) { card in
                            choice(Card.name(card), draft.shown == card) { draft.shown = draft.shown == card ? nil : card }
                        }
                    }
                }
            }
        }
        // Whose turn it should be, until the user says otherwise.
        .onAppear { if let game = store.game(index) { draft.asker = store.nextAsker(game) } }
        .navigationTitle("Rumor")
        .formButtons(save: "Save", ready: draft.input != nil, changed: changed) {
            if let input = draft.input, store.suggest(input, in: index) { dismiss() }
        }
    }

    private func choices(_ title: LocalizedStringKey, @ViewBuilder _ buttons: () -> some View) -> some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 106), spacing: 8)], spacing: 8, content: buttons)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
        } header: {
            Text(title)
        }
    }

    @ViewBuilder
    private func choice(_ name: String, _ picked: Bool, _ pick: @escaping () -> Void) -> some View {
        let button = Button(action: pick) {
            // All of the same height, with one row or two.
            Text(verbatim: name)
                .font(.subheadline)
                .lineLimit(name.contains(" ") ? 2 : 1)
                .minimumScaleFactor(0.6)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 38)
        }
        .accessibilityAddTraits(picked ? .isSelected : [])
        if picked {
            button.buttonStyle(.borderedProminent).foregroundStyle(store.accent.ink)
        } else {
            button.buttonStyle(.bordered).tint(.primary)
        }
    }
}
