import Foundation
import CryptoKit
import Network

// Capture directe v1. Aucun droit de lecture/écriture de la bibliothèque distante.
// Le protocole est distinct de celui du partage PC.
enum DirectCaptureError: LocalizedError {
    case invalid, disconnected, refused, destination, storage, full, timeout, unsaved, declined, gone
    var errorDescription: String? {
        switch self {
        case .invalid: return "Message ou photo invalide."
        case .disconnected: return "Connexion interrompue."
        case .refused: return "Jumelage refusé ou incompatible."
        case .destination: return "Le carnet de destination a changé."
        case .unsaved: return "La dernière photo n'est pas encore enregistrée sur l'iPhone : réessaie ou abandonne-la avant de changer de carnet."
        case .declined: return "Carnet non choisi · touche Reconnecter pour le proposer à nouveau."
        case .gone: return "Carnet supprimé sur l'iPad · photos conservées sur l'iPhone."
        case .storage: return "Enregistrement non confirmé."
        case .full: return "File d'attente pleine : reconnecte l'iPad avant de continuer."
        case .timeout: return "Délai de connexion dépassé."
        }
    }
}

/// RG-158 : la clé durable ne sert que si les deux appareils l'ont encore. Si l'un
/// des deux a oublié le jumelage, les deux refont un jumelage avec comparaison du
/// code (même sécurité qu'un premier jumelage) au lieu d'un refus définitif.
enum DirectCapturePairingPolicy {
    static func usesStoredKey(local: Bool, remote: Bool?) -> Bool { local && remote == true }
}

/// L'ancien canal ne peut être remplacé que par le même appareil
/// muni de sa clé de jumelage ; la promotion suit la confirmation chiffrée.
enum DirectCaptureReconnectPolicy {
    static func canReplace(previous: UUID?, candidate: UUID, trusted: Bool, confirmed: Bool) -> Bool {
        previous == candidate && trusted && confirmed
    }
}

struct DirectCaptureTarget: Codable, Equatable, Hashable, Sendable {
    let device: UUID
    let notebook: UUID
    let title: String
    func sameDestination(as other: Self) -> Bool { device == other.device && notebook == other.notebook }
}

/// Compare-and-swap : UUID logique de la diapo + média qu'on améliore.
/// L'UUID du paquet reste distinct et immuable (outbox/ACK inchangés).
struct CourseCaptureRevision: Codable, Equatable, Sendable {
    let logicalID: UUID
    let baseMediaID: UUID
    var combineVisibleRegions: Bool? = nil
    func valid(packetID: UUID) -> Bool { packetID != logicalID && packetID != baseMediaID }
}

struct DirectCapturePhoto: Codable, Sendable {
    static let maximumBytes = 32 * 1024 * 1024
    let id: UUID
    let notebook: UUID
    let autoCrop: Bool
    let data: Data
    let digest: Data
    let chosen: Quad?
    let captureWarning: String?
    let revision: CourseCaptureRevision?

    init(id: UUID = UUID(), notebook: UUID, autoCrop: Bool, data: Data,
         chosen: Quad? = nil, captureWarning: String? = nil, revision: CourseCaptureRevision? = nil) throws {
        guard !data.isEmpty, data.count <= Self.maximumBytes else { throw DirectCaptureError.invalid }
        self.id = id; self.notebook = notebook; self.autoCrop = autoCrop
        self.data = data; digest = ShareCrypto.sha256(data)
        self.chosen = chosen; self.captureWarning = captureWarning; self.revision = revision
    }

    var receiptDigest: Data {
        guard let revision else { return digest }
        let base = ShareCrypto.sha256(digest, Data(revision.logicalID.uuidString.utf8), Data(revision.baseMediaID.uuidString.utf8))
        return revision.combineVisibleRegions == true ? ShareCrypto.sha256(base, Data("course-fusion-v1".utf8)) : base
    }

    func valid(for notebook: UUID) -> Bool {
        self.notebook == notebook && !data.isEmpty && data.count <= Self.maximumBytes &&
        ShareCrypto.same(digest, ShareCrypto.sha256(data)) &&
        (chosen.map { CropHandleGeometry.valid($0.points) } ?? true) && (captureWarning?.count ?? 0) <= 500 && (revision?.valid(packetID: id) ?? true)
    }
}

