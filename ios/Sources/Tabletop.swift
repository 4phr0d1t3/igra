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

/// What an owner does with a place, and the bank pays or charges.
struct Job: Codable, Hashable {
    var place: UInt8
    var work: WorkKind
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
    case step(StepKind)
    /// From the bank, with the dice.
    case take([Offer.Amount])
    /// `rate` of one for one of the other, with the bank.
    case swap(give: UInt8, get: UInt8, rate: UInt32)
    /// Moves the robber, with a 7 or with a knight.
    case robber(knight: Bool)
    case discard([Offer.Amount])
    /// One card, by chance.
    case steal(from: UInt8?)
    /// No seat is the bank.
    case bankrupt(to: UInt8?)
}

/// The robber on its way, in a game of resources.
struct Robber: Codable, Equatable {
    /// Who moves it.
    var by: UInt8
    /// By seat, how many each one still has to give back.
    var owes: [UInt32]
}

/// A game kept on another iPhone, as the ones connected to it see it.
struct SharedGame: Codable, Equatable {
    /// When it started: enough to know it again.
    var id: Int64
    var name: String
    var resources: Bool
    var players: [String]
    /// By seat and then by resource.
    var has: [[UInt32]]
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

/// What the iPhones tell each other. The one that keeps the game is the
/// bank: the others talk only to it, and only it changes anything.
enum Message: Codable {
    // From the bank.
    case refused
    case game(SharedGame)
    case asked(Question)
    case withdrawn(id: UUID)
    case result(id: UUID, outcome: Outcome)
    // To the bank. It knows whose iPhone sent them.
    /// Tells this iPhone apart, now and the next time it connects.
    case hello(phone: String)
    case sit(seat: UInt8)
    case ask(id: UUID, with: UInt8?, offer: Offer, rent: UInt8?, job: Job?)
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
///
/// Everything here runs on the main queue. iOS closes the connections when
/// the app leaves the screen: `pause` and `wake` do it in order, and each
/// iPhone finds its game and its seat again on its own.
@Observable
final class Tabletop: NSObject {
    /// Meters. Before touching: iOS uses the touch itself for NameDrop.
    private static let close: Float = 0.15

    /// What this iPhone proposed, and how it ended.
    struct Proposal {
        let id: UUID
        let with: UInt8?
        var outcome: Outcome?
    }

    /// An iPhone connected to this one, which keeps the game.
    private final class Link {
        let wire: Wire
        /// Known once it said hello and was let in.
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
    /// New iPhones can come in; the ones that already did, always.
    var inviting = false
    /// The seats of the iPhones connected to this one.
    private var guests: [UInt8] = []
    private var bidding: Auction?
    private var robbing: Robber?
    @ObservationIgnored private var links: [Link] = []
    @ObservationIgnored private var seats: [String: UInt8] = [:]
    @ObservationIgnored private var pending: [UUID: Question] = [:]
    @ObservationIgnored private var beacon: Beacon?

    // The others.
    /// The game this iPhone is in; the last known of it while it reconnects.
    private(set) var joined: SharedGame?
    /// The game it reached, without having said who it is.
    private(set) var offered: SharedGame?
    private(set) var connected = false
    private(set) var found: [Found] = []
    private(set) var joining: Int64?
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
    @ObservationIgnored private var latest: Pitch?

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
    var mySeat: UInt8 { isGuest ? joined?.seat ?? 0 : 0 }
    var resources: Bool { isGuest ? joined?.resources == true : store.current?.kind == .resources }
    var estate: EstateInfo? { isGuest ? joined?.estate : store.current.flatMap { store.estate($0.index) } }
    var placeNames: [String] { isGuest ? joined?.placeNames ?? [] : store.placeNames }
    var auction: Auction? { isGuest ? joined?.auction : bidding }
    var villages: [VillageInfo]? { isGuest ? joined?.villages : store.current.flatMap { store.villages($0.index) } }
    var robber: Robber? { isGuest ? joined?.robber : robbing }
    /// The seats of who is bankrupt.
    var out: [UInt8] {
        isGuest ? joined?.out ?? [] : store.current.map { Array(store.board($0.index).out) } ?? []
    }
    /// The seats still in the game.
    var playing: [UInt8] {
        let out = out
        return players.indices.map { UInt8($0) }.filter { !out.contains($0) }
    }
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

    func money(_ seat: UInt8) -> UInt32 { has(seat).first ?? 0 }

    /// The seats with an iPhone connected, this one's among them.
    var here: [UInt8] {
        if isGuest { return connected ? joined?.here ?? [] : [] }
        return [0] + guests
    }

