import SwiftUI
import UIKit

/// What a player can propose to another one, or to the bank.
enum Deal: Hashable {
    /// Money: from the other one, or to them.
    case request, pay
    /// Resources, both ways.
    case trade

    var title: LocalizedStringKey {
        switch self {
        case .request: "Request"
        case .pay: "Pay"
        case .trade: "Trade"
        }
    }

    var icon: String {
        switch self {
        case .request: "arrow.down.left"
        case .pay: "arrow.up.right"
        case .trade: "arrow.left.arrow.right"
        }
    }
}

/// The buttons over the players: what this iPhone's player can do.
struct DealButtons: View {
    let resources: Bool
    let board: Bool

    var body: some View {
        VStack(spacing: 12) {
            if !resources {
                HStack(spacing: 12) {
                    button(.request)
                    button(.pay)
                }
            }
            if resources || board { button(.trade) }
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
    }
    private func button(_ deal: Deal) -> some View {
        SheetButton(sheet: .deal(deal), title: deal.title, icon: deal.icon, main: true)
    }
}

/// A wide button that opens a sheet; the main ones, filled.
struct SheetButton: View {
    @Environment(Nav.self) private var nav
    let sheet: Sheet
    let title: LocalizedStringKey
    let icon: String
    var main = false

    var body: some View {
        if main {
            button.buttonStyle(.borderedProminent)
        } else {
            button.buttonStyle(.bordered)
        }
    }

    private var button: some View {
        Button {
            nav.sheet = sheet
        } label: {
            Label(title, systemImage: icon)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
        }
        .controlSize(.large)
    }
}

/// First how much, then with whom. On the classic board, a trade is of money,
/// places and cards with one player, who is chosen first: what can be asked
/// for is theirs.
struct DealForm: View {
    @Environment(Tabletop.self) private var table
    @Environment(\.dismiss) private var dismiss
    let deal: Deal

    @State private var amount: UInt32?
    @State private var gets = [UInt32](repeating: 0, count: Resource.icons.count)
    @State private var gives = [UInt32](repeating: 0, count: Resource.icons.count)
    @State private var other: UInt8?
    @State private var theirs = Half()
    @State private var mine = Half()
    @State private var choosing = false
    @FocusState private var typing: Bool

    /// One side of a trade on the board.
    private struct Half {
        var money: UInt32?
        /// As Rust numbers them (`Thing`).
        var things: Set<UInt8> = []

        var amounts: [Offer.Amount] {
            Offer.money(money ?? 0) + things.sorted().map { Offer.Amount(resource: $0, amount: 1) }
        }
    }

    private var trades: Bool { deal == .trade && !table.resources }
    private var partners: [UInt8] { table.playing.filter { $0 != table.mySeat } }
    private var partner: UInt8 { other ?? partners.first ?? 0 }

    private var pitch: Pitch {
        switch deal {
        case .request: Pitch(offer: Offer(gets: Offer.money(amount ?? 0)))
        case .pay: Pitch(offer: Offer(gives: Offer.money(amount ?? 0)))
        case .trade where trades:
            Pitch(offer: Offer(gets: theirs.amounts, gives: mine.amounts), to: .seat(partner))
        case .trade: Pitch(offer: Offer(gets: Offer.amounts(gets), gives: Offer.amounts(gives)))
        }
    }

    var body: some View {
        Form {
            if trades {
                Section {
                    Picker("With", selection: Binding(
                        get: { partner },
                        set: {
                            other = $0
                            theirs = Half()
                        })
                    ) {
                        ForEach(partners, id: \.self) {
                            Text(verbatim: table.name($0)).tag($0)
                        }
                    }
                }
                side("You get", $theirs, of: partner)
                side("You give", $mine, of: table.mySeat)
            } else if deal == .trade {
                steppers("You get", $gets, other: $gives)
                steppers("You give", $gives, other: $gets)
            } else {
                Section {
                    TextField("Amount", value: $amount, format: .number)
                        .keyboardType(.numberPad)
                        .font(.largeTitle.weight(.semibold))
                        .monospacedDigit()
                        .focused($typing)
                }
            }
        }
        .onAppear { typing = deal != .trade }
        .navigationTitle(deal.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Next") { choosing = true }
                    .disabled(pitch.offer.isEmpty)
            }
        }
        .navigationDestination(isPresented: $choosing) { WhoPage(pitch: pitch) }
    }