/// File durable, strictement séparée par destination ; aucun transfert vers un autre carnet.
/// Un fichier atomique contient la photo originale et ses métadonnées.
struct DirectCaptureOutbox: Sendable {
    let root: URL
    static let maxBytes = 512 * 1024 * 1024
    static let maxCount = 500
    private func folder(_ target: DirectCaptureTarget) -> URL {
        root.appendingPathComponent(target.device.uuidString, isDirectory: true)
            .appendingPathComponent(target.notebook.uuidString, isDirectory: true)
    }
    func pending(_ target: DirectCaptureTarget) throws -> [URL] {
        let dir = folder(target)
        guard FileManager.default.fileExists(atPath: dir.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "photo" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
    func append(_ photo: DirectCapturePhoto, to target: DirectCaptureTarget) throws {
        guard photo.valid(for: target.notebook) else { throw DirectCaptureError.invalid }
        let fm = FileManager.default
        let dir = folder(target)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if let existing = try pending(target).first(where: { $0.lastPathComponent.hasSuffix("-" + photo.id.uuidString + ".photo") }) {
            guard ShareCrypto.same(try read(existing, target: target).receiptDigest, photo.receiptDigest) else { throw DirectCaptureError.invalid }
            return
        }
        guard let all = fm.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey]) else { throw DirectCaptureError.storage }
        var bytes = 0, count = 0
        while let url = all.nextObject() as? URL {
            guard url.pathExtension == "photo" else { continue }
            bytes += (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
            count += 1
        }
        guard count < Self.maxCount, bytes + photo.data.count + 4096 <= Self.maxBytes else { throw DirectCaptureError.full }
        let previous = try pending(target)
        let last = previous.last.flatMap { Int64($0.lastPathComponent.prefix(20)) } ?? 0
        let sequence = max(last + 1, Int64(Date().timeIntervalSince1970 * 1_000_000))
        let name = String(format: "%020lld", sequence) + "-" + photo.id.uuidString + ".photo"
        let encoder = PropertyListEncoder(); encoder.outputFormat = .binary
        try encoder.encode(photo).write(to: dir.appendingPathComponent(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    func read(_ url: URL, target: DirectCaptureTarget) throws -> DirectCapturePhoto {
        guard url.deletingLastPathComponent().standardizedFileURL.path == folder(target).standardizedFileURL.path else { throw DirectCaptureError.destination }
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size > 0, size <= DirectCapturePhoto.maximumBytes + 65536 else { throw DirectCaptureError.invalid }
        let photo = try PropertyListDecoder().decode(DirectCapturePhoto.self, from: Data(contentsOf: url))
        guard photo.valid(for: target.notebook) else { throw DirectCaptureError.invalid }
        return photo
    }
    func acknowledge(_ url: URL, id: UUID, target: DirectCaptureTarget) throws {
        guard try read(url, target: target).id == id else { throw DirectCaptureError.invalid }
        try FileManager.default.removeItem(at: url)
    }

    /// RG-158 : files non vides (appareil, carnet, nombre de photos), une par destination.
    struct Queue: Equatable, Sendable {
        let device: UUID
        let notebook: UUID
        let count: Int
    }
    func queues() throws -> [Queue] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: root.path) else { return [] }
        var result: [Queue] = []
        for deviceURL in try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
            guard let device = UUID(uuidString: deviceURL.lastPathComponent) else { continue }
            for notebookURL in (try? fm.contentsOfDirectory(at: deviceURL, includingPropertiesForKeys: nil)) ?? [] {
                guard let notebook = UUID(uuidString: notebookURL.lastPathComponent) else { continue }
                let count = try pending(DirectCaptureTarget(device: device, notebook: notebook, title: "")).count
                if count > 0 { result.append(Queue(device: device, notebook: notebook, count: count)) }
            }
        }
        return result.sorted { ($0.device.uuidString, $0.notebook.uuidString) < ($1.device.uuidString, $1.notebook.uuidString) }
    }

    /// Choix explicite de l'utilisateur : les photos en attente rejoignent un autre carnet,
    /// dans leur ordre. Chaque photo est d'abord écrite dans la nouvelle file, puis retirée
    /// de l'ancienne : une interruption ne perd rien (au pire, une photo dans les deux files).
    @discardableResult
    func move(from source: DirectCaptureTarget, to destination: DirectCaptureTarget) throws -> Int {
        guard !source.sameDestination(as: destination) else { return 0 }
        var moved = 0
        for url in try pending(source) {
            let photo = try read(url, target: source)
            let copy = try DirectCapturePhoto(id: photo.id, notebook: destination.notebook, autoCrop: photo.autoCrop,
                                              data: photo.data, chosen: photo.chosen,
                                              captureWarning: photo.captureWarning, revision: photo.revision)
            try append(copy, to: destination)
            try FileManager.default.removeItem(at: url)
            moved += 1
        }
        return moved
    }

    /// RG-169 : « Garder dans Fichiers » : chaque photo est copiée telle quelle
    /// (octets d'origine) dans `folder`, puis retirée de la file seulement après
    /// écriture. Une reprise après interruption retrouve le fichier déjà copié
    /// (même contenu) ; un fichier différent du même nom n'est jamais écrasé.
    @discardableResult
    func export(_ target: DirectCaptureTarget, to folder: URL) throws -> Int {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        var exported = 0
        for url in try pending(target) {
            let photo = try read(url, target: target)
            let dest = folder.appendingPathComponent(
                DirectCaptureQueuePolicy.exportName(queueFile: url.lastPathComponent, id: photo.id, data: photo.data))
            if fm.fileExists(atPath: dest.path) {
                guard let existing = try? Data(contentsOf: dest),
                      ShareCrypto.same(ShareCrypto.sha256(existing), photo.digest) else { throw DirectCaptureError.storage }
            } else {
                try photo.data.write(to: dest, options: .atomic)
            }
            try fm.removeItem(at: url)
            exported += 1
        }
        return exported
    }

    /// Suppression demandée et confirmée par l'utilisateur, jamais automatique.
    @discardableResult
    func discard(_ target: DirectCaptureTarget) throws -> Int {
        let files = try pending(target)
        for url in files { try FileManager.default.removeItem(at: url) }
        return files.count
    }
}

/// Accusés durables indépendants de l'encre, de l'undo et du déplacement d'une photo.
/// Un identifiant ne peut jamais être acquitté pour un autre contenu.
struct DirectCaptureReceipts: Sendable {
    let root: URL
    private func url(_ photo: DirectCapturePhoto, sender: UUID) -> URL {
        root.appendingPathComponent(photo.notebook.uuidString, isDirectory: true)
            .appendingPathComponent(sender.uuidString + "-" + photo.id.uuidString)
    }
    func contains(_ photo: DirectCapturePhoto, sender: UUID) throws -> Bool {
        let file = url(photo, sender: sender)
        guard FileManager.default.fileExists(atPath: file.path) else { return false }
        guard ShareCrypto.same(try Data(contentsOf: file), photo.receiptDigest) else { throw DirectCaptureError.invalid }
        return true
    }
    func record(_ photo: DirectCapturePhoto, sender: UUID) throws {
        if try contains(photo, sender: sender) { return }
        let file = url(photo, sender: sender)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try photo.receiptDigest.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

/// Messages de jumelage de taille bornée ; les noms/carnets ne sont transmis qu'après authentification.
struct DirectCaptureHello: Codable, Sendable {
    let version: Int
    let device: UUID
    let publicKey: Data
    let paired: Bool?
    let commitment: Data?
}
struct DirectCaptureNonce: Codable, Sendable { let data: Data }
struct DirectCaptureMessage: Codable, Sendable {
    let kind: String
    var target: DirectCaptureTarget? = nil
    var photo: DirectCapturePhoto? = nil
    var id: UUID? = nil
    var accepted: Bool? = nil
    // Extension négociée après authentification ; absence = ancien récepteur.
    var courseRevisions: Bool? = nil
    var courseFusion: Bool? = nil
    // RG-169 : « confirm » de l'iPhone : carnets pour lesquels il garde des photos ;
    // « ready »/« ack » de l'iPad : ceux qui sont dans sa corbeille ou introuvables.
    // Champs absents = ancien appareil (ignorés au décodage par les anciennes versions).
    var queued: [UUID]? = nil
    var trashed: [UUID]? = nil
    var missing: [UUID]? = nil
}

/// Séparation cryptographique du partage PC, même primitives déjà éprouvées.
/// La clé de session dépend d'un ECDH frais, des nonces et des deux identités.
enum DirectCaptureCrypto {
    static func random() -> Data { SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) } }
    static func transcript(client: UUID, server: UUID, clientPublic: Data, serverPublic: Data,
                           clientNonce: Data, serverNonce: Data) -> Data {
        ShareCrypto.sha256(Data("Sidenotes-capture-v1".utf8), Data(client.uuidString.utf8),
                           Data(server.uuidString.utf8), clientPublic, serverPublic, clientNonce, serverNonce)
    }
    static func keys(privateKey: P256.KeyAgreement.PrivateKey, peerPublic: Data,
                     clientNonce: Data, serverNonce: Data, transcript: Data, trusted: Data?) throws -> (pair: Data, session: Data) {
        let shared = try ShareCrypto.pairingKey(privateKey: privateKey, peerPublic: peerPublic,
                                                pcNonce: clientNonce, deviceNonce: serverNonce)
        let pair = trusted ?? ShareCrypto.hmac(shared, Data("capture-pair".utf8), transcript)
        let session = ShareCrypto.hmac(pair, Data("capture-session".utf8), shared, transcript)
        return (pair, session)
    }
    static func code(_ transcript: Data) -> String {
        let n = transcript.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        return ShareCrypto.codeText(Int(n % 1_000_000))
    }
}

/// TCP avec framing borné. Un appel de lecture et un d'écriture à la fois.
/// Les callbacks ne mutent aucun état observable hors de l'acteur principal.
@MainActor
final class DirectCaptureChannel {
    let connection: NWConnection
    private var sendCounter: UInt64 = 0
    private var receiveCounter: UInt64 = 0
    private var key: Data?
    private let client: Bool
    private static let maximumFrame = DirectCapturePhoto.maximumBytes + 131072

