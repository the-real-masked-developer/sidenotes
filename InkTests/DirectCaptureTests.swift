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
