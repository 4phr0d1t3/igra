import SwiftUI

/// What moves on the classic board besides money, as Rust numbers it: 1 to 28
/// its places, 29 the cards to get out of jail.
enum Thing {
    static let jail: UInt8 = 29
    static func place(_ place: UInt8) -> UInt8 { place + 1 }
    static func place(of resource: UInt8) -> UInt8? { (1...28).contains(resource) ? resource - 1 : nil }

    /// "200", "2 🪵", "Blue 1".
    static func text(_ resource: UInt8, _ amount: UInt32, resources: Bool, names: [String]) -> String {
        let n = amount.formatted()
        if resources {
            return Resource.icons.indices.contains(Int(resource)) ? "\(n) \(Resource.icons[Int(resource)])" : n
        }
        if let place = place(of: resource) { return Site.name(place, names) }
        guard resource == jail else { return n }
        let card = String(localized: "Get out of jail card")
        return amount == 1 ? card : "\(n) × \(card)"
    }
}

/// The groups of places. They go by their color and a number until the user
/// names them.
enum Site {
    static let stations: UInt8 = 8
    static let utilities: UInt8 = 9
    static let hotel: UInt8 = 5

    private static let groups: [LocalizedStringResource] = [
        "Brown", "Light blue", "Pink", "Orange", "Red", "Yellow", "Green", "Blue",
    ]
    private static let colors: [Color] = [
        .brown, .cyan, Look.pink, .orange, .red, .yellow, .green, .blue,
    ]
    /// The first place of each group, in Rust's order.
    private static let first: [UInt8] = [0, 2, 5, 8, 11, 14, 17, 20, 22, 26]

    static func group(_ place: UInt8) -> UInt8 { UInt8((first.firstIndex { $0 > place } ?? first.count) - 1) }

    static func color(_ place: UInt8) -> Color {
        let group = Int(group(place))
        return colors.indices.contains(group) ? colors[group] : Color(uiColor: .systemGray)
    }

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
    static func usual(_ place: UInt8) -> String {
        switch place {
        case 26: return String(localized: "Electricity")
        case 27: return String(localized: "Water")
        default:
            let group = Int(group(place))
            let title = groups.indices.contains(group) ? groups[group] : "Station"
            return "\(String(localized: title)) \(place - first[group] + 1)"
        }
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

/// A place's color, or its symbol.
struct Swatch: View {
    let place: UInt8

    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(Site.color(place))
            .frame(width: 28, height: 28)
            .overlay {
                if let symbol = Site.symbol(place) {
                    Image(systemName: symbol).font(.footnote).foregroundStyle(.white)
                }
            }
            .accessibilityHidden(true)
    }
}

/// The houses on a place, or its hotel.
struct Buildings: View {
    let level: UInt8

    var body: some View {
        if level >= Site.hotel {
            Image(systemName: "building.fill").foregroundStyle(.red).accessibilityLabel("Hotel")
        } else if level > 0 {
            HStack(spacing: 2) {
                ForEach(0..<Int(level), id: \.self) { _ in Image(systemName: "house.fill") }
            }
            .foregroundStyle(.green)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Houses")
            .accessibilityValue(Text(Int(level), format: .number))
        }
    }
}

/// A place in a list: with its price while it is for sale, or its rent.
struct PlaceRow: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    let place: UInt8
    let deed: DeedInfo

    var body: some View {
        Button {
            nav.sheet = .place(place)
        } label: {
            HStack(spacing: 12) {
                Swatch(place: place)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: Site.name(place, table.placeNames)).foregroundStyle(Color.primary)
                    if deed.level > 0 { Buildings(level: deed.level).font(.caption) }
                }
                Spacer(minLength: 8)
                if deed.mortgaged {
                    Text("Mortgaged").foregroundStyle(.secondary)
                } else {
                    // A utility's depends on the dice.
                    Text(verbatim: deed.tag(place, price: store.places[Int(place)].price)).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
    }
}

extension DeedInfo {
    /// Its price while it is for sale, or its rent.
    func tag(_ place: UInt8, price: UInt32) -> String {
        guard owner != nil else { return price.formatted() }
        return Site.group(place) == Site.utilities ? "× \(rent.formatted())" : rent.formatted()
    }
}

/// A place of this iPhone's player: touched, it charges its rent.
struct PlaceCard: View {
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    let place: UInt8
    let deed: DeedInfo

