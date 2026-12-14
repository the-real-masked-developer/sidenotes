import XCTest
import UIKit
import PencilKit
@testable import Sidenotes

final class EditorBoundaryTests: XCTestCase {
    @MainActor
    func testRG88LayoutMeasuresThroughPorts() {
        let layout = EditorLayoutController(gap: 28, minimumSize: CGSize(width: 100, height: 150))
        let a = UUID(), b = UUID()
        layout.replaceOrder([a, b])
        var measured: [UUID] = []
        XCTAssertTrue(layout.rebuild(horizontal: false, width: { _ in 100 }, height: {
            measured.append($0); return $0 == a ? 150 : 200
        }))
        XCTAssertEqual(measured, [a, b])
        XCTAssertEqual(layout.displayHeight(for: b, fallback: 0), 200)
        XCTAssertEqual(layout.displayHeight(for: UUID(), fallback: 42), 42)
        XCTAssertFalse(layout.rebuild(horizontal: false, width: { _ in 100 }, height: { $0 == a ? 150 : 200 }))
    }

    @MainActor
    func testRG88HistoryDoesNotConstructRedundantSnapshot() {
        let history = EditorHistoryController(initial: 1)
        var captures = 0
        XCTAssertFalse(history.recordIfChanged(matches: { $0 == 1 }, snapshot: { captures += 1; return 1 }))
        XCTAssertEqual(captures, 0)
        XCTAssertTrue(history.recordIfChanged(matches: { $0 == 2 }, snapshot: { captures += 1; return 2 }))
        XCTAssertEqual(captures, 1)
        XCTAssertEqual(history.undo(), 1)
    }

    @MainActor
    func testRG88MediaCacheOwnsRenderOnMiss() {
        let cache = EditorMediaCache()
        let page = UUID()
        var renders = 0
        let image = UIImage()
        let key = cache.thumbnailKey(page: page, contentVersion: 1, textVersion: 0, landscape: false, paper: "lined")
        _ = cache.preview(page: page, key: key) { renders += 1; return image }
        _ = cache.preview(page: page, key: key) { renders += 1; return UIImage() }
        XCTAssertEqual(renders, 1)
        cache.invalidate(page)
        let next = cache.thumbnailKey(page: page, contentVersion: 1, textVersion: 0, landscape: false, paper: "lined")
        XCTAssertNotEqual(key, next)
        _ = cache.preview(page: page, key: next) { renders += 1; return image }
        XCTAssertEqual(renders, 2)
    }

    @MainActor
    func testRG88PreferencesOwnInputModeAndInkConfiguration() throws {
        let suite = "Sidenotes.RG88." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = EditorToolPreferences(defaults: defaults, defaultFingerDrawing: true)
        XCTAssertTrue(preferences.showHandTool)
        preferences.pencilSeen = true
        XCTAssertFalse(preferences.showHandTool)
        preferences.fingerDrawing = false
        XCTAssertFalse(defaults.bool(forKey: "fingerDrawing"))
        XCTAssertTrue(defaults.bool(forKey: "pencilSeen"))
        XCTAssertEqual(preferences.engineInk(for: .pen)?.width, preferences.activePenWidths[preferences.penWidthIndex])
        XCTAssertNil(preferences.engineInk(for: .hand))
        XCTAssertEqual(preferences.smoothing(for: .hand), 0)
    }

    @MainActor
    func testRG88InkReloadReadsOnlyUnretainedPages() {
        let ink = EditorInkController()
        let a = UUID(), b = UUID()
        ink.replaceAll([a: PKDrawing()])
        var reads: [UUID] = []
        ink.reload(pages: [a, b], retaining: [a]) { reads.append($0); return PKDrawing() }
        XCTAssertEqual(reads, [b])
        XCTAssertEqual(Set(ink.drawings.keys), [a, b])
        XCTAssertEqual(ink.drawingRevision, 1)
        ink.reload(pages: [b], retaining: [b]) { reads.append($0); return PKDrawing() }
        XCTAssertEqual(reads, [b])
        XCTAssertNil(ink.drawings[a])
    }

