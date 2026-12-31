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

/// How many of a resource.
struct ResourceStepper: View {
    let resource: Int
    @Binding var amount: UInt32
    var most: UInt32 = 99

    var body: some View {
        Stepper(value: $amount, in: 0...most) {
            LabeledContent {
                Text(amount, format: .number).monospacedDigit()
            } label: {
                Label {
                    Text(Resource.names[resource])
                } icon: {
                    ResourceIcon(resource, size: 24)
                }
            }
        }
    }
}

/// The five resources: touching one adds one of it.
struct ResourceTaps: View {
    @Binding var amounts: [UInt32]
    let most: UInt32

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(amounts.indices, id: \.self) { i in
                VStack(spacing: 4) {
                    Button {
                        amounts[i] = min(amounts[i] + 1, most)
                    } label: {
                        VStack(spacing: 6) {
                            ResourceIcon(i, size: 40)
                            Text(amounts[i], format: .number)
                                .font(.title2.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(amounts[i] > 0 ? Color.primary : Color.secondary)
                            Text(Resource.names[i])
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
                        .contentShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .accessibilityLabel(Text(Resource.names[i]))
                    .accessibilityValue(Text(amounts[i], format: .number))
                    Button {
                        amounts[i] -= 1
                    } label: {
                        Image(systemName: "minus.circle")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Take one off")
                    .disabled(amounts[i] == 0)
                    .opacity(amounts[i] == 0 ? 0 : 1)
                }
                .buttonStyle(.plain)
            }
        }
        .sensoryFeedback(.selection, trigger: amounts)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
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
        Form {
            Section {
                ResourceTaps(amounts: $amounts, most: 19)
            } footer: {
                Text("What a player gets from the bank with this roll.")
            }
        }
        .navigationTitle("Give")
        .proposes(Pitch(offer: offer, by: .bank), ready: !offer.isEmpty)
    }
}

/// Several of one resource for one of another, with the bank or a port.
struct SwapView: View {
    @Environment(Tabletop.self) private var table
    /// Whose resources they are.
    let seat: UInt8
    @State private var rate: UInt32 = 4
    @State private var give: UInt8 = 0
    @State private var get: UInt8 = 1

    var body: some View {
        let has = table.has(seat)
        let enough = has.indices.contains(Int(give)) && has[Int(give)] >= rate
        Form {
            Section {
                Picker("Rate", selection: $rate) {
                    ForEach([UInt32(4), 3, 2], id: \.self) { Text(verbatim: "\($0) : 1").tag($0) }
                }
            } header: {
                NameHeader(seat: seat)
            } footer: {
                Text("3 : 1 or 2 : 1 only if you have the port.")
            }
            Section("You give") { ResourcePicker(resource: $give) }
            Section("You get") { ResourcePicker(resource: $get) }
            if !enough {
                Section { Text("There is not enough to pay that.").foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("Bank")
        .proposes(
            Pitch(
                offer: Offer(
                    gets: [Offer.Amount(resource: get, amount: 1)], gives: [Offer.Amount(resource: give, amount: rate)]),
                to: .bank, by: table.by(seat)),
            ready: enough && give != get)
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
        Form {
            Section {
                ForEach(has.indices, id: \.self) { ResourceStepper(resource: $0, amount: $amounts[$0], most: has[$0]) }
            } header: {
                Text("\(Int(chosen)) of \(Int(owes))")
            }
        }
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
