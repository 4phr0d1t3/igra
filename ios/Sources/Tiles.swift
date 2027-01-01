import SwiftUI

extension View {
    /// The background of what is touched to choose it: once it is, with the
    /// app's color around.
    func choice(_ picked: Bool = false) -> some View { modifier(Choice(picked: picked)) }
}

private struct Choice: ViewModifier {
    @Environment(Store.self) private var store
    let picked: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20)
        content
            .background(picked ? store.accent.opacity(0.25) : .clear)
            .background(Color(uiColor: .secondarySystemGroupedBackground))
            .clipShape(shape)
            .overlay { if picked { shape.strokeBorder(store.accent, lineWidth: 2) } }
            .contentShape(shape)
    }
}

/// Takes one off what a tile has, on its left: the tile leaves 44 points free.
struct MinusButton: View {
    /// What there is one less of.
    let name: Text
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "minus")
                .fontWeight(.semibold)
                .foregroundStyle(Color.primary)
                .frame(width: 44, height: 44)
                .background(Color.primary.opacity(0.12), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .padding(.leading, 8)
        .accessibilityLabel("Take one off")
        .accessibilityValue(name)
        .transition(.opacity)
    }
}

/// Over a column of tiles.
struct ColumnTitle: View {
    let title: Text

    init(title: LocalizedStringKey) { self.init(Text(title)) }
    init(_ title: Text) { self.title = title }

    var body: some View {
        title
            .font(.headline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.leading, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A page of tiles, from the top: no wider than what is read at once.
struct TilePage<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) { content }
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
    }
}

/// A place, or another card of the board, lying down: its block of color at
/// its side.
struct SideTile: View {
    let color: Color
    /// Over its color, for those that share it.
    let symbol: String?
    let title: String
    var note: Text?
    var amount: String?
    /// What is built on it, on its color, darker: as in the player's cards.
    var level: UInt8 = 0
    /// Alone, all the way across: what its page is about.
    var large = false
    var picked = false
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 60
    /// A number and a house fit in it.
    @ScaledMetric(relativeTo: .callout) private var built: CGFloat = 40

    var body: some View {
        let block = level > 0 ? built : 28
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                WholeWords(text: title, fonts: large ? (.headline, .subheadline, .footnote) : (.subheadline, .footnote, .caption))
                if let note { note.font(large ? .subheadline : .caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let amount {
                Text(verbatim: amount)
                    .font((large ? Font.title : .body).weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .layoutPriority(1)
            }
        }
        .foregroundStyle(Color.primary)
        .padding(.vertical, 8)
        .padding(.leading, block + (level > 0 ? 8 : 10))
        .padding(.trailing, large ? 16 : 8)
        .frame(maxWidth: .infinity, minHeight: large ? height * 1.2 : height)
        .background(alignment: .leading) {
            color
                .frame(width: block)
                .overlay {
                    if level > 0 {
                        Buildings(level: level, small: true)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.black.opacity(0.5))
                    } else if let symbol {
                        Image(systemName: symbol).font(.footnote).foregroundStyle(.black).accessibilityHidden(true)
                    }
                }
        }
        .choice(picked)
    }
}

/// A name in one line, or two: smaller if a word doesn't fit, never cut with
/// a hyphen.
struct WholeWords: View {
    let text: String
    /// From the one it has if it fits.
    let fonts: (Font, Font, Font)

    var body: some View {
        let lines = Self.halves(text)
        ViewThatFits(in: .horizontal) {
            Text(verbatim: text).font(fonts.0.weight(.semibold)).lineLimit(1)
            if lines.count == 2 {
                two(lines, fonts.0)
                two(lines, fonts.1)
                two(lines, fonts.2)
                two(lines, .caption2).minimumScaleFactor(0.85)
            } else {
                Text(verbatim: text).font(fonts.0.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: text))
    }

    private func two(_ lines: [String], _ font: Font) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: lines[0]).lineLimit(1)
            Text(verbatim: lines[1]).lineLimit(1)
        }
        .font(font.weight(.semibold))
    }

    /// Parted where the longest of the two is the shortest.
    static func halves(_ text: String) -> [String] {
        let words = text.split(separator: " ")
        return (1..<max(words.count, 1))
            .map { [words[..<$0].joined(separator: " "), words[$0...].joined(separator: " ")] }
            .min { max($0[0].count, $0[1].count) < max($1[0].count, $1[1].count) } ?? []
    }
}

