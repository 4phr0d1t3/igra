import SwiftUI

extension StepKind {
    /// In the order of Rust's costs.
    static let paid: [StepKind] = [.road, .settlement, .city, .card]

    var title: LocalizedStringResource {
        switch self {
        case .road: "Road"
        case .settlement: "Settlement"
        case .city: "City"
        case .card: "Development card"
        case .play: "Use a card"
        case .point: "Show a point card"
        case .longestRoad: "Longest road"
        case .largestArmy: "Largest army"
        }
    }

    /// In the plays of a game.
    var past: LocalizedStringResource {
        switch self {
        case .road: "Built a road"
        case .settlement: "Built a settlement"
        case .city: "Built a city"
        case .card: "Bought a card"
        case .play: "Used a card"
        case .point: "Showed a point card"
        case .longestRoad: "Longest road"
        case .largestArmy: "Largest army"
        }
    }

    var icon: String {
        switch self {
        case .road: "road.lanes"
        case .settlement: "house.fill"
        case .city: "building.2.fill"
        case .card: "rectangle.portrait.fill"
        case .play: "rectangle.portrait.and.arrow.forward"
        case .point: "star.fill"
        case .longestRoad: "point.topleft.down.to.point.bottomright.curvepath"
        case .largestArmy: "shield.fill"
        }
    }
}

extension StepKind {
    /// Of the ones that are bought.
    var color: Color {
        switch self {
        case .road: .brown
        case .settlement: .green
        case .city: .blue
        default: .purple
        }
    }
}

extension VillageInfo {
    func count(_ step: StepKind) -> UInt8 {
        switch step {
        case .road: roads
        case .settlement: settlements
        case .city: cities
        case .card, .play: cards
        case .point: pointCards
        case .longestRoad: longestRoad ? 1 : 0
        case .largestArmy: largestArmy ? 1 : 0
        }
    }
}

/// What a player can do in a game of resources, by how often it is done:
/// giving what the dice say, trading, and building. Each purchase is one
/// touch away.
struct VillageSections: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    /// This iPhone's player's, or of one who has no iPhone.
    let seat: UInt8

    var body: some View {
        // On the page of another player, a trade is with them.
        let mine = seat == table.mySeat
        Section {
            VStack(spacing: 12) {
                // The bank's.
                if mine && !table.isGuest { SheetButton(sheet: .give, title: "Give", icon: "tray.and.arrow.up", main: true) }
                HStack(spacing: 12) {
                    SheetButton(
                        sheet: .deal(.trade, with: mine ? nil : seat), title: Deal.trade.title, icon: Deal.trade.icon)
                    SheetButton(sheet: .swap(seat), title: "Bank", icon: "building.columns")
                }
            }
            .looseRow()
        }
        if let villages = table.villages, villages.indices.contains(Int(seat)) {
            Section("Build") {
                ForEach(StepKind.paid.indices, id: \.self) { i in
                    buy(StepKind.paid[i], cost: store.costs[i], villages[Int(seat)])
                }
            }
        }
        Section {
            // It asks who moves it.
            if mine { opens(.robber, Text("Robber"), "hand.raised.fill", .gray) }
            opens(.points(seat), Text("Cards and points"), "trophy.fill", .orange)
        }
    }

    private func opens(_ sheet: Sheet, _ title: Text, _ icon: String, _ color: Color) -> some View {
        row(ready: true) { nav.sheet = sheet } label: { IconRow(title: title, icon: icon, color: color) { OpensMark() } }
    }

    /// A button only when it can be done: the system could fade a disabled
    /// one whole, and what the player has would look like what they lack.
    @ViewBuilder
    private func row(ready: Bool, action: @escaping () -> Void, @ViewBuilder label: () -> some View) -> some View {
        if ready {
            Button(action: action, label: label)
        } else {
            label().accessibilityElement(children: .combine)
        }
    }

    private func buy(_ step: StepKind, cost: [UInt32], _ village: VillageInfo) -> some View {
        let has = table.has(seat)
        let affords = has.count == cost.count && cost.indices.allSatisfy { has[$0] >= cost[$0] }
        let ready = village.can.contains(step) && affords
        return row(ready: ready) {
            table.confirm(nav, .build(step, cost), by: seat) {
                nav.sheet = .pitch(.build(step, cost: cost, by: table.by(seat)))
            }
        } label: {
            IconRow(title: Text(step.title), icon: step.icon, color: step.color, faded: !ready) {
                CostIcons(cost: cost, has: has)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: table.text(Offer.amounts(cost))))
            }
        }
    }
}

