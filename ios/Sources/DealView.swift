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
        Group {
            if deal == .amount { form } else if table.resources { resources } else { places }
        }
        .navigationTitle(deal.title)
        .proposes(pitch, ready: !pitch.offer.isEmpty, fixed: deal == .trade)
    }

    /// What is given on the left and what is got on the right. A resource goes
    /// one way only: adding it to a side clears the other.
    private var resources: some View {
        let has = table.has(table.mySeat)
        return ResourceTable(sides: [
            .init(title: Text("You give")) { i in
                let most = has.indices.contains(i) ? has[i] : 0
                return ResourceTile(resource: i, chosen: gives[i], have: most, ready: gives[i] < most) {
                    gives[i] += 1
                    gets[i] = 0
                } take: {
                    gives[i] -= 1
                }
            },
            .init(title: Text("You get")) { i in
                ResourceTile(resource: i, chosen: gets[i], ready: gets[i] < 99) {
                    gets[i] += 1
                    gives[i] = 0
                } take: {
                    gets[i] -= 1
                }
            },
        ]) {
            if let with {
                HStack(spacing: 6) {
                    Text("With").foregroundStyle(.secondary)
                    Text(verbatim: table.name(with))
                }
                .font(.headline)
            }
        }
    }

    /// The same with money, places and cards to get out of jail: touching one
    /// chooses it, or lets it go.
    private var places: some View {
        TilePage {
            ColumnTitle(title: "With")
            SeatTiles(seats: partners, picked: partner) { seat in
                guard seat != partner else { return }
                other = seat
                theirs = Half()
            }
            .padding(.bottom, 8)
            HStack(alignment: .top, spacing: 10) {
                side("You give", $mine, of: table.mySeat)
                side("You get", $theirs, of: partner)
            }
        }
    }

    private var form: some View {
        Form {
            Section {
                Picker("What", selection: $paying) {
                    Text("Request").tag(false)
                    Text("Pay").tag(true)
                }
                .pickerStyle(.segmented)
                .looseRow()
            } header: {
                NameHeader(seat: by)
            }
            Section("With") {
                HStack(spacing: 8) {
                    ChoiceTile(String(localized: "A player"), symbol: "person.fill", picked: !withBank) { withBank = false }
                    ChoiceTile(table.name(nil), symbol: "building.columns.fill", picked: withBank) { withBank = true }
                }
                .looseRow()
            }
            Section {
                MoneyTile(amount: $amount, first: true).looseRow()
            }
        }
        .listSectionSpacing(.compact)
    }

    /// Money, and what the player has that can change hands.
    private func side(_ title: LocalizedStringKey, _ side: Binding<Half>, of seat: UInt8) -> some View {
        VStack(spacing: 8) {
            ColumnTitle(title: title)
            MoneyTile(amount: side.money)
            if let estate = table.estate {
                ThingTiles(estate: estate, owner: seat, things: side.things)
                // Who gets it pays it.
                let getter = seat == partner ? table.mySeat : partner
                ForEach(table.interests(Offer(gets: side.wrappedValue.amounts), by: getter, with: seat), id: \.self) { interest in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Mortgage interest").foregroundStyle(.secondary)
                        Text(verbatim: table.text(interest))
                    }
                    .font(.footnote)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

/// What a player, or the bank, can give of the board: the places without
/// buildings and the cards to get out of jail. Touching one chooses it, or
/// lets it go.
struct ThingTiles: View {
    @Environment(Tabletop.self) private var table
    let estate: EstateInfo
    /// None is the bank.
    let owner: UInt8?
    /// As Rust numbers them (`Thing`).
    @Binding var things: Set<UInt8>

    var body: some View {
        ForEach(estate.places(of: owner).filter { !estate.deeds[Int($0)].built }, id: \.self) { place in
            thing(Thing.place(place)) { picked in
                SideTile(
                    place: place, names: table.placeNames,
                    note: estate.deeds[Int(place)].mortgaged ? Text("Mortgaged") : nil, picked: picked)
            }
        }
        if owner.map(estate.cards) ?? estate.cardsLeft > 0 {
            thing(Thing.jail) { picked in
                SideTile(
                    color: JailSwatch.color, symbol: JailSwatch.symbol, title: String(localized: "Get out of jail card"),
                    picked: picked)
            }
        }
    }

    private func thing(_ thing: UInt8, tile: (Bool) -> SideTile) -> some View {
        let picked = things.contains(thing)
        return Button { things.formSymmetricDifference([thing]) } label: { tile(picked) }
            .buttonStyle(.plain)
            .accessibilityAddTraits(picked ? .isSelected : [])
            .sensoryFeedback(.selection, trigger: picked)
    }
}

/// How much money goes on a side of a trade.
struct MoneyTile: View {
    @Environment(Store.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Binding var amount: UInt32?
    /// Nothing else is left to choose.
    var first = false
    @FocusState private var typing: Bool
    @ScaledMetric(relativeTo: .title3) private var height: CGFloat = 60

    var body: some View {
        let picked = (amount ?? 0) > 0
        TextField("Money", value: $amount, format: .number)
            // The app's color can't be read on light.
            .foregroundStyle(picked && scheme == .dark ? store.accent : Color.primary)
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .font(.title3.weight(.semibold))
            .monospacedDigit()
            .focused($typing)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: height)
            .choice(picked)
            // All of it, not only where the text is.
            .onTapGesture { typing = true }
            .onAppear { if first { typing = true } }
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
    /// the other iPhone can be brought close. With a `fixed` bar, what is
    /// touched doesn't move when it is, and it says the whole deal. On a page
    /// `pushed` over another one, the system already has a way back. Where
    /// there is no iPhone to bring close, a `check` does it instead.
    func proposes(
        _ pitch: Pitch, ready: Bool, fixed: Bool = false, pushed: Bool = false, close: LocalizedStringKey = "Cancel",
        check: (() -> Void)? = nil
    ) -> some View {
        modifier(Proposes(offered: pitch, complete: ready, fixed: fixed, pushed: pushed, close: close, check: check))
    }
}

private struct Proposes: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    let offered: Pitch
    let complete: Bool
    let fixed: Bool
    let pushed: Bool
    let close: LocalizedStringKey
    let check: (() -> Void)?

    func body(content: Content) -> some View {
        // What was sent stays as it was: once it is done, the page may find
        // that there is not enough any more, or nothing left to build.
        let sent = table.proposal == nil ? nil : table.latest
        let pitch = sent ?? offered
        let ready = sent != nil || complete
        // There is nobody to choose nor to come close to: a check is enough.
        let alone = check != nil || pitch.to == .bank && !table.canFeel(.bank)
        content
            // What was sent does not change while they answer.
            .disabled(table.proposal != nil)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if fixed || (ready && (!alone || table.proposal != nil)) {
                    DealBar(pitch: pitch, ready: ready, alone: alone, says: fixed)
                }
            }
            .animation(.default, value: ready)
            .modifier(Dealing(pitch: ready ? pitch : nil, atOnce: false))
            .modifier(SheetButtons(
                title: close,
                close: { if pushed { nav.sheet = nil } else { dismiss() } },
                pushed: pushed,
                save: alone
                    ? .init(title: "Confirm", ready: (check != nil || ready) && table.proposal == nil) {
                        if let check { check() } else { table.propose(pitch, with: nil) }
                    }
                    : nil))
    }
}

/// `CloseRows` in a bar, always in sight while the rest is chosen.
private struct DealBar: View {
    @Environment(Tabletop.self) private var table
    let pitch: Pitch
    /// Until then, only the room it takes.
    let ready: Bool
    /// With the bank, on the iPhone that is the bank.
    let alone: Bool
    /// The whole deal, too.
    let says: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if says { DealSummary(pitch: pitch) }
            if let proposal = table.proposal {
                HStack(spacing: 12) {
                    ProposalRows(proposal: proposal, cancel: again, again: again)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 44)
            } else if !alone {
                waiting
                    .opacity(ready ? 1 : 0)
                    .disabled(!ready)
                    .accessibilityHidden(!ready)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }

    @ViewBuilder
    private var waiting: some View {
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
                Text(target)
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

    /// Whose iPhone to bring it close to.
    private var target: LocalizedStringKey {
        switch pitch.to {
        case .bank: CloseRows.bank
        case .anyone: CloseRows.player
        case .seat(let seat): "Bring your iPhone close to \(table.name(seat))'s."
        }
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

/// The whole deal in a line, to look it over before the iPhones come close.
private struct DealSummary: View {
    @Environment(Tabletop.self) private var table
    let pitch: Pitch

    var body: some View {
        if table.resources {
            HStack(spacing: 14) {
                if !pitch.offer.gives.isEmpty { AmountIcons(amounts: pitch.offer.gives, size: 24) }
                // Something for something: the bank only gives.
                if pitch.by != .bank { arrow }
                if !pitch.offer.gets.isEmpty { AmountIcons(amounts: pitch.offer.gets, size: 24) }
            }
            .font(.title3.weight(.semibold))
            .monospacedDigit()
            .frame(maxWidth: .infinity, minHeight: 28)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    ForEach(pitch.offer.gives, id: \.resource) { thing($0) }
                    arrow
                    if case .houses(_, let houses)? = pitch.job { built(houses) }
                    ForEach(pitch.offer.gets, id: \.resource) { thing($0) }
                }
                .lineLimit(1)
                // Too many for a line.
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: table.text(pitch.offer.gives))
                    HStack(spacing: 8) {
                        arrow
                        Text(verbatim: table.text(pitch.offer.gets))
                    }
                }
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            }
            // The same with one line or two.
            .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    private var arrow: some View {
        Image(systemName: "arrow.forward").foregroundStyle(.secondary).accessibilityHidden(true)
    }

    @ViewBuilder
    private func thing(_ one: Offer.Amount) -> some View {
        if let place = Thing.place(of: one.resource) {
            named(Site.color(place), Text(verbatim: Site.name(place, table.placeNames)))
        } else if one.resource == Thing.jail {
            named(JailSwatch.color, Text("Get out of jail card"))
        } else {
            Text(one.amount, format: .number).font(.title3.weight(.semibold)).monospacedDigit()
        }
    }

    private func named(_ color: Color, _ name: Text) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 4).fill(color).frame(width: 13, height: 20)
            name.font(.subheadline.weight(.semibold))
        }
    }

    private func built(_ houses: Data) -> some View {
        let count = houses.reduce(0) { $0 + Int($1) }
        return HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(count, format: .number).monospacedDigit()
            Image(systemName: "house.fill")
        }
        .font(.title3.weight(.semibold))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Houses")
        .accessibilityValue(Text(count, format: .number))
    }
}

