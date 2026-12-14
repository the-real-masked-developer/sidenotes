import Foundation
import SwiftUI
import Network
import CryptoKit
import Observation

/// Une seule session photo par appareil, active uniquement à la demande.
/// Le carnet ne quitte jamais l'appareil récepteur.
@MainActor @Observable
final class DirectCaptureService {
    static let shared = DirectCaptureService()
    static let serviceType = "_sidenotes-photo._tcp"
    struct Peer: Identifiable {
        let id: UUID
        let endpoint: NWEndpoint
        var label: String { "Appareil · " + id.uuidString.prefix(6) }
    }
    struct Pairing: Identifiable {
        let id = UUID()
        let code: String
    }
    private(set) var peers: [Peer] = []
    private(set) var pairedDevices: [UUID] = []
    private(set) var pairing: Pairing?
    private(set) var receiverDoc: UUID?
    private(set) var destination: DirectCaptureTarget?
    private(set) var offeredDestination: DirectCaptureTarget?
    private(set) var connected = false
    private(set) var supportsCourseRevisions = false
    private(set) var supportsCourseFusion = false
    private(set) var status = "Prêt"
    private(set) var pendingCount = 0
    private(set) var deliveredCount = 0
    private(set) var captureError: String?
    private(set) var hasUnsavedCapture = false
    /// RG-158 : photos en attente pour un autre carnet que la destination actuelle.
    struct PendingQueue: Identifiable, Equatable {
        let target: DirectCaptureTarget
        let count: Int
        /// RG-169 : dernier état connu du carnet sur l'iPad (corbeille, introuvable).
        var state: DirectCaptureNotebookState = .present
        var id: String { target.device.uuidString + "/" + target.notebook.uuidString }
    }
    private(set) var otherQueues: [PendingQueue] = []
    /// RG-169 : état du carnet de destination actuel s'il a disparu de l'iPad.
    private(set) var destinationState: DirectCaptureNotebookState = .present
    private(set) var exporting = false
    private(set) var exportNotice: String?
    @ObservationIgnored private var unsaved: (target: DirectCaptureTarget, id: UUID, data: Data, autoCrop: Bool, chosen: Quad?, warning: String?, revision: CourseCaptureRevision?)?
    @ObservationIgnored private var pairAnswer: Bool?
    @ObservationIgnored private var destinationAnswer: Bool?
    @ObservationIgnored private var moveQueuedOnAccept = false
    @ObservationIgnored private var browser: NWBrowser?
    @ObservationIgnored private var listener: NWListener?
    @ObservationIgnored private var channel: DirectCaptureChannel?
    @ObservationIgnored private var candidate: DirectCaptureChannel?
    @ObservationIgnored private var candidateTask: Task<Void, Never>?
    @ObservationIgnored private var candidateDeadline: Task<Void, Never>?
    @ObservationIgnored private var receivingPhotoOwner: DirectCaptureChannel?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var reconnect: Task<Void, Never>?
    @ObservationIgnored private var deadline: Task<Void, Never>?
    @ObservationIgnored private var idleWait: Task<Void, Never>?
    @ObservationIgnored private var selectedPeer: UUID?
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var browsingRequested = false
    @ObservationIgnored private var foreground = true
    @ObservationIgnored private weak var receiver: NotebookEditorModel?
    private var ownID: UUID? {
        let name = "capture.direct.identity"
        if let data = Keychain.data(name), let id = String(data: data, encoding: .utf8).flatMap(UUID.init(uuidString:)) { return id }
        let id = UUID()
        return Keychain.setData(Data(id.uuidString.utf8), for: name) ? id : nil
    }
    private func keyName(_ id: UUID) -> String { "capture.direct.peer." + id.uuidString }
    private func trusted(_ id: UUID) -> Data? { Keychain.data(keyName(id)) }
    private static let pairedKey = "capture.direct.pairedDevices"
    private var lastSender: UUID? {
        UserDefaults.standard.string(forKey: "capture.direct.lastSender").flatMap(UUID.init(uuidString:))
    }

    private func loadPairedDevices() {
        let saved = UserDefaults.standard.stringArray(forKey: Self.pairedKey) ?? []
        var ids = Set(saved.compactMap(UUID.init(uuidString:)))
        if let remembered { ids.insert(remembered.device) }
        pairedDevices = ids.filter { trusted($0) != nil }.sorted { $0.uuidString < $1.uuidString }
    }

    private func rememberPairedDevice(_ id: UUID) {
        if !pairedDevices.contains(id) {
            pairedDevices.append(id)
            pairedDevices.sort { $0.uuidString < $1.uuidString }
        }
        UserDefaults.standard.set(pairedDevices.map(\.uuidString), forKey: Self.pairedKey)
    }

    private func removePairedDevice(_ id: UUID) {
        pairedDevices.removeAll { $0 == id }
        UserDefaults.standard.set(pairedDevices.map(\.uuidString), forKey: Self.pairedKey)
    }

