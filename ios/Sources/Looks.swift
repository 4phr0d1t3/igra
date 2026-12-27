import SwiftUI

/// The pieces of a game of money: our own drawings, with the numbers Rust
/// keeps from 1.
enum Piece {
    static let all: [(image: String, name: LocalizedStringResource)] = [
        ("PieceDog", "Dog"), ("PieceCar", "Racing car"), ("PieceHat", "Top hat"), ("PieceCat", "Cat"),
        ("PieceDuck", "Duck"), ("PiecePenguin", "Penguin"), ("PieceThimble", "Thimble"), ("PieceBag", "Money bag"),
        ("PieceShip", "Battleship"), ("PieceIron", "Iron"), ("PieceBoot", "Boot"), ("PieceBarrow", "Wheelbarrow"),
    ]
}

/// The colors of a detective's game, those of the suspects.
enum Shade {
    static let all: [Color] = [.green, .yellow, .blue, .purple, .red, .white]

    /// Behind a column of the sheet, where white would be nothing. None if
    /// the player has no color.
    static func column(_ look: UInt8) -> Color? {
        guard (1...all.count).contains(Int(look)) else { return nil }
        return all[Int(look) - 1] == .white ? .gray : all[Int(look) - 1]
    }
}

extension GameKind {
    /// How many pieces or colors there are to choose from.
    var looks: Int {
        switch self {
        case .money: Piece.all.count
        case .resources: 0
        case .detective: Shade.all.count
        }
    }

    func lookName(_ look: UInt8) -> String {
        guard (1...max(looks, 1)).contains(Int(look)), looks > 0 else { return "" }
        return self == .money ? String(localized: Piece.all[Int(look) - 1].name) : Card.name(look - 1)
    }
}

/// A player's piece, or their color, in a circle; nothing if they have none.
struct LookBadge: View {
    let kind: GameKind
    let look: UInt8
    let size: CGFloat

    var body: some View {
        if (1...max(kind.looks, 1)).contains(Int(look)) && kind.looks > 0 {
            Circle()
                .fill(kind == .money ? kind.color : Shade.all[Int(look) - 1])
                .overlay {
                    if kind == .money {
                        Image(Piece.all[Int(look) - 1].image)
                            .resizable()
                            .scaledToFit()
                            .foregroundStyle(.white)
                            .padding(size * 0.16)
                    } else {
                        // White, on white.
                        Circle().strokeBorder(Color(uiColor: .separator), lineWidth: 1)
                    }
                }
                .frame(width: size, height: size)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: kind.lookName(look)))
        }
    }
}

/// A player's piece or color; touching it shows them all, to change it.
struct LookPicker: View {
    let kind: GameKind
    @Binding var look: UInt8
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            LookBadge(kind: kind, look: look, size: 36).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $open) {
            let columns = kind == .money ? 4 : 3
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(56), spacing: 8), count: columns), spacing: 8) {
                ForEach(1...kind.looks, id: \.self) { n in
                    let picked = Int(look) == n
                    Button {
                        look = UInt8(n)
                        open = false
                    } label: {
                        LookBadge(kind: kind, look: UInt8(n), size: 46)
                            .padding(5)
                            .overlay { if picked { Circle().strokeBorder(.tint, lineWidth: 3) } }
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(picked ? .isSelected : [])
                }
            }
            .frame(width: CGFloat(columns * 64 - 8))
            .padding(16)
            .presentationCompactAdaptation(.popover)
        }
    }
}

/// The fewest letters that tell each name from the others: one, or up to
/// three if some start the same.
func initials(_ names: [String]) -> [String] {
    func start(_ name: String, _ count: Int) -> String {
        name.prefix(count).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
    return names.map { name in
        let count = (1...3).first { count in
            names.filter { start($0, count) == start(name, count) }.count == 1
        }
        return name.prefix(1).uppercased() + name.prefix(count ?? 3).dropFirst()
    }
}