/// How many of each resource. With many kinds they don't fit in a row.
struct AmountIcons: View {
    @Environment(Tabletop.self) private var table
    let amounts: [Offer.Amount]
    let size: CGFloat

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                ForEach(amounts, id: \.resource) { one in
                    HStack(spacing: 4) {
                        Text(one.amount, format: .number)
                        ResourceIcon(Int(one.resource), size: size)
                    }
                }
            }
            Text(verbatim: table.text(amounts))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: table.text(amounts)))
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
                case .build(let step)?:
                    Label { Text(step.title) } icon: { Image(systemName: step.icon) }
                // Houses are proposed where they are chosen, and so is whom
                // the robber takes a card from.
                case .houses?, .steal?, nil: EmptyView()
                }
            }
            CloseRows(pitch: pitch)
        }
        .modifier(Dealing(pitch: pitch))
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var title: LocalizedStringKey { pitch.to == .bank ? "Bank" : "With whom?" }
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
                    TileGrid {
                        ForEach(named, id: \.self) { seat in
                            ChoiceTile(table.name(seat), picked: false) { table.propose(pitch, with: seat) }
                        }
                    }
                }
            }
        }
    }

    static let bank: LocalizedStringKey = "Bring your iPhone close to the bank's."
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
                    AmountIcons(amounts: amounts, size: 26)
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
                whoAreYou(setup.players, looks: Array(setup.looks), taken: setup.taken) { seat in
                    if setup.seat == seat { settle(setup) } else { table.sit(seat) }
                }
            } else if let game = table.offered {
                whoAreYou(game.players, taken: game.here) { table.sit($0) }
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

    /// The names of the others, those of a detective's game with their color.
    private func whoAreYou(
        _ players: [String], looks: [UInt8] = [], taken: [UInt8], sit: @escaping (UInt8) -> Void
    ) -> some View {
        Section("Who are you?") {
            TileGrid {
                ForEach(players.indices.dropFirst(), id: \.self) { i in
                    let seat = UInt8(i)
                    let free = !taken.contains(seat)
                    let look = looks.indices.contains(i) && Shade.column(looks[i]) != nil ? looks[i] : 0
                    // The colors are those of the suspects.
                    ChoiceTile(players[i], card: look > 0 ? look - 1 : nil, picked: free && chosen == seat, ready: free) {
                        chosen = seat
                        sit(seat)
                    }
                    .accessibilityValue(Text(verbatim: GameKind.detective.lookName(look)))
                }
            }
        }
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