/// As many drawings as it costs; what the player lacks, faded.
struct CostIcons: View {
    let cost: [UInt32]
    let has: [UInt32]

    var body: some View {
        HStack(spacing: 5) {
            ForEach(cost.indices, id: \.self) { i in
                ForEach(0..<Int(cost[i]), id: \.self) { n in
                    ResourceIcon(i, size: 22).opacity(has.indices.contains(i) && Int(has[i]) > n ? 1 : 0.45)
                }
            }
        }
    }
}

/// Whom this iPhone does it for. Only on the one that keeps the game, when
/// there are players without an iPhone.
struct SeatPicker: View {
    @Environment(Tabletop.self) private var table
    let title: LocalizedStringKey
    @Binding var seat: UInt8

    var body: some View {
        if table.running.count > 1 {
            Picker(title, selection: $seat) {
                ForEach(table.running, id: \.self) { Text(verbatim: table.name($0)).tag($0) }
            }
        }
    }
}

/// A resource in a form: touching it adds one, and what is chosen has a minus
/// on its left. What can't be chosen is faded.
struct ResourceTile: View {
    @Environment(Store.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var calm
    let resource: Int
    let chosen: UInt32
    /// How many the player has, where it matters.
    var have: UInt32?
    /// One more can be added.
    let ready: Bool
    let add: () -> Void
    /// None where one is chosen, not how many.
    var take: (() -> Void)?
    /// The number under the icon, not on its right: five in a row are narrow.
    var stacked = false
    /// How far up and down from the middle the two numbers go.
    @ScaledMetric(relativeTo: .title3) private var step: CGFloat = 7

    var body: some View {
        let picked = chosen > 0
        let minus = picked && take != nil
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 6))
        ZStack(alignment: .leading) {
            // Not disabled: the system would fade what is already chosen.
            Button { if ready { add() } } label: {
                layout {
                    Image(Resource.images[resource])
                        .resizable()
                        .scaledToFit()
                        .frame(minWidth: 22, maxWidth: 44, minHeight: 22, maxHeight: 44)
                    if picked || have != nil { number(picked) }
                }
                .foregroundStyle(Color.primary)
                .opacity(ready || picked ? 1 : 0.45)
                .padding(8)
                // In the middle of what the minus leaves free.
                .padding(.leading, minus ? 44 : 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .choice(picked)
            }
            .accessibilityLabel(Text(Resource.names[resource]))
            .accessibilityValue(have.map { Text("\(Int(chosen)) of \(Int($0))") } ?? Text(chosen, format: .number))
            .accessibilityAddTraits(picked ? .isSelected : [])
            .accessibilityRespondsToUserInteraction(ready)
            if minus, let take { MinusButton(name: Text(Resource.names[resource]), action: take) }
        }
        .buttonStyle(.plain)
        .animation(calm ? nil : .snappy, value: chosen)
        .sensoryFeedback(.selection, trigger: chosen)
    }

