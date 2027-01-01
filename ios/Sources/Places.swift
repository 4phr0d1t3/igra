import SwiftUI

/// What moves on the classic board besides money, as Rust numbers it: 1 to 28
/// its places, 29 the cards to get out of jail.
enum Thing {
    static let jail: UInt8 = 29
    static func place(_ place: UInt8) -> UInt8 { place + 1 }
    static func place(of resource: UInt8) -> UInt8? { (1...28).contains(resource) ? resource - 1 : nil }

    /// "200", "2 Wood", "Blue 1".
    static func text(_ resource: UInt8, _ amount: UInt32, resources: Bool, names: [String]) -> String {
        let n = amount.formatted()
        if resources {
            return Resource.names.indices.contains(Int(resource)) ? "\(n) \(String(localized: Resource.names[Int(resource)]))" : n
        }
        if let place = place(of: resource) { return Site.name(place, names) }
        guard resource == jail else { return n }
        let card = String(localized: "Get out of jail card")
        return amount == 1 ? card : "\(n) × \(card)"
    }
}

/// The groups of places, and what each place is called until the user changes
/// it: as on the classic board of the United States.
enum Site {
    static let stations: UInt8 = 8
    static let utilities: UInt8 = 9
    static let hotel: UInt8 = 5

    private static let titles = [
        "Mediterranean Avenue", "Baltic Avenue",
        "Oriental Avenue", "Vermont Avenue", "Connecticut Avenue",
        "St. Charles Place", "States Avenue", "Virginia Avenue",
        "St. James Place", "Tennessee Avenue", "New York Avenue",
        "Kentucky Avenue", "Indiana Avenue", "Illinois Avenue",
        "Atlantic Avenue", "Ventnor Avenue", "Marvin Gardens",
        "Pacific Avenue", "North Carolina Avenue", "Pennsylvania Avenue",
        "Park Place", "Boardwalk",
        "Reading Railroad", "Pennsylvania Railroad", "B. & O. Railroad", "Short Line",
        "Electric Company", "Water Works",
    ]
    private static let colors: [Color] = [
        .brown, .cyan, Look.pink, .orange, .red, .yellow, .green,
        // The system's is too light for white to be read on it.
        Color(hex: 0x3D6BEF),
    ]
    /// The first place of each group, in Rust's order.
    private static let first: [UInt8] = [0, 2, 5, 8, 11, 14, 17, 20, 22, 26]

    static func group(_ place: UInt8) -> UInt8 { UInt8((first.firstIndex { $0 > place } ?? first.count) - 1) }

    /// The places of its same group, in the board's order.
    static func mates(_ place: UInt8) -> [UInt8] { (0..<28).filter { group($0) == group(place) } }

    static func color(_ place: UInt8) -> Color {
        let group = Int(group(place))
        return colors.indices.contains(group) ? colors[group] : Color(uiColor: .systemGray)
    }

    /// To write over its color: the one that reads best.
    static func ink(_ place: UInt8) -> Color { group(place) == 7 ? .white : .black }

    /// Only for those without a color.
    static func symbol(_ place: UInt8) -> String? {
        switch place {
        case 22...25: "tram.fill"
        case 26: "bolt.fill"
        case 27: "drop.fill"
        default: nil
        }
    }

    static func name(_ place: UInt8, _ names: [String]) -> String {
        if names.indices.contains(Int(place)), !names[Int(place)].isEmpty { return names[Int(place)] }
        return usual(place)
    }

    /// Without the user's name for it.
    static func usual(_ place: UInt8) -> String { titles[Int(place)] }

    /// "Boardwalk × 2, Park Place": one for each building.
    static func text(_ places: [UInt8], _ names: [String]) -> String {
        Set(places).sorted().map { place in
            let count = places.filter { $0 == place }.count
            return name(place, names) + (count > 1 ? " × \(count.formatted())" : "")
        }
        .joined(separator: ", ")
    }
}

extension EstateInfo {
    /// The places of a player, or the bank's.
    func places(of owner: UInt8?) -> [UInt8] {
        deeds.indices.filter { deeds[$0].owner == owner }.map { UInt8($0) }
    }

    func cards(of seat: UInt8) -> Int { jail.indices.contains(Int(seat)) ? Int(jail[Int(seat)]) : 0 }
    /// The ones still in the bank.
    var cardsLeft: Int { 2 - jail.reduce(0) { $0 + Int($1) } }
}

extension WorkKind {
    var title: LocalizedStringKey {
        switch self {
        case .build: "Build"
        case .sell: "Sell a building"
        case .mortgage: "Mortgage"
        case .redeem: "Lift the mortgage"
        }
    }

    /// The same, to write among other words.
    var words: LocalizedStringResource {
        switch self {
        case .build: "Build"
        case .sell: "Sell a building"
        case .mortgage: "Mortgage"
        case .redeem: "Lift the mortgage"
        }
    }

    /// In the plays of a game.
    var past: LocalizedStringResource {
        switch self {
        case .build: "Built"
        case .sell: "Sold a building"
        case .mortgage: "Mortgaged"
        case .redeem: "Lifted the mortgage"
        }
    }

    var icon: String {
        switch self {
        case .build: "house.fill"
        case .sell: "house"
        case .mortgage: "building.columns"
        case .redeem: "lock.open"
        }
    }

    /// Behind its icon.
    var color: Color {
        switch self {
        case .build: .blue
        case .sell: .gray
        case .mortgage: .brown
        case .redeem: .orange
        }
    }

