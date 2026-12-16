import XCTest
import SwiftUI
import Metal
import PencilKit
import UIKit
@testable import Sidenotes

final class Metal4RenderingTests: XCTestCase {
    @MainActor
    func testRTI02MetalLivePreviewEligibility() {
        func allowed(_ metal: Bool, _ setting: Bool, _ nib: GPenTMath.Nib = .ball,
                     _ type: PKInk.InkType = .monoline, _ straight: Bool = false,
                     _ alpha: CGFloat = 1) -> Bool {
            GPenTEngine.permitsMetalPreview(experimentalMetal: metal, settingEnabled: setting,
                nib: nib, inkType: type, straight: straight, alpha: alpha)
        }
        XCTAssertFalse(allowed(false, false))
        XCTAssertFalse(allowed(false, true), "matériel ou source non admissible")
        XCTAssertFalse(allowed(true, false), "désactivation du réglage")
        XCTAssertTrue(allowed(true, true))
        XCTAssertTrue(allowed(true, true, .fountain, .pen))
        XCTAssertTrue(allowed(true, true, .brush, .pen))
        XCTAssertFalse(allowed(true, true, .marker))
        XCTAssertFalse(allowed(true, true, .ball, .pencil))
        XCTAssertFalse(allowed(true, true, .ball, .monoline, true))
        XCTAssertFalse(allowed(true, true, .ball, .monoline, false, 0.4))
    }

    @MainActor
    func testRTI04MarkerPreviewAdmission() {
        func allowed(_ metal: Bool, _ enabled: Bool, _ alpha: CGFloat, _ straight: Bool = false) -> Bool {
            GPenTEngine.permitsMetalMarkerPreview(experimentalMetal: metal, settingEnabled: enabled,
                inkType: .monoline, straight: straight, alpha: alpha)
        }
        XCTAssertTrue(allowed(true, true, 0.1))
        XCTAssertTrue(allowed(true, true, 0.85))
        XCTAssertFalse(allowed(true, true, 0.9))
        XCTAssertFalse(allowed(true, true, 0))
        XCTAssertFalse(allowed(false, true, 0.5))
        XCTAssertFalse(allowed(true, false, 0.5))
        XCTAssertTrue(allowed(true, true, 0.5, true), "droite : remplacement GPU")
        XCTAssertFalse(allowed(true, true, .nan))
    }

    @MainActor
    func testRTI07RegionalInkReceiptInvalidatedOnScroll() {
        let source = PageMarkerSource(experimentalMetal:true)
        let viewport = CGRect(x:0,y:0,width:100,height:100)
        source.setMarkerVisible(true,viewport:viewport)
        let region = CGRect(x:0,y:0,width:256,height:256)
        XCTAssertFalse(source.acknowledgeMetalInk(revision:0,scale:2,native:true,
            coverage:CGRect(x:200,y:200,width:100,height:100)))
        XCTAssertTrue(source.acknowledgeMetalInk(revision:0,scale:2,native:true,coverage:region))
        XCTAssertTrue(source.metalInkExact)
        source.setMarkerVisible(true,viewport:CGRect(x:10,y:10,width:100,height:100))
        XCTAssertTrue(source.metalInkExact)
        source.setMarkerVisible(true,viewport:CGRect(x:400,y:400,width:100,height:100))
        XCTAssertFalse(source.metalInkExact)
        XCTAssertNil(source.metalInkCoverage)
    }

    @MainActor
    func testRTI06StaticPlanePixelOrientationAndAlpha() async throws {
        #if !targetEnvironment(simulator)
        try await runDeviceCheck("RTI-06a")
        #endif
    }

    @MainActor
    func testRTI06UnifiedPageLayerOrderAndFactorPixels() async throws {
        #if !targetEnvironment(simulator)
        try await runDeviceCheck("RTI-06b")
        #endif
    }

    @MainActor
    func testRTI06MarkerInteractionAdmission() {
        let source = PageMarkerSource(experimentalMetal:true)
        XCTAssertFalse(source.liveGestureIsMarker)
        source.setLiveGestureActive(true,marker:true)
        XCTAssertTrue(source.liveGestureIsMarker)
        XCTAssertFalse(source.markerWorkAllowed)
        source.setLiveGestureActive(false)
        XCTAssertFalse(source.liveGestureIsMarker)
        XCTAssertTrue(source.markerWorkAllowed)
        source.setLiveGestureActive(true)
        XCTAssertFalse(source.liveGestureIsMarker)
        XCTAssertFalse(source.markerWorkAllowed)
        source.setLiveGestureActive(false)
        let normal = PageMarkerSource()
        normal.setLiveGestureActive(true,marker:true)
        XCTAssertFalse(normal.liveGestureIsMarker)
        XCTAssertTrue(normal.markerWorkAllowed)
    }

    func testRTI06OpaqueFactorBlendAlgebra() {
        for base in [0.0,0.2,0.5,1.0] {
            for color in [0.0,0.4,1.0] {
                for alpha in [0.0,0.1,0.5,0.85,1.0] {
                    let premultiplied = color*alpha
                    XCTAssertEqual(base*premultiplied+base*(1-alpha),base*(1-alpha+color*alpha),accuracy:1e-12)
                    XCTAssertEqual(premultiplied*(1-base)+base,base+(1-base)*color*alpha,accuracy:1e-12)
                }
            }
        }
    }

    @MainActor
    func testRTI05LayeredSelectionPreviewDoesNotReplaceCanonicalContent() {
        let page = UUID()
        let stroke = GPenTEngine.makeStroke(type:.pen,color:.black,
            samples:[(CGPoint(x:10,y:10),0,3),(CGPoint(x:80,y:10),0.1,3)],created:Date())
        var sel = EditorSelection(pageID:page,strokes:[stroke],boxes:[],images:[],bounds:CGRect(x:0,y:0,width:100,height:40))
        let layers = SelectionLayeredPreview(ink:nil,files:[:],marks:[],dark:false,pageHeight:100)
        sel.layeredPreview = layers
        XCTAssertNil(sel.preview)
        XCTAssertEqual(sel.layeredPreview?.id,layers.id)
        XCTAssertTrue(EditorInkEquality.sameRendering(sel.strokes,[stroke]))
        XCTAssertEqual(sel.pageID,page)
    }

    @MainActor
    func testRTI04R8FactorKernel() async throws {
        #if !targetEnvironment(simulator)
        try await runDeviceCheck("RTI-04")
        #endif
    }