    var body: some View {
        Button {
            nav.sheet = .place(place)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Swatch(place: place)
                    Spacer(minLength: 8)
                    Buildings(level: deed.level).font(.caption)
                }
                Text(verbatim: Site.name(place, table.placeNames))
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                HStack {
                    if deed.mortgaged {
                        Text("Mortgaged").foregroundStyle(.secondary)
                    } else {
                        Text("Rent").foregroundStyle(.secondary)
                        Spacer(minLength: 8)
                        Text(verbatim: deed.tag(place, price: 0)).font(.headline).monospacedDigit()
                    }
                }
                .font(.subheadline)
                .lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
            .contentShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
    }
}

/// What this iPhone's player has on the board, first in the game's page.
struct MyPlaces: View {
    @Environment(Tabletop.self) private var table
    let estate: EstateInfo

    var body: some View {
        let mine = estate.places(of: table.mySeat)
        Section {
            if mine.isEmpty {
                Text("None yet. Buy the one you land on.").foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    ForEach(mine, id: \.self) { PlaceCard(place: $0, deed: estate.deeds[Int($0)]) }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
            }
            if estate.cards(of: table.mySeat) > 0 { JailRow(count: estate.cards(of: table.mySeat)) }
        } header: {
            Text("Your properties")
        } footer: {
            if !mine.isEmpty { Text("Touch one to charge its rent, build on it or mortgage it.") }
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

/// What the bank has for sale: touching one buys it. For who has no iPhone,
/// on the one that keeps the game.
struct BuyView: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    @Environment(\.dismiss) private var dismiss
    @State private var seat: UInt8?
    @State private var picked: UInt8?
    @State private var pitch: Pitch?

    var body: some View {
        let who = seat ?? table.running.first ?? table.mySeat
        List {
            if table.running.count > 1 {
                Section { SeatPicker(title: "For", seat: Binding(get: { who }, set: { seat = $0 })) }
            }
            if let estate = table.estate {
                Section {
                    ForEach(estate.places(of: nil), id: \.self) { place in
                        row(place, who).disabled(
                            table.money(who) < store.places[Int(place)].price || table.auction?.place == place)
                    }
                }
            }
        }
        .navigationTitle("Buy a property")
        .closeButton { dismiss() }
        // The bank is this same iPhone: nothing else asks first.
        .confirmationDialog(
            Text(verbatim: picked.map { Site.name($0, table.placeNames) } ?? ""),
            isPresented: Binding(get: { picked != nil }, set: { if !$0 { picked = nil } }), titleVisibility: .visible,
            presenting: picked
        ) { place in
            Button("Buy") { pitch = offer(place, who) }
        } message: { place in
            Text(verbatim: "\(table.name(who)): \(store.places[Int(place)].price.formatted())")
        }
        .navigationDestination(isPresented: Binding(get: { pitch != nil }, set: { if !$0 { pitch = nil } })) {
            if let pitch { WhoPage(pitch: pitch) }
        }
    }

    private func row(_ place: UInt8, _ who: UInt8) -> some View {
        Button {
            if table.isGuest { pitch = offer(place, who) } else { picked = place }
        } label: {
            HStack(spacing: 12) {
                Swatch(place: place)
                Text(verbatim: Site.name(place, table.placeNames)).foregroundStyle(Color.primary)
                Spacer(minLength: 8)
                Text(store.places[Int(place)].price, format: .number).monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }

    private func offer(_ place: UInt8, _ who: UInt8) -> Pitch {
        Pitch(
            offer: Offer(
                gets: [Offer.Amount(resource: Thing.place(place), amount: 1)],
                gives: Offer.money(store.places[Int(place)].price)),
            to: .bank, by: who == table.mySeat ? .me : .seat(who))
    }
}

struct JailRow: View {
    @Environment(Nav.self) private var nav
    let count: Int

    var body: some View {
        Button {
            nav.sheet = .jail
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "key.fill").frame(width: 28, height: 28).foregroundStyle(.orange)
                Text("Get out of jail card").foregroundStyle(Color.primary)
                Spacer(minLength: 8)
                Text(count, format: .number).monospacedDigit().foregroundStyle(.secondary)
            }
            .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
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
            Section {
                ForEach(places, id: \.self) { PlaceRow(place: $0, deed: estate.deeds[Int($0)]) }
                if cards > 0 { JailRow(count: cards) }
            } header: {
                title
            }
        }
    }
}

/// A place: what can be done with it now, and its rents.
struct PlaceView: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    @Environment(\.dismiss) private var dismiss
    let place: UInt8

    /// What a utility's rent is times of.
    @State private var dice: UInt32 = 7
    @State private var pitch: Pitch?
    @State private var renaming = false
    @State private var name = ""

    private var info: PlaceInfo { store.places[Int(place)] }
    private var isUtility: Bool { info.group == Site.utilities }

    var body: some View {
        List {
            if let estate = table.estate {
                let deed = estate.deeds[Int(place)]
                Section {
                    HStack(spacing: 12) {
                        Swatch(place: place)
                        Text(verbatim: table.name(deed.owner)).font(.headline)
                        Spacer(minLength: 8)
                        if deed.mortgaged { Text("Mortgaged").foregroundStyle(.secondary) }
                        Buildings(level: deed.level)
                    }
                }
                if let owner = deed.owner {
                    owned(deed, owner)
                } else {
                    forSale
                }
                rents(estate, deed)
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
        // Its rent, from the moment it opens.
        .modifier(Dealing(pitch: pitch == nil ? rent : nil))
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
                    pitch = Pitch(offer: Offer(gets: deedOnly, gives: Offer.money(info.price)), to: .bank)
                } label: {
                    action("Buy", "cart", info.price)
                }
                if !table.isGuest {
                    Button {
                        pitch = Pitch(offer: Offer(gets: Offer.money(info.price), gives: deedOnly), by: .bank)
                    } label: {
                        action("Sell to a player", "person", info.price)
                    }
                    Button("Auction", systemImage: "megaphone") {
                        table.startAuction(place)
                        nav.close(.game)
                        nav.sheet = nil
                    }
                    .disabled(table.auction != nil)
                }
            }
        }
    }