    /// The bank pays the owner.
    var pays: Bool { self == .sell || self == .mortgage }

    func amount(_ place: PlaceInfo) -> UInt32 {
        switch self {
        case .build: place.house
        case .sell: place.house / 2
        case .mortgage: place.mortgage
        case .redeem: place.redeem
        }
    }
}

/// How many houses a place has, or its hotel.
struct Buildings: View {
    let level: UInt8
    /// A smaller house, where it is narrow.
    var small = false
    /// The hotel's, our own drawing.
    @ScaledMetric(relativeTo: .callout) private var height: CGFloat = 20

    var body: some View {
        if level >= Site.hotel {
            HotelIcon(height: height)
        } else if level > 0 {
            // On the same baseline: the system centers a symbol with the
            // numbers, not with the whole line.
            HStack(alignment: .firstTextBaseline, spacing: small ? 2 : 3) {
                Text(Int(level), format: .number).monospacedDigit()
                Image(systemName: "house.fill").font(small ? .footnote.weight(.semibold) : nil)
            }
            .font(.callout.weight(.semibold))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Houses")
            .accessibilityValue(Text(Int(level), format: .number))
        }
    }
}

struct HotelIcon: View {
    let height: CGFloat

    var body: some View {
        Image("Hotel").resizable().scaledToFit().frame(height: height).accessibilityLabel("Hotel")
    }
}

extension DeedInfo {
    /// Its price while it is for sale, or its rent.
    func tag(_ place: UInt8, price: UInt32) -> String {
        guard owner != nil else { return price.formatted() }
        return Site.group(place) == Site.utilities ? "× \(rent.formatted())" : rent.formatted()
    }
}

/// One of what this iPhone's player has, as the board's cards: its block of
/// color on top, which opens it, and its button.
private struct BlockCard<Mark: View, Foot: View>: View {
    let color: Color
    let ink: Color
    let name: Text
    /// What it has, on a darker block at the left. None, and the name takes
    /// it all.
    let marked: Bool
    let open: () -> Void
    @ViewBuilder let mark: Mark
    @ViewBuilder let foot: Foot
    /// Two lines of the name.
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 50

    var body: some View {
        VStack(spacing: 0) {
            Button(action: open) {
                // What shows between the two is the line that parts them.
                HStack(spacing: 2) {
                    if marked {
                        mark
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .frame(minWidth: 48, maxHeight: .infinity)
                            .background(Color.black.opacity(0.5))
                            .background(color)
                    }
                    name
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(ink)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(color)
                }
                .frame(height: height)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            foot
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(10)
        }
        .choice()
    }
}

/// The button of a card. The amount stands out, away from what it does.
private struct BlockButton: View {
    let title: LocalizedStringKey
    var amount: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title).onFill(.primary.opacity(0.75))
                if let amount {
                    Spacer(minLength: 0)
                    Text(verbatim: amount).font(.title3.weight(.bold)).monospacedDigit().onFill(.primary).layoutPriority(1)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 30)
        }
        .buttonStyle(.bordered)
        .tint(.primary)
    }
}

/// A place of this iPhone's player: touched, it opens; its button charges the
/// rent.
struct PlaceCard: View {
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    let place: UInt8
    let deed: DeedInfo

    var body: some View {
        BlockCard(
            color: Site.color(place), ink: Site.ink(place), name: Text(verbatim: Site.name(place, table.placeNames)),
            marked: deed.level > 0, open: { nav.sheet = .place(place) }
        ) {
            Buildings(level: deed.level)
        } foot: {
            if deed.mortgaged {
                Text("Mortgaged").font(.subheadline).foregroundStyle(.secondary)
            } else {
                BlockButton(title: "Charge", amount: deed.tag(place, price: 0)) { nav.sheet = .rent(place) }
                    .disabled(deed.rent == 0)
            }
        }
    }
}

/// The cards to get out of jail of this iPhone's player, among their places.
struct JailCard: View {
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    let count: Int

    var body: some View {
        BlockCard(
            color: JailSwatch.color, ink: .black, name: Text("Get out of jail card"), marked: true,
            open: { nav.sheet = .jail }
        ) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(count, format: .number)
                Image(systemName: JailSwatch.symbol).accessibilityHidden(true)
            }
            .font(.callout.weight(.semibold))
        } foot: {
            BlockButton(title: "Use it") {
                table.confirm(nav, .jail(use: true)) { nav.sheet = .pitch(.useJail) }
            }
        }
    }
}

/// As a place's, for the cards to get out of jail.
enum JailSwatch {
    static let color = Color.orange
    static let symbol = "key.fill"
}

extension Pitch {
    private static let jail = [Offer.Amount(resource: Thing.jail, amount: 1)]
    static var useJail: Pitch { Pitch(offer: Offer(gives: jail), to: .bank) }
    static var takeJail: Pitch { Pitch(offer: Offer(gets: jail), to: .bank) }
}

extension Tabletop {
    /// What is done with the bank.
    enum Business {
        case buy(UInt8, UInt32)
        case work(UInt8, WorkKind, UInt32)
        case jail(use: Bool)
        case build(StepKind, [UInt32])
    }