    /// "3", what there is; "2/3", chosen from it: one up and the other down,
    /// with a slash between them, or in a line under the icon.
    private func number(_ picked: Bool) -> some View {
        HStack(spacing: picked && have != nil && !stacked ? -step / 2 : 0) {
            if picked {
                Text(chosen, format: .number)
                    // The app's color can't be read on light.
                    .foregroundStyle(scheme == .dark ? store.accent : Color.primary)
                    .offset(y: have == nil || stacked ? 0 : -step)
                if let have {
                    if stacked {
                        Text(verbatim: "/\(have)").fontWeight(.regular).foregroundStyle(.secondary)
                    } else {
                        Slash()
                            .stroke(.secondary, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .frame(width: step * 2, height: step * 4)
                        Text(have, format: .number).fontWeight(.regular).foregroundStyle(.secondary).offset(y: step)
                    }
                }
            } else if let have {
                Text(have, format: .number)
            }
        }
        .font(stacked ? .headline : .title3.weight(.semibold))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .layoutPriority(1)
    }
}

private struct Slash: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
    }
}

/// The five resources, a row each, as tall as there is room for: what is
/// given on the left and what is got on the right, or a single column. Lying
/// down there is no height for that: each side is a row.
struct ResourceTable<Top: View>: View {
    struct Side {
        var title: LocalizedStringKey?
        let tile: (Int) -> ResourceTile
    }

    let sides: [Side]
    /// Over the resources.
    @ViewBuilder let top: Top
    @ScaledMetric private var row: CGFloat = 56

