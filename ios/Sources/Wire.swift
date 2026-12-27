import CryptoKit
import Foundation
import Network

/// How the iPhones reach each other: straight from one to the other, as
/// AirDrop does, with no network and no internet (Network framework).
/// Everything calls back on the main queue.
enum Radio {
    /// Also in Info.plist (NSBonjourServices).
    static let service = "_igra._tcp"
    /// Goes up when the messages change: other versions are not listed.
    static let version = "7"

    static var parameters: NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        // An iPhone that goes away without a word is noticed in seconds.
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 3
        tcp.keepaliveInterval = 2
        tcp.keepaliveCount = 3
        let parameters = NWParameters(tls: nil, tcp: tcp)
        parameters.includePeerToPeer = true
        return parameters
    }

    /// The user said no to the Local Network permission.
    static func isDenied(_ error: NWError) -> Bool {
        // kDNSServiceErr_PolicyDenied
        if case .dns(let code) = error { return code == -65570 }
        return false
    }
}

/// A game found nearby.
struct Found: Identifiable {
    let id: NWEndpoint
    /// When it started: enough to know it again.
    let game: Int64
    let kind: GameKind
}

extension GameKind {
    /// What the iPhones call it to each other.
    fileprivate var word: String {
        switch self {
        case .money: "money"
        case .resources: "resources"
        case .detective: "detective"
        }
    }
}

/// Lets other iPhones find a game and open a wire to this one.
final class Beacon {
    private var listener: NWListener?

    init(game: Int64, kind: GameKind, denied: @escaping (Bool) -> Void, arrived: @escaping (Wire) -> Void) {
        listener = try? NWListener(using: Radio.parameters)
        listener?.service = NWListener.Service(
            name: UUID().uuidString, type: Radio.service,
            txtRecord: NWTXTRecord(["v": Radio.version, "game": String(game), "kind": kind.word]))
        listener?.newConnectionHandler = { arrived(Wire($0)) }
        listener?.stateUpdateHandler = { state in
            switch state {
            case .waiting(let error), .failed(let error): denied(Radio.isDenied(error))
            case .ready: denied(false)
            default: break
            }
        }
        listener?.start(queue: .main)
    }

    func stop() {
        listener?.newConnectionHandler = nil
        listener?.stateUpdateHandler = nil
        listener?.cancel()
        listener = nil
    }
}

/// Finds the games nearby.
final class Scout {
    private let browser = NWBrowser(for: .bonjourWithTXTRecord(type: Radio.service, domain: nil), using: Radio.parameters)

    init(denied: @escaping (Bool) -> Void, found: @escaping ([Found]) -> Void) {
        browser.browseResultsChangedHandler = { results, _ in
            found(results.compactMap(Self.read).sorted { $0.game < $1.game })
        }
        browser.stateUpdateHandler = { state in
            switch state {
            case .waiting(let error), .failed(let error): denied(Radio.isDenied(error))
            case .ready: denied(false)
            default: break
            }
        }
        browser.start(queue: .main)
    }

    func stop() {
        browser.browseResultsChangedHandler = nil
        browser.stateUpdateHandler = nil
        browser.cancel()
    }

    private static func read(_ result: NWBrowser.Result) -> Found? {
        guard case .bonjour(let record) = result.metadata, record["v"] == Radio.version,
              let game = record["game"].flatMap({ Int64($0) }),
              let kind = GameKind.all.first(where: { $0.word == record["kind"] })
        else { return nil }
        return Found(id: result.endpoint, game: game, kind: kind)
    }
}

/// A connection with another iPhone. Each one sends first a key made for it,
/// and with both everything else goes encrypted. What is sent is its size
/// (4 bytes) and its bytes.
final class Wire {
    var opened: (() -> Void)?
    var got: ((Message) -> Void)?
    /// Said once, and not after `close`.
    var closed: (() -> Void)?

    private let connection: NWConnection
    private let secret = Curve25519.KeyAgreement.PrivateKey()
    private var key: SymmetricKey?
    /// Nothing sent between iPhones is near this.
    private static let most = 1 << 20

    init(_ connection: NWConnection) { self.connection = connection }

    convenience init(to game: Found) {
        self.init(NWConnection(to: game.id, using: Radio.parameters))
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                write(secret.publicKey.rawRepresentation)
                read()
            case .failed, .cancelled: end()
            default: break
            }
        }
        connection.start(queue: .main)
        // Out of reach before it opened.
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
            if let self, key == nil { end() }
        }
    }

    /// False if it is not open.
    @discardableResult
    func send(_ message: Message) -> Bool {
        guard let key, let plain = try? JSONEncoder().encode(message),
              let box = try? ChaChaPoly.seal(plain, using: key)
        else { return false }
        write(box.combined)
        return true
    }

    func close() {
        closed = nil
        end()
    }

    private func end() {
        connection.stateUpdateHandler = nil
        connection.cancel()
        key = nil
        opened = nil
        got = nil
        let closed = closed
        self.closed = nil
        closed?()
    }

    private func write(_ data: Data) {
        let size = withUnsafeBytes(of: UInt32(data.count).bigEndian) { Data($0) }
        connection.send(content: size + data, completion: .contentProcessed { _ in })
    }

    private func read() {
        take(4) { [weak self] head in
            let size = head.reduce(0) { $0 << 8 | Int($1) }
            guard let self, (1...Self.most).contains(size) else {
                self?.end()
                return
            }
            take(size) { [weak self] data in
                guard let self else { return }
                if arrived(data) { read() } else { end() }
            }
        }
    }

    private func take(_ count: Int, _ then: @escaping (Data) -> Void) {
        connection.receive(minimumIncompleteLength: count, maximumLength: count) { [weak self] data, _, _, _ in
            if let data, data.count == count { then(data) } else { self?.end() }
        }
    }

    private func arrived(_ data: Data) -> Bool {
        if let key {
            guard let box = try? ChaChaPoly.SealedBox(combined: data), let plain = try? ChaChaPoly.open(box, using: key)
            else { return false }
            if let message = try? JSONDecoder().decode(Message.self, from: plain) { got?(message) }
            return true
        }
        guard let theirs = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: data),
              let shared = try? secret.sharedSecretFromKeyAgreement(with: theirs)
        else { return false }
        key = shared.hkdfDerivedSymmetricKey(
            using: SHA256.self, salt: Data(), sharedInfo: Data(Radio.service.utf8), outputByteCount: 32)
        opened?()
        return true
    }
}
