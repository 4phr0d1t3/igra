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
    /// Cancel and a green button that saves, for a form in a sheet.
    /// `changed`: something would be lost by closing.
    func formButtons(
        save: LocalizedStringKey, ready: Bool, changed: Bool = false, action: @escaping () -> Void
    ) -> some View {
        modifier(FormButtons(save: save, ready: ready, changed: changed, action: action))
    }
}

private struct FormButtons: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    let save: LocalizedStringKey
    let ready: Bool
    /// Swiping the sheet down does not close it, and Cancel asks first.
    let changed: Bool
    let action: () -> Void
    @State private var asking = false

    func body(content: Content) -> some View {
        content
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if changed { asking = true } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(save, action: action)
                        .tint(Look.green)
                        .disabled(!ready)
                }
            }
            .interactiveDismissDisabled(changed)
            .alert("Discard changes?", isPresented: $asking) {
                Button("Keep editing", role: .cancel) {}
                Button("Discard", role: .destructive) { dismiss() }
            }
            // Here too: the app's own waits behind this sheet.
            .modifier(ErrorAlert())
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
    /// Who was there and with what when the form opened.
    @State private var opened: [AnyHashable]?

    private var written: [AnyHashable] {
        let who: [AnyHashable] = players.map { AnyHashable($0.name) }
        let looks: [AnyHashable] = players.map { AnyHashable($0.look) }
        let rest: [AnyHashable] = [start, hand, extra]
        return who + looks + rest
    }
    private var changed: Bool { opened != nil && opened != written }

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
                            .foregroundStyle(hand.count > fits.upperBound ? Look.red : Color.secondary)
                    }
                } footer: {
                    Text("Check the cards in your hand.")
                }
                ForEach(Card.groups, id: \.cards) { group in
                    Section {
                        ForEach(group.cards, id: \.self) { card in
                            Toggle(isOn: Binding(
                                get: { hand.contains(card) },
                                set: { if $0 { hand.insert(card) } else { hand.remove(card) } })
                            ) {
                                Text(verbatim: Card.name(card))
                            }
                            .toggleStyle(.check)
                            // No more than were dealt.
                            .disabled(!hand.contains(card) && hand.count >= fits.upperBound)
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
        .onAppear {
            guard opened == nil else { return }
            remember()
            opened = written
        }
        .navigationTitle(Text(kind.title))
        .formButtons(save: "Start", ready: ready, changed: changed) {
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

/// Who gives, who gets and how much; with resources, also what is given in
/// return.
struct TransferForm: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let index: UInt32

    private enum Side: Hashable {
        case bank
        /// Every player but the other side.
        case everyone
        case seat(UInt8)
    }

    @State private var from: Side
    @State private var to: Side
    @State private var amount: UInt32?
    @State private var resource: UInt8 = 0
    @State private var trading = false
    @State private var returned: UInt8 = 1
    @State private var returnedAmount: UInt32 = 1
    @FocusState private var typing: Bool

    init(index: UInt32, from: UInt8?) {
        self.index = index
        _from = State(initialValue: from.map(Side.seat) ?? .bank)
        _to = State(initialValue: from == nil ? .seat(0) : .bank)
    }

    var body: some View {
        Form {
            if let game = store.game(index) {
                Section {
                    side("From", $from, game)
                    side("To", $to, game)
                    Button("Swap", systemImage: "arrow.up.arrow.down") { (from, to) = (to, from) }
                }
                if let estate = store.estate(index) { what(estate) }
                if game.kind == .money && resource == 0 {
                    Section {
                        TextField("Amount", value: $amount, format: .number)
                            .keyboardType(.numberPad)
                            .font(.largeTitle.weight(.semibold))
                            .monospacedDigit()
                            .focused($typing)
                    }
                } else if game.kind == .resources {
                    Section {
                        ResourcePicker(resource: $resource)
                        Stepper(value: Binding(get: { amount ?? 1 }, set: { amount = $0 }), in: 1...99) {
                            LabeledContent("Amount") { Text(amount ?? 1, format: .number) }
                        }
                    }
                    Section {
                        Toggle("In return", isOn: $trading).toggleStyle(.check)
                        if trading {
                            ResourcePicker(resource: $returned)
                            Stepper(value: $returnedAmount, in: 1...99) {
                                LabeledContent("Amount") { Text(returnedAmount, format: .number) }
                            }
                        }
                    }
                }
            }
        }
        .onAppear { typing = store.game(index)?.kind == .money }
        // What the other side had is not this one's.
        .onChange(of: from) { if store.game(index)?.kind == .money { resource = 0 } }
        .navigationTitle("New transfer")
        .formButtons(save: "Save", ready: !transfers.isEmpty, changed: amount != nil || trading) {
            if store.transfer(transfers, in: index) { dismiss() }
        }
    }

    private func side(_ title: LocalizedStringKey, _ side: Binding<Side>, _ game: GameInfo) -> some View {
        Picker(title, selection: side) {
            Text("Bank").tag(Side.bank)
            ForEach(game.seats, id: \.self) { Text(verbatim: game.name($0)).tag(Side.seat($0)) }
            Text("Everyone").tag(Side.everyone)
        }
    }

    /// Money, or something of the board that the side who gives has.
    @ViewBuilder
    private func what(_ estate: EstateInfo) -> some View {
        let owner: UInt8? = if case .seat(let seat) = from { seat } else { nil }
        let places = from == .everyone ? [] : estate.places(of: owner).filter { !estate.deeds[Int($0)].built }
        let cards = from == .everyone ? 0 : owner.map(estate.cards) ?? estate.cardsLeft
        Section {
            Picker("What", selection: $resource) {
                Text("Money").tag(UInt8(0))
                ForEach(places, id: \.self) { Text(verbatim: Site.name($0, store.placeNames)).tag(Thing.place($0)) }
                if cards > 0 { Text("Get out of jail card").tag(Thing.jail) }
            }
        }
    }

    /// What is written, as moves; none while it is not one.
    private var transfers: [Transfer] {
        guard let game = store.game(index), from != to else { return [] }
        if game.kind == .money && resource > 0 {
            // One thing, so between two.
            let pairs = pairs(game)
            return pairs.count == 1 ? [Transfer(from: pairs[0].0, to: pairs[0].1, resource: resource, amount: 1)] : []
        }
        let amount = amount ?? (game.kind == .resources ? 1 : 0)
        guard amount > 0 else { return [] }
        var moves = pairs(game).map { Transfer(from: $0, to: $1, resource: resource, amount: amount) }
        if game.kind == .resources && trading {
            moves += pairs(game).map { Transfer(from: $1, to: $0, resource: returned, amount: returnedAmount) }
        }
        return moves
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

/// The five resources, as round buttons.
struct ResourcePicker: View {
    @Environment(Store.self) private var store
    @Binding var resource: UInt8

    var body: some View {
        HStack {
            ForEach(Resource.icons.indices, id: \.self) { i in
                let picked = Int(resource) == i
                Button {
                    resource = UInt8(i)
                } label: {
                    VStack(spacing: 4) {
                        Text(verbatim: Resource.icons[i])
                            .font(.title2)
                            .frame(width: 48, height: 48)
                            .background(picked ? store.accent.opacity(0.25) : Color(uiColor: .tertiarySystemFill), in: Circle())
                            .overlay { if picked { Circle().strokeBorder(store.accent, lineWidth: 2) } }
                        Text(Resource.names[i])
                            .font(.caption2)
                            .foregroundStyle(picked ? store.accent : Color.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(Text(Resource.names[i]))
                .accessibilityAddTraits(picked ? .isSelected : [])
            }
        }
    }
}

/// What the user writes about a game.
struct NoteForm: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let index: UInt32
    @State private var note = ""
    /// The one it had.
    private var saved: String { store.game(index)?.note ?? "" }

    var body: some View {
        Form {
            TextField("Note", text: $note, axis: .vertical)
                .lineLimit(6...)
        }
        .onAppear { note = saved }
        .navigationTitle("Note")
        .formButtons(save: "Save", ready: true, changed: note != saved) {
            if store.setNote(note, of: index) { dismiss() }
        }
    }
}
