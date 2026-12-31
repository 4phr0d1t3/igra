import Foundation
import NearbyInteraction
import Observation
import UIKit

/// What a player proposes, seen from their side. With money, resource 0; on
/// the classic board, also its places and cards (`Thing`).
struct Offer: Codable, Hashable {
    struct Amount: Codable, Hashable {
        var resource: UInt8
        var amount: UInt32
    }

    var gets: [Amount] = []
    var gives: [Amount] = []

    var isEmpty: Bool { gets.isEmpty && gives.isEmpty }
    /// The same, seen from the other side.
    var mirrored: Offer { Offer(gets: gives, gives: gets) }

    static func money(_ amount: UInt32) -> [Amount] { amount > 0 ? [Amount(resource: 0, amount: amount)] : [] }
}

/// What is done besides what moves.
enum Job: Codable, Hashable {
    /// What an owner does with a place, and the bank pays or charges.
    case work(place: UInt8, work: WorkKind)
    /// Several buildings on the color of a place: how many on each one.
    case houses(place: UInt8, houses: Data)
    /// Buying what is built with resources.
    case build(StepKind)
    /// One card, by chance, because of the robber. Nobody is asked.
    case steal
}

/// What is paid to the bank, or got from it, for where a player lands.
enum Fee: String, Codable {
    case go, incomeTax, luxuryTax, jail
    /// For each building, as the card says.
    case repairs

    /// The ones that are always the same, as on the classic board.
    static let fixed: [Fee] = [.go, .incomeTax, .luxuryTax, .jail]

    /// 0 if it depends on what is built.
    var amount: UInt32 {
        switch self {
        case .go, .incomeTax: 200
        case .luxuryTax: 100
        case .jail: 50
        case .repairs: 0
        }
    }
}

extension Fee {
    func pitch(_ amount: UInt32, by: Pitch.Side) -> Pitch {
        let money = Offer.money(amount)
        return Pitch(offer: self == .go ? Offer(gets: money) : Offer(gives: money), to: .bank, by: by, fee: self)
    }

    /// Whether an offer to the bank is what the board asks from that player.
    func isRight(_ offer: Offer, by: Pitch.Side, _ estate: EstateInfo, _ seat: UInt8) -> Bool {
        let amounts = self == .repairs ? Repairs.all.map { $0.total(estate.buildings(of: seat)) } : [amount]
        return amounts.contains { $0 > 0 && offer == pitch($0, by: by).offer }
    }

    var reason: Reason {
        switch self {
        case .go: .go
        case .incomeTax: .incomeTax
        case .luxuryTax: .luxuryTax
        case .jail: .jail
        case .repairs: .repairs
        }
    }
}

/// What a card asks for each building.
struct Repairs: Hashable {
    let house: UInt32
    let hotel: UInt32

    /// The two there are on the classic board.
    static let all = [Repairs(house: 40, hotel: 115), Repairs(house: 25, hotel: 100)]

    func total(_ buildings: (houses: UInt32, hotels: UInt32)) -> UInt32 {
        buildings.houses * house + buildings.hotels * hotel
    }

    var text: String { "\(house.formatted())/\(hotel.formatted())" }
}

extension EstateInfo {
    /// The houses of a player and, apart, the hotels.
    func buildings(of seat: UInt8) -> (houses: UInt32, hotels: UInt32) {
        let levels = deeds.filter { $0.owner == seat }.map(\.level)
        return (
            levels.filter { $0 < Site.hotel }.reduce(0) { $0 + UInt32($1) },
            UInt32(levels.filter { $0 >= Site.hotel }.count)
        )
    }
}

/// An offer on its way: whose it is, and for whom.
struct Pitch: Hashable {
    enum Target: Hashable {
        /// Whoever is brought close, or touched.
        case anyone
        case bank
        case seat(UInt8)
    }

    /// Whose it is. The iPhone that keeps the game proposes also for the
    /// bank and for who has no iPhone.
    enum Side: Hashable {
        case me
        case bank
        case seat(UInt8)
    }

    var offer: Offer
    var to = Target.anyone
    var by = Side.me
    /// The place it is the rent of.
    var rent: UInt8?
    /// What the money of the offer is for, with the bank.
    var job: Job?
    /// Only to say it: what moves is in the offer.
    var fee: Fee?
}

/// What a player pays the bank for the mortgaged places they get.
struct Interest: Hashable {
    let seat: UInt8
    let amount: UInt32
}

/// How a proposal ended.
enum Outcome: String, Codable {
    case done, declined, notEnough, notAllowed
    /// The other player had just proposed something else to this one.
    case crossed
    /// The other iPhone is not there any more.
    case lost
}

/// A proposal, for the other side to answer. No seat is the bank.
struct Question: Codable, Equatable, Identifiable {
    let id: UUID
    let by: UInt8?
    let with: UInt8?
    let offer: Offer
    var rent: UInt8?
    var job: Job?
    var fee: Fee?
}

/// A place the bank sells to who bids the most.
struct Auction: Codable, Equatable {
    var place: UInt8
    var amount: UInt32 = 0
    /// Whose the highest bid is.
    var by: UInt8?
}

/// What a player does with what is theirs, without asking anybody.
enum Act: Codable {
    case work(place: UInt8, work: WorkKind)
    case houses(place: UInt8, houses: Data)
    /// Only what costs nothing: the rest is a `Job`.
    case step(StepKind)
    /// Moves the robber, with a 7 or with a knight.
    case robber(knight: Bool)
    case discard([Offer.Amount])
    /// The robber takes no card.
    case nobody
    /// No seat is the bank.
    case bankrupt(to: UInt8?)
}

/// The robber on its way, in a game of resources.
struct Robber: Codable, Equatable {
    /// Who moves it.
    var by: UInt8
    /// By seat, how many each one had to give back: none with a knight.
    let asked: [UInt32]
    /// And how many they still have to.
    var owes: [UInt32]

    init(by: UInt8, owes: [UInt32]) {
        self.by = by
        self.owes = owes
        asked = owes
    }

    /// What is left is taking a card.
    var paid: Bool { owes.allSatisfy { $0 == 0 } }
}