extension SideTile {
    init(
        place: UInt8, names: [String], note: Text? = nil, amount: String? = nil, level: UInt8 = 0, large: Bool = false,
        picked: Bool = false
    ) {
        self.init(
            color: Site.color(place), symbol: Site.symbol(place), title: Site.name(place, names), note: note,
            amount: amount, level: level, large: large, picked: picked)
    }
}

/// Tiles in a list, three in a row where the screen is narrow.
struct TileGrid<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 106), spacing: 8)], spacing: 8) { content }.looseRow()
    }
}

/// Players to choose one of them; no seat is the bank.
struct SeatTiles: View {
    @Environment(Tabletop.self) private var table
    let seats: [UInt8?]
    let picked: UInt8?
    let choose: (UInt8?) -> Void

    var body: some View {
        TileGrid {
            ForEach(seats, id: \.self) { seat in
                ChoiceTile(table.name(seat), picked: seat == picked) { choose(seat) }
            }
        }
    }
}

/// A player, or one of a detective's cards: a suspect with a line of their
/// color, a weapon or a room under its drawing.
struct ChoiceTile: View {
    let name: String
    let card: UInt8?
    /// In place of the name, where it says the same.
    let symbol: String?
    let picked: Bool
    /// It can be chosen now.
    let ready: Bool
    let action: () -> Void
    @ScaledMetric(relativeTo: .subheadline) private var low: CGFloat = 46
    @ScaledMetric(relativeTo: .footnote) private var tall: CGFloat = 62

    init(
        _ name: String, card: UInt8? = nil, symbol: String? = nil, picked: Bool, ready: Bool = true,
        action: @escaping () -> Void
    ) {
        self.name = name
        self.card = card
        self.symbol = symbol
        self.picked = picked
        self.ready = ready
        self.action = action
    }

    init(card: UInt8, picked: Bool, ready: Bool = true, action: @escaping () -> Void) {
        self.init(Card.name(card), card: card, picked: picked, ready: ready, action: action)
    }

    var body: some View {
        let image = card.flatMap(Card.image)
        Button(action: action) {
            Group {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.title2)
                        .frame(maxWidth: .infinity, minHeight: low)
                        .accessibilityLabel(Text(verbatim: name))
                } else if let image {
                    VStack(spacing: 2) {
                        image.resizable().scaledToFit().frame(width: 28, height: 28).accessibilityHidden(true)
                        title.font(.footnote)
                    }
                    .padding(6)
                    .frame(maxWidth: .infinity, minHeight: tall)
                } else {
                    HStack(spacing: 8) {
                        if let card, Shade.all.indices.contains(Int(card)) {
                            RoundedRectangle(cornerRadius: 3.5)
                                .fill(Shade.all[Int(card)])
                                // White, on white.
                                .overlay { RoundedRectangle(cornerRadius: 3.5).strokeBorder(Color(uiColor: .separator), lineWidth: 1) }
                                .frame(width: 7, height: 26)
                                .accessibilityHidden(true)
                        }
                        title.font(.subheadline)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, minHeight: low, alignment: card == nil ? .center : .leading)
                }
            }
            .foregroundStyle(Color.primary)
            .choice(picked)
        }
        .buttonStyle(.plain)
        .disabled(!ready && !picked)
        .accessibilityAddTraits(picked ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: picked) { _, now in now }
    }

    private var title: some View {
        Text(verbatim: name)
            .lineLimit(name.contains(" ") ? 2 : 1)
            .minimumScaleFactor(0.85)
            .multilineTextAlignment(.center)
    }
}