    /// On the iPhone that is the bank there is no other one to bring close:
    /// it is asked first. From the others, coming close is saying yes.
    func confirm(_ nav: Nav, _ business: Business, by seat: UInt8? = nil, _ action: @escaping () -> Void) {
        guard !isGuest else { return action() }
        let who = name(seat ?? mySeat)
        func pays(_ what: String) -> String { "\(who) → \(name(nil)): \(what)" }
        let (title, message): (String, String) = switch business {
        case .buy(let place, let price):
            ("\(String(localized: "Buy")): \(Site.name(place, placeNames))", pays(price.formatted()))
        case .work(let place, let work, let amount):
            (
                "\(String(localized: work.words)): \(Site.name(place, placeNames))",
                work.pays ? "\(name(nil)) → \(who): \(amount.formatted())" : pays(amount.formatted())
            )
        case .jail(let use):
            (String(localized: "Get out of jail card"), use ? String(localized: "Use it") : String(localized: "Take one from the bank"))
        case .build(let step, let cost):
            (
                "\(step == .card ? String(localized: "Buy") : String(localized: "Build")): \(String(localized: step.title))",
                pays(text(Offer.amounts(cost)))
            )
        }
        nav.ask = Ask(title: title, message: message, action: action)
    }
}

extension Fee {
    var title: LocalizedStringResource {
        switch self {
        case .go: "Pass Go"
        case .incomeTax: "Income tax"
        case .luxuryTax: "Luxury tax"
        case .jail: "Get out of jail"
        case .repairs: "Repairs"
        }
    }

    var icon: String {
        switch self {
        case .go: "arrow.clockwise"
        case .incomeTax: "doc.text"
        case .luxuryTax: "sparkles"
        case .jail: "key"
        case .repairs: "hammer"
        }
    }

    var color: Color {
        switch self {
        case .go: .green
        case .incomeTax: .gray
        case .luxuryTax: .purple
        case .jail: .orange
        case .repairs: .brown
        }
    }
}

extension Reason {
    /// In the plays of a game.
    func text(_ names: [String]) -> String {
        switch self {
        case .rent(let place): String(localized: "Rent: \(Site.name(place, names))")
        case .go: String(localized: Fee.go.title)
        case .incomeTax: String(localized: Fee.incomeTax.title)
        case .luxuryTax: String(localized: Fee.luxuryTax.title)
        case .jail: String(localized: Fee.jail.title)
        case .repairs: String(localized: Fee.repairs.title)
        }
    }
}

/// What a player does with the bank, one row each: a touch, and it only
/// waits for the iPhone to come close.
struct BankRows: View {
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    /// This iPhone's player's, or of one who has no iPhone.
    let seat: UInt8

    var body: some View {
        Section("Bank") {
            ForEach(Fee.fixed, id: \.self) { fee in
                let gets = fee == .go
                row(
                    Text(fee.title), fee.icon, fee.color, (gets ? "+" : "−") + fee.amount.formatted(), gets: gets,
                    enabled: gets || table.money(seat) >= fee.amount, .pitch(fee.pitch(fee.amount, by: table.by(seat))))
            }
            row(Text(Fee.repairs.title), Fee.repairs.icon, Fee.repairs.color, nil, .repairs(seat))
            row(Text(Deal.amount.title), Deal.amount.icon, .blue, nil, .deal(.amount, by: seat))
        }
    }

    /// Without an amount, it is asked next.
    private func row(
        _ title: Text, _ icon: String, _ color: Color, _ amount: String?, gets: Bool = false, enabled: Bool = true,
        _ sheet: Sheet
    ) -> some View {
        Button {
            nav.sheet = sheet
        } label: {
            IconRow(title: title, icon: icon, color: color) {
                if let amount {
                    Text(verbatim: amount)
                        .monospacedDigit()
                        .fontWeight(.semibold)
                        .foregroundStyle(gets ? Color.green : Color.primary)
                } else {
                    OpensMark()
                }
            }
            .opacity(enabled ? 1 : 0.4)
        }
        .disabled(!enabled)
    }
}

/// Something to do in a list: its icon, its name, and what it costs or gives.
/// Where both don't fit side by side, one under the other.
struct IconRow<Side: View>: View {
    let title: Text
    let icon: String
    let color: Color
    /// It can't be done now.
    var faded = false
    @ViewBuilder let side: Side

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 6)
                .fill(color)
                .frame(width: 28, height: 28)
                .overlay { Image(systemName: icon).font(.footnote).foregroundStyle(.white) }
                .accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    name
                    Spacer(minLength: 0)
                    side
                }
                VStack(alignment: .leading, spacing: 6) {
                    name
                    side
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        // From the name on, as the system does.
        .alignmentGuide(.listRowSeparatorLeading) { _ in 40 }
    }

    private var name: some View { title.foregroundStyle(faded ? Color.secondary : Color.primary) }
}

/// At the end of a row that opens something.
struct OpensMark: View {
    var body: some View {
        Image(systemName: "chevron.forward")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
    }
}

/// Which card came up; its total is already counted.
struct RepairsView: View {
    @Environment(Tabletop.self) private var table
    @Environment(\.dismiss) private var dismiss
    let seat: UInt8
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 19

