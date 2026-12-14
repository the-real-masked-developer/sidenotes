import XCTest
import CryptoKit
@testable import Sidenotes

final class DirectCaptureTests: XCTestCase {
    private func target(_ device: UUID = UUID(), _ notebook: UUID = UUID()) -> DirectCaptureTarget {
        .init(device: device, notebook: notebook, title: "Cours")
    }
    func testRG146CourseDraftPersistsOriginalAndCropMetadata() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let a = CourseDraftStore(folder: root.appendingPathComponent("a"))
        let b = CourseDraftStore(folder: root.appendingPathComponent("b"))
        var draft = CourseCaptureDraft(data: Data([1, 2, 3]), autoCrop: true)
        try a.save(draft)
        XCTAssertEqual(try a.pendingIDs(), [draft.id])
        XCTAssertTrue(try b.pendingIDs().isEmpty)
        draft.chosen = .full
        draft.warning = "Secours"
        try a.save(draft)
        let reopened = try a.read(draft.id)
        XCTAssertEqual(reopened.data, draft.data)
        XCTAssertEqual(reopened.chosen, .full)
        XCTAssertEqual(reopened.warning, "Secours")
        let packet = try DirectCapturePhoto(id: reopened.id, notebook: UUID(), autoCrop: true,
                                            data: reopened.data, chosen: reopened.chosen,
                                            captureWarning: reopened.warning)
        let decoded = try PropertyListDecoder().decode(DirectCapturePhoto.self,
                         from: PropertyListEncoder().encode(packet))
        XCTAssertEqual(decoded.id, draft.id)
        XCTAssertEqual(decoded.chosen, .full)
        XCTAssertTrue(decoded.valid(for: packet.notebook))
        try a.remove(draft.id)
        XCTAssertTrue(try a.pendingIDs().isEmpty)
    }

    func testDirectCaptureOutboxPersistsOrderAndDestination() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let a = target(), b = target(a.device)
        let queue = DirectCaptureOutbox(root: root)
        let first = try DirectCapturePhoto(notebook: a.notebook, autoCrop: true, data: Data([1, 2, 3]))
        let second = try DirectCapturePhoto(notebook: a.notebook, autoCrop: false, data: Data([4, 5]))
        try queue.append(first, to: a); try queue.append(second, to: a)
        try queue.append(first, to: a) // même UUID, pas de doublon
        let reopened = DirectCaptureOutbox(root: root)
        let files = try reopened.pending(a)
        XCTAssertEqual(files.count, 2)
        XCTAssertEqual(try files.map { try reopened.read($0, target: a).id }, [first.id, second.id])
        XCTAssertTrue(try reopened.pending(b).isEmpty)
        XCTAssertThrowsError(try reopened.read(files[0], target: b))
        XCTAssertThrowsError(try reopened.append(first, to: b))
        XCTAssertThrowsError(try reopened.acknowledge(files[0], id: second.id, target: a))
        XCTAssertEqual(try reopened.pending(a).count, 2)
        try reopened.acknowledge(files[0], id: first.id, target: a)
        XCTAssertEqual(try reopened.pending(a).count, 1)
        XCTAssertEqual(try reopened.read(files[1], target: a).id, second.id)
    }
    /// RG-158 : changer de carnet ne bloque plus : les files restent séparées, se listent,
    /// se déplacent sur choix explicite (ordre conservé) et ne se suppriment que sur demande.
    func testRG158QueuedPhotosStaySeparateMoveOnRequestAndPairingFallsBack() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let old = target(), new = target(old.device), other = target()
        let queue = DirectCaptureOutbox(root: root)
        let first = try DirectCapturePhoto(notebook: old.notebook, autoCrop: true, data: Data([1, 2, 3]), captureWarning: "Secours")
        let second = try DirectCapturePhoto(notebook: old.notebook, autoCrop: false, data: Data([4, 5]))
        try queue.append(first, to: old); try queue.append(second, to: old)
        try queue.append(try DirectCapturePhoto(notebook: other.notebook, autoCrop: true, data: Data([9])), to: other)
        let listed = try queue.queues()
        XCTAssertEqual(Set(listed.map(\.notebook)), [old.notebook, other.notebook])
        XCTAssertEqual(listed.first { $0.notebook == old.notebook }?.count, 2)
        XCTAssertTrue(try queue.pending(new).isEmpty, "Aucun transfert implicite vers le nouveau carnet")
        XCTAssertEqual(try queue.move(from: old, to: new), 2)
        XCTAssertTrue(try queue.pending(old).isEmpty)
        let moved = try queue.pending(new).map { try queue.read($0, target: new) }
        XCTAssertEqual(moved.map(\.id), [first.id, second.id], "Ordre conservé")
        XCTAssertEqual(moved.first?.captureWarning, "Secours")
        XCTAssertTrue(moved.allSatisfy { $0.valid(for: new.notebook) && !$0.valid(for: old.notebook) })
        XCTAssertEqual(try queue.pending(other).count, 1, "Les autres files ne bougent pas")
        XCTAssertEqual(try queue.move(from: new, to: new), 0)
        XCTAssertEqual(try queue.discard(other), 1)
        XCTAssertEqual(try queue.queues().map(\.notebook), [new.notebook])
        // Jumelage : la clé durable seulement si les deux côtés l'ont ; sinon nouveau code.
        XCTAssertTrue(DirectCapturePairingPolicy.usesStoredKey(local: true, remote: true))
        XCTAssertFalse(DirectCapturePairingPolicy.usesStoredKey(local: true, remote: false))
        XCTAssertFalse(DirectCapturePairingPolicy.usesStoredKey(local: false, remote: true))
        XCTAssertFalse(DirectCapturePairingPolicy.usesStoredKey(local: true, remote: nil))
    }

    /// RG-169 : carnet supprimé → « Garder dans Fichiers » copie les octets d'origine puis vide la file ;
    /// une reprise retrouve le fichier déjà copié ; un fichier différent du même nom n'est jamais écrasé.
    /// Les nouveaux champs du protocole restent lisibles par une ancienne version (et inversement).
    func testRG169ExportKeepsQueuedPhotosAndProtocolStaysCompatible() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let gone = target(), queue = DirectCaptureOutbox(root: root.appendingPathComponent("Outbox"))
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3])
        let first = try DirectCapturePhoto(notebook: gone.notebook, autoCrop: true, data: jpeg)
        let second = try DirectCapturePhoto(notebook: gone.notebook, autoCrop: false, data: jpeg + Data([4]))
        try queue.append(first, to: gone); try queue.append(second, to: gone)
        let files = root.appendingPathComponent("Fichiers")
        XCTAssertEqual(try queue.export(gone, to: files), 2)
        XCTAssertTrue(try queue.pending(gone).isEmpty, "File vidée seulement après écriture")
        let written = try FileManager.default.contentsOfDirectory(at: files, includingPropertiesForKeys: nil)
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        XCTAssertEqual(written.count, 2)
        XCTAssertEqual(Set(try written.map { try Data(contentsOf: $0) }), [first.data, second.data], "Octets d'origine")
        XCTAssertTrue(written.allSatisfy { $0.pathExtension == "jpg" })
        XCTAssertEqual(try queue.export(gone, to: files), 0)

        // Reprise après interruption (fichier copié, file pas encore vidée) : pas d'erreur, pas de doublon.
        // Le nom suit la seconde de la prise : dans la même seconde que le premier export, c'est le même
        // fichier (octets identiques), réutilisé ; plus tard, un nouveau fichier. Jamais de doublon.
        let initialNames = Set(written.map(\.lastPathComponent))
        try queue.append(first, to: gone)
        let resumed = try XCTUnwrap(try queue.pending(gone).first)
        let resumedName = DirectCaptureQueuePolicy.exportName(queueFile: resumed.lastPathComponent, id: first.id, data: first.data)
        try first.data.write(to: files.appendingPathComponent(resumedName))
        XCTAssertEqual(try queue.export(gone, to: files), 1)
        XCTAssertEqual(Set(try FileManager.default.contentsOfDirectory(atPath: files.path)), initialNames.union([resumedName]))
        XCTAssertEqual(try Data(contentsOf: files.appendingPathComponent(resumedName)), first.data)
        XCTAssertTrue(try queue.pending(gone).isEmpty)
        // Même nom mais contenu différent : on n'écrase rien et la photo reste dans la file.
        try queue.append(second, to: gone)
        let clash = try XCTUnwrap(try queue.pending(gone).first)
        try Data([9, 9]).write(to: files.appendingPathComponent(
            DirectCaptureQueuePolicy.exportName(queueFile: clash.lastPathComponent, id: second.id, data: second.data)))
        XCTAssertThrowsError(try queue.export(gone, to: files))
        XCTAssertEqual(try queue.pending(gone).count, 1, "Rien de perdu en cas de conflit")

        // Clichés de secours d'un carnet supprimé définitivement.
        let drafts = CourseDraftStore(folder: root.appendingPathComponent("Drafts"))
        let draft = CourseCaptureDraft(data: jpeg, autoCrop: true)
        try drafts.save(draft)
        let kept = root.appendingPathComponent("Secours")
        XCTAssertEqual(try drafts.export(to: kept), 1)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: kept.path).count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: drafts.folder.path), "Journal vidé après copie")
        XCTAssertEqual(try CourseDraftStore(folder: root.appendingPathComponent("Vide")).export(to: kept), 0)

        // Compatibilité : nouveaux champs ignorés par une ancienne version, absents → nil.
        struct OldMessage: Codable { let kind: String; var id: UUID?; var accepted: Bool? }
        let encoder = PropertyListEncoder(); encoder.outputFormat = .binary
        let modern = DirectCaptureMessage(kind: "ack", id: first.id, accepted: false, trashed: [gone.notebook])
        let old = try PropertyListDecoder().decode(OldMessage.self, from: encoder.encode(modern))
        XCTAssertEqual(old.kind, "ack"); XCTAssertEqual(old.accepted, false)
        let fromOld = try PropertyListDecoder().decode(DirectCaptureMessage.self, from: encoder.encode(OldMessage(kind: "confirm")))
        XCTAssertNil(fromOld.queued); XCTAssertNil(fromOld.trashed); XCTAssertNil(fromOld.missing)
    }

    func testDirectCaptureReceiptSurvivesReopeningAndRejectsChangedContent() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let notebook = UUID(), sender = UUID()
        let photo = try DirectCapturePhoto(notebook: notebook, autoCrop: true, data: Data([9, 8, 7]))
        let ledger = DirectCaptureReceipts(root: root)
        XCTAssertFalse(try ledger.contains(photo, sender: sender))
        try ledger.record(photo, sender: sender)
        let reopened = DirectCaptureReceipts(root: root)
        XCTAssertTrue(try reopened.contains(photo, sender: sender))
        XCTAssertFalse(try reopened.contains(photo, sender: UUID()))
        try reopened.record(photo, sender: sender)
        let changed = try DirectCapturePhoto(id: photo.id, notebook: notebook, autoCrop: true, data: Data([1]))
        XCTAssertThrowsError(try reopened.contains(changed, sender: sender))
        XCTAssertThrowsError(try reopened.record(changed, sender: sender))
    }
    func testDirectCaptureAuthenticatedSessionFreshKeysAndReplayRejection() throws {
        let client = P256.KeyAgreement.PrivateKey(), server = P256.KeyAgreement.PrivateKey()
        let cp = client.publicKey.x963Representation, sp = server.publicKey.x963Representation
        let cn = DirectCaptureCrypto.random(), sn = DirectCaptureCrypto.random(), a = UUID(), b = UUID()
        let transcript = DirectCaptureCrypto.transcript(client: a, server: b, clientPublic: cp, serverPublic: sp,
                                                       clientNonce: cn, serverNonce: sn)
        let lhs = try DirectCaptureCrypto.keys(privateKey: client, peerPublic: sp, clientNonce: cn, serverNonce: sn,
                                               transcript: transcript, trusted: nil)
        let rhs = try DirectCaptureCrypto.keys(privateKey: server, peerPublic: cp, clientNonce: cn, serverNonce: sn,
                                               transcript: transcript, trusted: nil)
        XCTAssertEqual(lhs.pair, rhs.pair); XCTAssertEqual(lhs.session, rhs.session)
        XCTAssertEqual(DirectCaptureCrypto.code(transcript).count, 7)
        let newer = DirectCaptureCrypto.random()
        let nextTranscript = DirectCaptureCrypto.transcript(client: a, server: b, clientPublic: cp, serverPublic: sp,
                                                            clientNonce: newer, serverNonce: sn)
        let next = try DirectCaptureCrypto.keys(privateKey: client, peerPublic: sp, clientNonce: newer, serverNonce: sn,
                                                transcript: nextTranscript, trusted: lhs.pair)
        XCTAssertEqual(next.pair, lhs.pair); XCTAssertNotEqual(next.session, lhs.session)
        let payload = Data([1, 4, 9])
        let sealed = try ShareCrypto.seal(payload, key: lhs.session, direction: 1, counter: 1)
        XCTAssertEqual(try ShareCrypto.open(sealed, key: rhs.session, direction: 1, counter: 1), payload)
        XCTAssertThrowsError(try ShareCrypto.open(sealed, key: next.session, direction: 1, counter: 1))
        XCTAssertThrowsError(try ShareCrypto.open(sealed, key: rhs.session, direction: 1, counter: 2))
        XCTAssertThrowsError(try ShareCrypto.open(sealed, key: rhs.session, direction: 2, counter: 1))
        let wrong = try DirectCaptureCrypto.keys(privateKey: server, peerPublic: cp, clientNonce: cn, serverNonce: sn,
                                                 transcript: transcript, trusted: DirectCaptureCrypto.random())
        XCTAssertThrowsError(try ShareCrypto.open(sealed, key: wrong.session, direction: 1, counter: 1))
    }
    func testReconnectRequiresSameAuthenticatedPeer() {
        let previous = UUID(), stranger = UUID()
        XCTAssertTrue(DirectCaptureReconnectPolicy.canReplace(previous: previous, candidate: previous, trusted: true, confirmed: true))
        XCTAssertFalse(DirectCaptureReconnectPolicy.canReplace(previous: previous, candidate: stranger, trusted: true, confirmed: true))
        XCTAssertFalse(DirectCaptureReconnectPolicy.canReplace(previous: previous, candidate: previous, trusted: false, confirmed: true))
        XCTAssertFalse(DirectCaptureReconnectPolicy.canReplace(previous: previous, candidate: previous, trusted: true, confirmed: false))
        XCTAssertFalse(DirectCaptureReconnectPolicy.canReplace(previous: nil, candidate: previous, trusted: true, confirmed: true))
        // Le champ de jumelage est facultatif sur le fil. Une valeur absente
        // ne constitue jamais une confirmation, même avec une clé existante.
        let absentPairing: Bool? = nil
        XCTAssertFalse(DirectCaptureReconnectPolicy.canReplace(previous: previous, candidate: previous, trusted: true, confirmed: absentPairing == true))
    }

    func testDirectCaptureTargetAndPayloadValidation() throws {
        let t = target()
        XCTAssertTrue(t.sameDestination(as: .init(device: t.device, notebook: t.notebook, title: "Renommé")))
        XCTAssertFalse(t.sameDestination(as: target(t.device)))
        XCTAssertFalse(t.sameDestination(as: target(UUID(), t.notebook)))
        XCTAssertThrowsError(try DirectCapturePhoto(notebook: t.notebook, autoCrop: true, data: Data()))
        let photo = try DirectCapturePhoto(notebook: t.notebook, autoCrop: false, data: Data([1, 2]))
        XCTAssertTrue(photo.valid(for: t.notebook))
        XCTAssertFalse(photo.valid(for: UUID()))
        let encoder = PropertyListEncoder(); encoder.outputFormat = .binary
        let wire = try encoder.encode(DirectCaptureMessage(kind: "photo", photo: photo))
        let decoded = try PropertyListDecoder().decode(DirectCaptureMessage.self, from: wire)
        XCTAssertEqual(decoded.photo?.id, photo.id)
        XCTAssertEqual(decoded.photo?.data, photo.data)
        XCTAssertEqual(decoded.photo?.autoCrop, false)
    }

    func testRG147RevisionPacketAndReceiptIdentity() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let t = target(), sender = UUID(), logical = UUID(), packetID = UUID()
        let revision = CourseCaptureRevision(logicalID: logical, baseMediaID: logical)
        XCTAssertFalse(revision.valid(packetID: logical))
        XCTAssertTrue(revision.valid(packetID: packetID))
        let first = try DirectCapturePhoto(id: packetID, notebook: t.notebook, autoCrop: true,
                                           data: Data([4, 5, 6]), revision: revision)
        let decoded = try PropertyListDecoder().decode(DirectCapturePhoto.self,
                          from: PropertyListEncoder().encode(first))
        XCTAssertEqual(decoded.revision, revision)
        XCTAssertTrue(decoded.valid(for: t.notebook))
        let conflict = try DirectCapturePhoto(id: packetID, notebook: t.notebook, autoCrop: true,
                        data: first.data, revision: .init(logicalID: logical, baseMediaID: UUID()))
        XCTAssertEqual(first.digest, conflict.digest)
        XCTAssertNotEqual(first.receiptDigest, conflict.receiptDigest)
        let queue = DirectCaptureOutbox(root: root.appendingPathComponent("queue"))
        try queue.append(first, to: t)
        try queue.append(decoded, to: t)
        XCTAssertEqual(try queue.pending(t).count, 1)
        XCTAssertThrowsError(try queue.append(conflict, to: t))
        let ledger = DirectCaptureReceipts(root: root.appendingPathComponent("receipts"))
        try ledger.record(first, sender: sender)
        XCTAssertTrue(try ledger.contains(decoded, sender: sender))
        XCTAssertThrowsError(try ledger.contains(conflict, sender: sender))
    }

    func testRG147RevisionMergePreservesManualTextGeometryAndFiles() throws {
        let doc = UUID(), replacement = UUID(), earlier = UUID()
        var base = SlidePhoto(origin: .zero, width: 200, aspect: 1.5)
        base.text = "Original"; base.ocrText = "Original"; base.slot = 1
        var ours = base
        ours.captureMediaID = replacement
        ours.captureMediaHistory = [earlier]
        ours.version += 1
        var theirs = base
        theirs.text = "Notes personnelles"
        theirs.origin = CGPoint(x: 12, y: 34)
        theirs.showNotes = false
        let merged = Merge.coursePhoto(base: base, ours: ours, theirs: theirs)
        XCTAssertEqual(merged.id, base.id)
        XCTAssertEqual(merged.mediaID, replacement)
        XCTAssertEqual(merged.text, theirs.text)
        XCTAssertEqual(merged.origin, theirs.origin)
        XCTAssertEqual(merged.showNotes, false)
        XCTAssertEqual(merged.slot, base.slot)
        XCTAssertEqual(Set(merged.retainedMediaIDs), Set([base.id, earlier, replacement]))
        let paths = LibraryPaths(root: FileManager.default.temporaryDirectory)
        XCTAssertEqual(Set(paths.photoFiles(doc, merged)), Set([base.id, earlier, replacement].flatMap {
            [paths.photoOriginal(doc, $0), paths.photoCropped(doc, $0)]
        }))
        let decoded = try JSONDecoder().decode(SlidePhoto.self, from: JSONEncoder().encode(merged))
        XCTAssertEqual(decoded, merged)
        var copy = merged
        copy.clearCaptureRevision()
        XCTAssertEqual(copy.retainedMediaIDs, [base.id])
    }

    /// RG-150/RG-154 : métadonnées de capture et ordre de superposition survivent à l'enregistrement, et un
    /// ancien fichier sans ces clés reste lisible sans rien inventer.
    func testRG150CaptureMetadataSurvivesSaveAndOldFilesStayReadable() throws {
        var photo = SlidePhoto(origin: CGPoint(x: 3, y: 4), width: 200, aspect: 1.5)
        photo.captureWarning = "Vue complémentaire"
        photo.captureMediaID = UUID()
        photo.captureMediaHistory = [UUID(), UUID()]
        photo.captureComposite = true
        photo.layerOrder = 3 // RG-154 : ordre de superposition conservé
        let decoded = try JSONDecoder().decode(SlidePhoto.self, from: JSONEncoder().encode(photo))
        XCTAssertEqual(decoded, photo)
        XCTAssertEqual(decoded.layerOrder, 3)
        XCTAssertEqual(decoded.retainedMediaIDs, photo.retainedMediaIDs)

        let plain = SlidePhoto(origin: .zero, width: 120, aspect: 1)
        let plainData = try JSONEncoder().encode(plain)
        let keys = try XCTUnwrap(JSONSerialization.jsonObject(with: plainData) as? [String: Any]).keys
        for key in ["captureWarning", "captureMediaID", "captureMediaHistory", "captureComposite", "layerOrder"] {
            XCTAssertFalse(keys.contains(key), "Clé \(key) écrite sans valeur")
        }
        let old = try JSONDecoder().decode(SlidePhoto.self, from: plainData)
        XCTAssertNil(old.captureWarning)
        XCTAssertNil(old.captureMediaID)
        XCTAssertNil(old.captureMediaHistory)
        XCTAssertNil(old.captureComposite)
        XCTAssertNil(old.layerOrder)
        XCTAssertEqual(old.mediaID, plain.id)
    }

    func testRG148CompositeCopyPreservesAllMedia() throws {
        var photo = SlidePhoto(origin: .zero, width: 200, aspect: 1.5)
        photo.captureMediaID = UUID()
        photo.captureMediaHistory = [UUID()]
        photo.captureComposite = true
        var copied = [UUID: UUID]()
        let clone = photo.duplicatingMedia { old, new in copied[old] = new }
        XCTAssertEqual(Set(copied.keys), Set(photo.retainedMediaIDs))
        XCTAssertEqual(Set(copied.values), Set(clone.retainedMediaIDs))
        XCTAssertNotEqual(clone.id, photo.id)
        XCTAssertEqual(clone.captureComposite, true)
        XCTAssertEqual(clone.mediaID, copied[photo.mediaID])
        XCTAssertTrue(Set(photo.retainedMediaIDs).isDisjoint(with: clone.retainedMediaIDs))
    }
    func testRG148FusionReceiptBindsIntent() throws {
        let t = target(), id = UUID(), logical = UUID()
        let normal = try DirectCapturePhoto(id: id, notebook: t.notebook, autoCrop: true, data: Data([1,2]),
                                            revision: .init(logicalID: logical, baseMediaID: logical))
        let fusion = try DirectCapturePhoto(id: id, notebook: t.notebook, autoCrop: true, data: normal.data,
                                            revision: .init(logicalID: logical, baseMediaID: logical, combineVisibleRegions: true))
        XCTAssertNotEqual(normal.receiptDigest, fusion.receiptDigest)
        let decoded = try PropertyListDecoder().decode(DirectCapturePhoto.self, from: PropertyListEncoder().encode(fusion))
        XCTAssertEqual(decoded.revision?.combineVisibleRegions, true)
        XCTAssertEqual(decoded.receiptDigest, fusion.receiptDigest)
    }

}
