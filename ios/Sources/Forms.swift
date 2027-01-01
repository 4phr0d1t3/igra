import SwiftUI

/// A circle that is checked when touched, for what is chosen among several.
/// What is turned on and off, as in Settings, keeps the system's switch.
struct CheckStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 12) {
                configuration.label.foregroundStyle(Color.primary)
                Spacer(minLength: 8)
                Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(configuration.isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    .contentTransition(.symbolEffect(.replace))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

extension ToggleStyle where Self == CheckStyle {
    static var check: CheckStyle { CheckStyle() }
}

extension View {
    /// Cancel and a green check that saves, for a form in a sheet, or on a
    /// page `pushed` over another one.
    func formButtons(
        save: LocalizedStringKey, ready: Bool, pushed: Bool = false, action: @escaping () -> Void
    ) -> some View {
        modifier(FormButtons(save: SheetButtons.Save(title: save, ready: ready, action: action), pushed: pushed))
    }

    /// For a sheet with nothing to save.
    func closeButton(_ close: @escaping () -> Void) -> some View {
        modifier(SheetButtons(title: "Close", close: close))
    }
}

private struct FormButtons: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    let save: SheetButtons.Save
    let pushed: Bool

    func body(content: Content) -> some View {
        content
            .modifier(SheetButtons(close: { dismiss() }, pushed: pushed, save: save))
            // Here too: the app's own waits behind this sheet. The page it is
            // over has its own.
            .modifier(ErrorAlert(active: !pushed))
    }
}

/// The buttons of a sheet, as icons: a check that saves and a cross that
/// closes. On the Duo they go in the system's column, as the app's own do:
/// the check under the indicators, and the cross at the bottom, away from it.
struct SheetButtons: ViewModifier {
    struct Save {
        let title: LocalizedStringKey
        let ready: Bool
        let action: () -> Void
    }

    @Environment(Nav.self) private var nav
    var title: LocalizedStringKey = "Cancel"
    let close: () -> Void
    /// Over another page: the bar already has the way back, in the cross's place.
    var pushed = false
    var save: Save?
    /// The column reaches this sheet: unfolded, a sheet may not touch it.
    @State private var reached = true

    func body(content: Content) -> some View {
        let column = nav.rail && reached
        content
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !column {
                    if !pushed {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(title, systemImage: "xmark", action: close)
                        }
                    }
                    if let save {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(save.title, systemImage: "checkmark", action: save.action)
                                .tint(.green)
                                .disabled(!save.ready)
                        }
                    }
                }
            }
            .overlay { if nav.rail { inColumn(shown: column) } }
    }

    private func inColumn(shown: Bool) -> some View {
        GeometryReader { safe in
            let insets = safe.safeAreaInsets
            let width = nav.railOnLeft ? insets.leading : insets.trailing
            GeometryReader { sheet in
                if shown {
                    VStack(spacing: 12) {
                        if let save {
                            RoundButton(
                                systemImage: "checkmark", label: save.title, tint: save.ready ? .green : nil,
                                ink: save.ready ? .black : .secondary, action: save.action)
                                .disabled(!save.ready)
                        }
                        Spacer(minLength: 0)
                        RoundButton(systemImage: "xmark", label: title, action: close)
                    }
                    // From the screen's top, as the column's.
                    .padding(.top, max(0, nav.railTop - sheet.frame(in: .global).minY))
                    .padding(.bottom, 38)
                    .frame(width: width, height: sheet.size.height)
                    .position(
                        x: nav.railOnLeft ? width / 2 : sheet.size.width - width / 2 - RootView.statusShift,
                        y: sheet.size.height / 2)
                }
            }
            // Above the keyboard: the cross has to be in sight.
            .ignoresSafeArea(.container)
            .onChange(of: width, initial: true) { _, now in reached = now >= RoundButton.size }
        }
    }
}