/// A game kept on another iPhone, as the ones connected to it see it.
struct SharedGame: Codable, Equatable {
    /// When it started: enough to know it again.
    var id: Int64
    var resources: Bool
    var players: [String]
    /// Their pieces, by seat.
    var looks: [UInt8]
    /// By seat and then by resource. Resources are secret: only this
    /// iPhone's, and of the others how many cards.
    var has: [[UInt32]]
    var cards: [UInt32]
    /// The classic board, if it is played on it, and what its places are
    /// called.
    var estate: EstateInfo?
    var placeNames: [String]
    var auction: Auction?
    /// What each one has built, in a game of resources.
    var villages: [VillageInfo]?
    var robber: Robber?
    /// The seats of who is bankrupt.
    var out: [UInt8]
    /// The seats with an iPhone connected, the bank's (0) among them.
    var here: [UInt8]
    /// Whose iPhone this is; none until they say it.
    var seat: UInt8?
    var over: Bool
    /// Once it is over, if anybody won.
    var winner: UInt8?
}

/// How a detective's game was set up, for each one to keep their own sheet:
/// nothing of anybody's cards.
struct Setup: Codable, Equatable {
    /// When the game started: enough to know it again.
    var id: Int64
    /// In turn order, and their colors.
    var players: [String]
    var looks: [UInt8]
    /// The cards left over, if any, are in the rooms.
    var inRooms: Bool
    /// The seats that were dealt one card more; empty if it is not known.
    var more: [UInt8]
    /// The seats other iPhones chose.
    var taken: [UInt8] = []
    /// Whose this iPhone is; none until they say it.
    var seat: UInt8?

    /// As that player has it: from them, and then in turn order.
    func seen(by seat: UInt8) -> Setup {
        let (first, count) = (Int(seat), players.count)
        guard first < count else { return self }
        func turned<T>(_ all: [T]) -> [T] { all.count == count ? Array(all[first...] + all[..<first]) : all }
        var mine = self
        mine.players = turned(players)
        mine.looks = turned(looks)
        mine.more = more.map { UInt8((Int($0) + count - first) % count) }.sorted()
        mine.taken = []
        mine.seat = 0
        return mine
    }
}

/// What the iPhones tell each other. The one that keeps the game is the
/// bank: the others talk only to it, and only it changes anything.
enum Message: Codable {
    // From the bank.
    /// It was not let in, or it was put out.
    case refused
    /// It can come in: bringing it close, if `near`, or asking.
    case door(near: Bool)
    case game(SharedGame)
    case setup(Setup)
    case asked(Question)
    case withdrawn(id: UUID)
    case result(id: UUID, outcome: Outcome)
    // To the bank. It knows whose iPhone sent them.
    /// Tells this iPhone apart, now and the next time it connects. `back`
    /// if it was already in the game.
    case hello(phone: String, back: Bool)
    /// Asks to come in, without bringing it close.
    case knock
    case sit(seat: UInt8)
    case ask(id: UUID, with: UInt8?, offer: Offer, rent: UInt8?, job: Job?, fee: Fee?)
    case withdraw(id: UUID)
    case answer(id: UUID, yes: Bool)
    case act(id: UUID, act: Act)
    case bid(amount: UInt32)
    /// To measure how close two iPhones are. Goes through the bank: to it,
    /// `seat` is who it is for; from it, who it comes from.
    case token(seat: UInt8, data: Data, reply: Bool)
}

/// The players' iPhones around a game of money or resources: `Wire` carries
/// the messages, and Nearby Interaction says which iPhone was brought close.
/// Of a detective's game only how it was set up is given; then each iPhone
/// keeps its own.
///
/// Everything here runs on the main queue. iOS closes the connections when
/// the app leaves the screen: `pause` and `wake` do it in order, and each
/// iPhone finds its game and its seat again on its own.
@Observable
final class Tabletop: NSObject {
    /// Meters: almost touching, so that sitting side by side is not enough.
    private static let close: Float = 0.08
    /// How many measures in a row have to be that close: one alone can be
    /// wrong, or an iPhone passing by.
    private static let steady = 3

    /// What this iPhone proposed, and how it ended.
    struct Proposal {
        let id: UUID
        let with: UInt8?
        var outcome: Outcome?
    }

    /// An iPhone connected to this one, which keeps the game.
    private final class Link {
        let id = UUID()
        let wire: Wire
        /// Who it is, while it is not let in, and how far.
        var outside: String?
        var feeler: Feeler?
        /// Known once it was let in.
        var phone: String?
        var seat: UInt8?

        init(_ wire: Wire) { self.wire = wire }
    }

    /// Measures how far another iPhone is.
    private final class Feeler {
        let session = NISession()
        /// This iPhone waits to be brought close to that one.
        var asking: Bool
        /// That one waits to be brought close to this one.
        var asked = false
        var peer: NIDiscoveryToken?
        /// Measures in a row that were close enough.
        var streak = 0

        init(asking: Bool) { self.asking = asking }
    }

    private struct Hosted: Codable {
        var game: Int64
        var seats: [String: UInt8]
    }

    @ObservationIgnored private let store: Store
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let phone: String
    @ObservationIgnored private var awake = false
    /// The Local Network permission is off: nothing can be found.
    private(set) var denied = false

    // The iPhone that keeps the game.
    /// The game it shares, by when it started.
    private(set) var hosting: Int64?
    /// An iPhone that asks to come in, to say yes or no; the rest wait.
    private(set) var knock: UUID?
    @ObservationIgnored private var knocks: [UUID] = []
    /// The seats of the iPhones connected to this one.
    private var guests: [UInt8] = []
    private var bidding: Auction?
    private var robbing: Robber?
    @ObservationIgnored private var links: [Link] = []
    private var seats: [String: UInt8] = [:]
    @ObservationIgnored private var pending: [UUID: Question] = [:]
    @ObservationIgnored private var beacon: Beacon?
    /// A game set up elsewhere is being saved.
    @ObservationIgnored private var copying = false