    @MainActor
    func testRTI04MarkerEpochChangesOnlyOnNonAppend() {
        let source = PageMarkerSource(experimentalMetal: true)
        func marker(_ y: CGFloat) -> PKStroke {
            GPenTEngine.canonicalMarker(GPenTEngine.makeStroke(type: .monoline,
                color: UIColor.yellow.withAlphaComponent(0.5),
                samples: [(CGPoint(x: 10,y: y),0,8),(CGPoint(x: 80,y: y),0.1,8)],
                created: Date(), calibrate: false))
        }
        let a = marker(20), b = marker(40), c = marker(60)
        source.setDrawing(PKDrawing(strokes: [a]))
        let epoch = source.markerEpoch
        source.setDrawing(PKDrawing(strokes: [a,b]))
        XCTAssertEqual(source.markerEpoch, epoch)
        source.setDrawing(PKDrawing(strokes: [a,b,c]))
        XCTAssertEqual(source.markerEpoch, epoch)
        source.setDrawing(PKDrawing(strokes: [a,c]))
        XCTAssertNotEqual(source.markerEpoch, epoch)
    }

    @MainActor
    func testRTI05ObjectEraseIndexMatchesReference() {
        let strokes = (0..<6).map { i in
            GPenTEngine.makeStroke(type: .monoline, color: UIColor.yellow.withAlphaComponent(0.5),
                samples: [(CGPoint(x: 20, y: 20 + 20*i), 0, 4),
                          (CGPoint(x: 90, y: 20 + 20*i), 0.1, 4)],
                created: Date(), calibrate: false)
        }
        let outside = GPenTEngine.makeStroke(type: .monoline, color: UIColor.yellow.withAlphaComponent(0.5),
            samples: [(CGPoint(x: -160,y: -128),0,4),(CGPoint(x: -100,y: -128),0.1,4)],
            created: Date(), calibrate: false)
        let opaque = GPenTEngine.makeStroke(type: .pen, color: .black,
            samples: [(CGPoint(x: 125,y: 128),0,6),(CGPoint(x: 185,y: 128),0.1,6)],
            created: Date())
        var reference = PKDrawing(strokes: strokes + [outside, opaque])
        let index = InkEraser.ObjectIndex(reference)
        var working = reference
        let contacts = [CGPoint(x: 45,y: 20), CGPoint(x: 45,y: 200),
                        CGPoint(x: 45,y: 80), CGPoint(x: 45,y: 20),
                        CGPoint(x: 45,y: 120), CGPoint(x: -128,y: -128),
                        CGPoint(x: 128,y: 128)]
        for contact in contacts {
            let path = InkEraser.coverage([contact], width: 10)
            let expected = InkEraser.erase(reference, coverage: path, partial: false)
            let actual = index.erase(coverage: path)
            XCTAssertEqual(actual != nil, expected.changed)
            reference = expected.drawing
            if let actual { working = actual }
            XCTAssertTrue(EditorInkEquality.sameRendering(working.strokes, reference.strokes))
        }
    }

    @MainActor
    func testRTI05MetalLassoMixedObjects() async throws {
        #if !targetEnvironment(simulator)
        try await runDeviceCheck("RTI-05a")
        #endif
    }

    @MainActor
    func testRG141ComposedFallbackIsDeferredUntilInvalidation() throws {
        let source = PageMarkerSource(experimentalMetal: true)
        source.setMarkerVisible(true)
        let marker = GPenTEngine.makeStroke(type: .monoline,
            color: UIColor.yellow.withAlphaComponent(0.35),
            samples: [(CGPoint(x: 20,y: 20),0,8),(CGPoint(x: 80,y: 20),0.1,8)],
            created: Date(), calibrate: false)
        let pen = GPenTEngine.makeStroke(type: .pen,color: .black,
            samples: [(CGPoint(x: 30,y: 60),0,3),(CGPoint(x: 90,y: 60),0.1,3)],created: Date())
        let old = PKDrawing(strokes:[marker])
        let next = PKDrawing(strokes:[marker,pen])
        source.setDrawing(old)
        XCTAssertTrue(source.needsComposite)
        let before = source.writingRevision
        XCTAssertTrue(source.beginMetalAppend(expected:next))
        source.setDrawing(next)
        XCTAssertTrue(source.metalAppendPending)
        XCTAssertNil(source.writingRaster)
        XCTAssertNil(source.writingTiles)
        XCTAssertFalse(source.acknowledgeMetalInk(revision:before,scale:source.metalInkScale,native:false))
        XCTAssertTrue(source.metalAppendPending)
        XCTAssertTrue(source.acknowledgeMetalInk(revision:source.writingRevision,scale:source.metalInkScale,native:false))
        XCTAssertTrue(source.metalInkExact)
        XCTAssertFalse(source.metalAppendPending)
        XCTAssertNil(source.writingRaster)
        XCTAssertNil(source.writingTiles)
        source.invalidateMetalInk()
        XCTAssertFalse(source.metalInkExact)
        XCTAssertTrue(source.writingTiles != nil || source.writingRaster != nil)
    }

    @MainActor
    func testRTI07ExactInkSurvivesOnlyScaleChange() throws {
        let source = PageMarkerSource(experimentalMetal:true)
        source.setMarkerVisible(true)
        let pen = GPenTEngine.makeStroke(type:.pen,color:.black,
            samples:[(CGPoint(x:20,y:20),0,3),(CGPoint(x:100,y:20),0.1,3)],created:Date())
        source.setDrawing(PKDrawing(strokes:[pen]))
        let revision = source.writingRevision
        XCTAssertTrue(source.acknowledgeMetalInk(revision:revision,scale:source.metalInkScale,native:true))
        source.setDisplayScale(3.125)
        XCTAssertTrue(source.metalInkExact)
        XCTAssertEqual(source.writingRevision,revision)
        XCTAssertFalse(source.acknowledgeMetalInk(revision:revision,scale:2,native:true))
        XCTAssertTrue(source.acknowledgeMetalInk(revision:revision,scale:3.125,native:true))
        source.setDrawing(PKDrawing())
        XCTAssertFalse(source.metalInkExact)
    }

    @MainActor
    func testRTI06VectorMarkerFactorsAndHole() async throws {
        #if !targetEnvironment(simulator)
        try await runDeviceCheck("RTI-06c")
        #endif
    }