    var body: some View {
        let buildings = table.estate?.buildings(of: seat) ?? (houses: 0, hotels: 0)
        List {
            Section {
                HStack(spacing: 24) {
                    BuildingCount(count: buildings.houses, hotels: false)
                    BuildingCount(count: buildings.hotels, hotels: true)
                }
                .font(.title3.weight(.semibold))
            } header: {
                Text(verbatim: table.name(seat))
            }
            Section("What does the card say?") {
                ForEach(Repairs.all, id: \.self) { card in
                    let total = card.total(buildings)
                    NavigationLink {
                        WhoPage(pitch: Fee.repairs.pitch(total, by: table.by(seat)))
                    } label: {
                        LabeledContent {
                            Text(total, format: .number).monospacedDigit().fontWeight(.semibold)
                        } label: {
                            // What each one costs: a number before would be how many.
                            HStack(spacing: 20) {
                                HStack(spacing: 5) {
                                    Image(systemName: "house.fill")
                                    Text(verbatim: "× \(card.house.formatted())")
                                }
                                HStack(spacing: 5) {
                                    HotelIcon(height: height)
                                    Text(verbatim: "× \(card.hotel.formatted())")
                                }
                            }
                            .monospacedDigit()
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(Int(card.house)) per house, \(Int(card.hotel)) per hotel")
                        }
                    }
                    .disabled(total == 0 || table.money(seat) < total)
                }
            }
        }
        .navigationTitle(Text(Fee.repairs.title))
        .closeButton { dismiss() }
    }
}

/// How many houses or hotels somebody has.
private struct BuildingCount: View {
    let count: UInt32
    let hotels: Bool
    @ScaledMetric(relativeTo: .title3) private var height: CGFloat = 22

    var body: some View {
        HStack(spacing: 5) {
            Text(count, format: .number).monospacedDigit()
            if hotels { HotelIcon(height: height) } else { Image(systemName: "house.fill") }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hotels ? "Hotels" : "Houses")
        .accessibilityValue(Text(count, format: .number))
    }
}

/// What this iPhone's player has on the board, first in the game's page.
struct MyPlaces: View {
    @Environment(Tabletop.self) private var table
    let estate: EstateInfo

    /// Two where the screen is narrow.
    static let columns = [GridItem(.adaptive(minimum: 150), spacing: 10)]

    var body: some View {
        let mine = estate.places(of: table.mySeat)
        let cards = estate.cards(of: table.mySeat)
        Section {
            if mine.isEmpty {
                Text("None yet. Buy the one you land on.").foregroundStyle(.secondary)
            }
            if !mine.isEmpty || cards > 0 {
                LazyVGrid(columns: Self.columns, spacing: 10) {
                    ForEach(mine, id: \.self) { PlaceCard(place: $0, deed: estate.deeds[Int($0)]) }
                    if cards > 0 { JailCard(count: cards) }
                }
                .looseRow()
            }
        } header: {
            Text("Your properties")
        } footer: {
            if !mine.isEmpty { Text("Touch one to see its card, build on it or mortgage it.") }
        }
    }
}

/// The way to the whole board.
struct AllPlaces: View {
    var body: some View {
        Section {
            NavigationLink(value: Page.places) {
                Label("All properties", systemImage: "building.2")
            }
        }
    }
}

/// What the bank has for sale: touching one buys it.
struct BuyView: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    @Environment(\.dismiss) private var dismiss
    /// Who buys.
    let seat: UInt8
    @State private var pitch: Pitch?

    var body: some View {
        List {
            if let estate = table.estate {
                Section {
                    LazyVGrid(columns: MyPlaces.columns, spacing: 10) {
                        ForEach(estate.places(of: nil), id: \.self) { place in
                            tile(place).disabled(
                                table.money(seat) < store.places[Int(place)].price || table.auction?.place == place)
                        }
                    }
                    .looseRow()
                } header: {
                    NameHeader(seat: seat)
                }
            }
        }
        .navigationTitle("Buy a property")
        .closeButton { dismiss() }
        .navigationDestination(isPresented: Binding(get: { pitch != nil }, set: { if !$0 { pitch = nil } })) {
            if let pitch { WhoPage(pitch: pitch) }
        }
    }

    private func tile(_ place: UInt8) -> some View {
        Button {
            table.confirm(nav, .buy(place, store.places[Int(place)].price), by: seat) { pitch = offer(place) }
        } label: {
            SideTile(place: place, names: table.placeNames, amount: store.places[Int(place)].price.formatted())
        }
        .buttonStyle(.plain)
    }

    private func offer(_ place: UInt8) -> Pitch {
        Pitch(
            offer: Offer(
                gets: [Offer.Amount(resource: Thing.place(place), amount: 1)],
                gives: Offer.money(store.places[Int(place)].price)),
            to: .bank, by: table.by(seat))
    }
}

/// The whole board: what the bank has for sale, and what is each player's.
struct PlacesPage: View {
    @Environment(Tabletop.self) private var table

    var body: some View {
        List {
            if let estate = table.estate {
                section(Text("Bank"), estate.places(of: nil), estate, cards: estate.cardsLeft)
                ForEach(table.players.indices, id: \.self) { i in
                    let seat = UInt8(i)
                    section(
                        Text(verbatim: table.players[i]), estate.places(of: seat), estate, cards: estate.cards(of: seat))
                }
            }
        }
        .navigationTitle("Properties")
    }

    @ViewBuilder
    private func section(_ title: Text, _ places: [UInt8], _ estate: EstateInfo, cards: Int) -> some View {
        if !places.isEmpty || cards > 0 {
            Section { PlaceTiles(estate: estate, places: places, cards: cards) } header: { title }
        }
    }
}

