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

    var icon: String {
        switch self {
        case .money: "banknote"
        case .resources: "shippingbox"
        case .detective: "magnifyingglass"
        }
    }

    /// What + adds to a game going on.
    var action: LocalizedStringKey { self == .detective ? "New suggestion" : "New transfer" }

    var fewest: Int { self == .detective ? 3 : 2 }
    var most: Int { self == .money ? 8 : 6 }
}

extension GameInfo {
    var actionSheet: Sheet { kind == .detective ? .suggestion(index) : .transfer(index, nil) }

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

    /// Every seat, from the user's.
    var seats: [UInt8] { players.indices.map { UInt8($0) } }
}

/// What players have in a game of resources, in Rust's order.
enum Resource {
    static let names: [LocalizedStringResource] = ["Wood", "Brick", "Wool", "Grain", "Ore"]
    static let icons = ["tree.fill", "square.grid.3x2.fill", "cloud.fill", "laurel.leading", "mountain.2.fill"]
    static let colors: [Color] = [.green, .red, .mint, .yellow, .gray]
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
}