    @MainActor
    func testRTI05PathErasureWithoutMaskTexture() async throws {
        #if !targetEnvironment(simulator)
        try await runDeviceCheck("RTI-05c")
        #endif
    }

    @MainActor
    func testRG142ThumbnailBudgetAndLiveCadence() {
        let rect = CGRect(x:0,y:0,width:900,height:50_000)
        let scale = PageInkRaster.effectiveResolution(rect:rect,scale:0.9,pixelBudget:2_000_000)!
        XCTAssertLessThanOrEqual(rect.width*rect.height*scale*scale,2_000_001)
        XCTAssertLessThanOrEqual(rect.height*scale,4096.0001)
        XCTAssertEqual(PageInkRaster.effectiveResolution(rect:CGRect(x:0,y:0,width:595,height:842),
            scale:0.9,pixelBudget:2_000_000),0.9)
        XCTAssertTrue(LiveStrokeCadence.shouldOfferImmediately(now:1,last:nil,displayFPS:120))
        XCTAssertFalse(LiveStrokeCadence.shouldOfferImmediately(now:1.004,last:1,displayFPS:120))
        XCTAssertTrue(LiveStrokeCadence.shouldOfferImmediately(now:1.009,last:1,displayFPS:120))
        XCTAssertFalse(LiveStrokeCadence.shouldOfferImmediately(now:1.009,last:1,displayFPS:60))
        XCTAssertTrue(LiveStrokeCadence.shouldOfferImmediately(now:1.017,last:1,displayFPS:60))
    }

    @MainActor
    func testRTI07SignedThumbnailReduction() async throws {
        let plan = try XCTUnwrap(InkThumbnailReductionPlan(keys:[.init(x:-1,y:0),.init(x:1,y:1)],scale:4))
        XCTAssertEqual(plan.divisor,8)
        XCTAssertEqual(plan.width,192)
        XCTAssertEqual(plan.rect,CGRect(x:-128,y:0,width:384,height:256))
        #if !targetEnvironment(simulator)
        try await runDeviceCheck("RTI-07")
        #endif
    }

    @MainActor
    func testRTI03FinalCoverageSubtileTransfer() async throws {
        #if !targetEnvironment(simulator)
        try await runDeviceCheck("RTI-03a")
        #endif
    }

    @MainActor
    func testRTI05MetalLassoMatchesReference() async throws {
        #if !targetEnvironment(simulator)
        try await runDeviceCheck("RTI-05b")
        #endif
    }

    @MainActor
    func testRTI05PersistentMaskGeometry() throws {
        let path = CGMutablePath()
        path.addRect(CGRect(x: -5,y: -5,width: 25,height: 25))
        let edges = try XCTUnwrap(PersistentMaskEdges.make(path, rect: CGRect(x: -5,y: -5,width: 30,height: 30),scale: 2))
        XCTAssertEqual(edges.count,4)
        XCTAssertNil(PersistentMaskEdges.make(path,rect: CGRect(x: 0,y: 0,width: 30,height: 30),scale: 0))
    }

    @MainActor
    func testRTI05PersistentMaskDoesNotEraseUnderlyingStroke() async throws {
        #if !targetEnvironment(simulator)
        try await runDeviceCheck("RTI-05d")
        #endif
    }

    @MainActor
    func testRTI03AdoptExactRasterWithoutComposition() async throws {
        #if !targetEnvironment(simulator)
        try await runDeviceCheck("RTI-03b")
        #endif
    }

    @MainActor
    func testRTI03LazySourceOnlyLoadsChangedTiles() async throws {
        #if !targetEnvironment(simulator)
        try await runDeviceCheck("RTI-03c")
        #endif
    }

    @MainActor
    func testRG140SmoothLiveStrokeAndCadence() throws {
        let grid = try XCTUnwrap(RenderTileGrid(width: 256, height: 256))
        let controls = try [(20, 20, 2), (60, 75, 4), (100, 25, 3), (150, 90, 6), (210, 40, 2)].map {
            try XCTUnwrap(LiveStrokePoint(x: Float($0.0), y: Float($0.1), radius: Float($0.2)))
        }
        var incremental = LiveStrokePlan(grid: grid, smoothCurves: true)
        let initial = try XCTUnwrap(incremental.update(appending: [controls[0]], tail: Array(controls[1...2])))
        XCTAssertTrue(initial.allSatisfy { $0.append.isEmpty })
        let first = try XCTUnwrap(incremental.update(appending: Array(controls[1...2]), tail: [controls[3]]))
        let second = try XCTUnwrap(incremental.update(appending: [controls[3]], tail: [controls[4]]))
        var reference = LiveStrokePlan(grid: grid, smoothCurves: true)
        let whole = try XCTUnwrap(reference.update(appending: Array(controls.prefix(4)), tail: [controls[4]]))
        XCTAssertEqual(first.flatMap(\.append) + second.flatMap(\.append), whole.flatMap(\.append))
        XCTAssertEqual(second.flatMap(\.tail), whole.flatMap(\.tail))
        XCTAssertGreaterThan(whole.flatMap(\.append).count, 2)
        XCTAssertEqual(whole.flatMap(\.append).first?.start, controls[0].value)
        XCTAssertEqual(whole.flatMap(\.tail).last?.end, controls[4].value)
        let segments = whole.flatMap(\.append) + whole.flatMap(\.tail)
        XCTAssertTrue(zip(segments, segments.dropFirst()).allSatisfy { $0.0.end == $0.1.start })
        XCTAssertEqual(incremental.update(appending: [], tail: [controls[4]]), [])
        XCTAssertEqual(LiveStrokeCadence.preferredFPS(metal: true, profileFPS: 60, displayFPS: 120), 120)
        XCTAssertEqual(LiveStrokeCadence.preferredFPS(metal: true, profileFPS: 120, displayFPS: 60), 60)
        XCTAssertEqual(LiveStrokeCadence.preferredFPS(metal: false, profileFPS: 60, displayFPS: 120), 60)
    }

    @MainActor
    func testRG140CurvedGPUIncrementalPixels() async throws {
        #if !targetEnvironment(simulator)
        try await runDeviceCheck("RG-140")
        #endif
    }

