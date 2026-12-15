import XCTest
import UIKit
import CoreGraphics
@testable import Sidenotes

final class Swift6MigrationTests: XCTestCase {
    func testM03CameraAnalysisRejectsOldEpochsWithoutStartingHardware() {
        let pipeline = CameraCapturePipeline(onReady: { _, _ in }, onFrame: { _, _, _, _, _ in },
                                             onPhoto: { _, _ in })
        XCTAssertFalse(pipeline.accepts(generation: 0, epoch: 0))
        pipeline.setAnalysis(generation: 1, paused: false, continuous: true)
        XCTAssertTrue(pipeline.accepts(generation: 1, epoch: 1))
        pipeline.setAnalysis(generation: 1, paused: false, continuous: true)
        XCTAssertTrue(pipeline.accepts(generation: 1, epoch: 1), "Transition identique : pas d'invalidation")
        pipeline.setAnalysis(generation: 1, paused: true, continuous: true)
        XCTAssertFalse(pipeline.accepts(generation: 1, epoch: 1))
        XCTAssertFalse(pipeline.accepts(generation: 1, epoch: 2))
        pipeline.setAnalysis(generation: 1, paused: false, continuous: true)
        XCTAssertFalse(pipeline.accepts(generation: 1, epoch: 1))
        XCTAssertTrue(pipeline.accepts(generation: 1, epoch: 3))
        pipeline.setAnalysis(generation: 2, paused: false, continuous: true)
        XCTAssertFalse(pipeline.accepts(generation: 1, epoch: 3))
        XCTAssertTrue(pipeline.accepts(generation: 2, epoch: 4))
        XCTAssertNil(pipeline.currentSignature(), "Nouvelle session : aucun résultat ancien")
        // RG-152/153 : référence, recherche et orientation du masque n'invalident aucune analyse.
        pipeline.setCourse(active: true, reference: [UInt8](repeating: 128, count: SlideChange.count * 7), seeking: true)
        pipeline.setCaptureTurns(-1)
        pipeline.setSensor(continuous: true, visible: false, seeking: true)
        XCTAssertTrue(pipeline.accepts(generation: 2, epoch: 4))
    }

    func testM03CameraUnavailableCaptureReturnsOriginalRequest() async {
        let request = UUID()
        let received: Bool = await withCheckedContinuation { continuation in
            let pipeline = CameraCapturePipeline(onReady: { _, _ in }, onFrame: { _, _, _, _, _ in },
                onPhoto: { id, data in
                    continuation.resume(returning: id == request && data == nil)
                })
            // Sans session matérielle : le résultat doit libérer le déclencheur.
            pipeline.capture(request: request, angle: 90, flashRaw: 0)
        }
        XCTAssertTrue(received)
    }

    @MainActor
    func testM03PDFPresentationAndExportLoadersPreserveGeometry() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let paths = LibraryPaths(root: directory)
        let date = Date()
        var slide = Slide(id: UUID(), hasPhoto: false, quad: .full, detectedQuad: .full,
                          enhance: false, text: "Test PDF", ocrText: "", createdAt: date, version: 0)
        slide.pdfAspect = 2
        let doc = ScanDocument(id: UUID(), title: "Test", createdAt: date, updatedAt: date, slides: [slide])
        try FileManager.default.createDirectory(at: paths.folder(doc.id), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = paths.pdfPage(doc.id, slide.id)
        let bounds = CGRect(x: 0, y: 0, width: 120, height: 240)
        let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            context.beginPage()
            context.cgContext.setFillColor(UIColor.black.cgColor)
            context.cgContext.fill(CGRect(x: 10, y: 20, width: 30, height: 40))
        }
        try data.write(to: url)
        let document = try XCTUnwrap(PDFPageCache.document(url))
        XCTAssertTrue(document === PDFPageCache.document(url))
        let displayed = paths.content(slide, in: doc, loadPDF: PDFPageCache.page) { _ in nil }
        let exported = await Self.readForExport(paths, slide: slide, doc: doc)
        XCTAssertEqual(displayed.pdfPage?.getBoxRect(.mediaBox), bounds)
        XCTAssertEqual(exported.pdfPage?.getBoxRect(.mediaBox), bounds)
        XCTAssertEqual(displayed.text, exported.text)
        XCTAssertEqual(displayed.minHeight, exported.minHeight)
        XCTAssertEqual(try Data(contentsOf: url), data, "Les sources restent intactes")
        XCTAssertNil(PDFPageCache.uncachedPage(directory.appendingPathComponent("missing.pdf")))
    }

    // Reproduit la frontière d'isolation de l'export, sans Sendable forcé.
    @concurrent nonisolated private static func readForExport(
        _ paths: LibraryPaths, slide: Slide, doc: ScanDocument
    ) async -> sending PageContent {
        paths.content(slide, in: doc) { _ in nil }
    }

    func testM03ConcurrentCaptionMeasurementsRemainStable() async {
        let samples = await withTaskGroup(of: CGFloat.self) { group in
            for _ in 0..<32 {
                group.addTask {
                    var photo = SlidePhoto(origin: .zero, width: 180, aspect: 1.5)
                    photo.text = String(repeating: "Texte de la diapo ", count: 40)
                    return photo.autoSize
                }
            }
            var values: [CGFloat] = []
            for await value in group { values.append(value) }
            return values
        }
        XCTAssertEqual(samples.count, 32)
        XCTAssertEqual(Set(samples).count, 1)
        XCTAssertTrue(samples.allSatisfy { $0.isFinite && $0 > 0 })
    }

    /// RG-174 : RenderBox libère les images Metal sur un fil d'arrière-plan.
    /// Le rappel de libération ne doit porter aucune vérification du fil
    /// principal (plantage EXC_BREAKPOINT v1.0.353) et doit rendre la mémoire
    /// exactement une fois, depuis le fil qui libère l'image.
    @MainActor
    func testRG174ImageReleasedOffMainThreadFreesItsOwner() throws {
        final class Owner {
            let bytes = UnsafeMutableRawPointer.allocate(byteCount: 64, alignment: 16)
            let freed: @Sendable (Bool) -> Void
            init(freed: @escaping @Sendable (Bool) -> Void) {
                self.freed = freed
                bytes.initializeMemory(as: UInt8.self, repeating: 0xFF, count: 64)
            }
            deinit { freed(Thread.isMainThread); bytes.deallocate() }
        }
        final class Slot: @unchecked Sendable { var image: CGImage? }
        let released = expectation(description: "propriétaire rendu hors du fil principal")
        let slot = Slot()
        do {
            let owner = Owner { onMain in
                XCTAssertFalse(onMain, "Libération attendue sur le fil qui relâche l'image")
                released.fulfill()
            }
            let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
            let provider = try XCTUnwrap(RetainedImageProvider.make(owner: owner, bytes: owner.bytes, size: 64))
            slot.image = CGImage(width: 4, height: 4, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 16,
                                 space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                 provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        }
        XCTAssertEqual(slot.image?.width, 4, "L'image garde sa mémoire tant qu'elle vit")
        DispatchQueue.global(qos: .userInitiated).async { slot.image = nil }
        wait(for: [released], timeout: 5)
        let refused = Owner { _ in }
        XCTAssertNil(RetainedImageProvider.make(owner: refused, bytes: refused.bytes, size: 0))
    }
}