    // The others.
    /// The game this iPhone is in; the last known of it while it reconnects.
    private(set) var joined: SharedGame?
    /// The game it reached, without having said who it is.
    private(set) var offered: SharedGame?
    /// The same, of a detective's game.
    private(set) var setup: Setup?
    private(set) var connected = false
    private(set) var found: [Found] = []
    /// The game it is reaching.
    private(set) var joining: Int64?
    /// How it can come in, once there.
    enum Door { case near, asking, asked }
    private(set) var door: Door?
    private(set) var turnedDown = false
    @ObservationIgnored private var looking = false
    @ObservationIgnored private var line: Wire?
    @ObservationIgnored private var scout: Scout?

    // Both.
    private(set) var proposal: Proposal?
    /// What this iPhone has to answer now; the rest wait.
    private(set) var question: Question?
    @ObservationIgnored private var waiting: [Question] = []
    @ObservationIgnored private var feelers: [UInt8: Feeler] = [:]
    /// What is proposed to whoever comes close.
    @ObservationIgnored private var ready: Pitch?
    /// The last one proposed, or ready to be.
    @ObservationIgnored private(set) var latest: Pitch?

    init(store: Store, defaults: UserDefaults = .standard) {
        self.store = store
        self.defaults = defaults
        phone = defaults.string(forKey: "phone") ?? UUID().uuidString
        defaults.set(phone, forKey: "phone")
        super.init()
        joined = saved("joined")
        store.onChange = { [weak self] in self?.broadcast() }
    }

    // MARK: The game on screen, from here or from the other iPhone

    /// The game is on another iPhone.
    var isGuest: Bool { store.current == nil && joined != nil }
    var players: [String] { isGuest ? joined?.players ?? [] : store.current?.players ?? [] }
    var looks: [UInt8] { isGuest ? joined?.looks ?? [] : store.current.map { Array($0.looks) } ?? [] }
    var mySeat: UInt8 { isGuest ? joined?.seat ?? 0 : 0 }
    var resources: Bool { isGuest ? joined?.resources == true : store.current?.kind == .resources }
    var estate: EstateInfo? { isGuest ? joined?.estate : store.current.flatMap { store.estate($0.index) } }
    var placeNames: [String] { isGuest ? joined?.placeNames ?? [] : store.placeNames }
    var auction: Auction? { isGuest ? joined?.auction : bidding }
    var villages: [VillageInfo]? { isGuest ? joined?.villages : store.current.flatMap { store.villages($0.index) } }
    var robber: Robber? { isGuest ? joined?.robber : robbing }
    /// Whom the robber can take a card from.
    func victims(_ robber: Robber) -> [UInt8] { playing.filter { $0 != robber.by && cards($0) > 0 } }
    /// Somebody this iPhone plays for has cards to give back.
    var owing: Bool { robber.map { r in running.contains { r.owes[Int($0)] > 0 } } ?? false }
    /// The seats of who is bankrupt.
    var out: [UInt8] {
        isGuest ? joined?.out ?? [] : store.current.map { Array(store.board($0.index).out) } ?? []
    }
    /// The seats still in the game.
    var playing: [UInt8] {
        let out = out
        return players.indices.map { UInt8($0) }.filter { !out.contains($0) }
    }
    /// Everybody but this iPhone's player, also who is out.
    var others: [UInt8] { players.indices.map { UInt8($0) }.filter { $0 != mySeat } }
    /// The ones this iPhone decides for, its own first.
    var running: [UInt8] { playing.filter(runs) }

    /// Who has won, if somebody has: the points, or being the only one left.
    var champion: UInt8? {
        if let villages { return villages.firstIndex { $0.points >= store.goal }.map { UInt8($0) } }
        let playing = playing
        return playing.count == 1 && players.count > 1 ? playing[0] : nil
    }

    /// By resource.
    func has(_ seat: UInt8) -> [UInt32] {
        let has = isGuest ? joined?.has ?? [] : store.current.map { store.board($0.index).has } ?? []
        return has.indices.contains(Int(seat)) ? has[Int(seat)] : []
    }

    /// How many cards of resources.
    func cards(_ seat: UInt8) -> UInt32 {
        guard isGuest else { return has(seat).reduce(0, +) }
        let cards = joined?.cards ?? []
        return cards.indices.contains(Int(seat)) ? cards[Int(seat)] : 0
    }

    /// What this iPhone shows of each one: nothing of the resources of who
    /// has their own, not even while it is away.
    var shown: [[UInt32]] {
        players.indices.map { i in
            let seat = UInt8(i)
            let secret = resources && seat != mySeat && (guests.contains(seat) || seats.values.contains(seat))
            return secret ? [] : has(seat)
        }
    }

    func money(_ seat: UInt8) -> UInt32 { has(seat).first ?? 0 }

    /// What each one pays the bank to get mortgaged places from the other: a
    /// tenth of each mortgage, rounded up.
    func interests(_ offer: Offer, by: UInt8?, with: UInt8?) -> [Interest] {
        guard let by, let with, let deeds = estate?.deeds else { return [] }
        func tenth(_ amounts: [Offer.Amount]) -> UInt32 {
            var sum: UInt32 = 0
            for amount in amounts {
                guard let place = Thing.place(of: amount.resource), deeds[Int(place)].mortgaged else { continue }
                let card = store.places[Int(place)]
                sum += card.redeem - card.mortgage
            }
            return sum
        }
        let both = [Interest(seat: by, amount: tenth(offer.gets)), Interest(seat: with, amount: tenth(offer.gives))]
        return both.filter { $0.amount > 0 }
    }

    /// The seats with an iPhone connected, this one's among them.
    var here: [UInt8] {
        if isGuest { return connected ? joined?.here ?? [] : [] }
        return [0] + guests
    }

    private static var measures: Bool { NISession.deviceCapabilities.supportsPreciseDistanceMeasurement }

    /// It can tell which iPhone is brought close, and there is one for `to`.
    func canFeel(_ to: Pitch.Target) -> Bool {
        Self.measures && here.contains { fits($0, to) }
    }