    @MainActor
    func testRTI02LiveDrawableCrop() throws {
        let grid = try XCTUnwrap(RenderTileGrid(width: 2048, height: 2048, edge: 256))
        let crop = try XCTUnwrap(LiveStrokePresentationCrop.rect(for: [.init(x: 2, y: 3)], grid: grid, previous: nil))
        XCTAssertEqual(crop, CGRect(x: 256, y: 512, width: 768, height: 768))
        XCTAssertEqual(LiveStrokePresentationCrop.rect(for: [.init(x: 3, y: 3)], grid: grid, previous: crop), crop)
        let expanded = try XCTUnwrap(LiveStrokePresentationCrop.rect(for: [.init(x: 2, y: 3), .init(x: 7, y: 3)], grid: grid, previous: crop))
        XCTAssertTrue(expanded.contains(crop))
        XCTAssertEqual(expanded.maxX, 2048)
        XCTAssertEqual(LiveStrokePresentationCrop.rect(for: [], grid: grid, previous: expanded), expanded)
        XCTAssertNil(LiveStrokePresentationCrop.rect(for: [.init(x: -1, y: 0)], grid: grid, previous: expanded))
    }

    @MainActor
    func testRTI03InkTilePlanExactChanges() throws {
        let a = UUID(), b = UUID(), c = UUID()
        let left = RenderTile(x: -1, y: 0), right = RenderTile(x: 0, y: 0)
        let previous = [left: [a], right: [b]]
        let updated = try XCTUnwrap(InkTileCachePlan.diff(previous: previous,
            next: [left: [a, c], right: [b]], sameScene: true))
        XCTAssertEqual(updated.changes, [.init(tile: left, action: .append(from: 1)),
                                         .init(tile: right, action: .keep)])
        let erased = try XCTUnwrap(InkTileCachePlan.diff(previous: [left: [a,c], right: [b]],
            next: [left: [c]], sameScene: true))
        XCTAssertEqual(erased.changes, [.init(tile: left, action: .rebuild)])
        XCTAssertEqual(erased.removed, [right])
        XCTAssertTrue(try XCTUnwrap(InkTileCachePlan.diff(previous: previous, next: previous,
            sameScene: false)).changes.allSatisfy { $0.action == .rebuild })
        XCTAssertNil(InkTileCachePlan.diff(previous: previous, next: [left: []], sameScene: true))
    }

    @MainActor
    func testRTI03GPUInkTileAppendMatchesRebuild() async throws {
        #if !targetEnvironment(simulator)
        try await runDeviceCheck("RTI-03d")
        #else
        XCTAssertEqual(InkTileCachePlan.maxTiles, 40)
        #endif
    }

    @MainActor
    func testRTI02LiveStrokeSparsePlan() throws {
        var plan = LiveStrokePlan(grid: try XCTUnwrap(RenderTileGrid(width: 384, height: 128, edge: 128)))
        let a = try XCTUnwrap(LiveStrokePoint(x: 20, y: 30, radius: 5))
        let b = try XCTUnwrap(LiveStrokePoint(x: 150, y: 30, radius: 5))
        let c = try XCTUnwrap(LiveStrokePoint(x: 180, y: 30, radius: 5))
        let d = try XCTUnwrap(LiveStrokePoint(x: 180, y: 65, radius: 7))
        let initial = try XCTUnwrap(plan.update(appending: [a], tail: [b]))
        XCTAssertEqual(initial.count, 2)
        XCTAssertEqual(initial[0].append.count, 1)
        XCTAssertEqual(initial[1].append.count, 0)
        XCTAssertTrue(try XCTUnwrap(plan.update(appending: [], tail: [b])).isEmpty)
        let promoted = try XCTUnwrap(plan.update(appending: [b], tail: [c]))
        XCTAssertTrue(promoted.allSatisfy { $0.append.count == 1 })
        let tail = try XCTUnwrap(plan.update(appending: [], tail: [d]))
        XCTAssertEqual(tail.map(\.tile), [RenderTile(x: 1, y: 0)])
        XCTAssertTrue(tail[0].append.isEmpty)
        let removed = try XCTUnwrap(plan.update(appending: [], tail: []))
        XCTAssertTrue(removed.allSatisfy { $0.append.isEmpty && $0.tail.isEmpty })
        XCTAssertEqual(plan.settledCount, 2)
        XCTAssertNil(plan.update(appending: [], tail: Array(repeating: a, count: 65)))
        XCTAssertEqual(plan.lastStable, b)
    }

    @MainActor
    func testRTI02FeedCoalescesWhileGPUIsBusy() throws {
        var feed = LiveStrokeFeed()
        let a = try XCTUnwrap(LiveStrokePoint(x: 10, y: 10, radius: 2))
        let b = try XCTUnwrap(LiveStrokePoint(x: 20, y: 10, radius: 2))
        let c = try XCTUnwrap(LiveStrokePoint(x: 30, y: 10, radius: 2))
        let d = try XCTUnwrap(LiveStrokePoint(x: 40, y: 10, radius: 2))
        XCTAssertTrue(feed.offer(appending: [a], tail: [b]))
        let first = try XCTUnwrap(feed.begin())
        XCTAssertTrue(feed.offer(appending: [b], tail: [c]))
        XCTAssertTrue(feed.offer(appending: [c], tail: [d]))
        XCTAssertNil(feed.begin(), "une seule commande en vol")
        XCTAssertTrue(feed.complete(first, succeeded: true))
        let next = try XCTUnwrap(feed.begin())
        XCTAssertEqual(next.settled, [b, c])
        XCTAssertEqual(next.tail, [d])
        XCTAssertFalse(feed.complete(first, succeeded: true), "reçu obsolète")
        XCTAssertTrue(feed.complete(next, succeeded: true))
        XCTAssertEqual(feed.confirmedCount, 3)
        XCTAssertFalse(feed.hasWork)
        XCTAssertTrue(feed.offer(appending: [], tail: []))
        let removal = try XCTUnwrap(feed.begin())
        feed.reset()
        XCTAssertFalse(feed.complete(removal, succeeded: true))
        XCTAssertEqual(feed.confirmedCount, 0)
        XCTAssertTrue(feed.offer(appending: [d], tail: []))
        let failed = try XCTUnwrap(feed.begin())
        XCTAssertFalse(feed.complete(failed, succeeded: false))
        XCTAssertTrue(feed.failed)
        XCTAssertFalse(feed.hasWork)
        XCTAssertFalse(feed.offer(appending: [a], tail: []))
    }