/// What the bank or a player has on the board, in the same tiles as where it
/// is bought: touching one opens its card.
struct PlaceTiles: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    let estate: EstateInfo
    let places: [UInt8]
    let cards: Int

    var body: some View {
        LazyVGrid(columns: MyPlaces.columns, spacing: 10) {
            ForEach(places, id: \.self) { place in
                let deed = estate.deeds[Int(place)]
                opens(.place(place), SideTile(
                    place: place, names: table.placeNames, note: deed.mortgaged ? Text("Mortgaged") : nil,
                    amount: deed.mortgaged ? nil : deed.tag(place, price: store.places[Int(place)].price), level: deed.level))
            }
            if cards > 0 {
                opens(.jail, SideTile(
                    color: JailSwatch.color, symbol: JailSwatch.symbol, title: String(localized: "Get out of jail card"),
                    amount: cards.formatted()))
            }
        }
        .looseRow()
    }

    private func opens(_ sheet: Sheet, _ tile: SideTile) -> some View {
        Button { nav.sheet = sheet } label: { tile }.buttonStyle(.plain)
    }
}

/// A place: its card, as the one of the board, and what can be done with it
/// now.
struct PlaceView: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    @Environment(\.dismiss) private var dismiss
    let place: UInt8

    @State private var pitch: Pitch?
    @State private var renaming = false
    @State private var name = ""

    private var info: PlaceInfo { store.places[Int(place)] }

    var body: some View {
        List {
            if let estate = table.estate {
                let deed = estate.deeds[Int(place)]
                Section {
                    DeedCard(place: place, deed: deed).listRowInsets(EdgeInsets())
                }
                Section {
                    HStack(spacing: 12) {
                        Label {
                            Text(verbatim: table.name(deed.owner)).font(.headline)
                        } icon: {
                            Image(systemName: deed.owner == nil ? "building.columns" : "person")
                        }
                        Spacer(minLength: 8)
                        if deed.mortgaged { Text("Mortgaged").foregroundStyle(.secondary) }
                        Buildings(level: deed.level)
                    }
                    if let owner = deed.owner, deed.rent > 0 {
                        NavigationLink {
                            RentView(place: place)
                        } label: {
                            row(table.runs(owner) ? "Charge rent" : "Pay rent", "banknote", .green, deed.tag(place, price: 0))
                        }
                    }
                }
                if let owner = deed.owner {
                    owned(estate, deed, owner)
                } else {
                    forSale
                }
            }
        }
        .navigationTitle(Text(verbatim: Site.name(place, table.placeNames)))
        .toolbar {
            // The names are the ones of the iPhone that keeps the game.
            if !table.isGuest {
                ToolbarItem(placement: .primaryAction) {
                    Button("Rename", systemImage: "pencil") {
                        name = table.placeNames[Int(place)]
                        renaming = true
                    }
                }
            }
        }
        .closeButton { dismiss() }
        .alert("Rename", isPresented: $renaming) {
            TextField("Name", text: $name, prompt: Text(verbatim: Site.usual(place)))
            Button("Save") { store.namePlace(place, name) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It keeps this name in every game.")
        }
        .navigationDestination(isPresented: Binding(get: { pitch != nil }, set: { if !$0 { pitch = nil } })) {
            if let pitch { WhoPage(pitch: pitch) }
        }
        .modifier(ErrorAlert())
    }

    @ViewBuilder
    private var forSale: some View {
        if table.auction?.place == place {
            Section { Text("It is being auctioned.") }
        } else {
            Section {
                Button {
                    table.confirm(nav, .buy(place, info.price)) {
                        pitch = Pitch(offer: Offer(gets: deedOnly, gives: Offer.money(info.price)), to: .bank)
                    }
                } label: {
                    row("Buy", "cart", .blue, info.price.formatted())
                }
                if !table.isGuest {
                    Button {
                        pitch = Pitch(offer: Offer(gets: Offer.money(info.price), gives: deedOnly), by: .bank)
                    } label: {
                        row("Sell to a player", "person.fill", .green, info.price.formatted())
                    }
                    Button {
                        table.startAuction(place)
                        nav.close(.game)
                        nav.sheet = nil
                    } label: {
                        row("Auction", "megaphone.fill", .orange, enabled: table.auction == nil)
                    }
                    .disabled(table.auction != nil)
                }
            }
        }
    }

    private var deedOnly: [Offer.Amount] { [Offer.Amount(resource: Thing.place(place), amount: 1)] }

    @ViewBuilder
    private func owned(_ estate: EstateInfo, _ deed: DeedInfo, _ owner: UInt8) -> some View {
        // Building is for the whole color.
        let builds = Site.mates(place).contains { estate.deeds[Int($0)].can.contains(.build) && estate.deeds[Int($0)].owner == owner }
        let rest = deed.can.filter { $0 != .build }
        if table.runs(owner) && (builds || !rest.isEmpty) {
            Section {
                if builds {
                    NavigationLink {
                        HousesView(place: place)
                    } label: {
                        row(
                            WorkKind.build.title, WorkKind.build.icon, WorkKind.build.color, info.house.formatted(),
                            enabled: table.money(owner) >= info.house)
                    }
                    .disabled(table.money(owner) < info.house)
                }
                ForEach(rest, id: \.self) { work in
                    Button {
                        if table.isGuest {
                            let money = Offer.money(work.amount(info))
                            pitch = Pitch(
                                offer: work.pays ? Offer(gets: money) : Offer(gives: money), to: .bank,
                                job: .work(place: place, work: work))
                        } else {
                            // The bank is this same iPhone.
                            table.confirm(nav, .work(place, work, work.amount(info)), by: owner) {
                                table.act(.work(place: place, work: work), for: owner)
                            }
                        }
                    } label: {
                        // + if the owner gets it from the bank.
                        row(
                            work.title, work.icon, work.color, (work.pays ? "+" : "") + work.amount(info).formatted(),
                            enabled: work.pays || table.money(owner) >= work.amount(info))
                    }
                    .disabled(!work.pays && table.money(owner) < work.amount(info))
                }
            } footer: {
                if deed.built { Text("To mortgage or trade it, sell first the buildings of its color.") }
            }
        }
    }

    /// As the bank's, with the money at the end.
    private func row(
        _ title: LocalizedStringKey, _ icon: String, _ color: Color, _ amount: String = "", enabled: Bool = true
    ) -> some View {
        IconRow(title: Text(title), icon: icon, color: color) {
            Text(verbatim: amount).monospacedDigit().fontWeight(.semibold).foregroundStyle(Color.primary)
        }
        .opacity(enabled ? 1 : 0.4)
    }
}

