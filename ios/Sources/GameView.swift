import SwiftUI

/// The first tab: the game going on, or how to start one.
struct GameView: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav

    var body: some View {
        @Bindable var nav = nav
        NavigationStack(path: nav.path(.game)) {
            Group {
                if let game = store.current {
                    TableView(game: game)
                        .navigationTitle(Text(game.kind.title))
                        .toolbar { tools(game) }
                        .alert("Finish this game?", isPresented: $nav.finishing) {
                            ForEach(game.seats, id: \.self) { seat in
                                Button { store.finish(game.index, winner: seat) } label: { Text(verbatim: game.name(seat)) }
                            }
                            Button("Nobody") { store.finish(game.index, winner: nil) }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("Choose who won. It goes to History, where you can see it play by play.")
                        }
                } else if let game = table.joined {
                    GuestView(game: game)
                } else {
                    GamePicker()
                    .navigationTitle("Game")
                }
            }
            .pages()
        }
    }

    /// On the Duo these are in the column.
    @ToolbarContentBuilder
    private func tools(_ game: GameInfo) -> some ToolbarContent {
        if !nav.rail {
            ToolbarItem(placement: .topBarLeading) {
                Menu("More", systemImage: "ellipsis") { GameMenu(game: game) }
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Undo", systemImage: "arrow.uturn.backward") { nav.undo(game, store) }
                    .disabled(store.plays(game.index).isEmpty)
                if game.kind == .detective {
                    Button("Rumor", systemImage: "questionmark.bubble") { nav.sheet = .rumor(game.index) }
                }
            }
        }
    }
}

/// The games there are, to start one, or to join another iPhone's.
struct GamePicker: View {
    @Environment(Nav.self) private var nav

    var body: some View {
        List {
            Section("New game") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12)], spacing: 12) {
                    ForEach(GameKind.all, id: \.self) { kind in
                        Button { nav.sheet = .newGame(kind) } label: { tile(kind) }
                            .buttonStyle(.plain)
                    }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
            }
            Section {
                Button("Join a game", systemImage: "iphone.radiowaves.left.and.right") { nav.sheet = .join }
            }
        }
    }

    private func tile(_ kind: GameKind) -> some View {
        HStack(spacing: 16) {
            RoundedRectangle(cornerRadius: 16)
                .fill(kind.color)
                .frame(width: 64, height: 64)
                .overlay { kind.icon.resizable().scaledToFit().frame(width: 36, height: 36).foregroundStyle(.white) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(kind.title).font(.title3.weight(.semibold))
                Text(kind.about)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3, reservesSpace: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
        .contentShape(RoundedRectangle(cornerRadius: 22))
    }
}

/// The rest of what can be done with the game going on.
struct GameMenu: View {
    static let join: LocalizedStringKey =
        "To play from their iPhone, the others open Igra, touch Join a game and bring it close to this one."
    static let back: LocalizedStringResource = "To come back, bring the iPhones close again."

    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    let game: GameInfo

    var body: some View {
        if game.kind != .detective {
            Button("New transfer", systemImage: "arrow.left.arrow.right") { nav.sheet = .transfer(game.index, nil) }
        }
        Button("Note", systemImage: "note.text") { nav.sheet = .note(game.index) }
        Button("Finish game", systemImage: "flag.checkered") { nav.finishing = true }
        if table.here.count > 1 {
            Button("Disconnect everyone", systemImage: "iphone.slash", role: .destructive) {
                nav.ask = Ask(
                    title: String(localized: "Disconnect everyone"), message: String(localized: Self.back), removes: true
                ) { table.putOut() }
            }
        }
    }
}

/// How the game going on stands, and what can be done in it.
struct TableView: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    let game: GameInfo

    var body: some View {
        List {
            if game.kind == .detective {
                CardRows(game: game, plays: nil, writing: true)
            } else {
                if let seat = table.champion { ChampionRows(seat: seat) }
                if let auction = table.auction { AuctionRows(auction: auction) }
                if let robber = table.robber { RobberRows(robber: robber) }
                let estate = store.estate(game.index)
                let villages = store.villages(game.index)
                // Without a board nor buildings, touching who pays is enough.
                let bare = estate == nil && villages == nil
                Section { PlayerCards(table, only: [table.mySeat], large: true, touch: bare ? { nav.sheet = .transfer(game.index, $0) } : nil) }
                // Bankrupt, it goes on being the bank: the others are touched.
                if table.playing.contains(table.mySeat) {
                    if villages != nil {
                        VillageSections(seat: table.mySeat)
                    } else {
                        Section {
                            DealButtons(resources: game.kind == .resources, board: estate != nil, seat: table.mySeat)
                        }
                    }
                    if let estate {
                        MyPlaces(estate: estate)
                        BankRows(seat: table.mySeat)
                    }
                }
                Section {
                    PlayerCards(table, only: table.others) {
                        if bare { nav.sheet = .transfer(game.index, $0) } else { nav.open(.player($0)) }
                    }
                } header: {
                    Text("Players")
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        if bare { Text("Touch who pays.") } else { Text(table.others.contains(where: table.running.contains) ? PlayerPage.bankHint : PlayerPage.hint) }
                        if table.here.count == 1 {
                            Text(GameMenu.join)
                        }
                    }
                }
                if estate != nil { AllPlaces() }
            }
            if table.denied { Section { DeniedRows() } }
            // Only here: the other iPhones leave the game, not finish it.
            Section {
                if game.kind == .money { BankruptButton() }
                Button("Finish game", systemImage: "flag.checkered") { nav.finishing = true }
            } footer: {
                if game.kind == .detective && table.hosting == game.started { Text(GameMenu.join) }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if game.kind == .detective { SheetBar(game: game) }
        }
    }
}