    @MainActor
    func testRTI02IncrementalGPUCoverageAndTailRemoval() async throws {
        #if !targetEnvironment(simulator)
        try await runDeviceCheck("RTI-02")
        #else
        // Le contrat de planification est couvert sur simulateur par le
        // test ci-dessus ; les pixels Metal 4 nécessitent un appareil.
        XCTAssertEqual(MemoryLayout<LiveStrokeSegment>.stride, 32)
        #endif
    }

    @MainActor
    func testM06PoolDoesNotRecycleLiveBufferAndReusesReleasedStorage() async throws {
        #if targetEnvironment(simulator)
        let budget = MarkerSurfaceBudget(limit: 100)
        var lease: MarkerSurfaceBudget.Lease? = try XCTUnwrap(budget.acquire(80))
        budget.setLimit(40)
        XCTAssertEqual(lease?.bytes, 80)
        XCTAssertNil(budget.acquire(1))
        lease = nil
        XCTAssertEqual(budget.bytes, 0)
        XCTAssertNotNil(budget.acquire(40))
        #else
        try await runDeviceCheck("M06")
        #endif
    }

    @MainActor
    func testM06GlobalAdmissionStopsBeforeSubmissionOnContact() async throws {
        let scheduler = RenderEnergyScheduler()
        let permit = try await scheduler.acquire(.maintenance)
        XCTAssertTrue(scheduler.maySubmit(permit))
        let interaction = UUID()
        scheduler.setInteraction(interaction, active: true)
        XCTAssertFalse(scheduler.maySubmit(permit))
        scheduler.release(permit)
        scheduler.setInteraction(interaction, active: false)
        let next = try await scheduler.acquire(.maintenance)
        scheduler.setEnvironmentAllowed(false)
        XCTAssertFalse(scheduler.maySubmit(next))
        scheduler.release(next)
    }

    @MainActor
    func testM07DrawableWaitDoesNotHoldGlobalGPUAdmission() async throws {
        let drawable = RenderEnergyScheduler()
        let gpu = RenderEnergyScheduler()
        let surface = try await drawable.acquire(.maintenance)
        defer { drawable.release(surface) }
        let prepare = try await gpu.acquire(.maintenance)
        XCTAssertTrue(gpu.owns(prepare))
        gpu.release(prepare)
        // Simuler nextDrawable en attente : le compute reste admissible.
        XCTAssertTrue(drawable.owns(surface))
        let compute = try await gpu.acquire(.maintenance)
        XCTAssertTrue(gpu.maySubmit(compute))
        XCTAssertTrue(drawable.owns(surface))
        gpu.release(compute)
        // Le présentateur doit réacquérir et revalider avant soumission.
        let present = try await gpu.acquire(.maintenance)
        let pencil = UUID()
        gpu.setInteraction(pencil, active: true)
        XCTAssertFalse(gpu.maySubmit(present))
        gpu.release(present)
        gpu.setInteraction(pencil, active: false)
        drawable.setEnvironmentAllowed(false)
        XCTAssertFalse(drawable.maySubmit(surface))
    }