    init(_ connection: NWConnection, client: Bool) {
        self.connection = connection; self.client = client
        connection.start(queue: .global(qos: .userInitiated))
    }
    func close() { connection.cancel() }
    func authenticate(_ key: Data) { self.key = key }

    private func exact(_ count: Int) async throws -> Data {
        var result = Data()
        result.reserveCapacity(count)
        while result.count < count {
            let remaining = count - result.count
            let part: Data = try await withCheckedThrowingContinuation { continuation in
                connection.receive(minimumIncompleteLength: min(remaining, 1 << 20), maximumLength: min(remaining, 1 << 20)) { data, _, _, error in
                    if let error { continuation.resume(throwing: error) }
                    else if let data, !data.isEmpty { continuation.resume(returning: data) }
                    else { continuation.resume(throwing: DirectCaptureError.disconnected) }
                }
            }
            result.append(part)
        }
        return result
    }
    func send<T: Encodable & Sendable>(_ value: T) async throws {
        let key = self.key, direction: UInt8 = client ? 1 : 2
        if key != nil { sendCounter += 1 }
        let counter = sendCounter, maximum = key == nil ? 4096 : Self.maximumFrame
        // Encodage et chiffrement potentiellement coûteux hors acteur principal.
        let frame = try await Task.detached(priority: .userInitiated) {
            let encoder = PropertyListEncoder(); encoder.outputFormat = .binary
            var data = try encoder.encode(value)
            if let key { data = try ShareCrypto.seal(data, key: key, direction: direction, counter: counter) }
            guard !data.isEmpty, data.count <= maximum else { throw DirectCaptureError.invalid }
            return ShareCrypto.framed(data)
        }.value
        try Task.checkCancellation()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.send(content: frame, completion: .contentProcessed { error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume() }
            })
        }
    }
    func receive<T: Decodable & Sendable>(_ type: T.Type) async throws -> T {
        let header = try await exact(4)
        let size = header.reduce(0) { ($0 << 8) | Int($1) }
        guard size > 0, size <= (key == nil ? 4096 : Self.maximumFrame) else { throw DirectCaptureError.invalid }
        let body = try await exact(size)
        let key = self.key, direction: UInt8 = client ? 2 : 1
        if key != nil { receiveCounter += 1 }
        let counter = receiveCounter
        let decoded = try await Task.detached(priority: .userInitiated) {
            let plain: Data
            if let key { plain = try ShareCrypto.open(body, key: key, direction: direction, counter: counter) }
            else { plain = body }
            return try PropertyListDecoder().decode(type, from: plain)
        }.value
        try Task.checkCancellation()
        return decoded
    }
}