    /// It can tell which iPhone is brought close, and there is one for `to`.
    func canFeel(_ to: Pitch.Target) -> Bool {
        NISession.deviceCapabilities.supportsPreciseDistanceMeasurement && here.contains { fits($0, to) }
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
        if let game = store.current {
            if let old: Hosted = saved("hosted"), old.game == game.started {
                host(game)
            }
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

    /// Lets other iPhones find this game.
    func host(_ game: GameInfo) {
        guard hosting != game.started else { return }
        dropGuests()
        hosting = game.started
        let old: Hosted? = saved("hosted")
        seats = old?.game == game.started ? old?.seats ?? [:] : [:]
        saveHosted()
        beacon = Beacon(
            game: game.started, name: game.name,
            denied: { [weak self] in self?.denied = $0 },
            arrived: { [weak self] in self?.arrived($0) })
    }

    func stopHosting() {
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
        for link in old { link.wire.close() }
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
        guard let hosting else { return }
        guard let game = kept else {
            stopHosting()
            return
        }
        let now = links.compactMap(\.seat).sorted()
        if guests != now { guests = now }
        for link in links where link.phone != nil { link.wire.send(.game(shared(game, link.seat))) }
        feelWhoIsMissing()
        if game.finished {
            // Once they know it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                if self.hosting == hosting && self.kept?.finished != false { self.stopHosting() }
            }
        }
    }

    private func shared(_ game: GameInfo, _ seat: UInt8?) -> SharedGame {
        SharedGame(
            id: game.started, name: game.name, resources: game.kind == .resources, players: game.players,
            has: store.board(game.index).has, estate: store.estate(game.index),
            placeNames: game.board ? store.placeNames : [], auction: bidding,
            villages: store.villages(game.index), robber: robbing, out: Array(store.board(game.index).out),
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

    private func letIn(_ link: Link, _ phone: String) {
        guard link.phone == nil else { return }
        guard inviting || seats[phone] != nil else {
            link.wire.send(.refused)
            return
        }
        // The same iPhone, back before its old connection was given up.
        for old in links where old.phone == phone {
            old.wire.close()
            drop(old)
        }
        link.phone = phone
        // Unless someone else sat there meanwhile.
        if self.link(seats[phone]) == nil { link.seat = seats[phone] }
        broadcast()
        keepScreenOn()
    }

    private func drop(_ link: Link) {
        links.removeAll { $0 === link }
        guard let seat = link.seat else { return }
        for q in pending.values {
            if q.by == seat {
                withdraw(q)
            } else if q.with == seat {
                pending[q.id] = nil
                tell(q.by, q.id, .lost)
            }
        }
    }

    private func got(_ message: Message, _ link: Link) {
        if case .hello(let phone) = message {
            letIn(link, phone)
            return
        }
        guard link.phone != nil else { return }
        if case .sit(let seat) = message {
            take(seat, link)
            return
        }
        guard let by = link.seat else { return }
        switch message {
        case .ask(let id, let with, let offer, let rent, let job):
            weigh(Question(id: id, by: by, with: with, offer: offer, rent: rent, job: job))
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
        case .refused, .game, .asked, .withdrawn, .result, .hello, .sit: break
        }
    }

    private func take(_ seat: UInt8, _ link: Link) {
        guard let game = kept, let phone = link.phone else { return }
        if seat > 0, Int(seat) < game.players.count, self.link(seat) == nil {
            seats = seats.filter { $0.value != seat }
            seats[phone] = seat
            link.seat = seat
            saveHosted()
        }
        // If it was taken, they choose again.
        broadcast()
    }

    /// Asks whoever has to say yes: the other side, or this iPhone for the
    /// bank and for who has no iPhone.
    private func weigh(_ q: Question) {
        guard !q.offer.isEmpty, q.with != q.by else {
            tell(q.by, q.id, .lost)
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
            let outcome = make(other)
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
        if let job = q.job {
            guard let by = q.by, q.with == nil else { return .notAllowed }
            return perform(.work(place: job.place, work: job.work), by)
        }
        func party(_ seat: UInt8?) -> Party { seat.map { .player(seat: $0) } ?? .bank }
        let (by, with) = (party(q.by), party(q.with))
        return store.make(
            q.offer.gives.map { Transfer(from: by, to: with, resource: $0.resource, amount: $0.amount) }
                + q.offer.gets.map { Transfer(from: with, to: by, resource: $0.resource, amount: $0.amount) },
            in: game.index)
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

    func join(_ game: Found) {
        guard line == nil else { return }
        let wire = Wire(to: game)
        line = wire
        joining = game.game
        turnedDown = false
        wire.opened = { [weak self, weak wire] in
            if let self { wire?.send(.hello(phone: phone)) }
        }
        wire.got = { [weak self] in self?.got($0) }
        wire.closed = { [weak self] in self?.cut() }
        wire.start()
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
        guard let joined, !joined.over, line == nil, let mine = games.first(where: { $0.game == joined.id })
        else { return }
        join(mine)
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
        turnedDown = offered == nil && !connected && looking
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
        if store.current == nil && joined != nil {
            // What is ready to be proposed goes on once it is back.
            for seat in feelers.keys { stopFeeler(seat) }
            forgetQuestions()
            loseProposal()
        }
    }

    private func got(_ message: Message) {
        switch message {
        case .refused:
            line?.close()
            cut()
        case .game(let game):
            joining = nil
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
        case .hello, .sit, .ask, .withdraw, .answer, .act, .bid: break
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

    func propose(_ pitch: Pitch, with seat: UInt8?) {
        stopFeeling()
        latest = pitch
        let q = Question(
            id: UUID(), by: side(pitch.by), with: seat, offer: pitch.offer, rent: pitch.rent, job: pitch.job)
        proposal = Proposal(id: q.id, with: seat, outcome: nil)
        if !isGuest {
            weigh(q)
        } else if line?.send(.ask(id: q.id, with: seat, offer: q.offer, rent: q.rent, job: q.job)) != true {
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
        let me = Party.player(seat: seat)
        func pay(_ from: Party, _ to: Party, _ amounts: [Offer.Amount]) -> Outcome {
            guard game.kind == .resources, !amounts.isEmpty else { return .notAllowed }
            return store.make(
                amounts.map { Transfer(from: from, to: to, resource: $0.resource, amount: $0.amount) }, in: game.index)
        }
        switch act {
        case .work(let place, let work):
            let deeds = estate?.deeds ?? []
            guard deeds.indices.contains(Int(place)), deeds[Int(place)].owner == seat else { return .notAllowed }
            return store.work(work, on: place, in: game.index)
        case .step(let step): return store.step(step, by: seat, in: game.index)
        case .take(let amounts): return pay(.bank, me, amounts)
        case .swap(let give, let get, let rate):
            guard game.kind == .resources, (2...4).contains(rate), give != get else { return .notAllowed }
            return store.make(
                [
                    Transfer(from: me, to: .bank, resource: give, amount: rate),
                    Transfer(from: .bank, to: me, resource: get, amount: 1),
                ], in: game.index)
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
            guard let owes = robbing?.owes[Int(seat)], owes > 0,
                  amounts.reduce(0, { $0 + UInt64($1.amount) }) == UInt64(owes)
            else { return .notAllowed }
            let outcome = pay(me, .bank, amounts)
            if outcome == .done {
                robbing?.owes[Int(seat)] = 0
                broadcast()
            }
            return outcome
        case .steal(let victim):
            guard let robbing, robbing.by == seat, victim != seat, robbing.owes.allSatisfy({ $0 == 0 })
            else { return .notAllowed }
            var outcome = Outcome.done
            if let victim {
                let cards = has(victim).enumerated().flatMap { Array(repeating: UInt8($0.offset), count: Int($0.element)) }
                guard let card = cards.randomElement() else { return .notEnough }
                outcome = pay(.player(seat: victim), me, [Offer.Amount(resource: card, amount: 1)])
            }
            stopRobber()
            return outcome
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
        guard let token = feelers[seat]?.session.discoveryToken,
              let data = try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true)
        else { return }
        if isGuest {
            line?.send(.token(seat: seat, data: data, reply: reply))
        } else {
            link(seat)?.wire.send(.token(seat: 0, data: data, reply: reply))
        }
    }

    /// The other iPhone's token: with it, each one measures the other.
    private func felt(_ seat: UInt8, _ data: Data, _ reply: Bool) {
        guard NISession.deviceCapabilities.supportsPreciseDistanceMeasurement,
              let token = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NIDiscoveryToken.self, from: data)
        else { return }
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
        guard distance < Self.close, let pitch = ready,
              let seat = feelers.first(where: { $0.value.session === session && $0.value.asking })?.key
        else { return }
        propose(pitch, with: pitch.to == .bank ? nil : seat)
    }

    /// The other iPhone stopped measuring, or went out of reach.
    private func lost(_ session: NISession, ended: Bool) {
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