    func deviceLabel(_ id: UUID) -> String { "Appareil · " + id.uuidString.prefix(6) }
    private var root: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DirectCapture", isDirectory: true)
    }
    private var outbox: DirectCaptureOutbox { .init(root: root.appendingPathComponent("Outbox", isDirectory: true)) }
    private var receipts: DirectCaptureReceipts { .init(root: root.appendingPathComponent("Receipts", isDirectory: true)) }
    private static let targetKey = "capture.direct.target"
    private static let titlesKey = "capture.direct.knownTitles"
    private static let statesKey = "capture.direct.notebookStates"
    private var notebookStates: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: Self.statesKey) as? [String: String] ?? [:] }
        set {
            if newValue.isEmpty { UserDefaults.standard.removeObject(forKey: Self.statesKey) }
            else { UserDefaults.standard.set(newValue, forKey: Self.statesKey) }
        }
    }
    private func remember(_ value: DirectCaptureTarget) {
        if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: Self.targetKey) }
        var titles = UserDefaults.standard.dictionary(forKey: Self.titlesKey) as? [String: String] ?? [:]
        titles[value.notebook.uuidString] = value.title
        UserDefaults.standard.set(titles, forKey: Self.titlesKey)
    }
    private func knownTitle(_ notebook: UUID) -> String {
        (UserDefaults.standard.dictionary(forKey: Self.titlesKey) as? [String: String])?[notebook.uuidString] ?? "Carnet précédent"
    }
    private var remembered: DirectCaptureTarget? {
        UserDefaults.standard.data(forKey: Self.targetKey).flatMap { try? JSONDecoder().decode(DirectCaptureTarget.self, from: $0) }
    }
    private func parameters() -> NWParameters {
        let p = NWParameters.tcp
        p.includePeerToPeer = true
        return p
    }
    var receiverLabel: String { ownID.map { "Appareil · " + $0.uuidString.prefix(6) } ?? "Identité indisponible" }

    func startReceiving(_ model: NotebookEditorModel) {
        if receiver === model, receiverDoc == model.docID {
            if foreground && listener == nil { reconnectNow() }
            return
        }
        stop()
        guard let id = ownID, model.lectureTemplate != nil else { status = "Carnet ou identité indisponible"; return }
        guard Self.notebookState(model.docID, in: model.store) == .present else {
            status = "Carnet dans la corbeille · réception impossible"; return
        }
        receiver = model; receiverDoc = model.docID; deliveredCount = 0
        if foreground { startListener(id: id) }
        else { status = "Réception suspendue" }
    }

    private func startListener(id: UUID) {
        let run = generation
        do {
            let l = try NWListener(using: parameters())
            l.service = NWListener.Service(name: id.uuidString, type: Self.serviceType, domain: nil, txtRecord: nil)
            l.stateUpdateHandler = { [weak self] state in
                Task { @MainActor in
                    guard let self, self.generation == run else { return }
                    switch state {
                    case .ready: self.status = "En attente de l'iPhone"
                    case .failed(let error): self.status = error.localizedDescription; self.stopConnection()
                    case .waiting(let error): self.status = "Réseau local : " + error.localizedDescription
                    default: break
                    }
                }
            }
            l.newConnectionHandler = { [weak self] connection in
                Task { @MainActor in
                    guard let self, self.generation == run, self.candidate == nil else { connection.cancel(); return }
                    if self.channel == nil {
                        let ch = DirectCaptureChannel(connection, client: false)
                        self.channel = ch
                        self.task = Task { [weak self] in
                            guard let self else { return }
                            await self.serve(ch, generation: run)
                        }
                    } else if self.connected, self.lastSender != nil {
                        // Le TCP précédent peut rester à moitié ouvert après verrouillage.
                        // Un nouveau canal ne remplace l'ancien qu'après preuve de la clé
                        // du même appareil ; un inconnu ne peut pas évincer la session.
                        let ch = DirectCaptureChannel(connection, client: false)
                        self.candidate = ch
                        self.candidateTask = Task { [weak self] in
                            guard let self else { return }
                            await self.serve(ch, generation: run, replacement: true)
                        }
                    } else { connection.cancel() }
                }
            }
            listener = l
            status = "Recherche de connexion directe…"
            l.start(queue: .global(qos: .utility))
        } catch { status = error.localizedDescription }
    }

    func stopReceiving(notebook: UUID) {
        if receiverDoc == notebook { stop() }
    }

    func startBrowsing() {
        stop()
        guard ownID != nil else { status = "Identité indisponible"; return }
        deliveredCount = 0
        browsingRequested = true
        destination = remembered
        selectedPeer = destination?.device
        loadPairedDevices()
        refreshCount()
        adoptStrandedDrafts()
        if foreground { startBrowser() }
        else { status = "Connexion suspendue" }
    }

    private func startBrowser() {
        let run = generation
        let b = NWBrowser(for: .bonjour(type: Self.serviceType, domain: nil), using: parameters())
        b.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                guard let self, self.generation == run else { return }
                switch state {
                case .failed(let error), .waiting(let error): self.status = "Réseau local : " + error.localizedDescription
                case .ready: if !self.connected { self.status = "Recherche d'un iPad à proximité…" }
                default: break
                }
            }
        }
        b.browseResultsChangedHandler = { [weak self] results, _ in
            Task { @MainActor in
                guard let self, self.generation == run else { return }
                var byID: [UUID: Peer] = [:]
                for result in results {
                    if case let .service(name, _, _, _) = result.endpoint,
                       let id = UUID(uuidString: name), id != self.ownID {
                        byID[id] = Peer(id: id, endpoint: result.endpoint)
                    }
                }
                if let selected = self.selectedPeer,
                   self.peers.contains(where: { $0.id == selected }), byID[selected] == nil,
                   self.channel != nil {
                    self.stopConnection()
                    self.status = "Appareil hors ligne · reprise automatique"
                }
                self.peers = byID.values.sorted { $0.id.uuidString < $1.id.uuidString }
                self.tryReconnect()
            }
        }
        browser = b; status = "Recherche d'un iPad à proximité…"
        b.start(queue: .global(qos: .utility))
    }

    func select(_ peer: Peer) { selectDevice(peer.id) }

    func selectDevice(_ id: UUID) {
        guard browsingRequested, peers.contains(where: { $0.id == id }) || pairedDevices.contains(id) else { return }
        // RG-158 : les photos en attente restent dans la file de leur carnet et
        // partiront quand il sera rouvert ; seule une photo non écrite bloque.
        guard !hasUnsavedCapture else {
            captureError = "La dernière photo n'est pas encore enregistrée sur l'iPhone : réessaie d'abord."; return
        }
        stopConnection()
        selectedPeer = id
        if destination?.device != id { destination = nil; refreshCount() }
        if let peer = peers.first(where: { $0.id == id }) { connect(peer) }
        else {
            status = "Appareil hors ligne · reprise automatique"
            if foreground { reconnectNow() }
        }
    }
    func forget(_ peer: Peer) {
        guard !hasUnsavedCapture else {
            captureError = "La dernière photo n'est pas encore enregistrée sur l'iPhone : réessaie d'abord."; return
        }
        if selectedPeer == peer.id { stopConnection(); selectedPeer = nil }
        _ = Keychain.setData(nil, for: keyName(peer.id))
        removePairedDevice(peer.id)
        if destination?.device == peer.id {
            // RG-158 : les photos en attente restent sur l'iPhone, dans la file de leur carnet.
            destination = nil; UserDefaults.standard.removeObject(forKey: Self.targetKey)
            refreshCount()
        }
        status = "Jumelage oublié · reconnecte l'appareil pour jumeler à nouveau"
    }
    func forgetReceiverPairing() {
        // Le récepteur n'autorise qu'une connexion à la fois ; oubli explicite
        // du dernier appareil jumelé (y compris si la clé de l'autre côté a disparu).
        guard let raw = UserDefaults.standard.string(forKey: "capture.direct.lastSender"),
              let id = UUID(uuidString: raw) else { return }
        stopCandidate()
        stopConnection()
        _ = Keychain.setData(nil, for: keyName(id))
        UserDefaults.standard.removeObject(forKey: "capture.direct.lastSender")
        status = "Jumelage oublié · en attente"
    }

    private func connect(_ peer: Peer) {
        guard channel == nil, browser != nil else { return }
        let run = generation
        let ch = DirectCaptureChannel(NWConnection(to: peer.endpoint, using: parameters()), client: true)
        channel = ch; status = "Connexion à " + peer.label
        task = Task { [weak self] in
            guard let self else { return }
            await self.sendLoop(ch, peer: peer, generation: run)
        }
    }
    private func tryReconnect() {
        guard channel == nil, browser != nil, let id = selectedPeer,
              let peer = peers.first(where: { $0.id == id }) else { return }
        connect(peer)
    }
    private func scheduleReconnect() {
        reconnect?.cancel()
        let run = generation
        reconnect = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, let self, self.generation == run else { return }
            self.tryReconnect()
        }
    }
    private func timeout(_ ch: DirectCaptureChannel, seconds: Int) {
        deadline?.cancel()
        deadline = Task { [weak ch] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            ch?.close()
        }
    }
    private func ensure(_ ch: DirectCaptureChannel, run: UUID) throws {
        guard generation == run, channel === ch, !Task.isCancelled else { throw DirectCaptureError.disconnected }
    }
    private func stopConnection() {
        deadline?.cancel(); deadline = nil
        idleWait?.cancel(); idleWait = nil
        reconnect?.cancel(); reconnect = nil
        task?.cancel(); task = nil
        channel?.close(); channel = nil
        connected = false; supportsCourseRevisions = false; supportsCourseFusion = false; pairing = nil; offeredDestination = nil
        pairAnswer = nil; destinationAnswer = nil
    }
    private func stopCandidate() {
        candidateDeadline?.cancel(); candidateDeadline = nil
        candidateTask?.cancel(); candidateTask = nil
        candidate?.close(); candidate = nil
    }

    private func ensureCandidate(_ ch: DirectCaptureChannel, run: UUID) throws {
        guard generation == run, candidate === ch, !Task.isCancelled else { throw DirectCaptureError.disconnected }
    }

    /// La suspension arrête le transport, pas la destination ni la file durable.
    private func stopTransport() {
        generation = UUID(); stopCandidate(); stopConnection()
        browser?.cancel(); browser = nil
        listener?.cancel(); listener = nil
        peers = []
    }

    func setForeground(_ active: Bool) {
        guard foreground != active else { return }
        foreground = active
        if !active {
            stopTransport()
            if browsingRequested || receiverDoc != nil { status = "Connexion suspendue · reprise automatique" }
        } else { resumeTransport() }
    }

    func reconnectNow() {
        guard browsingRequested || receiverDoc != nil else { return }
        if browsingRequested, selectedPeer == nil { selectedPeer = destination?.device }
        stopTransport()
        if foreground { resumeTransport() }
    }

    private func resumeTransport() {
        if browsingRequested {
            refreshCount()
            startBrowser()
        } else if let receiver, receiverDoc == receiver.docID, receiver.lectureTemplate != nil,
                  let id = ownID {
            startListener(id: id)
        }
    }

    func stop() {
        stopTransport()
        browsingRequested = false
        receiver = nil; receiverDoc = nil
        selectedPeer = nil
        destination = nil; pendingCount = 0
        status = "Prêt"
        if !hasUnsavedCapture { captureError = nil }
    }

    func answerPairing(_ answer: Bool) { pairAnswer = answer; pairing = nil }
    func answerDestination(_ answer: Bool, moveQueued: Bool = false) {
        moveQueuedOnAccept = answer && moveQueued
        destinationAnswer = answer; offeredDestination = nil
    }
    func clearError() { captureError = nil }
    private func confirmPair(_ code: String, ch: DirectCaptureChannel, run: UUID) async throws {
        pairAnswer = nil; pairing = Pairing(code: code)
        let until = ProcessInfo.processInfo.systemUptime + 60
        while pairAnswer == nil && ProcessInfo.processInfo.systemUptime < until {
            try ensure(ch, run: run)
            try await Task.sleep(for: .milliseconds(150))
        }
        pairing = nil
        guard pairAnswer == true else { throw DirectCaptureError.refused }
    }
    private func confirmTarget(_ target: DirectCaptureTarget, ch: DirectCaptureChannel, run: UUID) async throws {
        if destination?.sameDestination(as: target) == true {
            destination = target; remember(target); refreshCount(); return
        }
        // RG-158 : des photos en attente pour l'ancien carnet ne bloquent plus le
        // changement : elles restent dans leur file, ou suivent le nouveau carnet si
        // l'utilisateur le choisit. Seule une photo pas encore écrite bloque.
        guard !hasUnsavedCapture else { throw DirectCaptureError.unsaved }
        destinationAnswer = nil; moveQueuedOnAccept = false; offeredDestination = target
        let until = ProcessInfo.processInfo.systemUptime + 60
        while destinationAnswer == nil && ProcessInfo.processInfo.systemUptime < until {
            try ensure(ch, run: run)
            try await Task.sleep(for: .milliseconds(150))
        }
        offeredDestination = nil
        guard destinationAnswer == true else { throw DirectCaptureError.declined }
        guard !hasUnsavedCapture else { throw DirectCaptureError.unsaved }
        if moveQueuedOnAccept, let previous = destination {
            let queue = outbox
            do { try await StorageIOWorker.perform { _ = try queue.move(from: previous, to: target) } }
            catch { captureError = "Photos en attente non déplacées : " + error.localizedDescription }
        }
        moveQueuedOnAccept = false
        destination = target; remember(target); refreshCount()
    }

    /// Ne confirme la capture qu'après écriture de la file locale.
    @discardableResult
    func enqueue(_ data: Data, autoCrop: Bool, id: UUID = UUID(), chosen: Quad? = nil,
                 warning: String? = nil, revision: CourseCaptureRevision? = nil) -> Bool {
        guard unsaved == nil, let target = destination else { captureError = "Choisis un carnet de destination ou réessaie la photo en attente."; return false }
        unsaved = (target, id, data, autoCrop, chosen, warning, revision); hasUnsavedCapture = true
        return retryUnsavedCapture()
    }
    @discardableResult
    func retryUnsavedCapture() -> Bool {
        guard let item = unsaved else { return true }
        do {
            let photo = try DirectCapturePhoto(id: item.id, notebook: item.target.notebook, autoCrop: item.autoCrop, data: item.data, chosen: item.chosen, captureWarning: item.warning, revision: item.revision)
            try outbox.append(photo, to: item.target)
            unsaved = nil; hasUnsavedCapture = false; captureError = nil
            refreshCount()
            idleWait?.cancel()
            return true
        } catch {
            captureError = error.localizedDescription
            return false
        }
    }
    func abandonUnsavedCapture() { unsaved = nil; hasUnsavedCapture = false; captureError = nil }
    private func refreshCount() {
        refreshOtherQueues()
        guard let destination else { pendingCount = 0; return }
        do { pendingCount = try outbox.pending(destination).count }
        catch { captureError = error.localizedDescription; pendingCount = max(1, pendingCount) }
    }
    private func refreshOtherQueues() {
        guard let all = try? outbox.queues() else { return }
        var states = notebookStates
        // RG-169 : un état n'a de sens que pour une file encore présente
        // (ni pour la destination actuelle tant qu'elle reste valide).
        var keep = Set(all.map { DirectCaptureQueuePolicy.key(device: $0.device, notebook: $0.notebook) })
        if let destination { keep.insert(DirectCaptureQueuePolicy.key(device: destination.device, notebook: destination.notebook)) }
        let pruned = DirectCaptureQueuePolicy.prune(states, keeping: keep)
        if pruned != states { notebookStates = pruned; states = pruned }
        let others = all.filter { queue in
            !(queue.device == destination?.device && queue.notebook == destination?.notebook)
        }.map { queue in
            PendingQueue(target: DirectCaptureTarget(device: queue.device, notebook: queue.notebook,
                                                     title: knownTitle(queue.notebook)), count: queue.count,
                         state: DirectCaptureQueuePolicy.state(states, device: queue.device, notebook: queue.notebook))
        }
        if others != otherQueues { otherQueues = others }
        let current = destination.map { DirectCaptureQueuePolicy.state(states, device: $0.device, notebook: $0.notebook) } ?? .present
        if current != destinationState { destinationState = current }
    }

    /// RG-169 : réponse de l'iPad sur les carnets pour lesquels l'iPhone garde des photos.
    private func applyNotebookStates(device: UUID, asked: [UUID], trashed: [UUID]?, missing: [UUID]?) {
        let next = DirectCaptureQueuePolicy.merge(notebookStates, device: device, asked: asked,
                                                  trashed: trashed, missing: missing)
        if next != notebookStates { notebookStates = next }
        refreshOtherQueues()
    }

    /// Carnets de cet appareil pour lesquels des photos attendent (bornés).
    private func queuedNotebooks(for device: UUID) -> [UUID] {
        DirectCaptureQueuePolicy.asked(((try? outbox.queues()) ?? []).filter { $0.device == device }.map(\.notebook))
    }

    /// RG-169 : un cliché de secours resté pour un autre carnet que la destination
    /// (caméra fermée avant sa livraison, carnet supprimé…) rejoint la file de son
    /// carnet : visible ici, envoyable, exportable, jamais perdu. Seulement à
    /// l'ouverture de l'écran, caméra fermée : aucun cliché en cours n'est touché.
    private func adoptStrandedDrafts() {
        let skip = destination, box = outbox
        Task { [weak self] in
            let adopted = (try? await StorageIOWorker.perform { DirectCaptureService.adoptDrafts(outbox: box, skipping: skip) }) ?? 0
            guard adopted > 0, let self else { return }
            self.refreshCount()
        }
    }

    nonisolated private static func adoptDrafts(outbox: DirectCaptureOutbox, skipping skip: DirectCaptureTarget?) -> Int {
        var adopted = 0
        for (device, notebook) in CourseDraftStore.remoteTargets() {
            let target = DirectCaptureTarget(device: device, notebook: notebook, title: "")
            if skip?.sameDestination(as: target) == true { continue }
            let journal = CourseDraftStore.remote(target)
            guard let ids = try? journal.pendingIDs() else { continue }
            for id in ids {
                do {
                    let draft = try journal.read(id)
                    let photo = try DirectCapturePhoto(id: draft.id, notebook: notebook, autoCrop: draft.autoCrop,
                                                       data: draft.data, chosen: draft.chosen,
                                                       captureWarning: draft.warning, revision: draft.revision)
                    // Écrit d'abord dans la file, puis retiré du journal : au pire en double, jamais perdu.
                    try outbox.append(photo, to: target)
                    try journal.remove(id)
                    adopted += 1
                } catch { break }
            }
        }
        return adopted
    }

    /// RG-169 : « Garder dans Fichiers » : les photos sont copiées telles quelles dans
    /// Fichiers › Sidenotes › Photos en attente › <carnet>, puis retirées de la file.
    func exportQueue(_ queue: PendingQueue) async {
        guard !exporting else { return }
        exporting = true; exportNotice = nil
        defer { exporting = false }
        let folderName = DirectCaptureQueuePolicy.folderName(queue.target.title)
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Photos en attente", isDirectory: true)
            .appendingPathComponent(folderName, isDirectory: true)
        let box = outbox, target = queue.target
        do {
            let count = try await StorageIOWorker.perform { try box.export(target, to: folder) }
            exportNotice = "\(count) photo(s) enregistrée(s) dans Fichiers › Sidenotes › Photos en attente › \(folderName)."
        } catch {
            captureError = "Photos non enregistrées dans Fichiers : " + error.localizedDescription
        }
        refreshCount()
    }

    /// RG-158 : envoyer vers le carnet actuel des photos restées pour un autre carnet.
    func moveQueue(_ queue: PendingQueue) {
        guard let destination, !hasUnsavedCapture else { return }
        do { try outbox.move(from: queue.target, to: destination) }
        catch { captureError = "Photos non déplacées : " + error.localizedDescription }
        refreshCount()
        idleWait?.cancel()
    }

    /// RG-158 : suppression confirmée par l'utilisateur (aucune suppression automatique).
    func discardQueue(_ queue: PendingQueue) {
        do { try outbox.discard(queue.target) }
        catch { captureError = "Photos non supprimées : " + error.localizedDescription }
        refreshCount()
    }

    private func sendLoop(_ ch: DirectCaptureChannel, peer: Peer, generation run: UUID) async {
        // Un premier jumelage refusé ne doit pas rouvrir des alertes
        // automatiquement ; la reconnexion concerne les pairs déjà approuvés.
        var retry = trusted(peer.id) != nil
        defer {
            if channel === ch {
                stopConnection()
                if retry && generation == run { scheduleReconnect() }
                else { selectedPeer = nil }
            }
        }
        do {
            timeout(ch, seconds: 100)
            guard let mine = ownID else { throw DirectCaptureError.storage }
            let privateKey = P256.KeyAgreement.PrivateKey()
            let pub = privateKey.publicKey.x963Representation
            let stored = trusted(peer.id)
            try await ch.send(DirectCaptureHello(version: 1, device: mine, publicKey: pub, paired: stored != nil, commitment: nil))
            let hello = try await ch.receive(DirectCaptureHello.self)
            guard hello.version == 1, hello.device == peer.id,
                  hello.publicKey.count == 65, let commitment = hello.commitment, commitment.count == 32 else { throw DirectCaptureError.refused }
            // RG-158 : un côté a oublié le jumelage → nouveau jumelage avec code, pas de refus.
            let key = DirectCapturePairingPolicy.usesStoredKey(local: stored != nil, remote: hello.paired) ? stored : nil
            let cn = DirectCaptureCrypto.random()
            try await ch.send(DirectCaptureNonce(data: cn))
            let sn = try await ch.receive(DirectCaptureNonce.self).data
            guard sn.count == 32, ShareCrypto.same(commitment, ShareCrypto.commitment(devicePublic: hello.publicKey, pcPublic: pub, deviceNonce: sn)) else { throw DirectCaptureError.invalid }
            let transcript = DirectCaptureCrypto.transcript(client: mine, server: peer.id, clientPublic: pub,
                serverPublic: hello.publicKey, clientNonce: cn, serverNonce: sn)
            let keys = try DirectCaptureCrypto.keys(privateKey: privateKey, peerPublic: hello.publicKey,
                clientNonce: cn, serverNonce: sn, transcript: transcript, trusted: key)
            ch.authenticate(keys.session)
            if key == nil { try await confirmPair(DirectCaptureCrypto.code(transcript), ch: ch, run: run) }
            try ensure(ch, run: run)
            // RG-169 : l'iPad dira lesquels de ces carnets sont dans sa corbeille ou introuvables.
            let asked = queuedNotebooks(for: peer.id)
            try await ch.send(DirectCaptureMessage(kind: "confirm", queued: asked.isEmpty ? nil : asked))
            let response = try await ch.receive(DirectCaptureMessage.self)
            guard response.kind == "ready", let target = response.target, target.device == peer.id else { throw DirectCaptureError.refused }
            if key == nil && !Keychain.setData(keys.pair, for: keyName(peer.id)) { throw DirectCaptureError.storage }
            rememberPairedDevice(peer.id)
            if !asked.isEmpty {
                applyNotebookStates(device: peer.id, asked: asked, trashed: response.trashed, missing: response.missing)
            }
            try await confirmTarget(target, ch: ch, run: run)
            try ensure(ch, run: run)
            retry = true
            supportsCourseRevisions = response.courseRevisions == true
            supportsCourseFusion = supportsCourseRevisions && response.courseFusion == true
            connected = true; status = "Connecté directement"
            while true {
                try ensure(ch, run: run)
                timeout(ch, seconds: 120)
                if let file = try outbox.pending(target).first {
                    let queue = outbox
                    let photo = try await StorageIOWorker.perform { try queue.read(file, target: target) }
                    try ensure(ch, run: run)
                    if (photo.revision != nil && response.courseRevisions != true) ||
                        (photo.revision?.combineVisibleRegions == true && response.courseFusion != true) {
                        status = "Révision conservée · mets l’iPad à jour"
                        try await Task.sleep(for: .seconds(3))
                        continue
                    }
                    try await ch.send(DirectCaptureMessage(kind: "photo", photo: photo))
                    let ack = try await ch.receive(DirectCaptureMessage.self)
                    try ensure(ch, run: run)
                    guard ack.kind == "ack", ack.id == photo.id else { throw DirectCaptureError.invalid }
                    if ack.accepted != true, ack.trashed?.contains(target.notebook) == true || ack.missing?.contains(target.notebook) == true {
                        // RG-169 : carnet supprimé sur l'iPad pendant la session : les photos
                        // restent sur l'iPhone, dans la file de ce carnet.
                        applyNotebookStates(device: peer.id, asked: [target.notebook],
                                            trashed: ack.trashed.map { $0.filter { $0 == target.notebook } },
                                            missing: ack.missing.map { $0.filter { $0 == target.notebook } })
                        throw DirectCaptureError.gone
                    }
                    if ack.accepted == true {
                        try await StorageIOWorker.perform { try queue.acknowledge(file, id: photo.id, target: target) }
                        try ensure(ch, run: run)
                        if photo.revision == nil { deliveredCount += 1 }; refreshCount(); status = "Connecté directement"
                    } else {
                        status = "Photo conservée · iPad occupé ou enregistrement en attente"
                        try await Task.sleep(for: .seconds(3))
                    }
                } else {
                    try await ch.send(DirectCaptureMessage(kind: "ping"))
                    guard try await ch.receive(DirectCaptureMessage.self).kind == "pong" else { throw DirectCaptureError.invalid }
                    try ensure(ch, run: run)
                    // La capture réveille l'envoi immédiatement ; aucune
                    // interrogation réseau à haute fréquence pendant le cours.
                    if pendingCount == 0 {
                        let wait = Task { try? await Task.sleep(for: .seconds(10)); return () }
                        idleWait = wait
                        await wait.value
                        try ensure(ch, run: run)
                        idleWait = nil
                    }
                }
            }
        } catch {
            if channel === ch && generation == run {
                status = error.localizedDescription
                if let e = error as? DirectCaptureError {
                    switch e {
                    case .refused, .destination, .invalid, .unsaved, .declined: retry = false; captureError = error.localizedDescription
                    case .gone:
                        // L'iPad a arrêté la réception ; la reconnexion reprend dès qu'un
                        // autre carnet y est ouvert en réception.
                        if let lost = destination {
                            captureError = "« \(lost.title) » a été supprimé sur l'iPad. Ses photos restent sur l'iPhone : envoie-les dans un autre carnet ou garde-les dans Fichiers."
                            destination = nil; UserDefaults.standard.removeObject(forKey: Self.targetKey)
                            refreshCount()
                        }
                    default: break
                    }
                }
            }
        }
    }

    /// RG-169 : état d'un carnet sur cet iPad (supprimé ici ou par la synchronisation).
    static func notebookState(_ id: UUID, in store: LibraryStore) -> DirectCaptureNotebookState {
        guard let doc = store.document(id) else { return .missing }
        return doc.deletedAt != nil || store.folderIsTrashed(doc.folderID) ? .trashed : .present
    }

    /// Le carnet ouvert a été supprimé : la réception s'arrête, l'iPhone garde ses photos.
    private func stopReceivingDeletedNotebook() {
        stop()
        status = "Carnet supprimé · réception arrêtée (les photos restent sur l'iPhone)"
    }

    private func serve(_ ch: DirectCaptureChannel, generation run: UUID, replacement: Bool = false) async {
        defer {
            if candidate === ch { stopCandidate() }
            if channel === ch {
                stopConnection()
                if generation == run && listener != nil { status = "En attente de l'iPhone" }
            }
        }
        do {
            if replacement {
                candidateDeadline = Task { [weak ch] in
                    try? await Task.sleep(for: .seconds(30))
                    guard !Task.isCancelled else { return }
                    ch?.close()
                }
            } else { timeout(ch, seconds: 100) }
            guard let mine = ownID, let model = receiver, let doc = model.document else { throw DirectCaptureError.destination }
            guard Self.notebookState(doc.id, in: model.store) == .present else {
                stopReceivingDeletedNotebook(); throw DirectCaptureError.gone
            }
            let target = DirectCaptureTarget(device: mine, notebook: doc.id, title: doc.title)
            let hello = try await ch.receive(DirectCaptureHello.self)
            guard hello.version == 1, hello.device != mine, hello.publicKey.count == 65 else { throw DirectCaptureError.invalid }
            let stored = trusted(hello.device)
            if replacement {
                try ensureCandidate(ch, run: run)
                guard DirectCaptureReconnectPolicy.canReplace(previous: lastSender, candidate: hello.device, trusted: stored != nil, confirmed: hello.paired == true) else {
                    throw DirectCaptureError.refused
                }
            }
            let privateKey = P256.KeyAgreement.PrivateKey(), sn = DirectCaptureCrypto.random()
            let pub = privateKey.publicKey.x963Representation
            let commitment = ShareCrypto.commitment(devicePublic: pub, pcPublic: hello.publicKey, deviceNonce: sn)
            try await ch.send(DirectCaptureHello(version: 1, device: mine, publicKey: pub, paired: stored != nil, commitment: commitment))
            // RG-158 : clé durable seulement si l'iPhone l'a aussi ; sinon nouveau jumelage avec code.
            let key = DirectCapturePairingPolicy.usesStoredKey(local: stored != nil, remote: hello.paired) ? stored : nil
            if replacement && key == nil { throw DirectCaptureError.refused }
            let cn = try await ch.receive(DirectCaptureNonce.self).data
            guard cn.count == 32 else { throw DirectCaptureError.invalid }
            try await ch.send(DirectCaptureNonce(data: sn))
            let transcript = DirectCaptureCrypto.transcript(client: hello.device, server: mine, clientPublic: hello.publicKey,
                serverPublic: pub, clientNonce: cn, serverNonce: sn)
            let keys = try DirectCaptureCrypto.keys(privateKey: privateKey, peerPublic: hello.publicKey,
                clientNonce: cn, serverNonce: sn, transcript: transcript, trusted: key)
            ch.authenticate(keys.session)
            if key == nil { try await confirmPair(DirectCaptureCrypto.code(transcript), ch: ch, run: run) }
            let confirm = try await ch.receive(DirectCaptureMessage.self)
            guard confirm.kind == "confirm" else { throw DirectCaptureError.refused }
            if replacement {
                // Le message confirm vient d'être déchiffré avec la clé de session
                // dérivée de la clé durable. Attendre la fin d'une écriture éventuelle
                // avant de remplacer le transport, sans concurrence sur les reçus.
                try ensureCandidate(ch, run: run)
                guard DirectCaptureReconnectPolicy.canReplace(previous: lastSender, candidate: hello.device, trusted: stored != nil, confirmed: true) else {
                    throw DirectCaptureError.refused
                }
                let until = ProcessInfo.processInfo.systemUptime + 20
                while receivingPhotoOwner != nil {
                    try ensureCandidate(ch, run: run)
                    guard ProcessInfo.processInfo.systemUptime < until else { throw DirectCaptureError.timeout }
                    try await Task.sleep(for: .milliseconds(100))
                }
                try ensureCandidate(ch, run: run)
                let promotedTask = candidateTask
                candidateDeadline?.cancel(); candidateDeadline = nil
                candidate = nil; candidateTask = nil
                stopConnection()
                channel = ch; task = promotedTask
                timeout(ch, seconds: 100)
            }
            try ensure(ch, run: run)
            if key == nil && !Keychain.setData(keys.pair, for: keyName(hello.device)) { throw DirectCaptureError.storage }
            if let raw = UserDefaults.standard.string(forKey: "capture.direct.lastSender"),
               let old = UUID(uuidString: raw), old != hello.device {
                _ = Keychain.setData(nil, for: keyName(old))
            }
            UserDefaults.standard.set(hello.device.uuidString, forKey: "capture.direct.lastSender")
            // RG-169 : pour les carnets où l'iPhone garde des photos, dire lesquels
            // sont dans la corbeille ou introuvables ici.
            let states = confirm.queued.map { asked in
                DirectCaptureQueuePolicy.classify(asked) { Self.notebookState($0, in: model.store) }
            }
            try await ch.send(DirectCaptureMessage(kind: "ready", target: target,
                                                   courseRevisions: CourseCaptureCompatibility.canGenerateMediaRevisions,
                                                   courseFusion: CourseCaptureCompatibility.canGenerateComposites,
                                                   trashed: states?.trashed, missing: states?.missing))
            connected = true; status = "iPhone connecté"
            while true {
                try ensure(ch, run: run)
                timeout(ch, seconds: 120)
                let message = try await ch.receive(DirectCaptureMessage.self)
                try ensure(ch, run: run)
                if message.kind == "ping" { try await ch.send(DirectCaptureMessage(kind: "pong")); continue }
                guard message.kind == "photo", let photo = message.photo,
                      receiver === model, model.docID == target.notebook, model.lectureTemplate != nil else { throw DirectCaptureError.destination }
                // La réouverture ne doit pas démarrer une deuxième insertion
                // pendant qu'une ancienne tâche annule ou finalise sa sauvegarde.
                while receivingPhotoOwner != nil {
                    try ensure(ch, run: run)
                    try await Task.sleep(for: .milliseconds(100))
                }
                try ensure(ch, run: run)
                let state = Self.notebookState(target.notebook, in: model.store)
                if state != .present {
                    // RG-169 : carnet supprimé pendant la réception (ici ou par la
                    // synchronisation) : refus explicite, l'iPhone garde la photo.
                    try await ch.send(DirectCaptureMessage(kind: "ack", id: photo.id, accepted: false,
                                                           trashed: state == .trashed ? [target.notebook] : nil,
                                                           missing: state == .missing ? [target.notebook] : nil))
                    stopReceivingDeletedNotebook()
                    throw DirectCaptureError.gone
                }
                receivingPhotoOwner = ch
                defer { if receivingPhotoOwner === ch { receivingPhotoOwner = nil } }
                let ledger = receipts
                let already = try await StorageIOWorker.perform {
                    guard photo.valid(for: target.notebook) else { throw DirectCaptureError.invalid }
                    return try ledger.contains(photo, sender: hello.device)
                }
                try ensure(ch, run: run)
                let ok: Bool
                if already { ok = true }
                else {
                    ok = await model.receiveDirectLecturePhoto(photo)
                    if ok {
                        try await StorageIOWorker.perform { try ledger.record(photo, sender: hello.device) }
                        try ensure(ch, run: run)
                        if photo.revision == nil { deliveredCount += 1 }
                    }
                }
                try ensure(ch, run: run)
                try await ch.send(DirectCaptureMessage(kind: "ack", id: photo.id, accepted: ok))
                status = ok ? "iPhone connecté" : "Photo en attente d'enregistrement"
            }
        } catch {
            if channel === ch && generation == run {
                if let failure = error as? DirectCaptureError {
                    switch failure {
                    case .invalid, .refused, .storage: captureError = error.localizedDescription
                    default: break
                    }
                }
            }
        }
    }
}