    @MainActor
    func testRG88SelectionMovesWithoutDocumentOrStore() {
        let controller = EditorSelectionController()
        let page = UUID()
        let box = TextBox(text: "Note", center: CGPoint(x: 20, y: 30), width: 60, fontSize: 12, colorHex: "#000000")
        controller.selection = EditorSelection(pageID: page, strokes: [], boxes: [box], images: [],
                                               bounds: CGRect(x: 0, y: 0, width: 100, height: 100))
        let target = CGRect(x: 12, y: 18, width: 100, height: 100)
        controller.transform(to: target, pageHeight: 800)
        XCTAssertEqual(controller.selection?.bounds, target)
        XCTAssertEqual(controller.selection?.boxes[0].center, CGPoint(x: 32, y: 48))
        XCTAssertEqual(controller.selection?.boxes[0].fontSize, 12)
    }

    @MainActor
    func testRG173CornerScalesTextSidesReflowAndChosenSizeStaysInPage() {
        let controller = EditorSelectionController()
        let page = UUID()
        var box = TextBox(text: "**✦ Essentiel**\n• un\n• deux", center: CGPoint(x: 200, y: 200), width: 200,
                          fontSize: 12, colorHex: "#2B2F3A")
        box.ai = true
        box.autoFit = true
        let start = EditorSelectionController.bounds(of: EditorSelection(pageID: page, strokes: [], boxes: [box], images: [],
                                                                         bounds: .zero), pageHeight: 842)
        controller.selection = EditorSelection(pageID: page, strokes: [], boxes: [box], images: [], bounds: start)
        // Coin tiré (×1,5) : le texte grandit avec la zone, comme dans l'aperçu du geste.
        controller.transform(to: CGRect(x: start.minX, y: start.minY, width: start.width * 1.5, height: start.height * 1.5),
                             pageHeight: 842)
        XCTAssertEqual(controller.selection?.boxes[0].fontSize, 18)
        XCTAssertEqual(controller.selection?.boxes[0].width ?? 0, 300, accuracy: 0.01)
        // Côté tiré : plus large seulement, le texte garde sa taille.
        let wide = controller.selection?.bounds ?? .zero
        controller.transform(to: CGRect(x: wide.minX, y: wide.minY, width: wide.width * 1.3, height: wide.height), pageHeight: 842)
        XCTAssertEqual(controller.selection?.boxes[0].fontSize, 18)
        // Simple déplacement : taille inchangée.
        let moved = controller.selection?.bounds ?? .zero
        controller.transform(to: moved.offsetBy(dx: 30, dy: 40), pageHeight: 842)
        XCTAssertEqual(controller.selection?.boxes[0].fontSize, 18)
        // A+ sur une zone près du bas : la taille choisie s'affiche vraiment, la zone remonte dans la page.
        var low = box
        low.center.y = 800
        XCTAssertLessThan(EditorSelectionController.shownFontSize(low, pageHeight: 842), 12)
        let bigger = EditorSelectionController.resized(low, fontSize: 24, pageWidth: 595, pageHeight: 842, displayHeight: 842)
        XCTAssertEqual(bigger.fontSize, 24)
        XCTAssertEqual(EditorSelectionController.shownFontSize(bigger, pageHeight: 842), 24)
        let frame = EditorSelectionController.frame(of: bigger, pageHeight: 842)
        XCTAssertLessThanOrEqual(frame.maxY, 842 - PageMetrics.margin)
        XCTAssertGreaterThanOrEqual(frame.minY, PageMetrics.margin / 2)
        // Zone haute : A− garde le haut en place.
        let smaller = EditorSelectionController.resized(box, fontSize: 10, pageWidth: 595, pageHeight: 842, displayHeight: 842)
        XCTAssertEqual(EditorSelectionController.frame(of: smaller, pageHeight: 842).minY,
                       EditorSelectionController.frame(of: box, pageHeight: 842).minY, accuracy: 0.01)
    }

