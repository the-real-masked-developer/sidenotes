import XCTest
import UIKit
import SwiftUI
import PencilKit
import Observation
@testable import Sidenotes

final class GPenTRasterTests: XCTestCase {
    @MainActor
    func testRTI01MetalUsesNativeInkUntilCompositionRequired() {
        let source = PageMarkerSource(experimentalMetal: true)
        let points: [(CGPoint, TimeInterval, CGFloat)] = [
            (CGPoint(x: 10, y: 30), 0, 4), (CGPoint(x: 80, y: 30), 0.1, 4)
        ]
        let pen = GPenTEngine.makeStroke(type: .pen, color: .black, samples: points, created: Date())
        let marker = GPenTEngine.makeStroke(type: .monoline, color: UIColor.yellow.withAlphaComponent(0.5),
                                          samples: points, created: Date())
        let drawing = PKDrawing(strokes: [pen])
        source.setDrawing(drawing)
        for scale: CGFloat in [2, 3, 8, 2] {
            source.setDisplayScale(scale)
            XCTAssertFalse(source.needsComposite)
            XCTAssertNil(source.writingTiles)
            XCTAssertNil(source.writingRaster)
            XCTAssertFalse(source.hasRegionalInkCache)
        }
        source.setLiveGestureActive(true)
        XCTAssertFalse(source.markerWorkAllowed, "Un geste natif bloque aussi la maintenance Metal")
        source.setLiveGestureActive(false)
        XCTAssertTrue(source.markerWorkAllowed)
        source.setActive(marker)
        XCTAssertTrue(source.needsComposite)
        XCTAssertNotNil(source.writingTiles)
        XCTAssertTrue(source.hasRegionalInkCache)
        source.setDrawing(PKDrawing(strokes: [pen, marker]))
        source.setActive(nil)
        XCTAssertTrue(source.needsComposite)
        source.setDrawing(drawing, holdingObjectErase: true)
        XCTAssertTrue(source.needsComposite)
        XCTAssertTrue(source.matchesCommittedDrawing(drawing))
        source.releaseObjectErasePresentation()
        XCTAssertFalse(source.needsComposite)
        XCTAssertNil(source.writingTiles)
        XCTAssertNil(source.writingRaster)
        XCTAssertFalse(source.hasRegionalInkCache)
        XCTAssertTrue(source.matchesCommittedDrawing(drawing))
    }

    @MainActor
    func testRTI02StableStrokePointsAreNotRecreated() {
        var prefix = GPenTStrokePointPrefix()
        var prepared: [Int] = []
        func point(_ i: Int, y: CGFloat) -> PKStrokePoint {
            PKStrokePoint(location: CGPoint(x: CGFloat(i), y: y), timeOffset: Double(i) * 0.01,
                          size: CGSize(width: 4, height: 4), opacity: 1, force: 1,
                          azimuth: 0, altitude: .pi / 2)
        }
        let first = prefix.makePoints(settledCount: 100, totalCount: 102) { i in
            prepared.append(i)
            return point(i, y: 5)
        }
        XCTAssertEqual(prepared, Array(0..<102))
        prepared.removeAll()
        let next = prefix.makePoints(settledCount: 101, totalCount: 103) { i in
            prepared.append(i)
            return point(i, y: 9)
        }
        XCTAssertEqual(prepared, [100, 101, 102])
        XCTAssertEqual(next.count, 103)
        for i in 0..<100 {
            XCTAssertEqual(next[i].location, first[i].location)
            XCTAssertEqual(next[i].size, first[i].size)
            XCTAssertEqual(next[i].timeOffset, first[i].timeOffset)
        }
        XCTAssertEqual(next[100].location.y, 9)
        XCTAssertEqual(next[102].location.y, 9)
        prefix.reset()
        prepared.removeAll()
        let restarted = prefix.makePoints(settledCount: 1, totalCount: 2) { i in
            prepared.append(i)
            return point(i, y: 21)
        }
        XCTAssertEqual(prepared, [0, 1])
        XCTAssertEqual(restarted[0].location.y, 21)
    }

    @MainActor
    func testRG117CompositeObservationOnlyChangesAtTransitions() {
        let source = PageMarkerSource()
        let points: [(CGPoint, TimeInterval, CGFloat)] = [
            (CGPoint(x: 10, y: 30), 0, 4), (CGPoint(x: 80, y: 30), 0.1, 4)
        ]
        let stroke = GPenTEngine.makeStroke(type: .monoline, color: UIColor.yellow.withAlphaComponent(0.5),
                                          samples: points, created: Date())
        let entering = expectation(description: "Première entrée en composition")
        withObservationTracking { _ = source.needsComposite } onChange: { entering.fulfill() }
        source.setActive(stroke)
        XCTAssertTrue(source.needsComposite)
        wait(for: [entering], timeout: 0.1)

        let stable = expectation(description: "Les points du surligneur ne modifient pas la présentation")
        stable.isInverted = true
        let paint = expectation(description: "Le plan du surligneur reçoit son aperçu")
        // Une observation est one-shot et peut survivre à l'attente inversée.
        // Utiliser un témoin distinct pour la sortie ci-dessous.
        withObservationTracking { _ = source.needsComposite } onChange: { stable.fulfill() }
        withObservationTracking { _ = source.active } onChange: { paint.fulfill() }
        source.setActive(stroke)
        source.setDrawing(PKDrawing(strokes: [stroke]))
        source.setActive(nil)
        XCTAssertTrue(source.needsComposite)
        wait(for: [paint, stable], timeout: 0.1)

        let exitingSource = PageMarkerSource()
        exitingSource.setDrawing(PKDrawing(strokes: [stroke]))
        let leaving = expectation(description: "Dernier surligneur supprimé")
        withObservationTracking { _ = exitingSource.needsComposite } onChange: { leaving.fulfill() }
        exitingSource.setDrawing(PKDrawing())
        XCTAssertFalse(exitingSource.needsComposite)
        wait(for: [leaving], timeout: 0.1)
    }

    @MainActor
    func testRG118RasterReuseAtEffectiveResolutionCap() throws {
        let points: [(CGPoint, TimeInterval, CGFloat)] = [
            (CGPoint(x: 10, y: 30), 0, 4), (CGPoint(x: 2210, y: 30), 0.1, 4)
        ]
        let pen = GPenTEngine.makeStroke(type: .pen, color: .black, samples: points, created: Date())
        let source = PageMarkerSource()
        source.setDrawing(PKDrawing(strokes: [pen]), holdingObjectErase: true)
        let first = try XCTUnwrap(source.writingRaster)
        XCTAssertLessThan(first.resolution, 2)
        source.setDisplayScale(7)
        let same = try XCTUnwrap(source.writingRaster)
        XCTAssertTrue(first.image === same.image)
        XCTAssertEqual(first.resolution, same.resolution)
        XCTAssertEqual(first.rect, same.rect)
        source.releaseObjectErasePresentation()
        XCTAssertNil(source.writingRaster)
        source.setDrawing(PKDrawing(), holdingObjectErase: true)
        XCTAssertTrue(source.needsComposite)
        XCTAssertNil(source.writingRaster)
    }

    @MainActor
    func testRG118RasterRegeneratedForRealScaleAndInkChanges() throws {
        let points: [(CGPoint, TimeInterval, CGFloat)] = [
            (CGPoint(x: 10, y: 30), 0, 4), (CGPoint(x: 80, y: 30), 0.1, 4)
        ]
        let pen = GPenTEngine.makeStroke(type: .pen, color: .black, samples: points, created: Date())
        let source = PageMarkerSource()
        source.setDrawing(PKDrawing(strokes: [pen]), holdingObjectErase: true)
        let first = try XCTUnwrap(source.writingRaster)
        source.setDisplayScale(3)
        let second = try XCTUnwrap(source.writingRaster)
        XCTAssertEqual(second.resolution, 3)
        XCTAssertFalse(first.image === second.image)
        source.setDisplayScale(3)
        XCTAssertTrue(second.image === source.writingRaster?.image)
        source.commitErasure(PKDrawing())
        XCTAssertNil(source.writingRaster)
        XCTAssertTrue(source.needsComposite)
    }