/// A game kept on another iPhone.
struct GuestView: View {
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    let game: SharedGame

    var body: some View {
        List {
            if game.over {
                Section {
                    Label("The game is over.", systemImage: "flag.checkered")
                    if let winner = game.winner { WinnerLabel(name: table.name(winner)) }
                    Button("Close") { table.leave() }
                }
            } else if table.connected {
                if let seat = table.champion { ChampionRows(seat: seat) }
                if let auction = game.auction { AuctionRows(auction: auction) }
                if let robber = game.robber { RobberRows(robber: robber) }
                Section { PlayerCards(table, only: [table.mySeat], large: true) }
                if game.villages != nil {
                    VillageSections(seat: table.mySeat)
                } else if !game.out.contains(table.mySeat) {
                    Section { DealButtons(resources: game.resources, board: game.estate != nil, seat: table.mySeat) }
                    if let estate = game.estate {
                        MyPlaces(estate: estate)
                        BankRows(seat: table.mySeat)
                    }
                }
            } else {
                Section {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Looking for the iPhone that keeps the game…").foregroundStyle(.secondary)
                    }
                    if table.denied { DeniedRows() }
                }
            }
            Section {
                let opens = table.connected && !game.over && (game.estate != nil || game.villages != nil)
                // Over, or while it looks for the bank, this one's is with the rest.
                PlayerCards(
                    table, only: table.connected && !game.over ? table.others : nil,
                    touch: opens ? { nav.open(.player($0)) } : nil)
            } header: {
                Text("Players")
            } footer: {
                if table.connected && !game.over && (game.estate != nil || game.villages != nil) { Text(PlayerPage.hint) }
            }
            if game.estate != nil && table.connected { AllPlaces() }
            if !game.resources && table.connected { Section { BankruptButton() } }
        }
        .navigationTitle(Text((game.resources ? GameKind.resources : .money).title))
        .toolbar {
            if !nav.rail && !game.over {
                ToolbarItem(placement: .topBarLeading) {
                    Menu("More", systemImage: "ellipsis") { GuestMenu() }
                }
            }
        }
    }
}

/// What another player has, from their card: their places, or what they have
/// built, and a trade with them. Of who has no iPhone, on the one that keeps
/// the game, also what they do with the bank.
struct PlayerPage: View {
    @Environment(Tabletop.self) private var table
    let seat: UInt8

    static let hint: LocalizedStringKey = "Touch a player to see what they have, and to trade."
    /// On the iPhone that keeps the game, with players without one.
    static let bankHint: LocalizedStringKey =
        "Touch a player to see what they have, and to trade. From there you also buy and pay for who has no iPhone."

    var body: some View {
        List {
            // The game may be gone while this is open.
            if table.players.indices.contains(Int(seat)) {
                Section { PlayerCards(table, only: [seat], large: true) }
                if seat != table.mySeat && table.running.contains(seat) {
                    if table.villages != nil {
                        VillageSections(seat: seat)
                    } else if table.estate != nil {
                        Section { DealButtons(resources: false, board: true, seat: seat) }
                        BankRows(seat: seat)
                    }
                } else if seat != table.mySeat && [seat, table.mySeat].allSatisfy(table.playing.contains) {
                    Section {
                        SheetButton(sheet: .deal(.trade, with: seat), title: Deal.trade.title, icon: Deal.trade.icon, main: true)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                    }
                }
                if let estate = table.estate {
                    let owned = estate.places(of: seat)
                    let cards = estate.cards(of: seat)
                    if !owned.isEmpty || cards > 0 {
                        Section("Properties") {
                            ForEach(owned, id: \.self) { PlaceRow(place: $0, deed: estate.deeds[Int($0)]) }
                            if cards > 0 { JailRow(count: cards) }
                        }
                    }
                }
            }
        }
        .navigationTitle(Text(verbatim: table.name(seat)))
    }
}

/// While there is somebody to play with, and this iPhone's is not out.
struct BankruptButton: View {
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav

    var body: some View {
        if table.playing.count > 1 && !table.running.isEmpty {
            Button("Bankruptcy", systemImage: "xmark.circle", role: .destructive) { nav.sheet = .bankrupt }
        }
    }
}

struct GuestMenu: View {
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav

    var body: some View {
        Button("Leave game", systemImage: "rectangle.portrait.and.arrow.right") {
            nav.ask = Ask(
                title: String(localized: "Leave game"), message: String(localized: GameMenu.back), removes: true
            ) { table.leave() }
        }
    }
}

/// What each player has, a card for each one: one column on an iPhone held
/// upright, two where they fit.
struct PlayerCards: View {
    let players: [String]
    /// Their pieces, by seat, in a game of money.
    let looks: [UInt8]
    /// Nothing for those whose resources are a secret.
    let has: [[UInt32]]
    /// How many each one has, to say it then.
    var cards: [UInt32] = []
    let resources: Bool
    /// The seats with an iPhone connected.
    var here: [UInt8] = []
    var estate: EstateInfo?
    var villages: [VillageInfo]?
    /// The seats of who is bankrupt.
    var out: [UInt8] = []
    /// All of them if none.
    var only: [UInt8]?
    /// The whole width, for the one the page is about; their places come
    /// under it.
    var large = false
    var touch: ((UInt8) -> Void)?

    var body: some View {
        LazyVGrid(columns: large ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 300), spacing: 12)], spacing: 12) {
            ForEach(only.map { $0.map(Int.init) } ?? Array(players.indices), id: \.self) { seat in
                if let touch {
                    Button { touch(UInt8(seat)) } label: { card(seat) }
                        .buttonStyle(.plain)
                } else {
                    card(seat)
                }
            }
        }
        .animation(.default, value: has)
        .animation(.default, value: cards)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
    }

    private func card(_ seat: Int) -> some View {
        let amounts = has.indices.contains(seat) ? has[seat] : []
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                if !resources && looks.indices.contains(seat) {
                    LookBadge(kind: .money, look: looks[seat], size: large ? 40 : 32)
                }
                Text(verbatim: players[seat])
                    .font(.headline)
                    .lineLimit(1)
                // Only once there is another one.
                if here.count > 1 && here.contains(UInt8(seat)) {
                    Image(systemName: "iphone")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Connected")
                }
                Spacer(minLength: 8)
                if out.contains(UInt8(seat)) {
                    Text("Bankrupt").foregroundStyle(.secondary)
                } else if let villages, villages.indices.contains(seat) {
                    HStack(spacing: 6) {
                        Image(systemName: "trophy").font(.footnote).foregroundStyle(.secondary)
                        Text(Int(villages[seat].points), format: .number)
                            .font(.title2.weight(.semibold))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Points")
                    .accessibilityValue(Text(Int(villages[seat].points), format: .number))
                } else if !resources {
                    Text(amounts.first ?? 0, format: .number)
                        .font((large ? Font.largeTitle : .title2).weight(.semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }
            if let estate, !large { places(estate, UInt8(seat)) }
            if let villages, villages.indices.contains(seat) { VillageRow(village: villages[seat]) }
            if resources && amounts.isEmpty && cards.indices.contains(seat) {
                LabeledContent("Cards in hand") {
                    Text(cards[seat], format: .number)
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(Color.primary)
                        .contentTransition(.numericText())
                }
            } else if resources {
                HStack(alignment: .top, spacing: 4) {
                    ForEach(amounts.indices, id: \.self) { resource($0, amounts[$0]) }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
        .contentShape(RoundedRectangle(cornerRadius: 22))
    }

    /// The colors of what they own; the mortgaged ones, faded.
    @ViewBuilder
    private func places(_ estate: EstateInfo, _ seat: UInt8) -> some View {
        let owned = estate.places(of: seat)
        if !owned.isEmpty || estate.cards(of: seat) > 0 {
            HStack(spacing: 3) {
                ForEach(owned, id: \.self) { place in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Site.color(place))
                        .opacity(estate.deeds[Int(place)].mortgaged ? 0.3 : 1)
                        .frame(maxWidth: 14, minHeight: 12, maxHeight: 12)
                }
                if estate.cards(of: seat) > 0 {
                    Image(systemName: "key.fill").font(.caption).foregroundStyle(.orange)
                        .accessibilityLabel("Get out of jail card")
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Properties")
            .accessibilityValue(Text(owned.count, format: .number))
        }
    }

    /// Its name is only read aloud: the forms where one is chosen write it.
    private func resource(_ i: Int, _ amount: UInt32) -> some View {
        VStack(spacing: 4) {
            ResourceIcon(i, size: 34).opacity(amount == 0 ? 0.45 : 1)
            Text(amount, format: .number)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(amount == 0 ? Color.secondary : Color.primary)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(Resource.names[i]))
        .accessibilityValue(Text(amount, format: .number))
    }
}

extension PlayerCards {
    /// The ones of the game going on, as this iPhone can see them.
    init(_ table: Tabletop, only: [UInt8]?, large: Bool = false, touch: ((UInt8) -> Void)? = nil) {
        self.init(
            players: table.players, looks: table.looks, has: table.shown, cards: table.players.indices.map { table.cards(UInt8($0)) },
            resources: table.resources, here: table.here, estate: table.estate, villages: table.villages, out: table.out,
            only: only, large: large, touch: touch)
    }
}