    /// Money, and what the player has that can change hands.
    @ViewBuilder
    private func side(_ title: LocalizedStringKey, _ side: Binding<Half>, of seat: UInt8) -> some View {
        Section(title) {
            LabeledContent("Money") {
                TextField("Money", value: side.money, format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
            }
            if let estate = table.estate {
                ForEach(estate.places(of: seat).filter { !estate.deeds[Int($0)].built }, id: \.self) { place in
                    Toggle(isOn: has(side, Thing.place(place))) {
                        HStack(spacing: 12) {
                            Swatch(place: place)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: Site.name(place, table.placeNames))
                                if estate.deeds[Int(place)].mortgaged {
                                    Text("Mortgaged").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                if estate.cards(of: seat) > 0 {
                    Toggle("Get out of jail card", isOn: has(side, Thing.jail))
                }
            }
        }
    }

    private func has(_ side: Binding<Half>, _ thing: UInt8) -> Binding<Bool> {
        Binding(
            get: { side.wrappedValue.things.contains(thing) },
            set: { on in
                if on { side.wrappedValue.things.insert(thing) } else { side.wrappedValue.things.remove(thing) }
            })
    }

    /// A resource goes one way only: adding it to a side clears the other.
    private func steppers(_ title: LocalizedStringKey, _ side: Binding<[UInt32]>, other: Binding<[UInt32]>) -> some View {
        Section(title) {
            ForEach(Resource.icons.indices, id: \.self) { i in
                ResourceStepper(resource: i, amount: Binding(
                    get: { side.wrappedValue[i] },
                    set: { now in
                        side.wrappedValue[i] = now
                        if now > 0 { other.wrappedValue[i] = 0 }
                    }))
            }
        }
    }
}

/// With whom: the iPhone brought close, or a name touched. Then it waits for
/// the answer.
struct WhoPage: View {
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    let pitch: Pitch

    var body: some View {
        let close = table.canFeel(pitch.to)
        List {
            Section {
                OfferRows(offer: pitch.offer, by: pitch.by)
                if let rent = pitch.rent {
                    LabeledContent("Rent") { Text(verbatim: Site.name(rent, table.placeNames)) }
                }
            }
            if let proposal = table.proposal {
                Section { state(proposal) }
            } else {
                if close {
                    Section {
                        VStack(spacing: 12) {
                            Image(systemName: "iphone.radiowaves.left.and.right")
                                .font(.system(size: 52))
                                .foregroundStyle(.tint)
                                .symbolEffect(.pulse)
                            Text("Bring your iPhone close to the other player's.")
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    }
                }
                Section(choose(close)) {
                    // Rent is between players.
                    if pitch.to == .anyone && pitch.by != .bank && pitch.rent == nil { who(nil) }
                    ForEach(seats, id: \.self) { who($0) }
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: start)
        .onDisappear { table.withdraw() }
        .onChange(of: table.proposal?.outcome) { _, now in
            guard now == .done else { return }
            Task {
                try? await Task.sleep(for: .seconds(1.2))
                nav.sheet = nil
            }
        }
        .sensoryFeedback(.impact, trigger: table.proposal?.id) { _, now in now != nil }
        .sensoryFeedback(.success, trigger: table.proposal?.outcome) { _, now in now == .done }
    }

    private var title: LocalizedStringKey { pitch.to == .bank ? "Bank" : "With whom?" }

    private func choose(_ close: Bool) -> LocalizedStringKey { close ? "Or choose who" : "Choose who" }

    /// With the bank there is nobody to choose.
    private func start() {
        if pitch.to == .bank { table.propose(pitch, with: nil) } else { table.feel(pitch) }
    }

    private var seats: [UInt8] {
        if case .seat(let only) = pitch.to { return [only] }
        return table.playing.filter { $0 != table.side(pitch.by) }
    }

    private func who(_ seat: UInt8?) -> some View {
        Button {
            table.propose(pitch, with: seat)
        } label: {
            Label {
                Text(verbatim: table.name(seat)).foregroundStyle(Color.primary)
            } icon: {
                Image(systemName: seat == nil ? "building.columns" : "person")
            }
        }
    }

    @ViewBuilder
    private func state(_ proposal: Tabletop.Proposal) -> some View {
        switch proposal.outcome {
        case nil:
            HStack(spacing: 12) {
                ProgressView()
                Text("Waiting for \(table.name(proposal.with))…")
            }
            Button("Cancel", role: .cancel) { if pitch.to == .bank { nav.sheet = nil } else { again() } }
        case .done?:
            Label {
                Text("Done").font(.headline)
            } icon: {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            }
        case .declined?: failed("They said no.")
        case .notEnough?: failed("There is not enough to pay that.")
        case .notAllowed?: failed("The rules of the board don't allow that.")
        case .crossed?: failed("They had just sent you another one. Answer it first.")
        case .lost?: failed("The connection was lost.")
        }
    }

    @ViewBuilder
    private func failed(_ why: LocalizedStringKey) -> some View {
        Label {
            Text(why)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
        Button("Try again") { again() }
    }

    private func again() {
        table.withdraw()
        start()
    }
}

/// What someone gets and gives, from their side.
struct OfferRows: View {
    @Environment(Tabletop.self) private var table
    let offer: Offer
    let by: Pitch.Side

    var body: some View {
        if by == .me {
            if !offer.gets.isEmpty { row(Text("You get"), offer.gets) }
            if !offer.gives.isEmpty { row(Text("You give"), offer.gives) }
        } else {
            let name = table.name(table.side(by))
            if !offer.gets.isEmpty { row(Text("\(name) gets"), offer.gets) }
            if !offer.gives.isEmpty { row(Text("\(name) gives"), offer.gives) }
        }
    }

    private func row(_ title: Text, _ amounts: [Offer.Amount]) -> some View {
        LabeledContent {
            Text(verbatim: table.text(amounts))
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .foregroundStyle(Color.primary)
        } label: {
            title
        }
    }
}

extension Tabletop {
    /// "200", "2 🪵 + 1 🐑", "100 + Blue 1".
    func text(_ amounts: [Offer.Amount]) -> String {
        let names = placeNames
        return amounts.map { Thing.text($0.resource, $0.amount, resources: resources, names: names) }
            .joined(separator: " + ")
    }
}

/// Another player's proposal, to say yes or no from any screen.
struct QuestionAlert: ViewModifier {
    @Environment(Tabletop.self) private var table
    var active = true

    func body(content: Content) -> some View {
        content
            .alert(
                Text("\(table.name(table.question?.by ?? 0)) asks you to confirm"),
                // Each button answers it, and that takes it away.
                isPresented: Binding(get: { active && table.question != nil }, set: { _ in }),
                presenting: table.question
            ) { q in
                Button("Accept") { table.answer(q, true) }
                Button("Decline", role: .cancel) { table.answer(q, false) }
            } message: { q in
                Text(verbatim: lines(q))
            }
            .sensoryFeedback(.warning, trigger: table.question?.id) { _, now in active && now != nil }
    }

    /// Who gives what to whom, as in the plays of a game.
    private func lines(_ q: Question) -> String {
        let (by, with) = (table.name(q.by), table.name(q.with))
        var lines: [String] = []
        if let rent = q.rent { lines.append(String(localized: "Rent: \(Site.name(rent, table.placeNames))")) }
        if !q.offer.gives.isEmpty { lines.append("\(by) → \(with): \(table.text(q.offer.gives))") }
        if !q.offer.gets.isEmpty { lines.append("\(with) → \(by): \(table.text(q.offer.gets))") }
        return lines.joined(separator: "\n")
    }
}

/// On the iPhone that keeps the game: who is connected. While it is open,
/// new iPhones can come in.
struct InviteView: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    @Environment(\.dismiss) private var dismiss
    let index: UInt32

    var body: some View {
        List {
            if let game = store.game(index) {
                Section {
                    ForEach(game.seats, id: \.self) { seat in
                        LabeledContent {
                            if seat == 0 {
                                Text("This iPhone")
                            } else if table.here.contains(seat) {
                                Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                            } else {
                                Text("Not connected")
                            }
                        } label: {
                            Text(verbatim: game.name(seat))
                        }
                    }
                } footer: {
                    Text("On each iPhone, open Igra and touch Join a game. Keep Igra open while you play.")
                }
                if table.denied { Section { DeniedRows() } }
                Section {
                    Button("Disconnect everyone", role: .destructive) {
                        table.stopHosting()
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            guard let game = store.game(index), !game.finished else { return }
            table.host(game)
            table.inviting = true
        }
        .onDisappear { table.inviting = false }
        .navigationTitle("Connect iPhones")
        .closeButton { dismiss() }
    }
}

/// On the other iPhones: finds the game, and says who this one is.
struct JoinView: View {
    @Environment(Tabletop.self) private var table
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            if let game = table.offered {
                Section("Who are you?") {
                    ForEach(game.players.indices.dropFirst(), id: \.self) { i in
                        Button { table.sit(UInt8(i)) } label: { Text(verbatim: game.players[i]) }
                            .disabled(game.here.contains(UInt8(i)))
                    }
                }
            } else {
                if table.denied { Section { DeniedRows() } }
                Section {
                    ForEach(table.found) { game in
                        Button {
                            table.join(game)
                        } label: {
                            LabeledContent {
                                if table.joining == game.game { ProgressView() }
                            } label: {
                                Text(verbatim: game.name)
                            }
                        }
                        .disabled(table.joining != nil)
                    }
                    if table.found.isEmpty {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Looking for games nearby…").foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        if table.turnedDown { Text("Couldn't join.").foregroundStyle(.red) }
                        Text("On the iPhone that keeps the game, open Connect iPhones and leave it open. Wi-Fi has to be on, without any network.")
                    }
                }
            }
        }
        .onAppear { table.look() }
        .onDisappear { table.stopLooking() }
        .onChange(of: table.joined?.id) { _, now in if now != nil { dismiss() } }
        .navigationTitle("Join a game")
        .closeButton { dismiss() }
    }
}

/// Without the permission the iPhones never find each other, and iOS says
/// nothing.
struct DeniedRows: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Label {
            Text("Igra can't find other iPhones: turn on Local Network for it in Settings.")
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
        Button("Open Settings") {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        }
    }
}

extension View {
    /// For a sheet with nothing to save.
    func closeButton(_ close: @escaping () -> Void) -> some View {
        navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark", action: close)
                }
            }
    }
}