/// The card of a place: its color and name, its rents, and what building on
/// it costs. The rent that counts now stands out.
struct DeedCard: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    let place: UInt8
    let deed: DeedInfo
    /// The hotel's, as tall as the houses.
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 15

    private var info: PlaceInfo { store.places[Int(place)] }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if let symbol = Site.symbol(place) { Image(systemName: symbol) }
                Text(verbatim: Site.name(place, table.placeNames)).multilineTextAlignment(.center)
            }
            .font(.headline)
            .foregroundStyle(Site.ink(place))
            .frame(maxWidth: .infinity)
            .padding(14)
            .background(Site.color(place))
            VStack(spacing: 8) {
                ForEach(lines.indices, id: \.self) { i in
                    let now = i == current
                    line((info.group == Site.utilities ? "× " : "") + lines[i].1.formatted()) { title(i) }
                        .fontWeight(now ? .bold : nil)
                        .foregroundStyle(now || current == nil ? Color.primary : Color.secondary)
                        .accessibilityAddTraits(now ? .isSelected : [])
                }
                Divider()
                line(info.price.formatted()) { Text("Price") }
                if info.house > 0 {
                    line(info.house.formatted()) {
                        HStack(spacing: 2) {
                            Text(verbatim: "+")
                            Image(systemName: "house.fill").font(.footnote)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Each building")
                    }
                }
                line(info.mortgage.formatted()) { Text("Mortgage value") }
            }
            .font(.subheadline)
            .padding(16)
        }
    }

    /// What each rent is for: with buildings, as many as there are.
    @ViewBuilder
    private func title(_ i: Int) -> some View {
        if info.house > 0 && i > 1 {
            HStack(spacing: 3) {
                if i - 1 < Int(Site.hotel) {
                    ForEach(1..<i, id: \.self) { _ in Image(systemName: "house.fill").font(.footnote) }
                } else {
                    HotelIcon(height: height)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(lines[i].0)
        } else {
            Text(lines[i].0)
        }
    }

    private func line(_ amount: String, @ViewBuilder title: () -> some View) -> some View {
        HStack {
            title()
            Spacer(minLength: 8)
            Text(verbatim: amount).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private var lines: [(LocalizedStringKey, UInt32)] {
        let r = info.rents
        switch info.group {
        case Site.stations: return [("1 station", r[0]), ("2 stations", r[1]), ("3 stations", r[2]), ("4 stations", r[3])]
        case Site.utilities: return [("Only this one", r[0]), ("With the other one", r[1])]
        default:
            return [
                ("Bare", r[0]), ("The whole color", r[0] * 2), ("1 house", r[1]), ("2 houses", r[2]),
                ("3 houses", r[3]), ("4 houses", r[4]), ("Hotel", r[5]),
            ]
        }
    }

    /// The line that counts now, if any.
    private var current: Int? {
        guard deed.owner != nil, !deed.mortgaged else { return nil }
        if info.house > 0 && deed.level > 0 { return Int(deed.level) + 1 }
        return lines.firstIndex { $0.1 == deed.rent }
    }
}

/// The rent of a place: its owner charges it to whoever comes close, and the
/// others pay it to them.
struct RentView: View {
    @Environment(Tabletop.self) private var table
    let place: UInt8
    /// What a utility's rent is times of.
    @State private var dice: UInt32 = 7

    private var isUtility: Bool { Site.group(place) == Site.utilities }

    private var pitch: Pitch? {
        guard let deed = table.estate?.deeds[Int(place)], let owner = deed.owner else { return nil }
        let amount = Offer.money(isUtility ? deed.rent * dice : deed.rent)
        guard !amount.isEmpty else { return nil }
        return table.runs(owner)
            ? Pitch(offer: Offer(gets: amount), by: table.by(owner), rent: place)
            : Pitch(offer: Offer(gives: amount), to: .seat(owner), rent: place)
    }

    var body: some View {
        List {
            if let pitch {
                let charges = pitch.offer.gives.isEmpty
                Section {
                    SideTile(
                        place: place, names: table.placeNames, note: Text(charges ? charge : pay),
                        amount: table.text(charges ? pitch.offer.gets : pitch.offer.gives), large: true
                    )
                    .accessibilityElement(children: .combine)
                    .looseRow()
                }
                if isUtility {
                    Section {
                        Picker("Dice", selection: $dice) {
                            ForEach(2...12, id: \.self) { n in Text(n, format: .number).tag(UInt32(n)) }
                        }
                    }
                }
                CloseRows(pitch: pitch)
            }
        }
        .modifier(Dealing(pitch: pitch))
        .navigationTitle("Rent")
        .navigationBarTitleDisplayMode(.inline)
    }

    private let charge: LocalizedStringKey = "Charge rent"
    private let pay: LocalizedStringKey = "Pay rent"
}

/// How many houses go on each place of a color, to pay them at once: a touch
/// on a place adds one.
struct HousesView: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    let place: UInt8

    /// The level each one will have.
    @State private var picked: [Int]?

    private var mates: [UInt8] { Site.mates(place) }
    private var now: [Int] { mates.map { Int(table.estate?.deeds[Int($0)].level ?? 0) } }

    /// At first, one more on the place it was opened from, if it can be.
    private var first: [Int] {
        let can = table.estate?.deeds[Int(place)].can.contains(.build) ?? false
        return zip(mates, now).map { $0 == place && can ? $1 + 1 : $1 }
    }

    var body: some View {
        // Something may have been built meanwhile.
        let levels = zip(picked ?? now, now).map { max($0, $1) }
        let total = cost(levels)
        let owner = table.estate?.deeds[Int(place)].owner ?? table.mySeat
        let houses = zip(levels, now).map { UInt8($0 - $1) }
        ViewThatFits(in: .vertical) {
            tiles(levels, money: table.money(owner))
            ScrollView { tiles(levels, money: table.money(owner)) }
        }
        .frame(maxWidth: 620)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .onAppear { if picked == nil { picked = first } }
        .navigationTitle("Build")
        .proposes(
            Pitch(
                offer: Offer(gives: Offer.money(total)), to: .bank, by: table.by(owner),
                job: .houses(place: place, houses: Data(houses))),
            ready: total > 0 && total <= table.money(owner), fixed: true, pushed: true)
    }

    private func tiles(_ levels: [Int], money: UInt32) -> some View {
        VStack(spacing: 10) {
            Text("A color is built evenly: the others follow.").font(.footnote).foregroundStyle(.secondary)
            ForEach(mates.indices, id: \.self) { i in
                let more = even(levels, i, levels[i] + 1)
                HouseTile(
                    place: mates[i], now: now[i], level: levels[i],
                    ready: levels[i] < Int(Site.hotel) && cost(more) <= money
                ) {
                    picked = more
                } take: {
                    picked = even(levels, i, levels[i] - 1)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func cost(_ levels: [Int]) -> UInt32 {
        zip(levels, now).reduce(0) { $0 + UInt32(max($1.0 - $1.1, 0)) } * store.places[Int(place)].house
    }

    /// With that place at `level`, the rest at most one away.
    private func even(_ levels: [Int], _ i: Int, _ level: Int) -> [Int] {
        levels.indices.map { $0 == i ? level : min(max(levels[$0], level - 1), level + 1) }
    }
}

/// A place to build on: what it has, what is added in the app's color, and
/// what still fits.
private struct HouseTile: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var calm
    let place: UInt8
    let now: Int
    let level: Int
    /// One more can be added.
    let ready: Bool
    let add: () -> Void
    let take: () -> Void
    @Environment(\.dynamicTypeSize) private var size
    /// What is new is not told only by its color.
    @Environment(\.accessibilityDifferentiateWithoutColor) private var plain
    /// The hotel's, our own drawing.
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 19

    /// Its color, at its side.
    private static let block: CGFloat = 28
    /// What the minus takes, with the room around it.
    private static let minus: CGFloat = 48

    var body: some View {
        let picked = level > now
        let name = Site.name(place, table.placeNames)
        // With the largest texts they don't fit side by side.
        let layout = size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 6))
        ZStack(alignment: .leading) {
            // Not disabled: the system would fade what is already chosen.
            Button { if ready { add() } } label: {
                layout {
                    WholeWords(text: name, fonts: (.subheadline, .footnote, .caption))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        // As wide without the minus: once it comes, the name
                        // moves, but doesn't go to another line.
                        .padding(.trailing, picked ? 0 : Self.minus)
                    buildings
                }
                .foregroundStyle(Color.primary)
                .opacity(ready || picked ? 1 : 0.45)
                .padding(.leading, Self.block + 10 + (picked ? Self.minus : 0))
                .padding(.trailing, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
                .background(alignment: .leading) { Site.color(place).frame(width: Self.block) }
                .choice(picked)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: name))
            .accessibilityValue(Text(verbatim: said))
            .accessibilityAddTraits(picked ? .isSelected : [])
            .accessibilityRespondsToUserInteraction(ready)
            if picked { MinusButton(name: Text(verbatim: name), action: take).padding(.leading, Self.block) }
        }
        .animation(calm ? nil : .snappy, value: level)
        .sensoryFeedback(.selection, trigger: level)
    }

    private var said: String {
        level < Int(Site.hotel) ? "\(String(localized: "Houses")): \(level)" : String(localized: "Hotel")
    }

    /// The four houses, and the hotel that takes their place.
    private var buildings: some View {
        HStack(spacing: 3) {
            ForEach(1...4, id: \.self) { i in
                slot(Image(systemName: "house.fill").font(.body), filled: i <= level && level < Int(Site.hotel), new: i > now)
            }
            slot(HotelIcon(height: height), filled: level >= Int(Site.hotel), new: now < Int(Site.hotel))
        }
    }

    /// In the app's color what is new, darker where the background is light;
    /// faded what it doesn't have.
    @ViewBuilder
    private func slot(_ icon: some View, filled: Bool, new: Bool) -> some View {
        if filled && new {
            icon
                .foregroundStyle(store.accent)
                .brightness(scheme == .dark ? 0 : -0.35)
                .overlay(alignment: .bottom) { if plain { Capsule().frame(height: 2).offset(y: 5) } }
        } else {
            icon.opacity(filled ? 1 : 0.45)
        }
    }
}

/// The two cards to get out of jail: one from the bank, and using it.
struct JailView: View {
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @State private var pitch: Pitch?

    var body: some View {
        List {
            if let estate = table.estate {
                Section {
                    count(table.name(nil), "building.columns", estate.cardsLeft)
                    ForEach(table.players.indices, id: \.self) { i in
                        if estate.cards(of: UInt8(i)) > 0 {
                            count(table.players[i], "person", estate.cards(of: UInt8(i)))
                        }
                    }
                } footer: {
                    Text("To sell it to another player, use Trade.")
                }
                Section {
                    if estate.cards(of: table.mySeat) > 0 {
                        Button {
                            table.confirm(nav, .jail(use: true)) { pitch = .useJail }
                        } label: {
                            IconRow(title: Text("Use it"), icon: "lock.open.fill", color: JailSwatch.color) { EmptyView() }
                        }
                    }
                    if estate.cardsLeft > 0 {
                        Button {
                            table.confirm(nav, .jail(use: false)) { pitch = .takeJail }
                        } label: {
                            IconRow(title: Text("Take one from the bank"), icon: JailSwatch.symbol, color: JailSwatch.color) {
                                EmptyView()
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Get out of jail card")
        .closeButton { dismiss() }
        .navigationDestination(isPresented: Binding(get: { pitch != nil }, set: { if !$0 { pitch = nil } })) {
            if let pitch { WhoPage(pitch: pitch) }
        }
    }

    private func count(_ who: String, _ icon: String, _ n: Int) -> some View {
        LabeledContent {
            HStack(spacing: 5) {
                Text(n, format: .number).monospacedDigit()
                Image(systemName: JailSwatch.symbol).font(.footnote).accessibilityHidden(true)
            }
            .foregroundStyle(Color.primary)
        } label: {
            Label { Text(verbatim: who) } icon: { Image(systemName: icon) }
        }
    }
}

/// The place being auctioned, on every iPhone. The one that keeps the game
/// bids too for the players without one, and says when it is sold.
struct AuctionRows: View {
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    let auction: Auction
    @State private var other: UInt8?

    private var seat: UInt8 {
        // Unless they connected meanwhile.
        if let other, table.running.contains(other) { return other }
        return table.running.first ?? table.mySeat
    }

    var body: some View {
        Section("Auction going on") {
            VStack(spacing: 12) {
                SideTile(
                    place: auction.place, names: table.placeNames,
                    note: auction.by.map { Text(verbatim: table.name($0)) } ?? Text("No bids yet"),
                    amount: auction.amount.formatted(), large: true
                )
                .accessibilityElement(children: .combine)
                .animation(.default, value: auction.amount)
                if table.running.count > 1 {
                    VStack(spacing: 8) {
                        ColumnTitle(title: "Bid for")
                        SeatTiles(seats: table.running, picked: seat) { other = $0 }
                    }
                }
                HStack(spacing: 12) {
                    ForEach([UInt32(1), 10, 100], id: \.self) { more in
                        Button {
                            table.bid(auction.amount + more, for: seat)
                        } label: {
                            Text(verbatim: "+\(more)").monospacedDigit().onFill(.primary).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(auction.amount + more > table.money(seat))
                    }
                }
                if !table.isGuest {
                    Button { sell(auction) } label: { Text("Sold").onFill(.black).frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent)
                        .tint(.green)
                        .disabled(auction.by == nil)
                }
            }
            .controlSize(.large)
            .looseRow()
        }
        if !table.isGuest {
            Section {
                Button("Cancel auction", role: .destructive) {
                    nav.ask = Ask(
                        title: String(localized: "Cancel auction"), message: Site.name(auction.place, table.placeNames),
                        removes: true, no: "Back"
                    ) { table.stopAuction() }
                }
            }
        }
    }

    /// Who bid the most pays bringing their iPhone close, if they have one.
    private func sell(_ auction: Auction) {
        guard let by = auction.by else { return }
        guard by != table.mySeat, table.here.contains(by) else {
            let place = Site.name(auction.place, table.placeNames)
            nav.ask = Ask(
                title: "\(String(localized: "Sold")): \(place)",
                message: "\(table.name(by)) → \(table.name(nil)): \(auction.amount.formatted())"
            ) {
                if table.auction == auction {
                    table.sell()
                } else if let now = table.auction {
                    // Somebody bid more meanwhile, from their iPhone.
                    nav.askAgain { sell(now) }
                }
            }
            return
        }
        nav.sheet = .pitch(Pitch(
            offer: Offer(
                gets: Offer.money(auction.amount),
                gives: [Offer.Amount(resource: Thing.place(auction.place), amount: 1)]),
            to: .seat(by), by: .bank))
    }
}