    @MainActor
    func testRG88PaginationDoesNotLoseTextWhenPageCreationFails() {
        let controller = EditorRichTextController()
        let a = UUID(), b = UUID()
        let original = NSAttributedString(string: "Première" + RichText.pageBreak + "Seconde", attributes: RichText.defaultStyle.attributes)
        let size = CGSize(width: 400, height: 2000)
        let failed = controller.paginate(page: a, text: original, cursor: original.length,
            nextPage: { _ in nil }, loadText: { _ in NSAttributedString() },
            size: { _ in size }, createPage: { _ in nil })
        XCTAssertFalse(failed.createdPage)
        XCTAssertEqual(failed.text.string, original.string)
        XCTAssertEqual(controller.cachedTexts[a]?.string, original.string)
        var added = false
        let success = controller.paginate(page: a, text: original, cursor: original.length,
            nextPage: { $0 == a && added ? b : nil }, loadText: { _ in NSAttributedString() },
            size: { _ in size }, createPage: { _ in added = true; return b })
        XCTAssertTrue(success.createdPage)
        XCTAssertEqual(success.cursorPage, b)
        XCTAssertEqual((controller.cachedTexts[a]?.string ?? "") + (controller.cachedTexts[b]?.string ?? ""), original.string)
    }

    @MainActor
    func testRG88PersistencePortConfirmsOnlySuccessfulWrite() {
        let persistence = EditorPersistenceController()
        let page = UUID()
        persistence.record(at: 1)
        func prepare() -> EditorPersistenceController.Prepared {
            persistence.prepare(pages: [page], drawings: [:], boxes: [:], images: [:], photos: [:], selection: nil)
        }
        let failure = persistence.write(prepare(), save: { notes in
            XCTAssertEqual(notes[page]?.inkDirty, true); return []
        }, hasPendingWrites: { true })
        XCTAssertFalse(failure.confirmed)
        XCTAssertTrue(persistence.isDirty)
        XCTAssertEqual(prepare().notes[page]?.inkDirty, true)
        let success = persistence.write(prepare(), save: { _ in [page] }, hasPendingWrites: { false })
        XCTAssertTrue(success.confirmed)
        XCTAssertEqual(success.merged, [page])
        XCTAssertFalse(persistence.isDirty)
        XCTAssertEqual(prepare().notes[page]?.inkDirty, false)
    }

    @MainActor
    func testRG88CancelledSyncLoopCannotPoll() async {
        let sync = EditorSyncController()
        var polls = 0
        let task = Task { @MainActor in
            await sync.run(waitingForCapture: { true }, lowPower: { false }, isActive: { true },
                           poll: { polls += 1 })
        }
        task.cancel()
        await task.value
        XCTAssertEqual(polls, 0)
    }

    @MainActor
    func testRG88CaptureRequestTransitionsAndNotesExclusion() {
        let capture = EditorCaptureController()
        let now = Date(), page = UUID()
        let remote = CaptureRequest(id: UUID(), page: page, from: "Mac", device: "remote", date: now)
        XCTAssertNil(capture.receive(current: remote, device: "local", now: now))
        XCTAssertEqual(capture.pendingCaptureRequest?.id, remote.id)
        capture.declinePending()
        XCTAssertNil(capture.pendingCaptureRequest)
        _ = capture.receive(current: remote, device: "local", now: now)
        XCTAssertNil(capture.pendingCaptureRequest)
        let own = CaptureRequest(id: UUID(), page: page, from: "iPad", device: "local", date: now)
        capture.waitingCapture = own
        XCTAssertNil(capture.receive(current: own, device: "local", now: now))
        XCTAssertEqual(capture.receive(current: nil, device: "local", now: now)?.id, own.id)
        XCTAssertEqual(capture.receivedCaptureToken, 1)
        XCTAssertNil(capture.receive(current: nil, device: "local", now: now))
        XCTAssertEqual(capture.receivedCaptureToken, 1)
        XCTAssertTrue(capture.beginNotes(photo: page))
        XCTAssertFalse(capture.beginNotes(photo: page))
        capture.finishNotes(photo: page)
        XCTAssertTrue(capture.beginNotes(photo: page))
    }
}
