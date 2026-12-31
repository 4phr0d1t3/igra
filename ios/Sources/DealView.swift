import SwiftUI
import UIKit

/// What a player can propose to another one, or to the bank.
enum Deal: Hashable {
    /// Money that is not of a place, one way or the other.
    case amount
    /// Resources, or what is on the board, both ways.
    case trade

    var title: LocalizedStringKey { self == .amount ? "Another amount" : "Trade" }
    var icon: String { self == .amount ? "banknote" : "arrow.left.arrow.right" }
}

/// What a player can do besides the bank's list: buying, where there is a
/// board, and trading. Without a board, money only has amounts, and
/// resources only trades.
struct DealButtons: View {
    @Environment(Tabletop.self) private var table
    let resources: Bool
    let board: Bool
    /// This iPhone's player's, or of one who has no iPhone.
    let seat: UInt8

    var body: some View {
        // On the page of another player, a trade is with them.
        let mine = seat == table.mySeat
        HStack(spacing: 12) {
            if board { SheetButton(sheet: .buy(seat), title: "Buy", icon: "cart", main: true) }
            if !resources && !board {
                SheetButton(sheet: .deal(.amount), title: Deal.amount.title, icon: Deal.amount.icon, main: true)
            } else if mine || table.playing.contains(table.mySeat) {
                SheetButton(
                    sheet: .deal(.trade, with: mine ? nil : seat), title: Deal.trade.title, icon: Deal.trade.icon, main: !board)
            }
        }
        .looseRow()
    }
}

extension View {
    /// Buttons that are the only row of their section: next to a row with a
    /// background, its corners would be cut.
    func looseRow() -> some View {
        listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
    }
}

/// An icon and its text for a button in a list: there, a `Label` takes the
/// color of the app, not seen on a filled button, and sets them far apart.
struct ButtonLabel: View {
    let title: Text
    let icon: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).accessibilityHidden(true)
            title
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

/// A wide button that opens a sheet; the main ones, filled.
struct SheetButton: View {
    @Environment(Store.self) private var store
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
            if main {
                ButtonLabel(title: Text(title).fontWeight(.semibold), icon: icon).onFill(store.ink).frame(maxWidth: .infinity)
            } else {
                ButtonLabel(title: Text(title), icon: icon).onFill(.primary).frame(maxWidth: .infinity)
            }
        }
        .controlSize(.large)
    }
}

/// First what, then with whom. On the classic board, a trade is of money,
/// places and cards with one player, who is chosen first: what can be asked
/// for is theirs.
struct DealForm: View {
    @Environment(Tabletop.self) private var table
    let deal: Deal
    /// The player it is with, if one was touched.
    let with: UInt8?
    /// Whose the amount is: a trade is always this iPhone's player's.
    let by: UInt8?

    @State private var amount: UInt32?
    @State private var paying = false
    @State private var withBank: Bool
    @State private var gets = [UInt32](repeating: 0, count: Resource.names.count)
    @State private var gives = [UInt32](repeating: 0, count: Resource.names.count)
    @State private var other: UInt8?
    @State private var theirs = Half()
    @State private var mine = Half()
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

    init(deal: Deal, with: UInt8? = nil, by: UInt8? = nil) {
        self.deal = deal
        self.with = with
        self.by = by
        // From the bank's list.
        _withBank = State(initialValue: by != nil)
        _other = State(initialValue: with)
    }

    private var trades: Bool { deal == .trade && !table.resources }
    private var partners: [UInt8] { table.playing.filter { $0 != table.mySeat } }
    private var partner: UInt8 { other ?? partners.first ?? 0 }

