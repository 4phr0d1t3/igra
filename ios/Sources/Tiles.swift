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
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .font(.headline)
            .foregroundStyle(.secondary)
            .padding(.leading, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A place, or another card of the board, lying down: its block of color at
/// its side.
struct SideTile: View {
    let color: Color
    /// Over its color, for those that share it.
    let symbol: String?
    let title: Text
    var note: Text?
    var price: UInt32?
    var picked = false
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 60

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                title
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                if let note { note.font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let price { Text(price, format: .number).font(.body.weight(.semibold)).monospacedDigit().layoutPriority(1) }
        }
        .foregroundStyle(Color.primary)
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .padding(.leading, 28)
        .frame(maxWidth: .infinity, minHeight: height)
        .background(alignment: .leading) {
            color
                .frame(width: 28)
                .overlay {
                    if let symbol { Image(systemName: symbol).font(.footnote).foregroundStyle(.black) }
                }
                .accessibilityHidden(true)
        }
        .choice(picked)
    }
}

extension SideTile {
    init(place: UInt8, names: [String], note: Text? = nil, price: UInt32? = nil, picked: Bool = false) {
        self.init(
            color: Site.color(place), symbol: Site.symbol(place), title: Text(verbatim: Site.name(place, names)),
            note: note, price: price, picked: picked)
    }
}

/// Tiles in a list, three in a row where the screen is narrow.
struct TileGrid<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 106), spacing: 8)], spacing: 8) { content }.looseRow()
    }
}

/// A player, or one of a detective's cards: a suspect with a line of their
/// color, a weapon or a room under its drawing.
struct ChoiceTile: View {
    let name: String
    let card: UInt8?
    let picked: Bool
    /// It can be chosen now.
    let ready: Bool
    let action: () -> Void
    @ScaledMetric(relativeTo: .subheadline) private var low: CGFloat = 46
    @ScaledMetric(relativeTo: .footnote) private var tall: CGFloat = 62

    init(_ name: String, card: UInt8? = nil, picked: Bool, ready: Bool = true, action: @escaping () -> Void) {
        self.name = name
        self.card = card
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
                if let image {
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