    /// RG-91 : plusieurs traits effacés l'un après l'autre, sans quitter la gomme.
    /// La composition ne doit jamais redonner la main à une toile native périmée.
    @MainActor
    func testRG91ObjectEraserKeepsCorrectPresentationBetweenGestures() throws {
        let rows: [CGFloat] = [30, 60, 90]
        var strokes: [PKStroke] = []
        for y in rows {
            var samples: [(CGPoint, TimeInterval, CGFloat)] = []
            for i in 0...20 {
                let x = CGFloat(20 + i * 3)
                let time = Double(i) * 0.01
                samples.append((CGPoint(x: x, y: y), time, 4))
            }
            strokes.append(GPenTEngine.makeStroke(type: .pen, color: .black, samples: samples, created: Date()))
        }
        let original = PKDrawing(strokes: strokes)
        let source = PageMarkerSource()
        source.setDrawing(original)
        XCTAssertFalse(source.needsComposite)
        var transitions = 0
        source.onPresentationChanged = { transitions += 1 }
        var working = original
        for (index, y) in rows.enumerated() {
            let result = InkEraser.erase(working, coverage: InkEraser.coverage([CGPoint(x: 50, y: y)], width: 10), partial: false)
            XCTAssertTrue(result.changed)
            working = result.drawing
            XCTAssertEqual(working.strokes.count, 2 - index)
            source.setDrawing(working, holdingObjectErase: true)
            XCTAssertTrue(source.holdsObjectErasePresentation)
            XCTAssertTrue(source.needsComposite)
            XCTAssertNil(source.erasure)
            if let raster = source.writingRaster {
                XCTAssertEqual(raster.rect, working.bounds.insetBy(dx: -4, dy: -4))
                XCTAssertFalse(raster.rect.contains(CGPoint(x: 50, y: y)), "Le trait supprimé n'est plus dans le raster")
            } else {
                XCTAssertTrue(working.strokes.isEmpty, "Un trait restant doit être visible")
            }
            // Levée du stylet : actualisation du dessin final et masque nul.
            source.commitErasure(working)
            XCTAssertTrue(source.needsComposite, "Aucune réapparition de toile native entre effacements")
            XCTAssertEqual(transitions, 1)
        }
        XCTAssertNil(source.writingRaster)
        source.releaseObjectErasePresentation()
        XCTAssertFalse(source.needsComposite)
        XCTAssertEqual(transitions, 2)
        source.setDrawing(original) // Annuler / rétablir restaure le modèle, pas le cache.
        XCTAssertFalse(source.needsComposite)
        XCTAssertFalse(source.holdsObjectErasePresentation)
    }

    @MainActor
    func testRG91ErasingLastMarkerDoesNotRevealNativeInkEarly() {
        let points: [(CGPoint, TimeInterval, CGFloat)] = [(CGPoint(x: 10, y: 30), 0, 4), (CGPoint(x: 80, y: 30), 0.1, 4)]
        let pen = GPenTEngine.makeStroke(type: .pen, color: .black, samples: points, created: Date())
        let marker = GPenTEngine.makeStroke(type: .monoline, color: UIColor.yellow.withAlphaComponent(0.5),
                                            samples: points, created: Date())
        let source = PageMarkerSource()
        source.setDrawing(PKDrawing(strokes: [pen, marker]))
        XCTAssertTrue(source.needsComposite)
        var transitions = 0
        source.onPresentationChanged = { transitions += 1 }
        let final = PKDrawing(strokes: [pen])
        source.setDrawing(final, holdingObjectErase: true)
        XCTAssertEqual(source.committedCount, 0)
        XCTAssertTrue(source.needsComposite)
        XCTAssertNotNil(source.writingRaster)
        XCTAssertEqual(transitions, 0)
        source.setDrawing(final)
        source.releaseObjectErasePresentation()
        XCTAssertFalse(source.needsComposite)
        XCTAssertEqual(transitions, 1)
    }


    @MainActor
    func testRG92PartialErasureCommitsBeforeMaskRemoval() throws {
        var samples: [(CGPoint, TimeInterval, CGFloat)] = []
        for i in 0...40 {
            samples.append((CGPoint(x: CGFloat(20 + i * 2), y: 30), Double(i) * 0.01, 4))
        }
        let pen = GPenTEngine.makeStroke(type: .pen, color: .black, samples: samples, created: Date())
        let original = PKDrawing(strokes: [pen])
        let source = PageMarkerSource()
        source.setDrawing(original)
        let mask = InkEraser.coverage([CGPoint(x: 60, y: 30)], width: 14)
        source.setErasure(mask)
        XCTAssertTrue(source.needsComposite)
        let result = InkEraser.erase(original, coverage: mask, partial: true)
        XCTAssertTrue(result.changed)
        let preview = try XCTUnwrap(source.writingRaster?.image)
        source.commitErasure(result.drawing)
        XCTAssertNil(source.erasure)
        XCTAssertTrue(source.holdsObjectErasePresentation)
        XCTAssertTrue(source.needsComposite)
        XCTAssertTrue(source.matchesCommittedDrawing(result.drawing))
        XCTAssertFalse(source.matchesCommittedDrawing(original))
        XCTAssertFalse(source.writingRaster?.image === preview)
        XCTAssertNotNil(source.writingRaster)
        // Un rafraîchissement du même modèle n'abandonne pas la composition.
        source.setDrawing(result.drawing)
        XCTAssertTrue(source.needsComposite)
        source.releaseObjectErasePresentation()
        XCTAssertTrue(source.needsComposite, "Le trait découpé reste dans le plan à masque explicite")
        XCTAssertTrue(source.hasMaskedWriting)
        source.setDrawing(original)
        XCTAssertFalse(source.hasMaskedWriting)
        XCTAssertFalse(source.needsComposite, "Le dessin sans masque reprend le chemin natif")
    }

    @MainActor
    func testInkWidthAndSerialization() throws {
        for nib in [GPenTMath.Nib.ball, .fountain, .brush] {
            let type: PKInk.InkType = nib == .ball ? .monoline : .pen
            let range = GPenTMath.nominalRange(nib)
            var previous: CGFloat = 0
            for nominal in [range.lowerBound, 1, 2, 4, 8, 12] {
                let width = GPenTMath.width(nib, nominal: nominal, pressure: 0.5,
                                           direction: 0, azimuth: nil, altitude: nil,
                                           pressureEnabled: true, tiltEnabled: false)
                let samples: [(CGPoint, TimeInterval, CGFloat)] = (0...40).map {
                    (CGPoint(x: 20 + $0 * 2, y: 30), Double($0) * 0.01, width)
                }
                let stroke = GPenTEngine.makeStroke(type: type, color: .black, samples: samples, created: Date())
                let live = PKDrawing(strokes: [stroke])
                let saved = try PKDrawing(data: live.dataRepresentation())
                let a = try opticalWidth(live)
                let b = try opticalWidth(saved)
                XCTAssertGreaterThan(a, 0.15, "\(nib), \(nominal): visible")
                XCTAssertGreaterThan(b, 0.15, "\(nib), \(nominal): visible après enregistrement")
                XCTAssertGreaterThanOrEqual(a + 0.05, previous, "Progression raster")
                XCTAssertLessThanOrEqual(abs(a - b), max(0.125, a * 0.05), "Aperçu et trait sérialisé")
                XCTAssertLessThanOrEqual(abs(a - width), max(0.45, width * 0.25), "Largeur optique attendue")
                previous = a
            }
        }
    }

    /// Le préfixe stabilisé d'un trait à pression variable doit survivre
    /// à l'ajout de la pointe puis au cycle de stockage. Test du raster,
    /// pas une simulation de la pression physique d'un Apple Pencil.
    @MainActor
    func testVariableWidthStablePrefix() throws {
        for nib in [GPenTMath.Nib.fountain, .brush] {
            let created = Date()
            var pressure: CGFloat = 0.45
            let samples: [(CGPoint, TimeInterval, CGFloat)] = (0...44).map { i in
                let target = 0.5 + 0.25 * sin(CGFloat(i) * 0.25)
                pressure = GPenTMath.temporalBlend(previous: pressure, target: target,
                                                  elapsed: 1.0 / 120, timeConstant: 0.025)
                let width = GPenTMath.width(nib, nominal: 4, pressure: pressure,
                                            direction: 0, azimuth: nil, altitude: nil,
                                            pressureEnabled: true, tiltEnabled: false)
                return (CGPoint(x: 12 + i * 2, y: 30), Double(i) / 120, width)
            }
            let live = PKDrawing(strokes: [GPenTEngine.makeStroke(type: .pen, color: .black,
                                    samples: Array(samples.prefix(39)), created: created)])
            let full = PKDrawing(strokes: [GPenTEngine.makeStroke(type: .pen, color: .black,
                                    samples: samples, created: created)])
            let saved = try PKDrawing(data: full.dataRepresentation())
            for x in [CGFloat(28), 44, 60] {
                let a = try opticalWidth(live, centerX: x)
                let b = try opticalWidth(saved, centerX: x)
                XCTAssertGreaterThan(a, 0.15)
                XCTAssertLessThanOrEqual(abs(a - b), max(0.125, a * 0.05), "Préfixe stabilisé à x=\(x)")
            }
        }
    }

    @MainActor
    func testExtraLargeInk() throws {
        for type in [PKInk.InkType.monoline, .pen] {
            for width in [CGFloat(48), 100, 200, 300] {
                let samples: [(CGPoint, TimeInterval, CGFloat)] = (0...60).map {
                    (CGPoint(x: 30 + $0 * 10, y: 250), Double($0) * 0.01, width)
                }
                let stroke = GPenTEngine.makeStroke(type: type, color: .black, samples: samples, created: Date())
                let drawing = PKDrawing(strokes: [stroke])
                let actual = try opticalWidth(drawing, centerX: 330, scale: 1,
                                             rect: CGRect(x: 0, y: 0, width: 660, height: 500))
                XCTAssertLessThanOrEqual(abs(actual-width), max(3, width*0.15), "Grande mine \(width)")
            }
        }
    }

    @MainActor
    func testFineAndWideInkAtDifferentRasterScales() throws {
        for type in [PKInk.InkType.monoline, .pen] {
            for width in [CGFloat(0.6), 1.2, 8, 12] {
                let samples: [(CGPoint, TimeInterval, CGFloat)] = (0...40).map {
                    (CGPoint(x: 20 + $0 * 2, y: 30), Double($0) * 0.01, width)
                }
                let drawing = PKDrawing(strokes: [GPenTEngine.makeStroke(type: type, color: .black,
                                                samples: samples, created: Date())])
                for scale in [CGFloat(2), 4] {
                    let actual = try opticalWidth(drawing, scale: scale)
                    XCTAssertGreaterThan(actual, 0.15, "Trait visible")
                    XCTAssertLessThanOrEqual(abs(actual - width), max(0.45, width * 0.25), "Largeur au raster ×\(scale)")
                }
            }
        }
    }