    private var pitch: Pitch {
        switch deal {
        case .amount:
            Pitch(
                offer: paying ? Offer(gives: Offer.money(amount ?? 0)) : Offer(gets: Offer.money(amount ?? 0)),
                to: withBank ? .bank : .anyone, by: table.by(by ?? table.mySeat))
        case .trade where trades:
            Pitch(offer: Offer(gets: theirs.amounts, gives: mine.amounts), to: .seat(partner))
        case .trade:
            Pitch(offer: Offer(gets: Offer.amounts(gets), gives: Offer.amounts(gives)), to: with.map { .seat($0) } ?? .anyone)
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
                if let with { Section { LabeledContent("With") { Text(verbatim: table.name(with)) } } }
                steppers("You get", $gets, other: $gives)
                steppers("You give", $gives, other: $gets)
            } else {
                Section {
                    Picker("What", selection: $paying) {
                        Text("Request").tag(false)
                        Text("Pay").tag(true)
                    }
                    .pickerStyle(.segmented)
                    Picker("With", selection: $withBank) {
                        Text("A player").tag(false)
                        Text("Bank").tag(true)
                    }
                } header: {
                    NameHeader(seat: by)
                }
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
        .proposes(pitch, ready: !pitch.offer.isEmpty)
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
                    .toggleStyle(.check)
                }
                if estate.cards(of: seat) > 0 {
                    Toggle("Get out of jail card", isOn: has(side, Thing.jail)).toggleStyle(.check)
                }
                // Who gets it pays it.
                let getter = seat == partner ? table.mySeat : partner
                ForEach(table.interests(Offer(gets: side.wrappedValue.amounts), by: getter, with: seat), id: \.self) { interest in
                    LabeledContent("Mortgage interest") { Text(verbatim: table.text(interest)) }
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
            ForEach(Resource.names.indices, id: \.self) { i in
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

/// Whose it is, when it is not this iPhone's player's.
struct NameHeader: View {
    @Environment(Tabletop.self) private var table
    let seat: UInt8?

    var body: some View {
        if let seat, seat != table.mySeat { Text(verbatim: table.name(seat)) }
    }
}

extension View {
    /// Under a form where a proposal is written: as soon as it is `ready`,
    /// the other iPhone can be brought close.
    func proposes(_ pitch: Pitch, ready: Bool) -> some View {
        modifier(Proposes(pitch: ready ? pitch : nil))
    }
}

private struct Proposes: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    @Environment(Tabletop.self) private var table
    let pitch: Pitch?

    func body(content: Content) -> some View {
        content
            // What was sent does not change while they answer.
            .disabled(table.proposal != nil)
            .scrollDismissesKeyboard(.interactively)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let pitch { DealBar(pitch: pitch) }
            }
            .animation(.default, value: pitch == nil)
            .modifier(Dealing(pitch: pitch, atOnce: false))
    }
}

/// `CloseRows` in a bar, always in sight while the rest is chosen.
private struct DealBar: View {
    @Environment(Tabletop.self) private var table
    let pitch: Pitch

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let proposal = table.proposal {
                HStack(spacing: 12) {
                    ProposalRows(proposal: proposal, cancel: again, again: again)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 44)
            } else if pitch.to == .bank && !table.canFeel(.bank) {
                // There is nobody to choose nor to come close to.
                Button { table.propose(pitch, with: nil) } label: { Text("Confirm").onFill(.black).frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(.green)
            } else {
                let close = table.canFeel(pitch.to)
                let targets = table.targets(pitch)
                let felt = close ? targets.filter { table.isHere($0, pitch) } : []
                let named = targets.filter { !felt.contains($0) }
                if close {
                    HStack(spacing: 12) {
                        Image(systemName: "iphone.radiowaves.left.and.right")
                            .font(.title)
                            .foregroundStyle(.tint)
                            .symbolEffect(.pulse)
                        Text(pitch.to == .bank ? CloseRows.bank : CloseRows.player)
                            .font(.subheadline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Menu {
                            Section("If it doesn't work, choose who") {
                                ForEach(felt, id: \.self) { who($0) }
                            }
                        } label: {
                            Image(systemName: "questionmark.circle").font(.title2).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("If it doesn't work, choose who")
                    }
                }
                if !named.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(close ? CloseRows.without : CloseRows.choose).font(.caption).foregroundStyle(.secondary)
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(named, id: \.self) { who($0) }
                            }
                        }
                        .scrollIndicators(.hidden)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }

    private func who(_ seat: UInt8?) -> some View {
        Button { table.propose(pitch, with: seat) } label: { Text(verbatim: table.name(seat)).onFill(.primary) }
    }

    /// Takes it back, and waits for the iPhones to come close again.
    private func again() {
        table.withdraw()
        table.feel(pitch)
    }
}

/// What is proposed, and with whom.
struct WhoPage: View {
    @Environment(Tabletop.self) private var table
    let pitch: Pitch

    var body: some View {
        List {
            Section {
                OfferRows(offer: pitch.offer, by: pitch.by)
                if let fee = pitch.fee { Label { Text(fee.title) } icon: { Image(systemName: fee.icon) } }
                if let rent = pitch.rent {
                    LabeledContent("Rent") { Text(verbatim: Site.name(rent, table.placeNames)) }
                }
                switch pitch.job {
                case .work(let place, let work)?:
                    LabeledContent(work.title) { Text(verbatim: Site.name(place, table.placeNames)) }
                case .houses(let place, let houses)?:
                    LabeledContent("Build") { Text(verbatim: Site.text(Job.places(place, houses), table.placeNames)) }
                case .build(let step)?:
                    Label { Text(step.title) } icon: { Image(systemName: step.icon) }
                case .steal?:
                    if case .seat(let from) = pitch.to {
                        Label("Take a card from \(table.name(from))", systemImage: "hand.raised")
                    }
                case nil: EmptyView()
                }
            }
            CloseRows(pitch: pitch)
        }
        .modifier(Dealing(pitch: pitch))
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var title: LocalizedStringKey {
        if pitch.job == .steal { return "Robber" }
        return pitch.to == .bank ? "Bank" : "With whom?"
    }
}

extension Job {
    /// The place of each building.
    static func places(_ place: UInt8, _ houses: Data) -> [UInt8] {
        zip(Site.mates(place), houses).flatMap { Array(repeating: $0, count: Int($1)) }
    }
}

/// While `pitch` is on screen, the first iPhone brought close gets it.
struct Dealing: ViewModifier {
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    /// None while there is nothing to propose.
    let pitch: Pitch?
    /// Where the bank can't be felt, asks it without waiting.
    var atOnce = true

    func body(content: Content) -> some View {
        content
            .onAppear { if let pitch { start(pitch) } }
            .onDisappear { if let pitch { table.withdraw(pitch) } }
            .onChange(of: pitch) { old, now in
                if let now { start(now) } else if let old { table.withdraw(old) }
            }
            .onChange(of: table.proposal?.outcome) { _, now in
                guard now == .done, pitch != nil else { return }
                Task {
                    try? await Task.sleep(for: .seconds(1.2))
                    nav.sheet = nil
                }
            }
            .sensoryFeedback(.impact, trigger: table.proposal?.id) { _, now in pitch != nil && now != nil }
            .sensoryFeedback(.success, trigger: table.proposal?.outcome) { _, now in pitch != nil && now == .done }
    }

    private func start(_ pitch: Pitch) {
        if atOnce { table.start(pitch) } else { table.feel(pitch) }
    }
}

extension Tabletop {
    /// Waits for the other iPhone to come close. With the bank there is
    /// nobody to choose: where it can't be felt, it is asked at once.
    func start(_ pitch: Pitch) {
        if pitch.to == .bank && !canFeel(.bank) { propose(pitch, with: nil) } else { feel(pitch) }
    }

    /// Who it can be with. No seat is the bank.
    func targets(_ pitch: Pitch) -> [UInt8?] {
        switch pitch.to {
        case .bank: return [nil]
        case .seat(let only): return [only]
        case .anyone:
            let seats: [UInt8?] = playing.filter { $0 != side(pitch.by) }
            // A game of resources where nobody builds has no other way.
            return resources && villages == nil ? [nil] + seats : seats
        }
    }

    /// With an iPhone to bring close: this one's player has none.
    func isHere(_ seat: UInt8?, _ pitch: Pitch) -> Bool {
        seat.map { $0 != mySeat && here.contains($0) } ?? (pitch.to == .bank)
    }
}

/// Says to bring the iPhones close, and then how it goes. A name is touched
/// only for who has no iPhone here, or if this one can't measure distances.
struct CloseRows: View {
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    let pitch: Pitch

    var body: some View {
        if let proposal = table.proposal {
            Section { ProposalRows(proposal: proposal, cancel: cancel, again: again) }
        } else {
            let close = table.canFeel(pitch.to)
            let targets = table.targets(pitch)
            let felt = close ? targets.filter { table.isHere($0, pitch) } : []
            let named = targets.filter { !felt.contains($0) }
            if close {
                Section {
                    BringClose(text: pitch.to == .bank ? Self.bank : Self.player)
                    DisclosureGroup("If it doesn't work, choose who") {
                        ForEach(felt, id: \.self) { who($0) }
                    }
                }
            }
            if !named.isEmpty {
                Section(close && !named.contains(table.mySeat) ? Self.without : Self.choose) {
                    ForEach(named, id: \.self) { who($0) }
                }
            }
        }
    }

    static let bank: LocalizedStringKey = "Bring your iPhone close to the bank's: the one that keeps the game."
    static let player: LocalizedStringKey = "Bring your iPhone close to the other player's."
    static let without: LocalizedStringKey = "Without an iPhone"
    static let choose: LocalizedStringKey = "Choose who"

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

    private func cancel() {
        if pitch.to == .bank && !table.canFeel(.bank) { nav.sheet = nil } else { again() }
    }

    private func again() {
        table.withdraw()
        table.start(pitch)
    }
}

/// How a proposal goes: a line, and a button if there is something to do.
struct ProposalRows: View {
    @Environment(Tabletop.self) private var table
    let proposal: Tabletop.Proposal
    let cancel: () -> Void
    let again: () -> Void

    var body: some View {
        switch proposal.outcome {
        case nil:
            HStack(spacing: 12) {
                ProgressView()
                Text("Waiting for \(table.name(proposal.with))…")
            }
            Button("Cancel", role: .cancel, action: cancel)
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
        Button("Try again", action: again)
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
            Group {
                if table.resources {
                    // With many kinds they don't fit in a row.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) {
                            ForEach(amounts, id: \.resource) { one in
                                HStack(spacing: 4) {
                                    Text(one.amount, format: .number)
                                    ResourceIcon(Int(one.resource), size: 26)
                                }
                            }
                        }
                        Text(verbatim: table.text(amounts))
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: table.text(amounts)))
                } else {
                    Text(verbatim: table.text(amounts))
                }
            }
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
    /// "200", "2 Wood + 1 Wool", "100 + Blue 1".
    func text(_ amounts: [Offer.Amount]) -> String {
        let names = placeNames
        return amounts.map { Thing.text($0.resource, $0.amount, resources: resources, names: names) }
            .joined(separator: " + ")
    }

    /// "Ana → Bank: 11".
    func text(_ interest: Interest) -> String {
        "\(name(interest.seat)) → \(name(nil)): \(interest.amount.formatted())"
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
        switch q.job {
        case .work(let place, let work)?:
            lines.append("\(String(localized: work.words)): \(Site.name(place, table.placeNames))")
        case .houses(let place, let houses)?:
            lines.append("\(String(localized: "Build")): \(Site.text(Job.places(place, houses), table.placeNames))")
        case .build(let step)?: lines.append(String(localized: step.title))
        case .steal?, nil: break
        }
        if let rent = q.rent { lines.append(String(localized: "Rent: \(Site.name(rent, table.placeNames))")) }
        if !q.offer.gives.isEmpty { lines.append("\(by) → \(with): \(table.text(q.offer.gives))") }
        if !q.offer.gets.isEmpty { lines.append("\(with) → \(by): \(table.text(q.offer.gets))") }
        for interest in table.interests(q.offer, by: q.by, with: q.with) {
            lines.append("\(String(localized: "Mortgage interest")): \(table.text(interest))")
        }
        return lines.joined(separator: "\n")
    }
}

/// Another iPhone wants to come in the game, and it was not brought close.
struct KnockAlert: ViewModifier {
    @Environment(Tabletop.self) private var table
    var active = true

    func body(content: Content) -> some View {
        content.alert(
            "Someone wants to join the game",
            // One at a time with the proposals.
            isPresented: Binding(get: { active && table.knock != nil && table.question == nil }, set: { _ in })
        ) {
            Button("Accept") { table.answerKnock(true) }
            Button("Decline", role: .cancel) { table.answerKnock(false) }
        }
    }
}

/// On the other iPhones: comes in the game by bringing it close to the one
/// that keeps it, and says who this one is.
struct JoinView: View {
    @Environment(Tabletop.self) private var table
    @Environment(\.dismiss) private var dismiss
    /// Who they touched, until the other iPhone says the name is theirs.
    @State private var chosen: UInt8?
    /// A detective's game, once its player is known: their cards are left.
    @State private var mine: Setup?

    var body: some View {
        if let mine {
            NewGameForm(kind: .detective, given: mine)
        } else {
            search
        }
    }

    private var search: some View {
        List {
            if let setup = table.setup {
                Section("Who are you?") {
                    ForEach(setup.players.indices.dropFirst(), id: \.self) { i in
                        Button {
                            chosen = UInt8(i)
                            if setup.seat == chosen { settle(setup) } else { table.sit(UInt8(i)) }
                        } label: {
                            HStack(spacing: 12) {
                                if setup.looks.indices.contains(i), setup.looks[i] > 0 {
                                    LookBadge(kind: .detective, look: setup.looks[i], size: 28)
                                }
                                Text(verbatim: setup.players[i])
                            }
                        }
                        .disabled(setup.taken.contains(UInt8(i)))
                    }
                }
            } else if let game = table.offered {
                Section("Who are you?") {
                    ForEach(game.players.indices.dropFirst(), id: \.self) { i in
                        Button { table.sit(UInt8(i)) } label: { Text(verbatim: game.players[i]) }
                            .disabled(game.here.contains(UInt8(i)))
                    }
                }
            } else {
                if table.denied { Section { DeniedRows() } }
                if table.found.count > 1 {
                    Section("Choose the game") {
                        ForEach(table.found) { game in
                            Button { table.join(game) } label: {
                                LabeledContent {
                                    if table.joining == game.game { Image(systemName: "checkmark") }
                                } label: {
                                    Text(game.kind.title)
                                    Text(Date(timeIntervalSince1970: TimeInterval(game.game)), format: .dateTime.hour().minute())
                                }
                            }
                        }
                    }
                }
                Section { state } footer: {
                    if table.turnedDown { Text("They said no.").foregroundStyle(.red) }
                }
            }
        }
        .onAppear { table.look() }
        .onDisappear { table.stopLooking() }
        .onChange(of: table.joined?.id) { _, now in if now != nil { dismiss() } }
        .onChange(of: table.setup) { _, now in if let now, now.seat != nil, now.seat == chosen { settle(now) } }
        .sensoryFeedback(.success, trigger: table.offered?.id ?? table.setup?.id) { _, now in now != nil }
        .navigationTitle("Join a game")
        .closeButton { dismiss() }
    }

    /// Nothing else is needed from the other iPhone.
    private func settle(_ setup: Setup) {
        guard let seat = setup.seat else { return }
        mine = setup.seen(by: seat)
        table.stopLooking()
    }

    @ViewBuilder
    private var state: some View {
        switch table.door {
        case .near?:
            BringClose(text: "Bring your iPhone close to the one that keeps the game.")
            Button("If it doesn't work, ask to join") { table.askToJoin() }
        case .asking?:
            Button("Ask to join") { table.askToJoin() }
        case .asked?: waiting("Waiting for them to accept…")
        case nil:
            if table.found.count < 2 || table.joining != nil { waiting("Looking for games nearby…") }
        }
    }

    private func waiting(_ what: LocalizedStringKey) -> some View {
        HStack(spacing: 12) {
            ProgressView()
            Text(what).foregroundStyle(.secondary)
        }
    }
}

/// The gesture, as a picture.
struct BringClose: View {
    let text: LocalizedStringKey

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "iphone.radiowaves.left.and.right")
                .font(.system(size: 52))
                .foregroundStyle(.tint)
                .symbolEffect(.pulse)
            Text(text).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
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