    /// Its owner charges it to whoever comes close; the others pay it to
    /// them.
    private var rent: Pitch? {
        guard let deed = table.estate?.deeds[Int(place)], let owner = deed.owner else { return nil }
        let amount = Offer.money(isUtility ? deed.rent * dice : deed.rent)
        guard !amount.isEmpty else { return nil }
        return table.runs(owner)
            ? Pitch(offer: Offer(gets: amount), by: owner == table.mySeat ? .me : .seat(owner), rent: place)
            : Pitch(offer: Offer(gives: amount), to: .seat(owner), rent: place)
    }

    private var deedOnly: [Offer.Amount] { [Offer.Amount(resource: Thing.place(place), amount: 1)] }

    @ViewBuilder
    private func owned(_ deed: DeedInfo, _ owner: UInt8) -> some View {
        let runs = table.runs(owner)
        if let rent {
            Section {
                if isUtility {
                    Picker("Dice", selection: $dice) {
                        ForEach(2...12, id: \.self) { n in Text(n, format: .number).tag(UInt32(n)) }
                    }
                }
                LabeledContent(runs ? charge : pay) {
                    Text(verbatim: table.text(runs ? rent.offer.gets : rent.offer.gives))
                        .font(.largeTitle.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color.primary)
                }
            }
            CloseRows(pitch: rent)
        }
        if runs && !deed.can.isEmpty {
            Section {
                ForEach(deed.can, id: \.self) { work in
                    Button {
                        if table.isGuest {
                            let money = Offer.money(work.amount(info))
                            pitch = Pitch(
                                offer: work.pays ? Offer(gets: money) : Offer(gives: money), to: .bank,
                                job: .work(place: place, work: work))
                        } else {
                            // The bank is this same iPhone.
                            table.act(.work(place: place, work: work), for: owner)
                        }
                    } label: {
                        action(work.title, work.icon, work.amount(info), gets: work.pays)
                    }
                    .disabled(!work.pays && table.money(owner) < work.amount(info))
                }
            } footer: {
                if deed.built { Text("To mortgage or trade it, sell first the buildings of its color.") }
            }
        }
    }

    private let charge: LocalizedStringKey = "Charge rent"
    private let pay: LocalizedStringKey = "Pay rent"