    @MainActor
    func testMarkerSelfOverlapAndSeparateGestures() throws {
        func marker(_ points: [CGPoint]) -> PKStroke {
            GPenTEngine.canonicalMarker(GPenTEngine.makeStroke(type: .monoline,
                color: UIColor.yellow.withAlphaComponent(0.5),
                samples: points.enumerated().map { ($0.element, Double($0.offset) * 0.01, CGFloat(3)) },
                created: Date(), calibrate: false))
        }
        let line = (0...40).map { CGPoint(x: 20 + $0 * 2, y: 30) }
        let first = marker(line)
        let returning = marker(line + Array(line.reversed()))
        let rect = CGRect(x: 0, y: 0, width: 120, height: 60)
        let diagnostic = "type=\(first.ink.inkType.rawValue), alpha=\(first.ink.color.cgColor.alpha), masque=\(String(describing: first.mask?.bounds)), vide=\(String(describing: first.mask?.isEmpty)), ranges=\(first.maskedPathRanges)"
        // PencilKit iOS 26 convertit parfois monoline en pen au stockage ;
        // le contrat est la conservation de la sémantique, pas du nom du type.
        XCTAssertTrue([PKInk.InkType.monoline, .pen].contains(first.ink.inkType), diagnostic)
        XCTAssertTrue(InkOrder.isHighlight(first), diagnostic)
        XCTAssertTrue(GPenMarkerRenderer.supports(first), diagnostic)
        XCTAssertEqual(first.ink.color.cgColor.alpha, 0.5, accuracy: 0.02)
        let path = try XCTUnwrap(GPenMarkerRenderer.geometry(first).first)
        XCTAssertTrue(path.contains(CGPoint(x: 60, y: 30)), "Le centre du trait doit être couvert")
        let single = try alphaAtCenter(GPenMarkerRenderer.render([first], rect: rect, scale: 4))
        let sameGesture = try alphaAtCenter(GPenMarkerRenderer.render([returning], rect: rect, scale: 4))
        let separate = try alphaAtCenter(GPenMarkerRenderer.render([first, marker(line)], rect: rect, scale: 4))
        XCTAssertGreaterThan(single, 0.25, diagnostic)
        XCTAssertEqual(single, 0.5, accuracy: 0.04, diagnostic)
        XCTAssertLessThan(abs(sameGesture - single), 0.04, "Un geste : alpha uniforme")
        XCTAssertGreaterThan(separate, single + 0.1, "Deux gestes : alpha cumulé")
        XCTAssertEqual(separate, 0.75, accuracy: 0.05, "Couverture cumulée avant fusion")
        let reloaded = try XCTUnwrap(PKDrawing(data: PKDrawing(strokes: [returning]).dataRepresentation()).strokes.first)
        XCTAssertEqual(GPenMarkerRenderer.geometry(returning).count, 1)
        XCTAssertTrue(InkOrder.isHighlight(reloaded))
        XCTAssertTrue(GPenMarkerRenderer.supports(reloaded))
        XCTAssertEqual(GPenMarkerRenderer.geometry(reloaded).count, 1)
        let a = try XCTUnwrap(GPenMarkerRenderer.geometry(returning).first).boundingBoxOfPath
        let b = try XCTUnwrap(GPenMarkerRenderer.geometry(reloaded).first).boundingBoxOfPath
        XCTAssertLessThan(abs(a.height - b.height), 0.125, "Largeur après stockage")
        XCTAssertEqual(try alphaAtCenter(GPenMarkerRenderer.render([reloaded], rect: rect, scale: 4)),
                       single, accuracy: 0.04, "Opacité après réouverture")
    }

    @MainActor
    func testMarkerClippingDoesNotRestoreErasedInk() throws {
        let samples: [(CGPoint, TimeInterval, CGFloat)] = (0...40).map {
            (CGPoint(x: 20 + $0 * 2, y: 30), Double($0) * 0.01, 3)
        }
        let raw = GPenTEngine.makeStroke(type: .monoline, color: UIColor.yellow.withAlphaComponent(0.5),
                                        samples: samples, created: Date(), calibrate: false)
        XCTAssertTrue(GPenMarkerRenderer.supports(raw))
        let mask = UIBezierPath(rect: CGRect(x: 0, y: 0, width: 45, height: 60))
        let masked = PKStroke(ink: raw.ink, path: raw.path, transform: .identity, mask: mask)
        let path = try XCTUnwrap(GPenMarkerRenderer.geometry(masked).first)
        XCTAssertTrue(path.contains(CGPoint(x: 30, y: 30)), "Portion non effacée")
        XCTAssertFalse(path.contains(CGPoint(x: 60, y: 30)), "Portion effacée")
        let rect = CGRect(x: 0, y: 0, width: 120, height: 60)
        let image = GPenMarkerRenderer.render([masked], rect: rect, scale: 4)
        XCTAssertLessThan(try alphaAtCenter(image), 0.01, "Pas de réapparition après effacement")
        let restored = try XCTUnwrap(PKDrawing(data: PKDrawing(strokes: [masked]).dataRepresentation()).strokes.first)
        XCTAssertTrue(InkOrder.isHighlight(restored))
        XCTAssertTrue(GPenMarkerRenderer.supports(restored))
        let restoredPath = try XCTUnwrap(GPenMarkerRenderer.geometry(restored).first)
        XCTAssertTrue(restoredPath.contains(CGPoint(x: 30, y: 30)))
        XCTAssertFalse(restoredPath.contains(CGPoint(x: 60, y: 30)))
        let visibleRect = CGRect(x: 0, y: 0, width: 60, height: 60)
        XCTAssertEqual(try alphaAtCenter(GPenMarkerRenderer.render([restored], rect: visibleRect, scale: 4)),
                       0.5, accuracy: 0.04, "Partie non gommée visible après stockage")
        XCTAssertLessThan(try alphaAtCenter(GPenMarkerRenderer.render([restored], rect: rect, scale: 4)),
                          0.01, "Pas de restauration après stockage")
        let native = GPenTEngine.makeStroke(type: .marker, color: .yellow, samples: samples,
                                           created: Date(), calibrate: false)
        XCTAssertFalse(GPenMarkerRenderer.supports(native), "Le marqueur natif garde son rendu")
        let pen = GPenTEngine.makeStroke(type: .monoline, color: .black, samples: samples,
                                        created: Date(), calibrate: false)
        XCTAssertFalse(GPenMarkerRenderer.supports(pen), "La bille opaque garde son rendu")
    }

    @MainActor
    func testMarkerIdentityAtEveryOpacityAfterSerialization() throws {
        let samples: [(CGPoint, TimeInterval, CGFloat)] = (0...40).map {
            (CGPoint(x: 20 + $0 * 2, y: 30), Double($0) * 0.01, 3)
        }
        let rect = CGRect(x: 0, y: 0, width: 120, height: 60)
        for type in [PKInk.InkType.monoline, .pen] {
            for opacity in [CGFloat(0.1), 0.5, 0.85] {
                let raw = GPenTEngine.makeStroke(type: type, color: UIColor.yellow.withAlphaComponent(opacity),
                                                samples: samples, created: Date(), calibrate: false)
                let stored = try XCTUnwrap(PKDrawing(data: PKDrawing(strokes: [raw]).dataRepresentation()).strokes.first)
                for stroke in [raw, stored] {
                    XCTAssertTrue(InkOrder.isHighlight(stroke))
                    XCTAssertTrue(GPenMarkerRenderer.supports(stroke))
                    XCTAssertEqual(stroke.ink.color.cgColor.alpha, opacity, accuracy: 0.02)
                    XCTAssertEqual(try alphaAtCenter(GPenMarkerRenderer.render([stroke], rect: rect, scale: 4)),
                                   opacity, accuracy: 0.04)
                }
                let opaque = GPenTEngine.makeStroke(type: type, color: .black, samples: samples,
                                                   created: Date(), calibrate: false)
                let savedOpaque = try XCTUnwrap(PKDrawing(data: PKDrawing(strokes: [opaque]).dataRepresentation()).strokes.first)
                XCTAssertFalse(InkOrder.isHighlight(opaque))
                XCTAssertFalse(InkOrder.isHighlight(savedOpaque))
                XCTAssertFalse(GPenMarkerRenderer.supports(savedOpaque))
                let source = PageMarkerSource()
                source.setDrawing(PKDrawing(strokes: [savedOpaque, stored]))
                XCTAssertEqual(source.committedCount, 1)
                XCTAssertEqual(source.paints.count, 1)
                XCTAssertNotNil(source.writingRaster)
                XCTAssertTrue(source.needsComposite)
            }
        }
    }

