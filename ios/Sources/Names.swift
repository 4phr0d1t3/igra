import SwiftUI

/// The words and symbols for what Rust keeps as numbers.
extension GameKind {
    static let all: [GameKind] = [.money, .resources, .detective]

    var title: LocalizedStringResource {
        switch self {
        case .money: "Money"
        case .resources: "Resources"
        case .detective: "Detective"
        }
    }

    var about: LocalizedStringKey {
        switch self {
        case .money: "The bank: everyone's money, and who pays whom."
        case .resources: "Wood, brick, wool, grain and ore: get, spend and trade."
        case .detective: "The sheet to find the suspect, the weapon and the room."
        }
    }

    /// The one it has in the app's icon.
    var color: Color {
        switch self {
        case .money: .green
        case .resources: .orange
        case .detective: .red
        }
    }

    /// As in the app's icon. The fingerprint is its own drawing: Apple keeps
    /// the symbol of one for Touch ID.
    var icon: Image {
        switch self {
        case .money: Image(systemName: "banknote")
        case .resources: Image(systemName: "hexagon")
        case .detective: Image("Fingerprint")
        }
    }

    var fewest: Int { self == .detective ? 3 : 2 }
    var most: Int { self == .money ? 8 : 6 }
}

extension GameInfo {
    var date: Date { Date(timeIntervalSince1970: TimeInterval(started)) }

    func name(_ seat: UInt8) -> String {
        players.indices.contains(Int(seat)) ? players[Int(seat)] : ""
    }

    func name(_ party: Party) -> String {
        switch party {
        case .bank: String(localized: "Bank")
        case .player(let seat): name(seat)
        }
    }

    func name(_ holder: Holder) -> String {
        switch holder {
        case .player(let seat): name(seat)
        case .table: String(localized: "Table")
        case .hidden: String(localized: "Hidden")
        }
    }

    /// Every seat, from the user's.
    var seats: [UInt8] { players.indices.map { UInt8($0) } }
}

/// What players have in a game of resources, in Rust's order.
enum Resource {
    static let names: [LocalizedStringResource] = ["Wood", "Brick", "Wool", "Grain", "Ore"]
    /// Drawings of our own: SF Symbols has no brick, sheep or wheat.
    static let images = ["ResourceWood", "ResourceBrick", "ResourceWool", "ResourceGrain", "ResourceOre"]
}

/// The drawing of a resource, white on dark and black on light, and as big
/// as the text around it. Whoever shows it says its name to VoiceOver.
struct ResourceIcon: View {
    private let resource: Int
    @ScaledMetric private var size: CGFloat

    init(_ resource: Int, size: CGFloat) {
        self.resource = resource
        _size = ScaledMetric(wrappedValue: size)
    }

    var body: some View {
        Image(Resource.images[resource])
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .foregroundStyle(Color.primary)
            .accessibilityHidden(true)
    }
}

/// The cards of a detective's game, in Rust's order: 6 suspects, 6 weapons
/// and 9 rooms. The suspects go by the color of their piece.
enum Card {
    static let suspects: [UInt8] = Array(0..<6)
    static let weapons: [UInt8] = Array(6..<12)
    static let rooms: [UInt8] = Array(12..<21)

    struct Group {
        let title: LocalizedStringKey
        let cards: [UInt8]
    }

    static let groups = [
        Group(title: "Suspects", cards: suspects),
        Group(title: "Weapons", cards: weapons),
        Group(title: "Rooms", cards: rooms),
    ]

    private static let names: [LocalizedStringResource] = [
        "Green", "Yellow", "Blue", "Purple", "Red", "White",
        "Knife", "Candlestick", "Revolver", "Rope", "Lead pipe", "Wrench",
        "Kitchen", "Ballroom", "Conservatory", "Dining room", "Billiard room",
        "Library", "Lounge", "Hall", "Study",
    ]

    static func name(_ card: UInt8) -> String { String(localized: names[Int(card)]) }

    /// A weapon's silhouette, our own, or a room's symbol. Suspects have a
    /// color (`Shade`).
    static func image(_ card: UInt8) -> Image? {
        switch card {
        case 6..<12: Image(silhouettes[Int(card) - 6])
        case 12..<21: Image(systemName: symbols[Int(card) - 12])
        default: nil
        }
    }

    private static let silhouettes = [
        "WeaponKnife", "WeaponCandlestick", "WeaponRevolver", "WeaponRope", "WeaponPipe", "WeaponWrench",
    ]
    private static let symbols = [
        "frying.pan.fill", "pianokeys", "leaf.fill", "fork.knife", "8.circle.fill", "books.vertical.fill",
        "sofa.fill", "door.left.hand.open", "lamp.desk.fill",
    ]
}