/// Starts a game of that kind: who plays and with what.
struct NewGameForm: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    @Environment(\.dismiss) private var dismiss
    let kind: GameKind
    /// Set up on another iPhone: only this player's cards are left.
    var given: Setup?

    private struct Entry: Identifiable {
        let id = UUID()
        var name = ""
        /// Their piece or color, if this kind of game has them.
        var look: UInt8 = 0
    }

    @State private var players = [Entry(), Entry(), Entry()]
    @State private var start: UInt32 = 1500
    @State private var hand: Set<UInt8> = []
    /// The others with one card more than the rest, when 18 does not divide
    /// evenly.
    @State private var extra: Set<UUID> = []
    /// Those left over stay in the rooms of the board; as it was last time.
    @AppStorage("leftInRooms") private var last = true

    private var inRooms: Bool { given?.inRooms ?? last }
    /// The seats with one card more, if the other iPhone knows them.
    private var more: [UInt8] { given?.more ?? [] }

    /// How many are left once everyone has the same.
    private var left: Int { kind == .detective && !players.isEmpty ? 18 % players.count : 0 }

    /// How many cards a player can get: 18 dealt as evenly as they go.
    private var fits: ClosedRange<Int> {
        let n = max(players.count, 1)
        if !more.isEmpty {
            let mine = 18 / n + (more.contains(0) ? 1 : 0)
            return mine...mine
        }
        return (18 / n)...(inRooms ? 18 / n : (18 + n - 1) / n)
    }

    /// How many of the others got one card more, once the user's hand is in.
    private var extras: Int {
        guard kind == .detective, !inRooms, more.isEmpty, fits.contains(hand.count) else { return 0 }
        let more = 18 % players.count
        return hand.count > fits.lowerBound ? more - 1 : more
    }

    /// Their seats, those still there.
    private var extraSeats: [UInt8] {
        if !more.isEmpty { return more.filter { $0 > 0 } }
        return extras == 0 ? [] : players.indices.dropFirst().filter { extra.contains(players[$0].id) }.map { UInt8($0) }
    }

    private var ready: Bool {
        (kind.fewest...kind.most).contains(players.count)
            && players.allSatisfy { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
            && (kind != .detective || fits.contains(hand.count))
            && (!more.isEmpty || extraSeats.isEmpty || extraSeats.count == extras)
    }

    var body: some View {
        Form {
            if given == nil { people }
            if kind == .money {
                Section {
                    LabeledContent("Money to start") {
                        TextField("Money to start", value: $start, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }
            if kind == .detective {
                if left > 0 && given == nil { leftOver }
                Section {
                    LabeledContent("Cards in hand") {
                        // "2/6", or "2/4–5" if some get one more.
                        Text(verbatim: "\(hand.count)/\(fits.lowerBound)" + (fits.count > 1 ? "–\(fits.upperBound)" : ""))
                            .monospacedDigit()
                            .foregroundStyle(hand.count > fits.upperBound ? Color.red : Color.secondary)
                    }
                } footer: {
                    Text("Check the cards in your hand.")
                }
                ForEach(Card.groups, id: \.cards) { group in
                    Section {
                        TileGrid {
                            ForEach(group.cards, id: \.self) { card in
                                // No more than were dealt.
                                ChoiceTile(card: card, picked: hand.contains(card), ready: hand.count < fits.upperBound) {
                                    hand.formSymmetricDifference([card])
                                }
                            }
                        }
                    } header: {
                        Text(group.title)
                    }
                }
                if extras > 0 {
                    Section {
                        ForEach(players.dropFirst()) { player in
                            Toggle(isOn: Binding(
                                get: { extra.contains(player.id) },
                                set: { if $0 { extra.insert(player.id) } else { extra.remove(player.id) } })
                            ) {
                                if player.name.isEmpty { Text("Player") } else { Text(verbatim: player.name) }
                            }
                            .toggleStyle(.check)
                            .disabled(!extra.contains(player.id) && extraSeats.count >= extras)
                        }
                    } header: {
                        Text("Who has one card more")
                    } footer: {
                        Text("Choose \(extras). If you don't know, leave them off.")
                    }
                }
            }
        }
        .listSectionSpacing(kind == .detective ? .compact : .default)
        .onAppear(perform: remember)
        .navigationTitle(Text(kind.title))
        .formButtons(save: "Start", ready: ready) {
            let game = NewGame(
                kind: kind,
                players: players.map(\.name),
                looks: Data(players.map(\.look)),
                start: start,
                hand: Data(hand.sorted()),
                extra: Data(extraSeats),
                board: kind != .detective || inRooms)
            if given == nil ? store.add(game) : table.copy(game) { dismiss() }
        }
    }

    private var people: some View {
        Section {
            ForEach($players) { $player in
                HStack(spacing: 12) {
                    if player.look > 0 {
                        LookPicker(kind: kind, look: Binding(get: { player.look }, set: { wear($0, player.id) }))
                    }
                    TextField("Player", text: $player.name, prompt: Text(player.id == players.first?.id ? "You" : "Player"))
                        .textContentType(.givenName)
                }
            }
            .onDelete { if players.count - $0.count >= kind.fewest { players.remove(atOffsets: $0) } }
            .onMove { players.move(fromOffsets: $0, toOffset: $1) }
            if players.count < kind.most {
                Button("Add player", systemImage: "plus") {
                    players.append(Entry())
                    dress()
                }
            }
        } header: {
            Text("Players")
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                Text("You first, then the rest in turn order.")
                if kind == .detective { Text(GameMenu.join) }
            }
        }
    }

    private var leftOver: some View {
        Section {
            Picker("Cards left over", selection: $last) {
                Text("In the rooms").tag(true)
                Text("Dealt").tag(false)
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        } header: {
            Text("Cards left over")
        } footer: {
            // Both are said, so that nothing moves.
            Text("\(left) are left over. In the rooms, only who goes in sees them. Dealt, some players have one card more.")
        }
    }

    /// The same people as last time, each with what they had in the last
    /// game of this kind.
    private func remember() {
        if let given {
            players = zip(given.players, given.looks).map { Entry(name: $0, look: $1) }
            return
        }
        if let last = store.games.first {
            players = last.players.prefix(kind.most).map { Entry(name: $0) }
            while players.count < kind.fewest { players.append(Entry()) }
        }
        if let same = store.games.first(where: { $0.kind == kind }) {
            for (name, look) in zip(same.players, same.looks) where !players.contains(where: { $0.look == look }) {
                if let i = players.firstIndex(where: { $0.name == name && $0.look == 0 }) { players[i].look = look }
            }
        }
        dress()
    }

    /// The first piece or color left, for whoever has none.
    private func dress() {
        for i in players.indices where players[i].look == 0 {
            players[i].look = (0..<kind.looks).map { UInt8($0 + 1) }.first { look in !players.contains { $0.look == look } } ?? 0
        }
    }

    /// Another piece or color for a player: whoever had it gets theirs.
    private func wear(_ look: UInt8, _ id: UUID) {
        guard let me = players.firstIndex(where: { $0.id == id }) else { return }
        if let other = players.firstIndex(where: { $0.look == look }) { players[other].look = players[me].look }
        players[me].look = look
    }
}

/// A move noted by hand: who gives, who gets and what; with resources, also
/// what is given in return. Everything is touched, as in a trade.
struct TransferForm: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    @Environment(\.dismiss) private var dismiss
    let index: UInt32
    /// Who gives was touched to open it: the amount is next.
    private let touched: Bool

    private enum Side: Hashable {
        case bank
        /// Every player but the other side.
        case everyone
        case seat(UInt8)
    }

    @State private var from: Side
    @State private var to: Side
    @State private var money: UInt32?
    @State private var things: Set<UInt8> = []
    @State private var gives = [UInt32](repeating: 0, count: Resource.names.count)
    @State private var returns = [UInt32](repeating: 0, count: Resource.names.count)

    init(index: UInt32, from: UInt8?) {
        self.index = index
        touched = from != nil
        _from = State(initialValue: from.map(Side.seat) ?? .bank)
        _to = State(initialValue: from == nil ? .seat(0) : .bank)
    }

    var body: some View {
        Group {
            if let game = store.game(index) {
                if game.kind == .resources { resources(game) } else { board(game) }
            }
        }
        // What the other side had is not this one's.
        .onChange(of: from) { things = [] }
        .onChange(of: [from, to]) {
            gives = fitting(gives, from)
            returns = fitting(returns, to)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("New transfer")
        .formButtons(save: "Save", ready: !transfers.isEmpty) {
            if store.transfer(transfers, in: index) { dismiss() }
        }
    }

    // MARK: Who

    @ViewBuilder
    private func people(_ game: GameInfo) -> some View {
        side("From", $from, $to, game)
        side("To", $to, $from, game).padding(.bottom, 8)
    }

    private func side(
        _ title: LocalizedStringKey, _ side: Binding<Side>, _ other: Binding<Side>, _ game: GameInfo
    ) -> some View {
        VStack(spacing: 8) {
            ColumnTitle(title: title)
            TileGrid {
                ForEach([Side.bank] + game.seats.map(Side.seat) + [.everyone], id: \.self) { one in
                    ChoiceTile(name(one, game), picked: side.wrappedValue == one) {
                        // The one on the other side: they change places.
                        if other.wrappedValue == one { other.wrappedValue = side.wrappedValue }
                        side.wrappedValue = one
                    }
                }
            }
        }
    }

    private func name(_ side: Side, _ game: GameInfo) -> String {
        switch side {
        case .bank: table.name(nil)
        case .everyone: String(localized: "Everyone")
        case .seat(let seat): game.name(seat)
        }
    }

    /// Over what goes from one to the other.
    private func way(_ from: Side, _ to: Side, _ game: GameInfo) -> Text {
        Text(verbatim: "\(name(from, game)) → \(name(to, game))")
    }

    // MARK: What

    private func board(_ game: GameInfo) -> some View {
        TilePage {
            people(game)
            ColumnTitle(way(from, to, game))
            MoneyTile(amount: $money, first: touched)
            if single, let estate = store.estate(index) {
                LazyVGrid(columns: MyPlaces.columns, spacing: 10) {
                    ThingTiles(estate: estate, owner: giver, things: $things)
                }
            }
        }
    }

    /// A place or a card of the board can only go from one to another.
    private var single: Bool { from != to && from != .everyone && to != .everyone }

    /// Whose they are: no seat is the bank.
    private var giver: UInt8? { if case .seat(let seat) = from { seat } else { nil } }

    private func resources(_ game: GameInfo) -> some View {
        let (has, have) = (has(from), has(to))
        return ResourceTable(sides: [
            .init(title: way(from, to, game)) { tile($0, $gives, $returns, has) },
            .init(title: way(to, from, game)) { tile($0, $returns, $gives, have) },
        ]) {
            people(game)
        }
    }

    /// A resource goes one way only, as in a trade.
    private func tile(_ i: Int, _ side: Binding<[UInt32]>, _ other: Binding<[UInt32]>, _ has: [UInt32]?) -> ResourceTile {
        let chosen = side.wrappedValue[i]
        return ResourceTile(resource: i, chosen: chosen, have: has?[i], ready: chosen < has?[i] ?? 99) {
            side.wrappedValue[i] += 1
            other.wrappedValue[i] = 0
        } take: {
            side.wrappedValue[i] -= 1
        }
    }

    /// Nothing of who has their own iPhone: their cards are secret.
    private func has(_ side: Side) -> [UInt32]? {
        guard case .seat(let seat) = side, table.shown.indices.contains(Int(seat)) else { return nil }
        let has = table.shown[Int(seat)]
        return has.count == Resource.names.count ? has : nil
    }

    private func fitting(_ amounts: [UInt32], _ side: Side) -> [UInt32] {
        guard let has = has(side) else { return amounts }
        return zip(amounts, has).map(min)
    }

    // MARK: Saving

    /// What is chosen, as moves; none while it is not one.
    private var transfers: [Transfer] {
        guard let game = store.game(index), from != to else { return [] }
        let pairs = pairs(game)
        if game.kind == .resources {
            return pairs.flatMap { moves(Offer.amounts(gives), $0, $1) } + pairs.flatMap { moves(Offer.amounts(returns), $1, $0) }
        }
        let board = single ? things.sorted().map { Offer.Amount(resource: $0, amount: 1) } : []
        return pairs.flatMap { moves(Offer.money(money ?? 0) + board, $0, $1) }
    }

    private func moves(_ amounts: [Offer.Amount], _ from: Party, _ to: Party) -> [Transfer] {
        amounts.map { Transfer(from: from, to: to, resource: $0.resource, amount: $0.amount) }
    }

    private func pairs(_ game: GameInfo) -> [(Party, Party)] {
        let out = store.board(index).out
        func parties(_ side: Side, but other: Side) -> [Party] {
            switch side {
            case .bank: [.bank]
            case .seat(let seat): [.player(seat: seat)]
            case .everyone: game.seats.filter { Side.seat($0) != other && !out.contains($0) }.map { .player(seat: $0) }
            }
        }
        let givers = parties(from, but: to)
        let takers = parties(to, but: from)
        return givers.flatMap { giver in takers.map { (giver, $0) } }
    }
}

/// What the user writes about a game.
struct NoteForm: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let index: UInt32
    @State private var note = ""

    var body: some View {
        Form {
            TextField("Note", text: $note, axis: .vertical)
                .lineLimit(6...)
        }
        .onAppear { note = store.game(index)?.note ?? "" }
        .navigationTitle("Note")
        .formButtons(save: "Save", ready: true) {
            if store.setNote(note, of: index) { dismiss() }
        }
    }
}