    /// Comparer le raster d'une jonction aiguë sans changer les branches.
    /// Ce test emploie la même règle de largeur que penDot ; les gestes
    /// physiques et la pression réelle restent à valider sur iPad.
    @MainActor
    func testFountainAcuteJoinRaster() throws {
        var points: [CGPoint] = []
        for i in 0...20 {
            let t = CGFloat(i)
            let x: CGFloat = 20 + 2 * t
            let y: CGFloat = 28 + 0.6 * t
            points.append(CGPoint(x: x, y: y))
        }
        for i in 1...20 {
            let t = CGFloat(i)
            let x: CGFloat = 60 - 2 * t
            let y: CGFloat = 40 + 0.6 * t
            points.append(CGPoint(x: x, y: y))
        }
        let rect = CGRect(x: -40, y: -40, width: 180, height: 160)
        var arc: [CGFloat] = [0]
        for i in 1..<points.count { arc.append(arc[i-1] + GPenTMath.distance(points[i-1], points[i])) }
        for nominal in [CGFloat(2), 9, 12, 14, 20, 40, 100] {
            let original: [(CGPoint, TimeInterval, CGFloat)] = points.enumerated().map { i, p in
                let a = points[max(0, i - 1)], c = points[min(points.count - 1, i + 1)]
                let width = GPenTMath.width(.fountain, nominal: nominal, pressure: 0.5,
                    direction: atan2(c.y - a.y, c.x - a.x), azimuth: nil, altitude: nil,
                    pressureEnabled: true, tiltEnabled: false)
                return (p, Double(i) / 120, width)
            }
            var corrected = original
            for i in 1..<(points.count - 1) {
                let width = GPenTMath.fountainWideJoinWidth(width: original[i].2, nominal: nominal, pressure: 0.5,
                    index: i, count: points.count, point: { points[$0] }, arc: { arc[$0] },
                    azimuth: nil, altitude: nil, pressureEnabled: true, tiltEnabled: false)
                corrected[i].2 = width
            }
            XCTAssertLessThan(corrected[20].2, original[20].2, "Sommet \(nominal)")
            XCTAssertEqual(corrected[10].2, original[10].2, "Branche entrante")
            XCTAssertEqual(corrected[30].2, original[30].2, "Branche sortante")
            let date = Date()
            let before = PKDrawing(strokes: [GPenTEngine.makeStroke(type: .pen, color: .black, samples: original, created: date)])
            let after = PKDrawing(strokes: [GPenTEngine.makeStroke(type: .pen, color: .black, samples: corrected, created: date)])
            let restored = try PKDrawing(data: after.dataRepresentation())
            let a = try alphaCoverage(before.image(from: rect, scale: 4))
            let b = try alphaCoverage(after.image(from: rect, scale: 4))
            let c = try alphaCoverage(restored.image(from: rect, scale: 4))
            XCTAssertGreaterThan(b, 0)
            XCTAssertLessThanOrEqual(b, a + 0.5, "Pas de surépaisseur globale au sommet")
            XCTAssertLessThanOrEqual(abs(b-c), max(1, b * 0.05), "Géométrie après stockage")
        }
    }