    private func fits(_ seat: UInt8, _ to: Pitch.Target) -> Bool {
        guard seat != mySeat else { return false }
        switch to {
        case .anyone: return true
        // The bank is the iPhone that keeps the game.
        case .bank: return isGuest && seat == 0
        case .seat(let only): return seat == only
        }
    }

    func name(_ seat: UInt8?) -> String {
        guard let seat else { return String(localized: "Bank") }
        return players.indices.contains(Int(seat)) ? players[Int(seat)] : ""
    }

    // MARK: In front and behind

    func wake() {
        guard !awake else { return }
        awake = true
        if store.current != nil {
            open()
        } else if joined != nil || looking {
            browse()
        }
    }

    func pause() {
        guard awake else { return }
        awake = false
        // What is ready to be proposed stays: its page is still open.
        for feeler in feelers.values { feeler.session.invalidate() }
        feelers = [:]
        dropGuests()
        hosting = nil
        hangUp()
        keepScreenOn()
    }

    private func keepScreenOn() {
        let on = connected || links.contains { $0.phone != nil }
        MainActor.assumeIsolated { UIApplication.shared.isIdleTimerDisabled = on }
    }

    // MARK: Keeping the game

    /// A game can be joined from the start.
    private func open() {
        if awake, !copying, let game = store.current, !isCopy(game) { host(game) }
    }

    /// Set up on another iPhone, which is the one that gives it.
    private func isCopy(_ game: GameInfo) -> Bool {
        game.kind == .detective && saved("copied") == game.started
    }

    /// Starts here a detective's game that was set up on another iPhone.
    func copy(_ game: NewGame) -> Bool {
        copying = true
        defer { copying = false }
        guard store.add(game) else { return false }
        if let game = store.current { save(game.started, "copied") }
        return true
    }

    /// Lets other iPhones find this game.
    private func host(_ game: GameInfo) {
        guard hosting != game.started else { return }
        dropGuests()
        hosting = game.started
        let old: Hosted? = saved("hosted")
        seats = old?.game == game.started ? old?.seats ?? [:] : [:]
        saveHosted()
        beacon = Beacon(
            game: game.started, kind: game.kind,
            denied: { [weak self] in self?.denied = $0 },
            arrived: { [weak self] in self?.arrived($0) })
    }

    /// The rest leave the game: to be back, they come in again.
    func putOut() {
        seats = [:]
        saveHosted()
        for link in links {
            free(link)
            link.phone = nil
            // The other one closes it, once it knows.
            link.wire.send(.refused)
        }
        broadcast()
        keepScreenOn()
    }

    private func stopHosting() {
        dropGuests()
        hosting = nil
        seats = [:]
        defaults.removeObject(forKey: "hosted")
        keepScreenOn()
    }

    private func dropGuests() {
        beacon?.stop()
        beacon = nil
        let old = links
        links = []
        guests = []
        for link in old {
            link.feeler?.session.invalidate()
            link.wire.close()
        }
        knocks = []
        knock = nil
        if hosting != nil {
            pending = [:]
            forgetQuestions()
            loseProposal()
        }
    }

    private func saveHosted() {
        guard let hosting else { return }
        save(Hosted(game: hosting, seats: seats), "hosted")
    }

    /// The game this iPhone shares, or the one going on.
    private var kept: GameInfo? {
        guard let hosting else { return store.current }
        return store.games.first { $0.started == hosting }
    }