    /// With the money at the end: + if the owner gets it from the bank.
    private func action(_ title: LocalizedStringKey, _ icon: String, _ amount: UInt32, gets: Bool = false) -> some View {
        HStack {
            Label(title, systemImage: icon)
            Spacer(minLength: 8)
            Text(verbatim: (gets ? "+" : "") + amount.formatted()).monospacedDigit()
        }
    }

    private func rents(_ estate: EstateInfo, _ deed: DeedInfo) -> some View {
        Section("Rent") {
            ForEach(lines.indices, id: \.self) { i in
                let now = i == current(estate, deed)
                LabeledContent(lines[i].0) {
                    Text(verbatim: (isUtility ? "× " : "") + lines[i].1.formatted())
                        .monospacedDigit()
                        .foregroundStyle(now ? Color.primary : Color.secondary)
                }
                .fontWeight(now ? .semibold : nil)
                .accessibilityAddTraits(now ? .isSelected : [])
            }
            LabeledContent("Price") { Text(info.price, format: .number).monospacedDigit() }
            if info.house > 0 {
                LabeledContent("Each building") { Text(info.house, format: .number).monospacedDigit() }
            }
            LabeledContent("Mortgage value") { Text(info.mortgage, format: .number).monospacedDigit() }
        }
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
    private func current(_ estate: EstateInfo, _ deed: DeedInfo) -> Int? {
        guard deed.owner != nil, !deed.mortgaged else { return nil }
        if info.house > 0 && deed.level > 0 { return Int(deed.level) + 1 }
        return lines.firstIndex { $0.1 == deed.rent }
    }
}

/// The two cards to get out of jail: one from the bank, and using it.
struct JailView: View {
    @Environment(Tabletop.self) private var table
    @Environment(\.dismiss) private var dismiss
    @State private var pitch: Pitch?

    private let card = [Offer.Amount(resource: Thing.jail, amount: 1)]

    var body: some View {
        List {
            if let estate = table.estate {
                Section {
                    count(Text("Bank"), estate.cardsLeft)
                    ForEach(table.players.indices, id: \.self) { i in
                        if estate.cards(of: UInt8(i)) > 0 {
                            count(Text(verbatim: table.players[i]), estate.cards(of: UInt8(i)))
                        }
                    }
                } footer: {
                    Text("To sell it to another player, use Trade.")
                }
                Section {
                    if estate.cards(of: table.mySeat) > 0 {
                        Button("Use it", systemImage: "lock.open") {
                            pitch = Pitch(offer: Offer(gives: card), to: .bank)
                        }
                    }
                    if estate.cardsLeft > 0 {
                        Button("Take one from the bank", systemImage: "key") {
                            pitch = Pitch(offer: Offer(gets: card), to: .bank)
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

    private func count(_ who: Text, _ n: Int) -> some View {
        LabeledContent { Text(n, format: .number).monospacedDigit() } label: { who }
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
            HStack(spacing: 12) {
                Swatch(place: auction.place)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: Site.name(auction.place, table.placeNames)).font(.headline)
                    if let by = auction.by {
                        Text(verbatim: table.name(by)).foregroundStyle(.secondary)
                    } else {
                        Text("No bids yet").foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                Text(auction.amount, format: .number)
                    .font(.title.weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.default, value: auction.amount)
            }
            SeatPicker(title: "Bid for", seat: Binding(get: { seat }, set: { other = $0 }))
            HStack(spacing: 12) {
                ForEach([UInt32(1), 10, 100], id: \.self) { more in
                    Button {
                        table.bid(auction.amount + more, for: seat)
                    } label: {
                        Text(verbatim: "+\(more)").monospacedDigit().frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .disabled(auction.amount + more > table.money(seat))
                }
            }
            if !table.isGuest {
                Button(action: sell) { Text("Sold").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(.green)
                    .disabled(auction.by == nil)
                Button("Cancel auction", role: .destructive) { table.stopAuction() }
            }
        }
    }

    /// Who bid the most pays bringing their iPhone close, if they have one.
    private func sell() {
        guard let by = auction.by, by != table.mySeat, table.here.contains(by) else { return table.sell() }
        nav.sheet = .pitch(Pitch(
            offer: Offer(
                gets: Offer.money(auction.amount),
                gives: [Offer.Amount(resource: Thing.place(auction.place), amount: 1)]),
            to: .seat(by), by: .bank))
    }
}