    private func alphaCoverage(_ image: UIImage) throws -> CGFloat {
        let cg = try XCTUnwrap(image.cgImage)
        let w = cg.width, h = cg.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        return try pixels.withUnsafeMutableBytes { raw in
            let ctx = try XCTUnwrap(CGContext(data: raw.baseAddress, width: w, height: h,
                bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            let bytes = raw.bindMemory(to: UInt8.self)
            var sum: CGFloat = 0
            for i in stride(from: 3, to: bytes.count, by: 4) { sum += CGFloat(bytes[i]) / 255 }
            return sum / (image.scale * image.scale)
        }
    }

    private func alphaAtCenter(_ image: UIImage) throws -> CGFloat {
        let cg = try XCTUnwrap(image.cgImage)
        let w = cg.width, h = cg.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        return try pixels.withUnsafeMutableBytes { raw in
            let ctx = try XCTUnwrap(CGContext(data: raw.baseAddress, width: w, height: h,
                bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            ctx.interpolationQuality = .none
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            let bytes = raw.bindMemory(to: UInt8.self)
            return CGFloat(bytes[((h / 2) * w + w / 2) * 4 + 3]) / 255
        }
    }

    @MainActor
    private func opticalWidth(_ drawing: PKDrawing, centerX: CGFloat = 60, scale: CGFloat = 4,
                              rect: CGRect = CGRect(x: 0, y: 0, width: 120, height: 60)) throws -> CGFloat {
        let image = drawing.image(from: rect, scale: scale)
        let cg = try XCTUnwrap(image.cgImage)
        let w = cg.width, h = cg.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        return try pixels.withUnsafeMutableBytes { raw in
            let context = try XCTUnwrap(CGContext(data: raw.baseAddress, width: w, height: h,
                                                    bitsPerComponent: 8, bytesPerRow: w * 4,
                                                    space: CGColorSpaceCreateDeviceRGB(),
                                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            let bytes = raw.bindMemory(to: UInt8.self)
            var coverage: CGFloat = 0
            let center = min(max(Int(centerX * scale), 4), w - 5)
            for x in (center - 4)...(center + 4) {
                for y in 0..<h { coverage += CGFloat(bytes[(y * w + x) * 4 + 3]) / 255 }
            }
            return coverage / (9 * scale)
        }
    }
}

final class PencilHoverCursorTests: XCTestCase {
    @MainActor
    func testBorderlessDiskTracksColorAndDiameter() throws {
        let cursor = PencilHoverCursorView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        XCTAssertTrue(cursor.isHidden)
        XCTAssertFalse(cursor.isUserInteractionEnabled)
        for (color, diameter) in [(UIColor.red, CGFloat(12)),
                                  (UIColor.blue.withAlphaComponent(0.6), 28),
                                  (UIColor.systemGray.withAlphaComponent(0.55), 40)] {
            cursor.display(at: CGPoint(x: 80, y: 90), diameter: diameter, tint: color)
            let layers = try XCTUnwrap(cursor.layer.sublayers)
            XCTAssertEqual(layers.count, 1)
            let disk = try XCTUnwrap(layers.first as? CAShapeLayer)
            XCTAssertNil(disk.strokeColor)
            XCTAssertEqual(disk.lineWidth, 0)
            XCTAssertEqual(disk.fillColor, color.cgColor)
            let rect = try XCTUnwrap(disk.path).boundingBox
            XCTAssertEqual(rect.width, diameter, accuracy: 0.01)
            XCTAssertEqual(rect.midX, 80, accuracy: 0.01)
            XCTAssertEqual(rect.midY, 90, accuracy: 0.01)
            XCTAssertFalse(cursor.isHidden)
            cursor.display(at: CGPoint(x: 80, y: 90), diameter: diameter, tint: color, outlined: true)
            XCTAssertEqual(disk.fillColor?.alpha ?? -1, 0)
            XCTAssertEqual(disk.strokeColor, color.cgColor)
            XCTAssertGreaterThan(disk.lineWidth, 0)
            XCTAssertLessThanOrEqual(disk.lineWidth, 1)
            let ring = try XCTUnwrap(disk.path).boundingBox
            XCTAssertEqual(ring.width + disk.lineWidth, diameter, accuracy: 0.01)
            XCTAssertEqual(ring.midX, 80, accuracy: 0.01)
            XCTAssertEqual(ring.midY, 90, accuracy: 0.01)
        }
    }
}

final class PDFZoomTests: XCTestCase {
    @MainActor
    func testTileGenerationsKeepTheirOwnGeometry() throws {
        // PDF simple, rouge à gauche, bleu à droite. Les deux couleurs
        // doivent couvrir la page entière à chaque taille, sans zone rognée.
        let data = NSMutableData()
        let consumer = try XCTUnwrap(CGDataConsumer(data: data as CFMutableData))
        var media = CGRect(x: 0, y: 0, width: 100, height: 140)
        let pdf = try XCTUnwrap(CGContext(consumer: consumer, mediaBox: &media, nil))
        pdf.beginPDFPage(nil)
        pdf.setFillColor(UIColor.red.cgColor)
        pdf.fill(CGRect(x: 0, y: 0, width: 50, height: 140))
        pdf.setFillColor(UIColor.blue.cgColor)
        pdf.fill(CGRect(x: 50, y: 0, width: 50, height: 140))
        pdf.endPDFPage()
        pdf.closePDF()
        let provider = try XCTUnwrap(CGDataProvider(data: data as CFData))
        let document = try XCTUnwrap(CGPDFDocument(provider))
        let drawing = try XCTUnwrap(PDFTileDrawing(data: data as Data))
        let sizes = [CGSize(width: 100, height: 140), CGSize(width: 22, height: 30.8),
                     CGSize(width: 500, height: 700), CGSize(width: 100, height: 140)]
        var previous: PDFTileView?
        for size in sizes {
            let tile = PDFTileView(frame: CGRect(origin: .zero, size: size), document: document, drawing: drawing)
            XCTAssertTrue(tile.matches(document: document, size: size))
            if let previous {
                XCTAssertFalse(previous.matches(document: document, size: size))
                XCTAssertNotEqual(previous.renderBounds.size, tile.renderBounds.size)
            }
            // Appeler le même chemin de dessin que CATiledLayer dans un
            // contexte déterministe. Le compositeur asynchrone nécessite un iPad.
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
                tile.draw(tile.layer, in: ctx.cgContext)
            }
            let cg = try XCTUnwrap(image.cgImage)
            for (fraction, expectedRed) in [(0.1, true), (0.9, false)] {
                let px = CGFloat(cg.width) * CGFloat(fraction)
                let sample = try XCTUnwrap(cg.cropping(to: CGRect(x: floor(px), y: CGFloat(cg.height / 2), width: 1, height: 1)))
                var bytes = [UInt8](repeating: 0, count: 4)
                try bytes.withUnsafeMutableBytes { raw in
                    let ctx = try XCTUnwrap(CGContext(data: raw.baseAddress, width: 1, height: 1,
                        bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                    ctx.draw(sample, in: CGRect(x: 0, y: 0, width: 1, height: 1))
                }
                XCTAssertGreaterThan(bytes[expectedRed ? 0 : 2], 180)
                XCTAssertLessThan(bytes[expectedRed ? 2 : 0], 70)
            }
            previous = tile
        }
    }

    /// RG-131 : reproduit le callback CATiledLayer sur des workers réels.
    /// Les tests précédents appelaient draw uniquement sur MainActor et ne
    /// pouvaient pas révéler le trap de la frontière Objective-C.
    @MainActor
    func testRG131PDFTileCallbackOffMainActor() async throws {
        let size = CGSize(width: 64, height: 64)
        let data = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: size)).pdfData { pdf in
            pdf.beginPage()
            pdf.cgContext.setFillColor(UIColor.red.cgColor)
            pdf.cgContext.fill(CGRect(x: 0, y: 0, width: 32, height: 64))
            pdf.cgContext.setFillColor(UIColor.blue.cgColor)
            pdf.cgContext.fill(CGRect(x: 32, y: 0, width: 32, height: 64))
        }
        let provider = try XCTUnwrap(CGDataProvider(data: data as CFData))
        let document = try XCTUnwrap(CGPDFDocument(provider))
        let drawing = try XCTUnwrap(PDFTileDrawing(data: data))
        let first = PDFTileView(frame: CGRect(origin: .zero, size: size), document: document, drawing: drawing)
        let second = PDFTileView(frame: CGRect(x: 0, y: 0, width: 128, height: 128), document: document, drawing: drawing)
        let jobs = [first, second].map { view in
            Task.detached { Self.workerPixels(view) }
        }
        for job in jobs {
            let result = await job.value
            let bytes = try XCTUnwrap(result)
            XCTAssertGreaterThan(bytes[0], 180)
            XCTAssertLessThan(bytes[1], 70)
            XCTAssertLessThan(bytes[2], 70)
            XCTAssertGreaterThan(bytes[3], 180)
        }
    }

    nonisolated private static func workerPixels(_ view: PDFTileView) -> [UInt8]? {
        dispatchPrecondition(condition: .notOnQueue(.main))
        let width = Int(view.renderBounds.width), height = Int(view.renderBounds.height)
        guard let context = CGContext(data: nil, width: width, height: height,
                                     bitsPerComponent: 8, bytesPerRow: width * 4,
                                     space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        // Le layer local n'est attaché à aucune vue UIKit ; le callback
        // est exactement celui invoqué par Core Animation.
        view.draw(CALayer(), in: context)
        let left = height / 2 * context.bytesPerRow + width / 4 * 4
        let right = height / 2 * context.bytesPerRow + (width * 3 / 4) * 4
        return [bytes[left], bytes[left + 2], bytes[right], bytes[right + 2]]
    }
}

final class KeyboardPageMarginTests: XCTestCase {
    func testMarginChangesWidthNotHeightAndClampsInvalidValues() {
        let normal = RichText.textSize(pageWidth: 595, pageHeight: 842)
        let inset = RichText.textSize(pageWidth: 595, pageHeight: 842, pageMargin: 40)
        XCTAssertEqual(inset.width, normal.width - 80)
        XCTAssertEqual(inset.height, normal.height)
        XCTAssertEqual(RichText.pageMargin(.infinity), 0)
        XCTAssertEqual(RichText.pageMargin(160), 120)
        XCTAssertEqual(RichText.pageMargin(-10), 0)
    }
}


final class PageCompositionTests: XCTestCase {
    /// Trois gestes distincts sur la même plume, avec sérialisation entre les gestes.
    @MainActor
    func testRG123SuccessivePartialErasureOfSameFountainStroke() throws {
        var samples: [(CGPoint, TimeInterval, CGFloat)] = []
        for i in 0...100 {
            samples.append((CGPoint(x: CGFloat(20 + i * 2), y: 30), Double(i) * 0.01, 4))
        }
        let stroke = GPenTEngine.makeStroke(type: .fountainPen, color: .black, samples: samples, created: Date())
        var drawing = try PKDrawing(data: PKDrawing(strokes: [stroke]).dataRepresentation())
        let source = PageMarkerSource()
        source.setDrawing(drawing)
        let area = CGRect(x: 0, y: 0, width: 240, height: 60)
        let cuts = [65, 125, 185]
        var erased: [Int] = []
        for x in cuts {
            let coverage = InkEraser.coverage([CGPoint(x: CGFloat(x), y: 30)], width: 16)
            source.setErasure(coverage)
            let previousRaster = try XCTUnwrap(source.writingRaster?.image)
            let next = InkEraser.erase(drawing, coverage: coverage, partial: true)
            XCTAssertTrue(next.changed, "Découpe successive à x=\(x)")
            XCTAssertFalse(EditorInkEquality.same(drawing, next.drawing))
            source.commitErasure(next.drawing)
            XCTAssertNil(source.erasure)
            XCTAssertFalse(source.writingRaster?.image === previousRaster)
            XCTAssertTrue(source.matchesCommittedDrawing(next.drawing))
            drawing = try PKDrawing(data: next.drawing.dataRepresentation())
            XCTAssertEqual(drawing.strokes.count, 1)
            erased.append(x)
            // RG-130 : le raster présenté applique explicitement le masque.
            // Le raster PencilKit brut ne constitue plus la référence des fragments.
            let image = MaskedInkRaster.image(drawing, rect: area, scale: 1)
            for hole in erased { XCTAssertLessThan(try pixel(image, x: hole)[3], 0.03) }
            XCTAssertGreaterThan(try pixel(image, x: 35)[3], 0.5)
            XCTAssertGreaterThan(try pixel(image, x: 210)[3], 0.5)
            source.setDrawing(drawing)
        }
        let repeated = InkEraser.coverage([CGPoint(x: 125, y: 30)], width: 10)
        XCTAssertFalse(InkEraser.erase(drawing, coverage: repeated, partial: true).changed)
    }



    /// RG-126 : plusieurs gestes réellement enchaînés, sans sauvegarde ou
    /// rechargement entre les découpes et sans reprendre le stylo.
    @MainActor
    func testRG126ConsecutivePartialErasureInLiveModel() throws {
        let samples: [(CGPoint, TimeInterval, CGFloat)] = (0...100).map {
            (CGPoint(x: 20 + CGFloat($0) * 2, y: 30), Double($0) * 0.01, 4)
        }
        let stroke = GPenTEngine.makeStroke(type: .fountainPen, color: .black, samples: samples, created: Date())
        let state = EditorInkController()
        let page = UUID()
        let initial = try PKDrawing(data: PKDrawing(strokes: [stroke]).dataRepresentation())
        state.record(initial, page: page)
        let source = PageMarkerSource()
        source.setDrawing(initial)
        let area = CGRect(x: 0, y: 0, width: 240, height: 60)
        let passes: [[CGPoint]] = [
            [CGPoint(x: 60, y: 30)],
            [CGPoint(x: 20, y: 30), CGPoint(x: 47, y: 30)],
            [CGPoint(x: 73, y: 30), CGPoint(x: 140, y: 30)],
            [CGPoint(x: 160, y: 30), CGPoint(x: 225, y: 30)]
        ]
        let probes = [60, 35, 100, 200]
        for (index, points) in passes.enumerated() {
            let previous = try XCTUnwrap(state.drawing(on: page))
            let revision = state.pageRevision(page)
            let coverage = InkEraser.coverage(points, width: 16)
            source.setErasure(coverage)
            let raster = try XCTUnwrap(source.writingRaster?.image)
            let next = InkEraser.erase(previous, coverage: coverage, partial: true)
            XCTAssertTrue(next.changed, "Geste \(index)")
            source.commitErasure(next.drawing)
            state.record(next.drawing, page: page)
            XCTAssertNotEqual(state.pageRevision(page), revision)
            XCTAssertNil(source.erasure)
            XCTAssertFalse(source.writingRaster?.image === raster)
            let live = try XCTUnwrap(state.drawing(on: page))
            XCTAssertTrue(source.matchesCommittedDrawing(live))
            let image = MaskedInkRaster.image(live, rect: area, scale: 1)
            for x in probes.prefix(index + 1) {
                XCTAssertLessThan(try pixel(image, x: x)[3], 0.03, "Pixel effacé à x=\(x)")
            }
            XCTAssertGreaterThan(try pixel(image, x: 150)[3], 0.5, "Partie non touchée préservée")
        }
        let final = try XCTUnwrap(state.drawing(on: page))
        let reopened = try PKDrawing(data: final.dataRepresentation())
        let image = MaskedInkRaster.image(reopened, rect: area, scale: 1)
        for x in probes { XCTAssertLessThan(try pixel(image, x: x)[3], 0.03) }
        XCTAssertGreaterThan(try pixel(image, x: 150)[3], 0.5)
    }


    /// RG-130 : les deux côtés d'une coupure traversant une jointure de tuiles
    /// sont réellement effaçables ; vérifier les pixels présentés, pas
    /// seulement la présence d'un masque ou une nouvelle révision.
    @MainActor
    func testRG130EraseRemainingFragmentsInBothRenderers() throws {
        let samples: [(CGPoint, TimeInterval, CGFloat)] = (0...170).map {
            (CGPoint(x: 40 + CGFloat($0) * 2, y: 128), Double($0) * 0.01, 4)
        }
        let pen = GPenTEngine.makeStroke(type: .fountainPen, color: .black,
                                        samples: samples, created: Date())
        let original = try PKDrawing(data: PKDrawing(strokes: [pen]).dataRepresentation())
        let area = CGRect(x: 0, y: 0, width: 420, height: 256)
        let passes: [[CGPoint]] = [
            [CGPoint(x: 256, y: 128)],
            [CGPoint(x: 25, y: 128), CGPoint(x: 246, y: 128)],
            [CGPoint(x: 266, y: 128), CGPoint(x: 400, y: 128)]
        ]
        for experimental in [false, true] {
            let source = PageMarkerSource(experimentalMetal: experimental)
            let state = EditorInkController()
            let page = UUID()
            source.setDrawing(original)
            state.record(original, page: page)

            func presentedAlpha(at x: CGFloat) throws -> CGFloat {
                if experimental {
                    guard let tile = source.writingTiles?.first(where: {
                        $0.raster.rect.contains(CGPoint(x: x, y: 128))
                    }) else { return 0 }
                    let raster = tile.raster
                    return try pixel(raster.image, x: Int((x - raster.rect.minX) * raster.resolution))[3]
                }
                guard let raster = source.writingRaster,
                      raster.rect.contains(CGPoint(x: x, y: 128)) else { return 0 }
                return try pixel(raster.image, x: Int((x - raster.rect.minX) * raster.resolution))[3]
            }

            var snapshots: [PKDrawing] = [original]
            for (index, points) in passes.enumerated() {
                let previous = try XCTUnwrap(state.drawing(on: page))
                let revision = state.pageRevision(page)
                let coverage = InkEraser.coverage(points, width: 24)
                source.setErasure(coverage)
                let result = InkEraser.erase(previous, coverage: coverage, partial: true)
                XCTAssertTrue(result.changed, "Mode Metal=\(experimental), geste \(index)")
                source.commitErasure(result.drawing)
                state.record(result.drawing, page: page)
                XCTAssertNotEqual(state.pageRevision(page), revision)
                XCTAssertNil(source.erasure)
                XCTAssertTrue(source.matchesCommittedDrawing(result.drawing))
                snapshots.append(result.drawing)
                XCTAssertLessThan(try presentedAlpha(at: 256), 0.03)
                if index == 0 {
                    XCTAssertGreaterThan(try presentedAlpha(at: 100), 0.5)
                    XCTAssertGreaterThan(try presentedAlpha(at: 320), 0.5)
                    let hit = InkEraser.erase(result.drawing,
                        coverage: InkEraser.coverage([CGPoint(x: 320, y: 128)], width: 6),
                        partial: false)
                    XCTAssertTrue(hit.changed, "La gomme objet retrouve un fragment à droite")
                    XCTAssertTrue(hit.drawing.strokes.isEmpty)
                    let hole = InkEraser.erase(result.drawing,
                        coverage: InkEraser.coverage([CGPoint(x: 256, y: 128)], width: 4),
                        partial: false)
                    XCTAssertFalse(hole.changed, "Le trou n'est pas un contact avec le trait")
                } else {
                    XCTAssertLessThan(try presentedAlpha(at: 100), 0.03)
                    if index == 1 {
                        XCTAssertGreaterThan(try presentedAlpha(at: 320), 0.5)
                    } else {
                        XCTAssertLessThan(try presentedAlpha(at: 320), 0.03)
                    }
                }
            }

            let final = try XCTUnwrap(state.drawing(on: page))
            XCTAssertTrue(final.strokes.isEmpty, "Le dernier fragment ne laisse pas de trait fantôme")
            XCTAssertNil(source.writingRaster)
            XCTAssertTrue(source.writingTiles?.isEmpty ?? true)
            let reopened = try PKDrawing(data: final.dataRepresentation())
            XCTAssertTrue(reopened.strokes.isEmpty)
            let saved = try PKDrawing(data: snapshots[1].dataRepresentation())
            let raster = MaskedInkRaster.image(saved, rect: area, scale: 1)
            XCTAssertLessThan(try pixel(raster, x: 256)[3], 0.03)
            XCTAssertGreaterThan(try pixel(raster, x: 100)[3], 0.5)
            XCTAssertGreaterThan(try pixel(raster, x: 320)[3], 0.5)
            source.setDrawing(snapshots[1]) // état restauré par undo
            XCTAssertGreaterThan(try presentedAlpha(at: 320), 0.5)
            source.setDrawing(final) // redo
            XCTAssertLessThan(try presentedAlpha(at: 320), 0.03)
        }
    }

    @MainActor
    func testReviewMediaCommitPreflightAndPublicationBoundary() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let original = dir.appendingPathComponent("original")
        let crop = dir.appendingPathComponent("crop.jpg")
        let old = Data([1, 2, 3])
        let fresh = Data([4, 5, 6])
        try old.write(to: crop)
        var published = 0
        XCTAssertThrowsError(try SyncIO.commitMedia([(original, fresh), (crop, nil)]) { published += 1 })
        XCTAssertFalse(FileManager.default.fileExists(atPath: original.path))
        XCTAssertEqual(try Data(contentsOf: crop), old)
        XCTAssertThrowsError(try SyncIO.commitMedia([(crop, fresh), (crop, old)]) { published += 1 })
        XCTAssertEqual(try Data(contentsOf: crop), old)
        let impossible = crop.appendingPathComponent("child")
        XCTAssertThrowsError(try SyncIO.commitMedia([(original, fresh), (impossible, fresh), (crop, fresh)]) { published += 1 })
        XCTAssertEqual(try Data(contentsOf: original), fresh)
        XCTAssertEqual(try Data(contentsOf: crop), old)
        XCTAssertEqual(published, 0)
        let result = try SyncIO.commitMedia([(original, fresh), (crop, fresh)]) {
            published += 1
            return true
        }
        XCTAssertTrue(result)
        XCTAssertEqual(published, 1)
        XCTAssertEqual(try Data(contentsOf: crop), fresh)

        // La réussite des médias n'est pas une confirmation des métadonnées.
        // Un document.json impossible doit propager false, pas un succès.
        let confirmed = try SyncIO.commitMedia([(original, fresh)]) {
            SyncIO.write(["page": "pending"], to: impossible)
        }
        XCTAssertFalse(confirmed)
        XCTAssertEqual(try Data(contentsOf: original), fresh)
    }

    @MainActor
    func testClipMediaRequiresEveryReferencedFile() throws {
        let photo = UUID().uuidString
        let image = UUID().uuidString
        let required = [image + "-img", photo + "-photo", photo + "-photo-original"]
        let bytes = Data([1, 2, 3])
        var files = Dictionary(uniqueKeysWithValues: required.map { ($0, bytes) })
        XCTAssertNoThrow(try SyncIO.validateClipMedia(files, required: required))
        for name in required {
            files[name] = nil
            XCTAssertThrowsError(try SyncIO.validateClipMedia(files, required: required), name)
            files[name] = Data()
            XCTAssertThrowsError(try SyncIO.validateClipMedia(files, required: required), name)
            files[name] = bytes
        }
        XCTAssertNoThrow(try SyncIO.validateClipMedia([:], required: []), "Texte et encre sans médias")
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        XCTAssertThrowsError(try SyncIO.readRequiredMedia(at: missing))
    }

    @MainActor
    func testPhotoPairPreflightAndSecondWriteFailure() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = directory.appendingPathComponent("original")
        let cropped = directory.appendingPathComponent("crop.jpg")
        let source = Data([1, 2, 3]), preview = Data([4, 5, 6])
        XCTAssertThrowsError(try SyncIO.writePhotoPair(original: source, cropped: nil,
                                                       originalURL: original, croppedURL: cropped))
        XCTAssertFalse(FileManager.default.fileExists(atPath: original.path))
        XCTAssertThrowsError(try SyncIO.writePhotoPair(original: Data(), cropped: preview,
                                                       originalURL: original, croppedURL: cropped))
        XCTAssertFalse(FileManager.default.fileExists(atPath: cropped.path))
        let invalidCrop = original.appendingPathComponent("child.jpg")
        XCTAssertThrowsError(try SyncIO.writePhotoPair(original: source, cropped: preview,
                                                       originalURL: original, croppedURL: invalidCrop))
        XCTAssertEqual(try Data(contentsOf: original), source, "La capture reste récupérable")
        XCTAssertFalse(FileManager.default.fileExists(atPath: invalidCrop.path))
        try SyncIO.writePhotoPair(original: source, cropped: preview, originalURL: original, croppedURL: cropped)
        XCTAssertEqual(try Data(contentsOf: original), source)
        XCTAssertEqual(try Data(contentsOf: cropped), preview)
    }

    @MainActor
    func testMediaWriteRejectsMissingBytesAndPreservesExistingFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("media.jpg")
        let bytes = Data([1, 2, 3])
        XCTAssertThrowsError(try SyncIO.writeMedia(nil, to: url))
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        try SyncIO.writeMedia(bytes, to: url)
        XCTAssertEqual(try Data(contentsOf: url), bytes)
        XCTAssertThrowsError(try SyncIO.writeMedia(Data(), to: url))
        XCTAssertEqual(try Data(contentsOf: url), bytes)
        // Un fichier ne peut pas servir de répertoire parent : échec réel d'écriture.
        let impossible = url.appendingPathComponent("child.jpg")
        XCTAssertThrowsError(try SyncIO.writeMedia(bytes, to: impossible))
        XCTAssertEqual(try Data(contentsOf: url), bytes)
    }

    @MainActor
    func testInkReadStateDistinguishesMissingBlankAndCorrupt() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("page-drawing.pk")
        let bytes = PKDrawing().dataRepresentation()
        let expected = SyncIO.hash(bytes)
        let placeholder = directory.appendingPathComponent(".page-drawing.pk.icloud")
        if case .blank = SyncIO.readInk(at: url, expectedHash: "") {} else { XCTFail("Page réellement vierge") }
        XCTAssertEqual(SyncIO.readInk(at: url, expectedHash: expected).issue, .unavailable)
        try Data([1]).write(to: placeholder)
        XCTAssertEqual(SyncIO.readInk(at: url, expectedHash: "").issue, .unavailable)
        try FileManager.default.removeItem(at: placeholder)
        let invalid = Data([0xff, 0x00, 0x7f])
        try invalid.write(to: url)
        XCTAssertEqual(SyncIO.readInk(at: url, expectedHash: SyncIO.hash(invalid)).issue, .corrupt)
        XCTAssertEqual(SyncIO.readInk(at: url, expectedHash: expected).issue, .unavailable)
        XCTAssertEqual(try Data(contentsOf: url), invalid, "La lecture n'écrase jamais le fichier")
        try bytes.write(to: url)
        let restored = SyncIO.readInk(at: url, expectedHash: expected)
        XCTAssertNil(restored.issue)
        if case .loaded(let drawing) = restored {
            XCTAssertTrue(drawing.strokes.isEmpty)
        } else { XCTFail("Le fichier restauré doit être lisible") }
        XCTAssertNil(SyncIO.readInk(at: url, expectedHash: "").issue)
    }

    @MainActor
    func testVerifiedInkRejectsCorruptAndMismatchedPayloads() throws {
        let samples: [(CGPoint, TimeInterval, CGFloat)] = (0...12).map {
            (CGPoint(x: 20 + $0 * 2, y: 30), Double($0) * 0.01, 2)
        }
        let stroke = GPenTEngine.makeStroke(type: .pen, color: .black, samples: samples, created: Date())
        let written = PKDrawing(strokes: [stroke]).dataRepresentation()
        let expected = SyncIO.hash(written)
        let empty = PKDrawing().dataRepresentation()
        let corrupt = Data([0xff, 0x00, 0x7f])
        XCTAssertEqual(try SyncIO.verifiedDrawing(written, expectedHash: expected).strokes.count, 1)
        XCTAssertEqual(try SyncIO.verifiedDrawing(written, expectedHash: "").strokes.count, 1,
                       "Ancien carnet sans empreinte")
        XCTAssertTrue(try SyncIO.verifiedDrawing(empty, expectedHash: "").strokes.isEmpty,
                      "Un vrai dessin vide reste valide")
        XCTAssertThrowsError(try SyncIO.verifiedDrawing(empty, expectedHash: expected),
                             "Un fichier valide mais décalé ne remplace pas l'encre annoncée")
        XCTAssertThrowsError(try SyncIO.verifiedDrawing(Data(), expectedHash: expected))
        XCTAssertThrowsError(try SyncIO.verifiedDrawing(corrupt, expectedHash: SyncIO.hash(corrupt)),
                             "Une empreinte correcte ne suffit pas si le dessin est indécodable")
        XCTAssertThrowsError(try SyncIO.verifiedDrawing(corrupt, expectedHash: ""))
    }

    @MainActor
    func testTransparentImageMarkerPreservesAlphaAndText() throws {
        // Le fond est déjà composé avec le PNG. Le facteur de fusion est
        // appliqué exactement une fois au pixel résultant, même dans un trou.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: 60, height: 24), format: format).image { c in
            c.cgContext.setFillColor(UIColor.red.withAlphaComponent(0.5).cgColor)
            c.cgContext.fill(CGRect(x: 20, y: 0, width: 20, height: 24))
            c.cgContext.setFillColor(UIColor.red.cgColor)
            c.cgContext.fill(CGRect(x: 40, y: 0, width: 20, height: 24))
        }
        let path = CGPath(rect: CGRect(x: 0, y: 0, width: 100, height: 24), transform: nil)
        let yellow = UIColor(red: 1, green: 1, blue: 0, alpha: 0.4)
        let paint = PageMarkerSource.Paint.vector(path, yellow.cgColor)
        for dark in [false, true] {
            let base = HStack(spacing: 0) {
                ZStack {
                    Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
                    Image(uiImage: image).resizable().frame(width: 60, height: 24)
                }.frame(width: 60, height: 24)
                (dark ? Color.white : Color.black).frame(width: 20, height: 24)
                (dark ? Color.black : Color.white).frame(width: 20, height: 24)
            }.frame(width: 100, height: 24)
            let reference = ImageRenderer(content: base)
            reference.scale = 1
            let untouched = try XCTUnwrap(reference.uiImage)
            XCTAssertLessThan(try pixel(image, x: 10)[3], 0.02)
            XCTAssertEqual(try pixel(image, x: 30)[3], 0.5, accuracy: 0.03)
            XCTAssertEqual(try pixel(image, x: 50)[3], 1, accuracy: 0.02)
            for count in [1, 2] {
                let rendered = ImageRenderer(content: base
                    .overlay { PageMarkerOverlay(paints: Array(repeating: paint, count: count), dark: dark) }
                    .compositingGroup())
                rendered.scale = 1
                let result = try XCTUnwrap(rendered.uiImage)
                let factor = CGFloat(pow(0.6, Double(count)))
                for x in [10, 30, 50, 70, 90] {
                    let before = try pixel(untouched, x: x)
                    let after = try pixel(result, x: x)
                    let expected: [CGFloat] = dark
                        ? [1 - (1 - before[0]) * factor, 1 - (1 - before[1]) * factor, before[2]]
                        : [before[0], before[1], before[2] * factor]
                    for channel in 0..<3 {
                        XCTAssertEqual(after[channel], expected[channel], accuracy: 0.06,
                                       "Mode sombre=\(dark), gestes=\(count), pixel=\(x), canal=\(channel)")
                    }
                    XCTAssertEqual(after[3], 1, accuracy: 0.02)
                }
            }
        }
    }

    @MainActor
    func testMarkerErasurePreviewRestoresUnderlyingPage() throws {
        let area = CGRect(x: 0, y: 0, width: 60, height: 24)
        let mark = PageMarkerSource.Paint.vector(CGPath(rect: area, transform: nil),
                                                   UIColor(red: 1, green: 1, blue: 0, alpha: 0.4).cgColor)
        let cut = InkEraser.coverage([CGPoint(x: 30, y: 12)], width: 16)
        for dark in [false, true] {
            let base = (dark ? Color.black : Color.white).frame(width: 60, height: 24)
            let renderer = ImageRenderer(content: base.overlay {
                PageMarkerOverlay(paints: [mark], dark: dark, erasure: cut)
            }.compositingGroup())
            renderer.scale = 1
            let result = try XCTUnwrap(renderer.uiImage)
            let erased = try pixel(result, x: 30)
            let untouched = try pixel(result, x: 10)
            for channel in 0..<3 { XCTAssertEqual(erased[channel], dark ? 0 : 1, accuracy: 0.03) }
            XCTAssertGreaterThan(abs(untouched[dark ? 0 : 2] - erased[dark ? 0 : 2]), 0.25)
        }
    }

    /// RG-160 : le repli recadré du facteur (moteur Metal, pendant la gomme)
    /// est placé sous une fusion parente comme le drawable. Hors des marques,
    /// la page (ici une diapo bleue) doit rester visible, jamais un fond blanc.
    @MainActor
    func testRG160MarkerFactorCropNeverCoversPageInsideParentBlend() throws {
        let mark = PageMarkerSource.Paint.vector(CGPath(rect: CGRect(x: 0, y: 0, width: 30, height: 24), transform: nil),
                                                   UIColor(red: 1, green: 1, blue: 0, alpha: 0.4).cgColor)
        let page = CGSize(width: 100, height: 24)
        let bounds = CGRect(x: 0, y: 0, width: 80, height: 24)
        let cut = InkEraser.coverage([CGPoint(x: 10, y: 12)], width: 8)
        for dark in [false, true] {
            let base = Color(.sRGB, red: 0.2, green: 0.4, blue: 0.9, opacity: 1).frame(width: page.width, height: page.height)
            let renderer = ImageRenderer(content: base.overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    ZStack {
                        PageMarkerFactorCrop(paints: [mark], dark: dark, erasure: cut, page: page, bounds: bounds)
                    }
                    .frame(width: bounds.width, height: bounds.height)
                    .position(x: bounds.midX, y: bounds.midY)
                    .blendMode(dark ? .screen : .multiply)
                }
                .frame(width: page.width, height: page.height, alignment: .topLeading)
            }.compositingGroup())
            renderer.scale = 1
            let result = try XCTUnwrap(renderer.uiImage)
            let page = [CGFloat(0.2), 0.4, 0.9]
            for x in [10, 50, 70, 90] {
                let p = try pixel(result, x: x)
                for channel in 0..<3 {
                    XCTAssertEqual(p[channel], page[channel], accuracy: 0.05,
                                   "Mode sombre=\(dark), pixel=\(x), canal=\(channel) : la page doit rester visible")
                }
            }
            let marked = try pixel(result, x: 22)
            XCTAssertGreaterThan(abs(marked[dark ? 0 : 2] - page[dark ? 0 : 2]), 0.2, "Mode sombre=\(dark) : surlignage visible")
        }
    }

    @MainActor
    func testEraserDiameterMasksAndConcurrentMerge() throws {
        let samples: [(CGPoint, TimeInterval, CGFloat)] = (0...40).map {
            (CGPoint(x: 20 + $0 * 2, y: 30), Double($0) * 0.01, 3)
        }
        let raw = GPenTEngine.canonicalMarker(GPenTEngine.makeStroke(type: .monoline,
                    color: UIColor.yellow.withAlphaComponent(0.5), samples: samples,
                    created: Date(), calibrate: false))
        let base = PKDrawing(strokes: [raw])
        let first = InkEraser.coverage([CGPoint(x: 40, y: 30)], width: 12)
        let second = InkEraser.coverage([CGPoint(x: 75, y: 30)], width: 12)
        XCTAssertEqual(first.boundingBoxOfPath.width, 12, accuracy: 0.01)
        XCTAssertEqual(first.boundingBoxOfPath.height, 12, accuracy: 0.01)
        let a = InkEraser.erase(base, coverage: first, partial: true)
        let b = InkEraser.erase(base, coverage: second, partial: true)
        XCTAssertTrue(a.changed)
        XCTAssertTrue(b.changed)
        let aStroke = try XCTUnwrap(a.drawing.strokes.first)
        XCTAssertEqual(aStroke.path.count, raw.path.count)
        XCTAssertEqual(aStroke.randomSeed, raw.randomSeed)
        XCTAssertEqual(aStroke.transform, raw.transform)
        let merged = Merge.ink(base: base, ours: a.drawing, theirs: b.drawing)
        let decoded = try PKDrawing(data: merged.dataRepresentation())
        let restored = try XCTUnwrap(decoded.strokes.first)
        let path = try XCTUnwrap(GPenMarkerRenderer.geometry(restored).first)
        XCTAssertFalse(path.contains(CGPoint(x: 40, y: 30)))
        XCTAssertFalse(path.contains(CGPoint(x: 75, y: 30)))
        XCTAssertTrue(path.contains(CGPoint(x: 58, y: 30)))
        XCTAssertTrue(path.contains(CGPoint(x: 47, y: 30)))
        XCTAssertTrue(path.contains(CGPoint(x: 33, y: 30)))
        let outside = InkEraser.coverage([CGPoint(x: 60, y: 55)], width: 6)
        XCTAssertFalse(InkEraser.erase(base, coverage: outside, partial: false).changed)
        XCTAssertTrue(InkEraser.erase(base, coverage: first, partial: false).drawing.strokes.isEmpty)
    }

    @MainActor
    func testNativePenErasureKeepsStrokeGeometry() throws {
        let points: [(CGPoint, TimeInterval, CGFloat)] = (0...40).map {
            (CGPoint(x: 20 + $0 * 2, y: 30), Double($0) * 0.01, 4)
        }
        let stroke = GPenTEngine.makeStroke(type: .pen, color: .black, samples: points, created: Date())
        let drawing = PKDrawing(strokes: [stroke])
        let cut = InkEraser.coverage([CGPoint(x: 60, y: 30)], width: 14)
        let result = InkEraser.erase(drawing, coverage: cut, partial: true)
        XCTAssertTrue(result.changed)
        let masked = try XCTUnwrap(result.drawing.strokes.first)
        XCTAssertEqual(masked.path.count, stroke.path.count)
        XCTAssertEqual(masked.randomSeed, stroke.randomSeed)
        XCTAssertEqual(masked.path.creationDate, stroke.path.creationDate)
        XCTAssertEqual(masked.transform, stroke.transform)
        XCTAssertEqual(masked.ink.color, stroke.ink.color)
        XCTAssertEqual(masked.ink.inkType, stroke.ink.inkType)
        let restored = try PKDrawing(data: result.drawing.dataRepresentation())
        let area = CGRect(x: 0, y: 0, width: 120, height: 60)
        let before = drawing.image(from: area, scale: 1)
        let after = restored.image(from: area, scale: 1)
        XCTAssertGreaterThan(try pixel(before, x: 60)[3], 0.5)
        XCTAssertLessThan(try pixel(after, x: 60)[3], 0.03)
        XCTAssertEqual(try pixel(before, x: 30)[3], try pixel(after, x: 30)[3], accuracy: 0.08)
        var a = Hasher(), b = Hasher()
        InkMask.hash(stroke, into: &a)
        InkMask.hash(masked, into: &b)
        XCTAssertNotEqual(a.finalize(), b.finalize())

        // RG-68 : traverser plusieurs traits déjà enregistrés, pas uniquement le dernier.
        let rows: [CGFloat] = [25, 55, 85]
        var strokes: [PKStroke] = []
        for (index, y) in rows.enumerated() {
            var samples: [(CGPoint, TimeInterval, CGFloat)] = []
            for point in 0...40 {
                let x = CGFloat(20 + point * 2)
                let time = Double(point) * 0.01
                samples.append((CGPoint(x: x, y: y), time, CGFloat(4)))
            }
            let created = Date(timeIntervalSince1970: Double(index + 1))
            let stroke = GPenTEngine.makeStroke(type: .pen, color: .black, samples: samples, created: created)
            strokes.append(stroke)
        }
        let stored = try PKDrawing(data: PKDrawing(strokes: strokes).dataRepresentation())
        let multiCut = InkEraser.coverage([CGPoint(x: 60, y: 12), CGPoint(x: 60, y: 98)], width: 14)
        let multi = InkEraser.erase(stored, coverage: multiCut, partial: true)
        XCTAssertTrue(multi.changed)
        let saved = try PKDrawing(data: multi.drawing.dataRepresentation())
        XCTAssertEqual(saved.strokes.count, 3)
        for y in rows {
            let rect = CGRect(x: 0, y: y - 10, width: 120, height: 20)
            let image = saved.image(from: rect, scale: 1)
            XCTAssertLessThan(try pixel(image, x: 60)[3], 0.03, "Ancien trait gommé durablement")
            XCTAssertGreaterThan(try pixel(image, x: 30)[3], 0.5, "Partie non gommée conservée")
        }
    }

    @MainActor
    func testLegacyImagePlaneAndFontDecode() throws {
        let image = PageImage(center: CGPoint(x: 10, y: 10), width: 20, aspect: 1)
        XCTAssertEqual(image.plane, 2)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(image)) as? [String: Any])
        object.removeValue(forKey: "writingPlane")
        let old = try JSONDecoder().decode(PageImage.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(old.plane, 1, "les anciens carnets gardent leur ordre")
        let box = TextBox(center: CGPoint(x: 10, y: 10))
        XCTAssertNil(box.fontFamily)
        var modern = box
        modern.fontFamily = "Avenir Next"
        XCTAssertEqual(try JSONDecoder().decode(TextBox.self, from: JSONEncoder().encode(modern)).fontFamily, "Avenir Next")

        // RG-71 : anciennes métadonnées lisibles, deux modifications indépendantes
        // (police et taille) fusionnées, puis réouverture.
        let doc = ScanDocument(id: UUID(), title: "Test", createdAt: .now, updatedAt: .now, slides: [])
        let base = StoredNotebook(doc, rev: "base")
        var ours = base
        ours.typingFont = "Avenir Next"
        var theirs = base
        theirs.typingSize = 23
        let merged = Merge.meta(base: base, ours: ours, theirs: theirs, deleted: [])
        let roundTrip = try JSONDecoder().decode(StoredNotebook.self, from: JSONEncoder().encode(merged))
        var reopened = doc
        roundTrip.apply(to: &reopened)
        XCTAssertEqual(reopened.typingFont, "Avenir Next")
        XCTAssertEqual(reopened.typingSize, 23)
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(roundTrip)) as? [String: Any])
        legacy.removeValue(forKey: "typingFont")
        legacy.removeValue(forKey: "typingSize")
        let oldMeta = try JSONDecoder().decode(StoredNotebook.self, from: JSONSerialization.data(withJSONObject: legacy))
        XCTAssertNil(oldMeta.typingFont)
        XCTAssertNil(oldMeta.typingSize)
        // RG-73 : un dossier ancien sans tombstone est toujours actif.
        let folder = LibraryFolder(name: "Cours")
        let savedFolder = try JSONDecoder().decode(LibraryFolder.self, from: JSONEncoder().encode(folder))
        XCTAssertNil(savedFolder.deletedAt)
        var trashed = folder
        trashed.deletedAt = .now
        let decodedFolder = try JSONDecoder().decode(LibraryFolder.self, from: JSONEncoder().encode(trashed))
        XCTAssertEqual(decodedFolder.id, folder.id)
        XCTAssertEqual(decodedFolder.parentID, folder.parentID)
        XCTAssertNotNil(decodedFolder.deletedAt)
    }

    private func pixel(_ image: UIImage, x: Int) throws -> [CGFloat] {
        let cg = try XCTUnwrap(image.cgImage)
        let w = cg.width, h = cg.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        return try bytes.withUnsafeMutableBytes { raw in
            let ctx = try XCTUnwrap(CGContext(data: raw.baseAddress, width: w, height: h,
                bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            let p = raw.bindMemory(to: UInt8.self)
            let i = ((h / 2) * w + x) * 4
            return (0..<4).map { CGFloat(p[i + $0]) / 255 }
        }
    }
}