    var body: some View {
        GeometryReader { room in
            let lying = room.size.width > room.size.height && room.size.height < row * 5 + 150
            ViewThatFits(in: .vertical) {
                all(lying)
                ScrollView { all(lying) }
            }
            .frame(maxWidth: lying ? .infinity : 620)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
    }

    private func all(_ lying: Bool) -> some View {
        VStack(spacing: 8) {
            top
            if lying {
                ForEach(sides.indices, id: \.self) { side in
                    if let title = sides[side].title { ColumnTitle(title: title) }
                    line(Resource.names.indices.map { (side, $0) }, height: row + 16, stacked: true)
                }
            } else {
                if sides.contains(where: { $0.title != nil }) {
                    HStack(spacing: 10) {
                        ForEach(sides.indices, id: \.self) { if let title = sides[$0].title { ColumnTitle(title: title) } }
                    }
                }
                ForEach(Resource.names.indices, id: \.self) { i in
                    line(sides.indices.map { ($0, i) }, height: row, stacked: false)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    /// Of each, its side and its resource.
    private func line(_ tiles: [(side: Int, resource: Int)], height: CGFloat, stacked: Bool) -> some View {
        HStack(spacing: 10) {
            ForEach(tiles.indices, id: \.self) { tile(tiles[$0].side, tiles[$0].resource, stacked: stacked) }
        }
        .frame(minHeight: height, idealHeight: height, maxHeight: 120)
    }

    private func tile(_ side: Int, _ resource: Int, stacked: Bool) -> ResourceTile {
        var tile = sides[side].tile(resource)
        tile.stacked = stacked
        return tile
    }
}

extension Offer {
    /// By resource, the ones that are something.
    static func amounts(_ side: [UInt32]) -> [Amount] {
        side.indices.filter { side[$0] > 0 }.map { Amount(resource: UInt8($0), amount: side[$0]) }
    }
}

/// What the bank gives with the dice, on the iPhone that keeps the game: the
/// player it is brought close to gets it.
struct GiveView: View {
    @State private var amounts = [UInt32](repeating: 0, count: Resource.names.count)

    var body: some View {
        let offer = Offer(gives: Offer.amounts(amounts))
        ResourceTable(sides: [
            .init { i in
                ResourceTile(resource: i, chosen: amounts[i], ready: amounts[i] < 19) {
                    amounts[i] += 1
                } take: {
                    amounts[i] -= 1
                }
            },
        ]) {
            Text("What a player gets from the bank with this roll.").font(.footnote).foregroundStyle(.secondary)
        }
        .navigationTitle("Give")
        .proposes(Pitch(offer: offer, by: .bank), ready: !offer.isEmpty, fixed: true)
    }
}

/// Several of one resource for one of another, with the bank or a port.
struct SwapView: View {
    @Environment(Tabletop.self) private var table
    /// Whose resources they are.
    let seat: UInt8
    @State private var rate: UInt32 = 4
    @State private var given: Int?
    @State private var wanted: Int?

    var body: some View {
        let has = table.has(seat)
        let enough = has.indices.filter { has[$0] >= rate }
        // With only one to give, there is nothing to choose.
        let give = given.flatMap { enough.contains($0) ? $0 : nil } ?? (enough.count == 1 ? enough.first : nil)
        let get = wanted == give ? nil : wanted
        ResourceTable(sides: [
            .init(title: "You give") { i in
                ResourceTile(
                    resource: i, chosen: give == i ? rate : 0, have: has.indices.contains(i) ? has[i] : 0,
                    ready: enough.contains(i), add: { given = i })
            },
            .init(title: "You get") { i in
                ResourceTile(resource: i, chosen: get == i ? 1 : 0, ready: give != i, add: { wanted = i })
            },
        ]) {
            if seat != table.mySeat { Text(verbatim: table.name(seat)).font(.headline) }
            Picker("Rate", selection: $rate) {
                ForEach([UInt32(4), 3, 2], id: \.self) { Text(verbatim: "\($0) : 1").tag($0) }
            }
            .pickerStyle(.segmented)
            Text("3 : 1 or 2 : 1 only if you have the port.").font(.caption).foregroundStyle(.secondary)
        }
        .navigationTitle("Bank")
        .proposes(
            Pitch(offer: Offer(gets: one(get, 1), gives: one(give, rate)), to: .bank, by: table.by(seat)),
            ready: give != nil && get != nil, fixed: true)
    }

    private func one(_ resource: Int?, _ amount: UInt32) -> [Offer.Amount] {
        resource.map { [Offer.Amount(resource: UInt8($0), amount: amount)] } ?? []
    }
}

extension Pitch {
    /// Something built, for its cost, with the bank.
    static func build(_ step: StepKind, cost: [UInt32], by: Side) -> Pitch {
        Pitch(offer: Offer(gives: Offer.amounts(cost)), to: .bank, by: by, job: .build(step))
    }
}

/// What gives points without being bought, and using a card.
struct PointsView: View {
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    @Environment(\.dismiss) private var dismiss
    /// Whose they are.
    let seat: UInt8

    var body: some View {
        List {
            if let villages = table.villages, villages.indices.contains(Int(seat)) {
                let mine = villages[Int(seat)]
                Section {
                    LabeledContent("Points") { Text(Int(mine.points), format: .number).monospacedDigit() }
                } header: {
                    NameHeader(seat: seat)
                }
                Section {
                    ForEach([StepKind.play, .point], id: \.self) { step in
                        Button {
                            // Who doesn't keep the game can't take it back.
                            nav.ask = Ask(title: String(localized: step.title), message: table.name(seat)) {
                                table.act(.step(step), for: seat)
                            }
                        } label: {
                            label(step, mine)
                        }
                            .disabled(!mine.can.contains(step))
                    }
                    ForEach([StepKind.longestRoad, .largestArmy], id: \.self) { step in
                        Toggle(isOn: Binding(
                            get: { mine.count(step) > 0 },
                            set: { on in if on != (mine.count(step) > 0) { table.act(.step(step), for: seat) } })
                        ) {
                            Label { Text(step.title) } icon: { Image(systemName: step.icon) }
                        }
                        .toggleStyle(.check)
                    }
                }
            }
        }
        .navigationTitle("Cards and points")
        .closeButton { dismiss() }
        .modifier(ErrorAlert())
    }

    private func label(_ step: StepKind, _ mine: VillageInfo) -> some View {
        HStack {
            Label { Text(step.title) } icon: { Image(systemName: step.icon) }
            Spacer(minLength: 8)
            Text(Int(mine.count(step)), format: .number).monospacedDigit().foregroundStyle(.secondary)
        }
    }
}

/// The robber, from what happened to the card it takes: a page with its steps
/// in order, on every iPhone.
struct RobberView: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    /// Who moves it.
    @State private var seat: UInt8?
    @State private var taking: Taking?
    /// Once it is over there is none, and how it went is still on screen.
    @State private var last: Robber?
    @ScaledMetric(relativeTo: .headline) private var high: CGFloat = 96
    @ScaledMetric(relativeTo: .headline) private var low: CGFloat = 60

    private enum Taking: Equatable {
        case from(UInt8)
        case nobody
    }

    private enum Moment { case done, now, later }

    var body: some View {
        let robber = table.robber ?? last
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let robber { steps(robber) } else { start }
            }
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("Robber")
        .proposes(pitch(robber), ready: victim != nil, close: "Close", check: check(robber))
        .modifier(ErrorAlert())
        .onChange(of: table.robber, initial: true) { _, now in
            guard let now else { return }
            last = now
            nav.robberSeen = true
        }
        // Not while it says that the card was taken: that closes it too.
        .onChange(of: last != nil && table.robber == nil && table.proposal == nil) { _, over in
            if over { nav.sheet = nil }
        }
    }

    private var victim: UInt8? { if case .from(let seat)? = taking { seat } else { nil } }

    private func pitch(_ robber: Robber?) -> Pitch {
        Pitch(
            offer: Offer(), to: victim.map { .seat($0) } ?? .anyone, by: table.by(robber?.by ?? table.mySeat), job: .steal)
    }

    /// There is no iPhone to bring close to.
    private func check(_ robber: Robber?) -> (() -> Void)? {
        guard let robber else { return nil }
        switch taking {
        case .nobody?: return { table.act(.nobody, for: robber.by) }
        case .from(let seat)? where !table.canFeel(.seat(seat)):
            return { table.propose(pitch(robber), with: seat) }
        default: return nil
        }
    }

    // MARK: What happened

    @ViewBuilder
    private var start: some View {
        let who = seat ?? table.running.first ?? table.mySeat
        if table.running.count > 1 {
            ColumnTitle(title: "Who moves it")
            TileGrid {
                ForEach(table.running, id: \.self) { one in
                    ChoiceTile(table.name(one), picked: one == who) { seat = one }
                }
            }
            .padding(.bottom, 10)
        }
        ColumnTitle(title: "What happened")
        event(
            Text(verbatim: "7").fontWeight(.bold), "A 7 came up", "Whoever has more than 7 cards gives half back.",
            knight: false, who)
        event(
            Text(Image(systemName: "shield.fill")), "A knight was used", "Nobody gives cards back.", knight: true, who)
    }

    private func event(
        _ icon: Text, _ title: LocalizedStringKey, _ about: LocalizedStringKey, knight: Bool, _ who: UInt8
    ) -> some View {
        Button {
            let go = { table.act(.robber(knight: knight), for: who) }
            // A knight is a card, and is spent.
            if knight {
                nav.ask = Ask(title: String(localized: "A knight was used"), message: table.name(who), action: go)
            } else {
                go()
            }
        } label: {
            HStack(spacing: 14) {
                icon.font(.largeTitle).frame(minWidth: 44).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(about).font(.subheadline).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.primary)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: high)
            .choice()
        }
        .buttonStyle(.plain)
    }

    // MARK: Its steps

    @ViewBuilder
    private func steps(_ robber: Robber) -> some View {
        let asked = robber.asked.indices.filter { robber.asked[$0] > 0 }.map { UInt8($0) }
        // Without anybody to give cards back, it is one step less.
        let first = asked.isEmpty ? 1 : 2
        if !asked.isEmpty {
            step(1, "Give cards back", robber.paid ? .done : .now)
            if !robber.paid { ForEach(asked, id: \.self) { back($0, robber) } }
        }
        step(first, "Move the robber on the board", robber.paid ? .now : .later)
        if !robber.paid {
            step(first + 1, "Take a card", .later)
        } else if table.runs(robber.by) {
            step(first + 1, "Take a card from", .now)
            LazyVGrid(columns: MyPlaces.columns, spacing: 10) {
                // Who had only one has none once it is taken.
                ForEach(table.playing.filter { table.victims(robber).contains($0) || $0 == victim }, id: \.self) { one in
                    tile(Text(verbatim: table.name(one)), .from(one), cards: table.cards(one))
                }
                tile(Text("Nobody"), .nobody)
            }
        } else {
            step(first + 1, "Take a card", .now)
            Text("\(table.name(robber.by)) chooses whom to take a card from.").foregroundStyle(.secondary)
        }
    }

    private func step(_ number: Int, _ title: LocalizedStringKey, _ moment: Moment) -> some View {
        HStack(spacing: 10) {
            Text(number, format: .number)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(moment == .later ? Color.secondary : store.ink)
                .frame(minWidth: 28, minHeight: 28)
                .background(moment == .later ? Color(uiColor: .tertiarySystemFill) : store.accent, in: Circle())
            Text(title).font(.headline).foregroundStyle(moment == .later ? Color.secondary : Color.primary)
            if moment == .done { CheckMark() }
        }
        .padding(.top, 10)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// Who gives cards back, and whether they have.
    private func back(_ seat: UInt8, _ robber: Robber) -> some View {
        HStack(spacing: 10) {
            Text(verbatim: table.name(seat)).font(.headline).lineLimit(1)
            Text("\(Int(robber.asked[Int(seat)])) cards").foregroundStyle(.secondary).layoutPriority(1)
            Spacer(minLength: 0)
            if robber.owes[Int(seat)] == 0 {
                CheckMark()
            } else if table.runs(seat) {
                NavigationLink { DiscardView(seat: seat) } label: { Text("Choose").onFill(.primary) }
                    .buttonStyle(.bordered)
                    .layoutPriority(1)
            } else {
                Text("Waiting…").foregroundStyle(.secondary).layoutPriority(1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: low)
        .choice()
    }

    private func tile(_ name: Text, _ choice: Taking, cards: UInt32? = nil) -> some View {
        let picked = taking == choice
        return Button { taking = choice } label: {
            HStack(spacing: 6) {
                name.lineLimit(2).minimumScaleFactor(0.85).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if let cards {
                    Image(systemName: "rectangle.portrait.on.rectangle.portrait.fill").font(.subheadline).accessibilityHidden(true)
                    Text(cards, format: .number).monospacedDigit().layoutPriority(1)
                }
            }
            .font(.headline)
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: low)
            .choice(picked)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: picked) { _, now in now }
    }
}

private struct CheckMark: View {
    var body: some View {
        Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(.green).accessibilityLabel("Done")
    }
}

/// While the robber is on its way, the way back to its page.
struct RobberRows: View {
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    let robber: Robber

    var body: some View {
        Section("Robber") {
            Button { nav.sheet = .robber } label: {
                IconRow(title: state, icon: "hand.raised.fill", color: .gray) { OpensMark() }
            }
            if !table.isGuest {
                Button("Cancel robber", role: .destructive) {
                    nav.ask = Ask(title: String(localized: "Cancel robber"), removes: true, no: "Back") { table.stopRobber() }
                }
            }
        }
    }

    private var state: Text {
        if !robber.paid { return Text("Give cards back") }
        return table.runs(robber.by) ? Text("Take a card") : Text("\(table.name(robber.by)) chooses whom to take a card from.")
    }
}

/// What a player gives back because of the robber, over its page.
struct DiscardView: View {
    @Environment(Tabletop.self) private var table
    @Environment(\.dismiss) private var dismiss
    let seat: UInt8
    @State private var amounts = [UInt32](repeating: 0, count: Resource.names.count)

    var body: some View {
        let has = table.has(seat)
        let owes = table.robber.map { $0.owes[Int(seat)] } ?? 0
        let chosen = amounts.reduce(0, +)
        ResourceTable(sides: [
            .init(title: "\(Int(chosen)) of \(Int(owes))") { i in
                let most = has.indices.contains(i) ? has[i] : 0
                return ResourceTile(
                    resource: i, chosen: amounts[i], have: most, ready: amounts[i] < most && chosen < owes
                ) {
                    amounts[i] += 1
                } take: {
                    amounts[i] -= 1
                }
            },
        ]) {}
        .navigationTitle(Text("\(table.name(seat)) gives back \(Int(owes))"))
        .formButtons(save: "Done", ready: owes > 0 && chosen == owes, pushed: true) {
            table.act(.discard(Offer.amounts(amounts)), for: seat)
            dismiss()
        }
    }
}

/// What a player has built, in their card.
struct VillageRow: View {
    let village: VillageInfo

    var body: some View {
        HStack(spacing: 14) {
            ForEach(StepKind.paid, id: \.self) { step in
                HStack(spacing: 4) {
                    Image(systemName: step.icon).foregroundStyle(.secondary)
                    Text(Int(village.count(step)), format: .number).monospacedDigit()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(step.title))
                .accessibilityValue(Text(Int(village.count(step)), format: .number))
            }
            Spacer(minLength: 0)
            ForEach([StepKind.longestRoad, .largestArmy].filter { village.count($0) > 0 }, id: \.self) { step in
                Image(systemName: step.icon).foregroundStyle(.orange).accessibilityLabel(Text(step.title))
            }
        }
        .font(.footnote)
    }
}

/// Who has won, and how to end it there.
struct ChampionRows: View {
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    let seat: UInt8

    var body: some View {
        Section {
            WinnerLabel(name: table.name(seat))
            if !table.isGuest {
                Button("Finish game", systemImage: "flag.checkered") { nav.finishing = true }
            }
        }
    }
}

struct WinnerLabel: View {
    let name: String

    var body: some View {
        Label {
            Text("\(name) won").font(.headline)
        } icon: {
            Image(systemName: "trophy.fill").foregroundStyle(.yellow)
        }
    }
}

/// A player gives up all they have.
struct BankruptView: View {
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @State private var seat: UInt8?
    /// No seat is the bank.
    @State private var to: UInt8?
    @State private var sure = false

    var body: some View {
        let who = seat ?? table.running.first ?? table.mySeat
        let others = table.playing.filter { $0 != who }
        let taker = to.flatMap { others.contains($0) ? $0 : nil }
        Form {
            Section {
                SeatPicker(title: "Who", seat: Binding(get: { who }, set: { seat = $0 }))
                Picker("Gives everything to", selection: Binding(get: { taker }, set: { to = $0 })) {
                    Text("Bank").tag(UInt8?.none)
                    ForEach(others, id: \.self) { Text(verbatim: table.name($0)).tag(UInt8?.some($0)) }
                }
            } footer: {
                Text("Whom they owe. Their houses and hotels are sold to the bank first, for half.")
            }
            Section {
                Button("Bankruptcy", role: .destructive) { sure = true }
                    .alert(Text("\(table.name(who)) goes bankrupt?"), isPresented: $sure) {
                        Button("Cancel", role: .cancel) {}
                        Button("Bankruptcy", role: .destructive) {
                            table.act(.bankrupt(to: taker), for: who)
                            nav.sheet = nil
                        }
                    } message: {
                        Text("They leave the game and can't play any more.")
                    }
            }
        }
        .navigationTitle("Bankruptcy")
        .closeButton { dismiss() }
    }
}
