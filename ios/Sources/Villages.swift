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
            if mine {
                opens(.robber, Text("Robber"), "hand.raised.fill", .gray, ready: table.robber == nil)
            }
            opens(.points(seat), Text("Cards and points"), "trophy.fill", .orange)
        }
    }

    private func opens(
        _ sheet: Sheet, _ title: Text, _ icon: String, _ color: Color, ready: Bool = true
    ) -> some View {
        row(sheet, ready: ready) {
            IconRow(title: title, icon: icon, color: color, faded: !ready) { if ready { OpensMark() } }
        }
    }

    /// A button only when it can be done: the system could fade a disabled
    /// one whole, and what the player has would look like what they lack.
    @ViewBuilder
    private func row(_ sheet: Sheet, ready: Bool, @ViewBuilder _ label: () -> some View) -> some View {
        if ready {
            Button(action: { nav.sheet = sheet }, label: label)
        } else {
            label().accessibilityElement(children: .combine)
        }
    }

    private func buy(_ step: StepKind, cost: [UInt32], _ village: VillageInfo) -> some View {
        let has = table.has(seat)
        let affords = has.count == cost.count && cost.indices.allSatisfy { has[$0] >= cost[$0] }
        let ready = village.can.contains(step) && affords
        return row(.pitch(.build(step, cost: cost, by: table.by(seat))), ready: ready) {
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
                        Button { table.act(.step(step), for: seat) } label: { label(step, mine) }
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

/// Someone moves the robber.
struct RobberView: View {
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @State private var seat: UInt8?

    var body: some View {
        let who = seat ?? table.running.first ?? table.mySeat
        List {
            Section { SeatPicker(title: "Who moves it", seat: Binding(get: { who }, set: { seat = $0 })) }
            Section {
                Button("A 7 came up", systemImage: "die.face.3") { move(who, knight: false) }
                Button("A knight was used", systemImage: "shield") { move(who, knight: true) }
            } footer: {
                Text("With a 7, whoever has more than 7 cards gives half back.")
            }
        }
        .navigationTitle("Robber")
        .closeButton { dismiss() }
    }

    private func move(_ seat: UInt8, knight: Bool) {
        table.act(.robber(knight: knight), for: seat)
        nav.sheet = nil
    }
}

/// While the robber moves, on every iPhone: who gives cards back, and then
/// whom one is taken from, bringing the iPhones close.
struct RobberRows: View {
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    let robber: Robber

    var body: some View {
        let owing = robber.owes.indices.filter { robber.owes[$0] > 0 }.map { UInt8($0) }
        Section("Robber") {
            ForEach(owing, id: \.self) { seat in
                LabeledContent {
                    if table.runs(seat) {
                        Button { nav.sheet = .discard(seat) } label: { Text("Choose").onFill(.primary) }
                            .buttonStyle(.bordered)
                    }
                } label: {
                    Text("\(table.name(seat)) gives back \(Int(robber.owes[Int(seat)]))")
                }
            }
            if owing.isEmpty {
                if table.runs(robber.by) {
                    ForEach(table.victims, id: \.self) { seat in
                        Button("Take a card from \(table.name(seat))", systemImage: "hand.raised") {
                            nav.sheet = .pitch(Pitch(
                                offer: Offer(), to: .seat(seat), by: table.by(robber.by), job: .steal))
                        }
                    }
                    Button("From nobody") { table.act(.nobody, for: robber.by) }
                } else {
                    Text("\(table.name(robber.by)) chooses whom to take a card from.").foregroundStyle(.secondary)
                }
            }
            if !table.isGuest { Button("Cancel", role: .destructive) { table.stopRobber() } }
        }
    }
}

/// What a player gives back because of the robber.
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
        .formButtons(save: "Done", ready: owes > 0 && chosen == owes) {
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
                    .confirmationDialog(
                        Text("\(table.name(who)) goes bankrupt?"), isPresented: $sure, titleVisibility: .visible
                    ) {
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