    /// Tells every iPhone how the game stands.
    private func broadcast() {
        // It ends when the place is sold.
        if let sale = bidding, store.current == nil || estate?.deeds[Int(sale.place)].owner != nil { bidding = nil }
        if robbing != nil && store.current == nil { robbing = nil }
        open()
        guard let hosting else { return }
        guard let game = kept else {
            stopHosting()
            return
        }
        let now = links.compactMap(\.seat).sorted()
        if guests != now { guests = now }
        for link in links {
            guard let phone = link.phone else { continue }
            link.wire.send(game.kind == .detective ? .setup(setup(game, phone)) : .game(shared(game, link.seat)))
        }
        feelWhoIsMissing()
        if game.finished {
            // Once they know it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                if self.hosting == hosting && self.kept?.finished != false { self.stopHosting() }
            }
        }
    }

    private func setup(_ game: GameInfo, _ phone: String) -> Setup {
        let hands = store.sheet(game.index)?.hands ?? []
        let known = !game.board && hands.allSatisfy { $0.fewest == $0.most }
        let fewest = hands.map(\.fewest).min()
        return Setup(
            id: game.started, players: game.players, looks: Array(game.looks), inRooms: game.board,
            more: known ? hands.indices.filter { hands[$0].fewest != fewest }.map { UInt8($0) } : [],
            taken: seats.filter { $0.key != phone }.values.sorted(), seat: seats[phone])
    }

    private func shared(_ game: GameInfo, _ seat: UInt8?) -> SharedGame {
        let has = store.board(game.index).has
        let secret = game.kind == .resources
        return SharedGame(
            id: game.started, resources: secret, players: game.players, looks: Array(game.looks),
            has: secret ? has.indices.map { seat.map(Int.init) == $0 ? has[$0] : [] } : has,
            cards: secret ? has.map { $0.reduce(0, +) } : [], estate: store.estate(game.index),
            placeNames: game.board ? store.placeNames : [], auction: bidding,
            villages: store.villages(game.index), robber: robbing,
            out: Array(store.board(game.index).out),
            here: here, seat: seat, over: game.finished, winner: game.winner)
    }

    private func link(_ seat: UInt8?) -> Link? {
        seat.flatMap { seat in links.first { $0.seat == seat } }
    }

    private func arrived(_ wire: Wire) {
        guard hosting != nil else {
            wire.close()
            return
        }
        let link = Link(wire)
        links.append(link)
        wire.got = { [weak self, weak link] in
            if let link { self?.got($0, link) }
        }
        wire.closed = { [weak self, weak link] in
            guard let self, let link else { return }
            drop(link)
            broadcast()
            keepScreenOn()
        }
        wire.start()
    }

    private func arrived(_ phone: String, back: Bool, _ link: Link) {
        guard link.phone == nil, link.outside == nil else { return }
        if seats[phone] != nil {
            letIn(link, phone)
        } else if back {
            link.wire.send(.refused)
        } else {
            for old in links where old.outside == phone {
                old.wire.close()
                drop(old)
            }
            link.outside = phone
            link.wire.send(.door(near: Self.measures))
        }
    }

    /// Bringing it close is asking and being let in.
    private func feelOutside(_ link: Link, _ data: Data) {
        guard Self.measures, let token = Self.token(data) else { return }
        link.feeler?.session.invalidate()
        let feeler = Feeler(asking: false)
        feeler.session.delegate = self
        feeler.peer = token
        link.feeler = feeler
        if let mine = Self.data(feeler.session) { link.wire.send(.token(seat: 0, data: mine, reply: true)) }
        feeler.session.run(NINearbyPeerConfiguration(peerToken: token))
    }

    /// Says yes or no to the iPhone that asks to come in.
    func answerKnock(_ yes: Bool) {
        let link = links.first { $0.id == knock }
        if let id = knock { forgetKnock(id) }
        guard let link, let phone = link.outside else { return }
        if yes { letIn(link, phone) } else { link.wire.send(.refused) }
    }

    private func forgetKnock(_ id: UUID) {
        knocks.removeAll { $0 == id }
        guard knock == id else { return }
        knock = nil
        // As with the questions.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.nextKnock() }
    }

    private func nextKnock() {
        if knock == nil { knock = knocks.first }
    }

    private func letIn(_ link: Link, _ phone: String) {
        link.outside = nil
        link.feeler?.session.invalidate()
        link.feeler = nil
        forgetKnock(link.id)
        // The same iPhone, back before its old connection was given up.
        for old in links where old.phone == phone {
            old.wire.close()
            drop(old)
        }
        link.phone = phone
        // Unless someone else sat there meanwhile. In a detective's game
        // they do nothing here: they only take how it was set up.
        if kept?.kind != .detective, self.link(seats[phone]) == nil { link.seat = seats[phone] }
        broadcast()
        keepScreenOn()
    }

    private func drop(_ link: Link) {
        links.removeAll { $0 === link }
        link.feeler?.session.invalidate()
        link.feeler = nil
        forgetKnock(link.id)
        free(link)
    }

    /// Its seat, and what waited for it.
    private func free(_ link: Link) {
        guard let seat = link.seat else { return }
        for q in pending.values {
            if q.by == seat {
                withdraw(q)
            } else if q.with == seat {
                pending[q.id] = nil
                tell(q.by, q.id, .lost)
            }
        }
        link.seat = nil
    }

    private func got(_ message: Message, _ link: Link) {
        if case .hello(let phone, let back) = message {
            arrived(phone, back: back, link)
            return
        }
        if link.outside != nil {
            switch message {
            case .token(_, let data, _): feelOutside(link, data)
            case .knock:
                if !knocks.contains(link.id) { knocks.append(link.id) }
                nextKnock()
            default: break
            }
            return
        }
        guard link.phone != nil else { return }
        if case .sit(let seat) = message {
            take(seat, link)
            return
        }
        guard let by = link.seat else { return }
        switch message {
        case .ask(let id, let with, let offer, let rent, let job, let fee):
            weigh(Question(id: id, by: by, with: with, offer: offer, rent: rent, job: job, fee: fee))
        case .withdraw(let id):
            if let q = pending[id], q.by == by { withdraw(q) }
        case .answer(let id, let yes):
            if let q = pending[id], q.with == by { settle(q, yes) }
        case .act(let id, let act):
            let outcome = perform(act, by)
            if outcome != .done { tell(by, id, outcome) }
        case .bid(let amount): bid(amount, by)
        case .token(let seat, let data, let reply):
            if seat == 0 {
                felt(by, data, reply)
            } else {
                self.link(seat)?.wire.send(.token(seat: by, data: data, reply: reply))
            }
        case .refused, .door, .game, .setup, .asked, .withdrawn, .result, .hello, .knock, .sit: break
        }
    }

    private func take(_ seat: UInt8, _ link: Link) {
        guard let game = kept, let phone = link.phone else { return }
        let alone = game.kind == .detective
        let free = alone ? !seats.contains { $0.value == seat && $0.key != phone } : self.link(seat) == nil
        if seat > 0, Int(seat) < game.players.count, free {
            seats = seats.filter { $0.value != seat }
            seats[phone] = seat
            if !alone { link.seat = seat }
            saveHosted()
        }
        // If it was taken, they choose again.
        broadcast()
    }

    /// Asks whoever has to say yes: the other side, or this iPhone for the
    /// bank and for who has no iPhone.
    private func weigh(_ q: Question) {
        guard !q.offer.isEmpty || q.job == .steal, q.with != q.by else {
            tell(q.by, q.id, .lost)
            return
        }
        // What the board asks: there is nothing to agree on.
        if let fee = q.fee {
            let right = q.by.flatMap { by in estate.map { fee.isRight(q.offer, by: .me, $0, by) } } ?? false
            tell(q.by, q.id, right && q.with == nil ? make(q) : .notAllowed)
            return
        }
        // The robber, and what the bank gives for nothing.
        if q.job == .steal || q.by == nil && q.offer.gets.isEmpty {
            tell(q.by, q.id, make(q))
            return
        }
        if let other = pending.values.first(where: { $0.by == q.with && $0.with == q.by }) {
            guard other.offer == q.offer.mirrored, other.job == nil, q.job == nil else {
                // Two different deals at once would both be done.
                tell(q.by, q.id, .crossed)
                return
            }
            // One asks and the other pays the same: both already agree, and
            // it is done only once.
            retract(other)
            pending[other.id] = nil
            // Only one of them may say what it is for.
            var both = other
            both.rent = other.rent ?? q.rent
            let outcome = make(both)
            tell(other.by, other.id, outcome)
            tell(q.by, q.id, outcome)
            return
        }
        if let other = link(q.with) {
            pending[q.id] = q
            other.wire.send(.asked(q))
        } else if link(q.by) == nil {
            settle(q, true)
        } else {
            pending[q.id] = q
            ask(q)
        }
    }

    private func settle(_ q: Question, _ yes: Bool) {
        pending[q.id] = nil
        let outcome = yes ? make(q) : .declined
        tell(q.by, q.id, outcome)
        // Who said yes learns that it could not be.
        let asked = link(q.with)?.seat ?? 0
        if yes, outcome != .done, asked != q.by ?? 0 { tell(asked, q.id, outcome) }
    }

    private func make(_ q: Question) -> Outcome {
        guard let game = kept else { return .lost }
        switch q.job {
        case .work(let place, let work)?:
            guard let by = q.by, q.with == nil else { return .notAllowed }
            return perform(.work(place: place, work: work), by)
        case .houses(let place, let houses)?:
            guard let by = q.by, q.with == nil else { return .notAllowed }
            return perform(.houses(place: place, houses: houses), by)
        case .build(let step)?:
            guard let by = q.by, q.with == nil else { return .notAllowed }
            return store.step(step, by: by, in: game.index)
        case .steal?:
            guard let robbing, robbing.by == q.by, robbing.paid, let from = q.with, victims(robbing).contains(from)
            else { return .notAllowed }
            let outcome = store.steal(from: from, to: robbing.by, in: game.index)
            if outcome == .done { stopRobber() }
            return outcome
        case nil: break
        }
        func party(_ seat: UInt8?) -> Party { seat.map { .player(seat: $0) } ?? .bank }
        let (by, with) = (party(q.by), party(q.with))
        let transfers =
            q.offer.gives.map { Transfer(from: by, to: with, resource: $0.resource, amount: $0.amount) }
                + q.offer.gets.map { Transfer(from: with, to: by, resource: $0.resource, amount: $0.amount) }
                + interests(q.offer, by: q.by, with: q.with).map {
                    Transfer(from: .player(seat: $0.seat), to: .bank, resource: 0, amount: $0.amount)
                }
        if transfers.count == 1, let why = q.fee?.reason ?? q.rent.map({ .rent(place: $0) }) {
            return store.pay(transfers[0], for: why, in: game.index)
        }
        return store.make(transfers, in: game.index)
    }

    /// The bank and who has no iPhone learn it on this one.
    private func tell(_ seat: UInt8?, _ id: UUID, _ outcome: Outcome) {
        if let link = link(seat) {
            link.wire.send(.result(id: id, outcome: outcome))
        } else {
            ended(id, outcome)
        }
    }

    private func withdraw(_ q: Question) {
        pending[q.id] = nil
        retract(q)
    }

    /// Takes the question off the screen where it waits.
    private func retract(_ q: Question) {
        if let other = link(q.with) {
            other.wire.send(.withdrawn(id: q.id))
        } else {
            unask(q.id)
        }
    }

    // MARK: Joining a game

    func look() {
        looking = true
        turnedDown = false
        browse()
    }

    /// The screen to join was closed.
    func stopLooking() {
        looking = false
        if joined == nil { hangUp() }
    }

    /// Goes to a game: with only one around, on its own.
    func join(_ game: Found) {
        guard joining != game.game else { return }
        line?.close()
        cutOff()
        let wire = Wire(to: game)
        line = wire
        joining = game.game
        wire.opened = { [weak self, weak wire] in
            if let self { wire?.send(.hello(phone: phone, back: joined != nil)) }
        }
        wire.got = { [weak self] in self?.got($0) }
        wire.closed = { [weak self] in self?.cut() }
        wire.start()
    }

    /// Asks to come in, where bringing it close does not work.
    func askToJoin() {
        turnedDown = false
        if line?.send(.knock) == true { door = .asked }
    }

    func sit(_ seat: UInt8) { line?.send(.sit(seat: seat)) }

    func leave() {
        withdraw()
        joined = nil
        defaults.removeObject(forKey: "joined")
        hangUp()
        keepScreenOn()
    }

    private func browse() {
        scout?.stop()
        found = []
        scout = Scout(
            denied: { [weak self] in self?.denied = $0 },
            found: { [weak self] in self?.saw($0) })
    }

    private func saw(_ games: [Found]) {
        found = games
        guard line == nil else { return }
        if let joined {
            if !joined.over, let mine = games.first(where: { $0.game == joined.id }) { join(mine) }
        } else if looking, games.count == 1 {
            join(games[0])
        }
    }

    private func hangUp() {
        scout?.stop()
        scout = nil
        found = []
        line?.close()
        line = nil
        cutOff()
    }

    /// The connection ended on its own: it is looked for again.
    private func cut() {
        line = nil
        cutOff()
        keepScreenOn()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            if self.awake && self.line == nil && (self.joined?.over == false || self.looking) { self.browse() }
        }
    }

    private func cutOff() {
        connected = false
        joining = nil
        offered = nil
        setup = nil
        closeDoor()
        if store.current == nil && joined != nil {
            // What is ready to be proposed goes on once it is back.
            for seat in feelers.keys { stopFeeler(seat) }
            forgetQuestions()
            loseProposal()
        }
    }

    private func closeDoor() {
        if door == .near || door == .asked { stopFeeler(0) }
        door = nil
    }

    private func got(_ message: Message) {
        switch message {
        case .refused:
            guard joined == nil else {
                // Out of the game it was in.
                leave()
                return
            }
            turnedDown = true
            line?.close()
            cut()
        case .door(let near):
            door = near && Self.measures ? .near : .asking
            if door == .near {
                startFeeler(0, asking: false)
                sendToken(0, reply: false)
            }
        case .setup(let game):
            joining = nil
            turnedDown = false
            closeDoor()
            setup = game
        case .game(let game):
            joining = nil
            turnedDown = false
            closeDoor()
            guard game.seat != nil else {
                // It has to say who it is, again if the seat was taken.
                offered = game
                return
            }
            offered = nil
            connected = true
            joined = game
            // Looking takes the radio from the connection.
            scout?.stop()
            scout = nil
            if game.over {
                // How it ended stays on screen.
                defaults.removeObject(forKey: "joined")
                hangUp()
            } else {
                save(game, "joined")
                feelWhoIsMissing()
            }
            keepScreenOn()
        case .asked(let q): ask(q)
        case .withdrawn(let id): unask(id)
        case .result(let id, let outcome): ended(id, outcome)
        case .token(let seat, let data, let reply): felt(seat, data, reply)
        case .hello, .knock, .sit, .ask, .withdraw, .answer, .act, .bid: break
        }
    }

    // MARK: Proposing and answering

    /// The seat of who proposes; none is the bank.
    func side(_ by: Pitch.Side) -> UInt8? {
        switch by {
        case .me: mySeat
        case .bank: nil
        case .seat(let seat): seat
        }
    }

    /// This iPhone decides for that player: its own, and on the one that
    /// keeps the game, those without an iPhone.
    func runs(_ seat: UInt8) -> Bool { seat == mySeat || (!isGuest && !here.contains(seat)) }

    /// To propose for that player.
    func by(_ seat: UInt8) -> Pitch.Side { seat == mySeat ? .me : .seat(seat) }

    func propose(_ pitch: Pitch, with seat: UInt8?) {
        stopFeeling()
        latest = pitch
        let q = Question(
            id: UUID(), by: side(pitch.by), with: seat, offer: pitch.offer, rent: pitch.rent, job: pitch.job,
            fee: pitch.fee)
        proposal = Proposal(id: q.id, with: seat, outcome: nil)
        if !isGuest {
            weigh(q)
        } else if line?.send(.ask(id: q.id, with: seat, offer: q.offer, rent: q.rent, job: q.job, fee: q.fee)) != true {
            proposal?.outcome = .lost
        }
    }

    /// Takes back what was proposed, if there is still no answer.
    func withdraw() {
        stopFeeling()
        if let proposal, proposal.outcome == nil {
            if isGuest {
                line?.send(.withdraw(id: proposal.id))
            } else if let q = pending[proposal.id] {
                withdraw(q)
            }
        }
        proposal = nil
        latest = nil
    }

    /// The same, unless another one took its place: a page may leave the
    /// screen once the next one is ready.
    func withdraw(_ pitch: Pitch) {
        if latest == pitch { withdraw() }
    }

    func answer(_ q: Question, _ yes: Bool) {
        unask(q.id)
        if isGuest {
            line?.send(.answer(id: q.id, yes: yes))
        } else if pending[q.id] != nil {
            settle(q, yes)
        }
    }

    private func ended(_ id: UUID, _ outcome: Outcome) {
        if proposal?.id == id {
            proposal?.outcome = outcome
        } else {
            complain(outcome)
        }
    }

    private func complain(_ outcome: Outcome) {
        switch outcome {
        case .notEnough: store.error = Store.text(for: ShelfError.NotEnough)
        case .notAllowed: store.error = Store.text(for: ShelfError.NotAllowed)
        case .done, .declined, .crossed, .lost: break
        }
    }

    private func loseProposal() {
        if proposal != nil && proposal?.outcome == nil { proposal?.outcome = .lost }
    }

    private func ask(_ q: Question) {
        waiting.append(q)
        showNext()
    }

    private func unask(_ id: UUID) {
        waiting.removeAll { $0.id == id }
        guard question?.id == id else { return }
        question = nil
        // Once the alert is gone: SwiftUI does not show another over it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.showNext() }
    }

    private func showNext() {
        if question == nil { question = waiting.first }
    }

    private func forgetQuestions() {
        waiting = []
        question = nil
    }

    // MARK: The board

    /// What this iPhone's player does, or one who has none.
    func act(_ act: Act, for seat: UInt8) {
        if isGuest {
            line?.send(.act(id: UUID(), act: act))
        } else {
            complain(perform(act, seat))
        }
    }

    // On the iPhone that keeps the game.
    private func perform(_ act: Act, _ seat: UInt8) -> Outcome {
        guard let game = store.current else { return .lost }
        switch act {
        case .work(let place, let work):
            let deeds = estate?.deeds ?? []
            guard deeds.indices.contains(Int(place)), deeds[Int(place)].owner == seat else { return .notAllowed }
            return store.work(work, on: place, in: game.index)
        case .houses(let place, let houses):
            let deeds = estate?.deeds ?? []
            guard deeds.indices.contains(Int(place)), deeds[Int(place)].owner == seat else { return .notAllowed }
            return store.build(houses, on: place, in: game.index)
        case .step(let step):
            return StepKind.paid.contains(step) ? .notAllowed : store.step(step, by: seat, in: game.index)
        case .robber(let knight):
            guard robbing == nil, let villages else { return .notAllowed }
            if knight && villages[Int(seat)].cards > 0 { _ = store.step(.play, by: seat, in: game.index) }
            robbing = Robber(
                by: seat,
                owes: villages.indices.map { i in
                    let cards = has(UInt8(i)).reduce(0, +)
                    return !knight && cards > 7 ? cards / 2 : 0
                })
            broadcast()
            return .done
        case .discard(let amounts):
            guard game.kind == .resources, let owes = robbing?.owes[Int(seat)], owes > 0,
                  amounts.reduce(0, { $0 + UInt64($1.amount) }) == UInt64(owes)
            else { return .notAllowed }
            let outcome = store.make(
                amounts.map { Transfer(from: .player(seat: seat), to: .bank, resource: $0.resource, amount: $0.amount) },
                in: game.index)
            if outcome == .done {
                robbing?.owes[Int(seat)] = 0
                broadcast()
            }
            return outcome
        case .nobody:
            guard let robbing, robbing.by == seat, robbing.paid else { return .notAllowed }
            stopRobber()
            return .done
        case .bankrupt(let to):
            let outcome = store.bankrupt(seat, to: to.map { .player(seat: $0) } ?? .bank, in: game.index)
            // The bid of who is out does not count.
            if outcome == .done, let sale = bidding, sale.by == seat { startAuction(sale.place) }
            return outcome
        }
    }

    func stopRobber() {
        robbing = nil
        broadcast()
    }

    func startAuction(_ place: UInt8) {
        bidding = Auction(place: place)
        broadcast()
    }

    func stopAuction() {
        bidding = nil
        broadcast()
    }

    /// To the highest bid.
    func sell() {
        guard let sale = bidding, let by = sale.by, let game = store.current else { return }
        let winner = Party.player(seat: by)
        complain(store.make(
            [
                Transfer(from: winner, to: .bank, resource: 0, amount: sale.amount),
                Transfer(from: .bank, to: winner, resource: Thing.place(sale.place), amount: 1),
            ], in: game.index))
    }

    /// A bid of this iPhone's player, or of one who has none.
    func bid(_ amount: UInt32, for seat: UInt8) {
        if isGuest {
            line?.send(.bid(amount: amount))
        } else {
            bid(amount, seat)
        }
    }

    /// If two bid the same at once, the first one counts.
    private func bid(_ amount: UInt32, _ seat: UInt8) {
        guard let now = bidding, amount > now.amount, amount <= money(seat) else { return }
        bidding = Auction(place: now.place, amount: amount, by: seat)
        broadcast()
    }

    // MARK: Bringing the iPhones close

    /// Proposes it to the first iPhone brought close.
    func feel(_ pitch: Pitch) {
        guard ready != pitch else { return }
        if let ready, ready.to == pitch.to, ready.by == pitch.by, proposal == nil {
            // Another amount: it goes on measuring, from the start.
            self.ready = pitch
            latest = pitch
            for feeler in feelers.values { feeler.streak = 0 }
            return
        }
        withdraw()
        ready = pitch
        latest = pitch
        feelWhoIsMissing()
    }

    func stopFeeling() {
        ready = nil
        for (seat, feeler) in feelers where feeler.asking {
            if feeler.asked {
                // The other one still waits.
                feeler.asking = false
            } else {
                stopFeeler(seat)
            }
        }
    }

    /// Every iPhone it can be for, also the ones that connect while it waits.
    private func feelWhoIsMissing() {
        let here = here
        for seat in feelers.keys where !here.contains(seat) { stopFeeler(seat) }
        guard let ready, canFeel(ready.to) else { return }
        for seat in here where fits(seat, ready.to) {
            if let feeler = feelers[seat] {
                if feeler.asking { continue }
                feeler.asking = true
            } else {
                startFeeler(seat, asking: true)
            }
            sendToken(seat, reply: false)
        }
    }

    private func stopFeeler(_ seat: UInt8) {
        feelers.removeValue(forKey: seat)?.session.invalidate()
    }

    private func startFeeler(_ seat: UInt8, asking: Bool) {
        feelers[seat]?.session.invalidate()
        let feeler = Feeler(asking: asking)
        feeler.session.delegate = self
        feelers[seat] = feeler
    }

    private func sendToken(_ seat: UInt8, reply: Bool) {
        guard let session = feelers[seat]?.session, let data = Self.data(session) else { return }
        if store.current == nil {
            line?.send(.token(seat: seat, data: data, reply: reply))
        } else {
            link(seat)?.wire.send(.token(seat: 0, data: data, reply: reply))
        }
    }

    private static func data(_ session: NISession) -> Data? {
        session.discoveryToken.flatMap {
            try? NSKeyedArchiver.archivedData(withRootObject: $0, requiringSecureCoding: true)
        }
    }

    private static func token(_ data: Data) -> NIDiscoveryToken? {
        try? NSKeyedUnarchiver.unarchivedObject(ofClass: NIDiscoveryToken.self, from: data)
    }

    /// The other iPhone's token: with it, each one measures the other.
    private func felt(_ seat: UInt8, _ data: Data, _ reply: Bool) {
        guard Self.measures, let token = Self.token(data) else { return }
        if !reply {
            // Its earlier wait, if any, is over: that one has a new session.
            if feelers[seat]?.asking != true { startFeeler(seat, asking: false) }
            feelers[seat]?.asked = true
            sendToken(seat, reply: true)
        }
        guard let feeler = feelers[seat], feeler.peer != token else { return }
        feeler.peer = token
        feeler.session.run(NINearbyPeerConfiguration(peerToken: token))
    }

    private func measured(_ session: NISession, _ distance: Float) {
        let outside = links.first { $0.feeler?.session === session }
        guard let feeler = outside?.feeler ?? feelers.values.first(where: { $0.session === session }) else { return }
        feeler.streak = distance < Self.close ? feeler.streak + 1 : 0
        guard feeler.streak >= Self.steady else { return }
        if let link = outside, let phone = link.outside {
            letIn(link, phone)
            return
        }
        guard let pitch = ready,
              let seat = feelers.first(where: { $0.value.session === session && $0.value.asking })?.key
        else { return }
        propose(pitch, with: pitch.to == .bank ? nil : seat)
    }

    /// The other iPhone stopped measuring, or went out of reach.
    private func lost(_ session: NISession, ended: Bool) {
        if let feeler = links.lazy.compactMap(\.feeler).first(where: { $0.session === session }) {
            if !ended, let peer = feeler.peer { session.run(NINearbyPeerConfiguration(peerToken: peer)) }
            return
        }
        guard let (seat, feeler) = feelers.first(where: { $0.value.session === session }) else { return }
        if !ended {
            if let configuration = session.configuration { session.run(configuration) }
        } else {
            let asking = feeler.asking
            stopFeeler(seat)
            if asking { feelWhoIsMissing() }
        }
    }

    // MARK: Saving

    private func saved<T: Decodable>(_ key: String) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }
}

/// Its sessions call on the main queue already.
extension Tabletop: NISessionDelegate {
    func session(_ session: NISession, didUpdate nearbyObjects: [NINearbyObject]) {
        if let distance = nearbyObjects.first?.distance { measured(session, distance) }
    }

    func session(_ session: NISession, didRemove nearbyObjects: [NINearbyObject], reason: NINearbyObject.RemovalReason) {
        lost(session, ended: reason == .peerEnded)
    }

    /// Back from a pause of the system's: it goes on measuring.
    func sessionSuspensionEnded(_ session: NISession) {
        if let configuration = session.configuration { session.run(configuration) }
    }
}