    @MainActor
    func testM07RegionalInkSeamMatchesFullRaster() throws {
        // Une plume traverse la jointure x=256pt à 2x, horizontalement
        // et en diagonale. Comparer les pixels de chaque côté à PencilKit.
        let horizontal = GPenTEngine.makeStroke(type: .pen, color: .black,
            samples: [(CGPoint(x: 220, y: 80), 0, 4), (CGPoint(x: 292, y: 80), 0.1, 4)], created: Date())
        let diagonal = GPenTEngine.makeStroke(type: .pen, color: .red,
            samples: [(CGPoint(x: 225, y: 110), 0, 6), (CGPoint(x: 287, y: 150), 0.1, 6)], created: Date())
        let drawing = PKDrawing(strokes: [horizontal, diagonal])
        let cache = RegionalInkRasterCache()
        let tiles = try XCTUnwrap(cache.update(drawing, scale: 2))
        XCTAssertEqual(tiles.count, 2)
        let left = try XCTUnwrap(tiles.first { $0.key == RenderTile(x: 0, y: 0) }?.raster.image.cgImage)
        let right = try XCTUnwrap(tiles.first { $0.key == RenderTile(x: 1, y: 0) }?.raster.image.cgImage)
        var full = UIImage()
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            full = drawing.image(from: CGRect(x: 0, y: 0, width: 512, height: 256), scale: 2)
        }
        let reference = try XCTUnwrap(full.cgImage)
        func rgba(_ image: CGImage, x: Int) throws -> [UInt8] {
            let crop = try XCTUnwrap(image.cropping(to: CGRect(x: x, y: 0, width: 8, height: 512)))
            var result = [UInt8](repeating: 0, count: 8 * 512 * 4)
            try result.withUnsafeMutableBytes { raw in
                let color = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
                let context = try XCTUnwrap(CGContext(data: raw.baseAddress, width: 8, height: 512,
                    bitsPerComponent: 8, bytesPerRow: 8 * 4, space: color,
                    bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue))
                context.interpolationQuality = .none
                context.setBlendMode(.copy)
                context.draw(crop, in: CGRect(x: 0, y: 0, width: 8, height: 512))
            }
            return result
        }
        let expectedLeft = try rgba(reference, x: 504)
        let expectedRight = try rgba(reference, x: 512)
        let actualLeft = try rgba(left, x: 504)
        let actualRight = try rgba(right, x: 0)
        XCTAssertTrue(stride(from: 3, to: expectedLeft.count, by: 4).contains { expectedLeft[$0] > 128 })
        XCTAssertTrue(stride(from: 3, to: expectedRight.count, by: 4).contains { expectedRight[$0] > 128 })
        for (expected, actual) in [(expectedLeft, actualLeft), (expectedRight, actualRight)] {
            // Tolérance 8/255 par canal : les différences d'AA au bord
            // sont mesurables, un trait absent ou une couture opaque échoue.
            let worst = zip(expected, actual).map { abs(Int($0.0) - Int($0.1)) }.max() ?? 0
            XCTAssertLessThanOrEqual(worst, 8, "Écart pixel à la jointure du raster régional")
        }
    }

    @MainActor
    func testM08SharedStrokePreparationAndActualRasterBudget() throws {
        let stroke = GPenTEngine.makeStroke(type: .pen, color: .black,
            samples: [(CGPoint(x: 220, y: 80), 0, 4), (CGPoint(x: 292, y: 80), 0.1, 4)], created: Date())
        let budget = MarkerSurfaceBudget(limit: 16 * 1024 * 1024)
        let before = budget.bytes
        let cache = RegionalInkRasterCache(memoryBudget: budget)
        var tiles: [InkRasterTile]? = try XCTUnwrap(cache.update(PKDrawing(strokes: [stroke]), scale: 2))
        XCTAssertEqual(tiles?.count, 2)
        XCTAssertEqual(cache.preparedStrokes, 1)
        let bytes = try XCTUnwrap(tiles).compactMap { $0.raster.image.cgImage }.reduce(0) { $0 + $1.bytesPerRow * $1.height }
        XCTAssertEqual(budget.bytes - before, bytes)
        cache.reset()
        XCTAssertEqual(budget.bytes - before, bytes)
        tiles = nil
        XCTAssertEqual(budget.bytes, before)
    }

    @MainActor
    func testM08MaskedPreparationRetainsExactFragmentBounds() throws {
        let pen = GPenTEngine.makeStroke(type: .pen, color: .black,
            samples: [(CGPoint(x: 220, y: 80), 0, 4), (CGPoint(x: 292, y: 80), 0.1, 4)], created: Date())
        let drawing = PKDrawing(strokes: [pen])
        XCTAssertFalse(MaskedInkRaster.hasMask(pen))
        let erased = InkEraser.erase(drawing, coverage: InkEraser.coverage([CGPoint(x: 256, y: 80)], width: 10), partial: true)
        XCTAssertTrue(erased.changed)
        let stroke = try XCTUnwrap(erased.drawing.strokes.first)
        XCTAssertTrue(MaskedInkRaster.hasMask(stroke))
        let prepared = MaskedInkRaster.prepare(stroke)
        let native = try XCTUnwrap(prepared.unmasked)
        let mask = try XCTUnwrap(prepared.pageMask)
        XCTAssertEqual(prepared.bounds, native.renderBounds.intersection(mask.boundingBoxOfPath))
        XCTAssertEqual(prepared.rasterBounds, native.renderBounds.insetBy(dx: -4, dy: -4)
            .intersection(mask.boundingBoxOfPath.insetBy(dx: -1, dy: -1)))
        let cache = RegionalInkRasterCache(memoryBudget: MarkerSurfaceBudget(limit: 16 * 1024 * 1024))
        let tiles = try XCTUnwrap(cache.update(erased.drawing, scale: 2))
        XCTAssertEqual(tiles.count, 2)
        XCTAssertEqual(cache.preparedStrokes, 1)
    }

    func testM08HeadroomAndLayerBudget() {
        let compact = RenderEnergyProfile.make(memoryBytes: 8 * 1024 * 1024 * 1024,
            lowPower: false, thermal: .nominal, active: true, pressure: false, availableBytes: 192 * 1024 * 1024)
        XCTAssertEqual(compact.maxDrawableLayers, 12)
        let critical = RenderEnergyProfile.make(memoryBytes: 8 * 1024 * 1024 * 1024,
            lowPower: false, thermal: .nominal, active: true, pressure: false, availableBytes: 64 * 1024 * 1024)
        XCTAssertEqual(critical.surfaceBytes, 0)
        XCTAssertEqual(critical.inkRasterBytes, 0)
        let count = MarkerSurfaceBudget(limit: 2)
        let first = count.acquire(1)
        let second = count.acquire(1)
        XCTAssertNotNil(first)
        XCTAssertNotNil(second)
        XCTAssertNil(count.acquire(1))
        withExtendedLifetime((first, second)) {}
    }

    @MainActor
    func testM06RegionalInkAppendAndErasePreserveUnchangedTiles() throws {
        func stroke(_ x: CGFloat) -> PKStroke {
            GPenTEngine.makeStroke(type: .pen, color: .black,
                samples: [(CGPoint(x: x, y: 80), 0, 4), (CGPoint(x: x + 20, y: 80), 0.1, 4)], created: Date())
        }
        let left = stroke(30), right = stroke(320), more = stroke(70)
        let cache = RegionalInkRasterCache()
        let first = try XCTUnwrap(cache.update(PKDrawing(strokes: [left, right]), scale: 2))
        XCTAssertEqual(first.count, 2)
        XCTAssertEqual(cache.rasterizedTiles, 2)
        let next = try XCTUnwrap(cache.update(PKDrawing(strokes: [left, right, more]), scale: 2))
        XCTAssertEqual(cache.rasterizedTiles, 3)
        XCTAssertTrue(first[1].raster.image === next[1].raster.image)
        XCTAssertFalse(first[0].raster.image === next[0].raster.image)
        let erased = try XCTUnwrap(cache.update(PKDrawing(strokes: [right]), scale: 2))
        XCTAssertEqual(erased.count, 1)
        XCTAssertTrue(next[1].raster.image === erased[0].raster.image)
        XCTAssertEqual(cache.rasterizedTiles, 3)
        XCTAssertEqual(cache.update(PKDrawing(), scale: 2)?.count, 0)
    }

    func testM05PresentationRequiresMatchingGPUAndDrawableReceipts() {
        var gate = RenderPresentationGate()
        let old = gate.token
        gate.completedGPU(old)
        XCTAssertFalse(gate.isReady)
        gate.invalidate()
        gate.completedDrawable(old)
        XCTAssertFalse(gate.isReady)
        let current = gate.token
        gate.completedDrawable(current)
        XCTAssertFalse(gate.isReady)
        gate.completedGPU(current)
        XCTAssertTrue(gate.isReady)
        gate.invalidate()
        XCTAssertFalse(gate.isReady)
    }

    @MainActor
    func testM05ExperimentalInkCompositionSurvivesLastErasure() {
        let experimental = PageMarkerSource(experimentalMetal: true)
        let normal = PageMarkerSource()
        let empty = PKDrawing()
        experimental.setDrawing(empty)
        normal.setDrawing(empty)
        XCTAssertFalse(experimental.needsComposite)
        XCTAssertFalse(normal.needsComposite)
        let stroke = GPenTEngine.makeStroke(type: .pen, color: .black,
            samples: [(CGPoint(x: 20, y: 20), 0, 4), (CGPoint(x: 90, y: 20), 0.1, 4)], created: Date())
        experimental.setDrawing(PKDrawing(strokes: [stroke]))
        XCTAssertFalse(experimental.needsComposite)
        XCTAssertNil(experimental.writingTiles)
        XCTAssertNil(experimental.writingRaster)
        experimental.setErasure(CGPath(rect: CGRect(x: 0, y: 0, width: 100, height: 100), transform: nil))
        XCTAssertTrue(experimental.needsComposite)
        XCTAssertNotNil(experimental.writingTiles)
        experimental.commitErasure(empty)
        XCTAssertTrue(experimental.needsComposite, "Ne pas révéler une ancienne toile pendant la gomme")
        XCTAssertTrue(experimental.holdsObjectErasePresentation)
        // PageCell ne libère cette présentation qu'après le handoff natif.
        experimental.releaseObjectErasePresentation()
        XCTAssertFalse(experimental.needsComposite, "La page vide reprend le chemin natif après handoff")
        XCTAssertNil(experimental.writingRaster)
        XCTAssertNil(experimental.writingTiles)
        XCTAssertNil(experimental.erasure)
        XCTAssertTrue(experimental.matchesCommittedDrawing(empty))
    }

    @MainActor
    func testRG136ScrollPreservesRegionalInkImages() throws {
        let source = PageMarkerSource(experimentalMetal: true)
        let stroke = GPenTEngine.makeStroke(type: .pen, color: .black,
            samples: [(CGPoint(x: 20, y: 80), 0, 4), (CGPoint(x: 350, y: 80), 0.1, 4)], created: Date())
        let drawing = PKDrawing(strokes: [stroke])
        // La composition régionale reste nécessaire pendant le handoff de gomme ;
        // le scroll ne doit pas la reconstruire.
        source.setDrawing(drawing, holdingObjectErase: true)
        let initial = try XCTUnwrap(source.writingTiles)
        XCTAssertGreaterThanOrEqual(initial.count, 2)
        XCTAssertEqual(source.committedCount, 0)
        for x in stride(from: 0, through: 500, by: 25) {
            source.setMarkerVisible(true, viewport: CGRect(x: CGFloat(x), y: 0, width: 120, height: 200))
            let current = try XCTUnwrap(source.writingTiles)
            XCTAssertEqual(current.map(\.key), initial.map(\.key))
            XCTAssertEqual(current.count, initial.count)
            for (a, b) in zip(initial, current) {
                XCTAssertTrue(a.raster.image === b.raster.image)
            }
        }
        source.setMarkerVisible(false)
        source.setMarkerVisible(true, viewport: CGRect(x: 0, y: 0, width: 120, height: 200))
        let returned = try XCTUnwrap(source.writingTiles)
        XCTAssertEqual(returned.map(\.key), initial.map(\.key))
        for (a, b) in zip(initial, returned) {
            XCTAssertTrue(a.raster.image === b.raster.image)
        }
        XCTAssertTrue(source.matchesCommittedDrawing(drawing))
        source.endExperimentalInteraction()
    }

    @MainActor
    func testM05ResourceIdentityAndMaskCoverage() async throws {
        #if targetEnvironment(simulator)
        let budget = MarkerSurfaceBudget(limit: 100)
        let lease = try XCTUnwrap(budget.acquire(64))
        XCTAssertEqual(lease.bytes, 64)
        XCTAssertNil(budget.acquire(64))
        print("M05: texture d'encre et masque GPU à vérifier sur appareil")
        #else
        try await runDeviceCheck("M05")
        #endif
    }

    func testM02DirtyTilesAndStaleGPUReceipts() throws {
        let grid = try XCTUnwrap(RenderTileGrid(width: 600, height: 600))
        let page = UUID(), scene = UUID()
        let a = RenderTileAddress(page: page, scene: scene, tile: .init(x: 0, y: 0))
        let b = RenderTileAddress(page: page, scene: scene, tile: .init(x: 2, y: 2))
        XCTAssertEqual(grid.changed(from: CGRect(x: 1, y: 1, width: 3, height: 3),
                                    to: CGRect(x: 550, y: 550, width: 3, height: 3),
                                    padding: 1), [a.tile, b.tile])
        XCTAssertEqual(grid.tiles(intersecting: CGRect(x: 0, y: 0, width: 256, height: 256)), [a.tile])
        XCTAssertEqual(grid.rect(for: b.tile)?.size, CGSize(width: 88, height: 88))
        var demand = RenderDemand()
        XCTAssertFalse(demand.hasWork)
        demand.setVisible([a, b])
        let first = try XCTUnwrap(demand.begin(maxTiles: 2))
        XCTAssertNil(demand.begin(maxTiles: 2))
        demand.invalidate([a])
        XCTAssertEqual(demand.complete(first, succeeded: [a, b]), [b])
        let next = try XCTUnwrap(demand.begin(maxTiles: 2))
        XCTAssertEqual(Set(next.versions.keys), [a])
        demand.setActive(false)
        XCTAssertTrue(demand.complete(next, succeeded: [a]).isEmpty)
        XCTAssertFalse(demand.hasWork)
        demand.setActive(true)
        let resumed = try XCTUnwrap(demand.begin(maxTiles: 2))
        XCTAssertEqual(demand.complete(resumed, succeeded: [a, b]), [a, b])
        XCTAssertFalse(demand.hasWork)
        XCTAssertNil(demand.begin(maxTiles: 2))
        demand.setVisible([])
        demand.invalidate([a])
        XCTAssertFalse(demand.hasWork)
    }

    @MainActor
    func testM02Metal4FactorProductAndNoWorkAtIdle() async throws {
        #if targetEnvironment(simulator)
        // Les protocoles MTL4 ne sont pas déclarés dans ce SDK simulateur.
        // Vérifier le contrat événementiel de repli, pas une exécution GPU fictive.
        var demand = RenderDemand()
        XCTAssertFalse(demand.hasWork)
        XCTAssertNil(demand.begin(maxTiles: 4))
        print("M02: Metal 4 à valider sur appareil physique ; repli simulateur")
        #else
        try await runDeviceCheck("M02")
        #endif
    }

    @MainActor
    func testM04SharedSurfaceKeepsBudgetUntilImageReleased() async throws {
        #if targetEnvironment(simulator)
        let budget = MarkerSurfaceBudget(limit: 100)
        var lease: MarkerSurfaceBudget.Lease? = try XCTUnwrap(budget.acquire(60))
        XCTAssertEqual(budget.bytes, 60)
        XCTAssertNil(budget.acquire(41))
        XCTAssertEqual(lease?.bytes, 60)
        lease = nil
        XCTAssertEqual(budget.bytes, 0)
        print("M04: durée de vie CGImage/Metal à vérifier sur appareil ; budget testé")
        #else
        try await runDeviceCheck("M04a")
        #endif
    }

    @MainActor
    func testM04VisiblePageIncrementalPublication() async throws {
        #if targetEnvironment(simulator)
        // Le même plan est exécuté sur simulateur, sans simuler un GPU.
        let grid = try XCTUnwrap(RenderTileGrid(width: 512, height: 256))
        var index = MarkerTileIndex()
        XCTAssertEqual(index.append([CGRect(x: 10, y: 10, width: 20, height: 20),
                                     CGRect(x: 300, y: 10, width: 20, height: 20)], grid: grid, scale: 1),
                       [.init(x: 0, y: 0), .init(x: 1, y: 0)])
        XCTAssertEqual(index.append([CGRect(x: 15, y: 15, width: 20, height: 20)], grid: grid, scale: 1),
                       [.init(x: 0, y: 0)])
        XCTAssertEqual(index.byTile[.init(x: 1, y: 0)], [1])
        print("M04: publication des textures partagées à vérifier sur appareil")
        #else
        try await runDeviceCheck("M04b")
        #endif
    }

    @MainActor
    func testM04MarkerRevisionAndGestureGates() {
        let source = PageMarkerSource()
        let marker = GPenTEngine.makeStroke(type: .monoline, color: UIColor.yellow.withAlphaComponent(0.5),
                                            samples: [(CGPoint(x: 20, y: 20), 0, 4), (CGPoint(x: 90, y: 20), 0.1, 4)],
                                            created: Date())
        XCTAssertFalse(source.markerVisible)
        XCTAssertTrue(source.markerWorkAllowed)
        source.setMarkerVisible(true)
        source.setActive(marker)
        XCTAssertFalse(source.markerWorkAllowed)
        XCTAssertEqual(source.markerRevision, 0)
        source.setDrawing(PKDrawing(strokes: [marker]))
        let revision = source.markerRevision
        XCTAssertGreaterThan(revision, 0)
        source.setActive(nil)
        XCTAssertTrue(source.markerWorkAllowed)
        XCTAssertEqual(source.markerRevision, revision)
        source.setDrawing(PKDrawing(strokes: [marker]))
        XCTAssertEqual(source.markerRevision, revision)
        source.setErasure(CGPath(rect: CGRect(x: 0, y: 0, width: 100, height: 100), transform: nil))
        XCTAssertFalse(source.markerWorkAllowed)
        source.commitErasure(PKDrawing())
        XCTAssertTrue(source.markerWorkAllowed)
        XCTAssertGreaterThan(source.markerRevision, revision)
        source.setMarkerVisible(false)
        XCTAssertFalse(source.markerVisible)
    }

    @MainActor
    func testM09RenderingEqualityRejectsChangedMaskAndGeometry() throws {
        let stroke = GPenTEngine.makeStroke(type: .pen, color: .black,
            samples: [(CGPoint(x: 20, y: 30), 0, 4), (CGPoint(x: 100, y: 30), 0.1, 4)], created: Date())
        let first = PKDrawing(strokes: [stroke])
        let second = PKDrawing(strokes: [stroke])
        XCTAssertTrue(EditorInkEquality.sameRendering(first.strokes, second.strokes))
        var moved = stroke
        moved.transform = CGAffineTransform(translationX: 1, y: 0)
        XCTAssertFalse(EditorInkEquality.sameRendering(first.strokes, [moved]))
        var recolored = stroke
        recolored.ink = PKInk(stroke.ink.inkType, color: .red)
        XCTAssertFalse(EditorInkEquality.sameRendering(first.strokes, [recolored]))
        var reseeded = stroke
        reseeded.randomSeed &+= 1
        XCTAssertFalse(EditorInkEquality.sameRendering(first.strokes, [reseeded]))
        let cut = InkEraser.erase(first, coverage: InkEraser.coverage([CGPoint(x: 60, y: 30)], width: 10), partial: true)
        XCTAssertTrue(cut.changed)
        XCTAssertFalse(EditorInkEquality.sameRendering(first.strokes, cut.drawing.strokes))
    }

    @MainActor
    func testM02MarkerPreparationKeepsExactCommittedPrefix() throws {
        let source = PageMarkerSource()
        func marker(_ y: CGFloat) -> PKStroke {
            GPenTEngine.makeStroke(type: .monoline, color: UIColor.yellow.withAlphaComponent(0.5),
                                  samples: [(CGPoint(x: 10, y: y), 0, 4), (CGPoint(x: 90, y: y), 0.1, 4)],
                                  created: Date())
        }
        let first = marker(20), second = marker(50)
        source.setDrawing(PKDrawing(strokes: [first]))
        guard case let .vector(original, _) = try XCTUnwrap(source.paints.first) else {
            return XCTFail("Facteur vectoriel attendu")
        }
        source.setDrawing(PKDrawing(strokes: [first, second]))
        XCTAssertEqual(source.committedCount, 2)
        guard case let .vector(kept, _) = try XCTUnwrap(source.paints.first) else {
            return XCTFail("Facteur vectoriel attendu")
        }
        XCTAssertTrue(original === kept, "Ne pas reconstruire la géométrie déjà validée")
        source.setDrawing(PKDrawing(strokes: [second]))
        XCTAssertEqual(source.committedCount, 1)
        guard case let .vector(remaining, _) = try XCTUnwrap(source.paints.first) else {
            return XCTFail("Facteur vectoriel attendu")
        }
        XCTAssertFalse(original === remaining)
    }
}

#if !targetEnvironment(simulator)
extension Metal4RenderingTests {
    /// Les vérifications physiques vivent dans l'app (`RenderSelfTestCases`, autotest du rendu de
    /// Réglages › Pages) : une seule copie, compilée par chaque IPA et exécutable sur l'iPad sans Mac.
    @MainActor
    func runDeviceCheck(_ id: String) async throws {
        guard #available(iOS 26.0, macCatalyst 26.0, *) else { return }
        guard let result = await RenderSelfTestCases.run(id: id) else {
            XCTFail("Vérification \(id) introuvable dans l'autotest du rendu")
            return
        }
        if case .failed(let message) = result.outcome { XCTFail("\(id) : \(message)") }
    }
}
#endif
