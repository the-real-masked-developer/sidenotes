#if !targetEnvironment(simulator)
import Foundation
import Metal
import SwiftUI
import UIKit
import PencilKit
import CoreGraphics

/// Autotest du rendu (Réglages › Pages) : vérifications exécutées sur la vraie carte graphique.
/// Ce sont les anciens tests XCTest « physiques » (jamais exécutés, faute de Mac) : ils vivent ici,
/// compilés par chaque IPA, lancés depuis l'app, et toujours appelés par InkTests sur un appareil.
/// Chaque vérification crée ses propres ressources (budget local) : rien ne touche aux carnets.
@available(iOS 26.0, macCatalyst 26.0, *)
@MainActor
enum RenderSelfTestCases: RenderSelfTestSuite {
    struct Case: Sendable {
        let id: String
        let title: String
        let run: @MainActor @Sendable () async throws -> String?
    }

    static let all: [Case] = [
        .init(id: "GPU-01", title: "Trait en direct : pixels identiques au calcul de référence", run: gpu01),
        .init(id: "RTI-02", title: "Trait en direct : ajout incrémental et queue provisoire effacée", run: rti02),
        .init(id: "RG-140", title: "Trait courbe : incrémental identique au rendu complet", run: rg140),
        .init(id: "RTI-03a", title: "Trait fini transféré au cache de page sans copie", run: rti03a),
        .init(id: "RTI-03b", title: "Cache de page : image exacte adoptée sans recomposition", run: rti03b),
        .init(id: "RTI-03c", title: "Cache de page : seules les tuiles modifiées sont rechargées", run: rti03c),
        .init(id: "RTI-03d", title: "Cache de page : ajout identique à la reconstruction, budget respecté", run: rti03d),
        .init(id: "RTI-04", title: "Surligneur : couverture du trait colorée par la carte graphique", run: rti04),
        .init(id: "RTI-05a", title: "Lasso : objets mélangés", run: rti05a),
        .init(id: "RTI-05b", title: "Lasso : traits identiques à la référence", run: rti05b),
        .init(id: "RTI-05c", title: "Gomme par tracé sans texture de masque", run: rti05c),
        .init(id: "RTI-05d", title: "Masque de gomme : le trait dessous reste intact", run: rti05d),
        .init(id: "RTI-06a", title: "Plan fixe : orientation et transparence", run: rti06a),
        .init(id: "RTI-06b", title: "Page composée : ordre des couches et surligneur (clair et sombre)", run: rti06b),
        .init(id: "RTI-06c", title: "Surligneur vectoriel : superposition et trou", run: rti06c),
        .init(id: "RTI-07", title: "Miniature réduite par la carte graphique", run: rti07),
        .init(id: "M02", title: "Facteurs Metal 4 et aucun travail au repos", run: m02),
        .init(id: "M04a", title: "Surface partagée : mémoire gardée jusqu'à la libération", run: m04a),
        .init(id: "M04b", title: "Surligneur de page : publication incrémentale", run: m04b),
        .init(id: "M05", title: "Ressources d'encre partagées et masque", run: m05),
        .init(id: "M06", title: "Réserve de tampons : jamais un tampon encore utilisé", run: m06)
    ]

    /// Une vérification par son identifiant (tests XCTest sur appareil).
    static func run(id: String, timeout: Double = 60) async -> RenderSelfTestResult? {
        guard let item = all.first(where: { $0.id == id }) else { return nil }
        return await run(item, timeout: timeout)
    }

    /// Exécute une vérification avec un délai maximal : une attente GPU bloquée ne fige pas l'autotest.
    static func run(_ item: Case, timeout: Double) async -> RenderSelfTestResult {
        let clock = ContinuousClock()
        let start = clock.now
        let gate = Gate()
        let result: Result<String?, any Error>? = await withCheckedContinuation { continuation in
            let work = Task { @MainActor in
                let value: Result<String?, any Error>
                do { value = .success(try await item.run()) } catch { value = .failure(error) }
                if gate.close() { continuation.resume(returning: value) }
            }
            Task {
                try? await Task.sleep(for: .seconds(timeout))
                if gate.close() {
                    work.cancel()
                    continuation.resume(returning: nil)
                }
            }
        }
        let elapsed = milliseconds(clock.now - start)
        let outcome: RenderSelfTestResult.Outcome
        var detail: String?
        switch result {
        case nil:
            outcome = .failed("délai dépassé (\(Int(timeout)) s) : la carte graphique n'a pas répondu")
        case .success(let value)?:
            outcome = .passed
            detail = value
        case .failure(let error as RenderSelfTestSkip)?:
            outcome = .skipped(error.reason)
        case .failure(let error as RenderSelfTestFailure)?:
            outcome = .failed("\(error.message) (ligne \(error.line))")
        case .failure(let error)?:
            outcome = .failed("erreur : \(RenderSelfTestReport.describe(error))")
        }
        return RenderSelfTestResult(id: item.id, title: item.title, outcome: outcome, milliseconds: elapsed, detail: detail)
    }

    /// Premier arrivé entre la vérification et le délai ; l'autre est ignoré.
    private final class Gate: @unchecked Sendable {
        private let lock = NSLock()
        private var open = true
        func close() -> Bool { lock.withLock { defer { open = false }; return open } }
    }

    static func milliseconds(_ duration: Duration) -> Double {
        let parts = duration.components
        return Double(parts.seconds) * 1000 + Double(parts.attoseconds) / 1e15
    }

    /// Demi-flottant (format des textures RGBA16F) sans le type Float16, absent sur Mac Intel.
    static func half(_ bits: UInt16) -> Float { RenderSelfTestHalf.value(bits) }

    // MARK: - Temps mesurés

    static func timings() async -> [RenderSelfTestTiming] {
        var result: [RenderSelfTestTiming] = []
        if let live = try? await liveStrokeTiming() { result.append(live) }
        if let page = try? await pageCompositionTimings() { result += page }
        return result
    }

    /// Trait en direct comme en écriture réelle : 2 points stabilisés et 2 points anticipés par image,
    /// stockage privé de la carte graphique comme en production.
    static func liveStrokeTiming() async throws -> RenderSelfTestTiming {
        guard let device = MTLCreateSystemDefaultDevice(), device.supportsFamily(.metal4),
              device.hasUnifiedMemory else { throw RenderSelfTestSkip.unavailable }
        let grid = try need(RenderTileGrid(width: 2048, height: 1536), "grille 2048 × 1536")
        let budget = MarkerSurfaceBudget(limit: 64 * 1024 * 1024)
        let renderer = try need(LiveStrokeRenderer(grid: grid, budget: budget), "trait en direct")
        func point(_ i: Int) throws -> LiveStrokePoint {
            let line = i / 300, t = Float(i - line * 300)
            let x = 100 + t * 6 + 8 * cos(Float(i) * 0.9)
            let y = 220 + Float(line) * 140 + 30 * sin(Float(i) * 0.45)
            return try need(LiveStrokePoint(x: x, y: y, radius: 2.5), "point \(i)")
        }
        let clock = ContinuousClock()
        var samples: [Double] = []
        var index = 0
        for _ in 0..<240 {
            let settled = [try point(index), try point(index + 1)]
            index += 2
            let tail = [try point(index), try point(index + 1)]
            let start = clock.now
            _ = try await renderer.update(appending: settled, tail: tail)
            samples.append(milliseconds(clock.now - start))
        }
        let note = "Calcul et attente de la carte graphique pour une image (\(renderer.submissions) envois, \(renderer.encodedTiles) tuiles) ; à 120 i/s, une image dispose de 8,33 ms."
        renderer.reset()
        return RenderSelfTestTiming(name: "Trait en direct Metal (240 images)", samples: samples, budget: 1000.0 / 120, note: note)
    }

    /// Page surlignée de 1024 × 1024 : papier, encre et surligneur. Le mode Normal recompose une page
    /// surlignée avec le processeur ; la même composition CoreGraphics sert de référence.
    static func pageCompositionTimings() async throws -> [RenderSelfTestTiming] {
        guard let compositor = MetalAnnotationCompositor.shared else { throw RenderSelfTestSkip.unavailable }
        let edge = 1024
        let budget = MarkerSurfaceBudget(limit: 64 * 1024 * 1024)
        /// Image en bandes horizontales : une couleur BGRA prémultipliée par rangée.
        func pixels(_ row: (Int) -> [UInt8]) -> [UInt8] {
            var bytes = [UInt8](repeating: 0, count: edge * edge * 4)
            for y in 0..<edge {
                let color = row(y)
                for x in 0..<edge {
                    let i = (y * edge + x) * 4
                    bytes[i] = color[0]; bytes[i + 1] = color[1]; bytes[i + 2] = color[2]; bytes[i + 3] = color[3]
                }
            }
            return bytes
        }
        // Papier crème, lignes d'encre, bandes de surligneur jaune.
        let paper = pixels { _ in [232, 246, 252, 255] }
        let ink = pixels { y in y % 32 < 3 ? [40, 20, 10, 255] : [0, 0, 0, 0] }
        let marker = pixels { y in y % 128 < 40 ? [60, 235, 255, 255] : [255, 255, 255, 255] }
        func texture(_ bytes: [UInt8]?) throws -> MetalAnnotationResources.Texture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: edge, height: edge, mipmapped: false)
            descriptor.storageMode = .shared
            descriptor.usage = bytes == nil ? [.renderTarget, .shaderRead] : [.shaderRead]
            let t = try need(compositor.device.makeTexture(descriptor: descriptor), "texture \(edge) px")
            let lease = try need(budget.acquire(max(edge * edge * 4, t.allocatedSize)), "budget de mémoire")
            if let bytes {
                bytes.withUnsafeBytes { raw in
                    if let p = raw.baseAddress {
                        t.replace(region: MTLRegionMake2D(0, 0, edge, edge), mipmapLevel: 0, withBytes: p, bytesPerRow: edge * 4)
                    }
                }
            }
            return .init(texture: t, owner: lease)
        }
        let output = try texture(nil)
        let extent = CGRect(x: 0, y: 0, width: edge, height: edge)
        let items: [MetalAnnotationCompositor.Item] = [
            .init(resource: try texture(paper), rect: extent),
            .init(resource: try texture(ink), rect: extent),
            .init(resource: try texture(marker), rect: extent, factorDark: false)
        ]
        let clock = ContinuousClock()
        var gpu: [Double] = []
        for _ in 0..<20 {
            let start = clock.now
            try await compositor.composePage(output: output, size: extent.size, clear: MTLClearColorMake(1, 1, 1, 1),
                                             items: items, stillCurrent: { true })
            gpu.append(milliseconds(clock.now - start))
        }
        // Même composition avec CoreGraphics (processeur).
        func image(_ bytes: [UInt8]) throws -> CGImage {
            let provider = try need(CGDataProvider(data: Data(bytes) as CFData), "image")
            return try need(CGImage(width: edge, height: edge, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: edge * 4,
                                    space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                                    provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent), "image")
        }
        let layers = [try image(paper), try image(ink), try image(marker)]
        let context = try need(CGContext(data: nil, width: edge, height: edge, bitsPerComponent: 8, bytesPerRow: edge * 4,
                                         space: CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                               "contexte CoreGraphics")
        var cpu: [Double] = []
        for _ in 0..<20 {
            let start = clock.now
            context.setBlendMode(.copy)
            context.draw(layers[0], in: extent)
            context.setBlendMode(.normal)
            context.draw(layers[1], in: extent)
            context.setBlendMode(.multiply)
            context.draw(layers[2], in: extent)
            _ = context.makeImage()
            cpu.append(milliseconds(clock.now - start))
        }
        return [
            RenderSelfTestTiming(name: "Page surlignée 1024 px, carte graphique (Metal)", samples: gpu, budget: nil,
                                 note: "Composition complète papier + encre + surligneur, attente de la carte graphique comprise."),
            RenderSelfTestTiming(name: "Page surlignée 1024 px, processeur (référence)", samples: cpu, budget: nil,
                                 note: "La même composition avec CoreGraphics, comme le mode Normal sur une page surlignée.")
        ]
    }

    // MARK: - Vérifications

    /// GPU-01 · Le trait en direct calculé par la carte graphique, comparé pixel par pixel à la
    /// réplique processeur du même noyau (`LiveStrokeReference`), en cours de geste et à la fin.
    static func gpu01() async throws -> String? {
        guard let device = MTLCreateSystemDefaultDevice(), device.supportsFamily(.metal4),
              device.hasUnifiedMemory else { throw RenderSelfTestSkip.unavailable }
        // Quatre tuiles de 256 px, la dernière rangée partielle (128 px).
        let grid = try need(RenderTileGrid(width: 512, height: 384), "grille 512 × 384")
        let budget = MarkerSurfaceBudget(limit: 16 * 1024 * 1024)
        let renderer = try need(LiveStrokeRenderer(grid: grid, budget: budget, storageMode: .shared), "trait en direct")
        // Écriture simulée : vagues sur plusieurs tuiles, rayon variable, point répété et rayon
        // qui croît plus vite que le pas (branches particulières du noyau).
        var samples: [(x: Float, y: Float, r: Float)] = (0..<48).map { i in
            let t = Float(i)
            return (x: 20 + t * 10, y: 190 + 120 * sin(t * 0.31), r: 1.5 + 4.5 * (0.5 + 0.5 * sin(t * 0.17)))
        }
        samples.insert(samples[10], at: 11)
        samples.insert((x: samples[20].x + 0.5, y: samples[20].y, r: samples[20].r + 3), at: 21)
        func point(_ s: (x: Float, y: Float, r: Float)) throws -> LiveStrokePoint {
            try need(LiveStrokePoint(x: s.x, y: s.y, radius: s.r), "point (\(s.x), \(s.y))")
        }
        var worst = 0, beyond = 0, compared = 0, inked = 0
        func compareAll(settled: [(x: Float, y: Float, r: Float)], tail: [(x: Float, y: Float, r: Float)]) throws {
            let segments = LiveStrokeReference.polyline(settled: settled, tail: tail)
            for ty in 0..<2 {
                for tx in 0..<2 {
                    let key = RenderTile(x: tx, y: ty)
                    let rect = try need(grid.rect(for: key), "tuile \(tx),\(ty)")
                    let width = Int(rect.width), height = Int(rect.height)
                    let expected = LiveStrokeReference.raster(originX: Int(rect.minX), originY: Int(rect.minY),
                                                              width: width, height: height, segments: segments)
                    var actual = [UInt8](repeating: 0, count: width * height)
                    if let coverage = renderer.coverage(for: key) {
                        let texture = coverage.texture
                        try checkEqual(texture.width * 10_000 + texture.height, width * 10_000 + height, "taille de la tuile \(tx),\(ty)")
                        actual.withUnsafeMutableBytes { raw in
                            if let p = raw.baseAddress {
                                texture.getBytes(p, bytesPerRow: width, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
                            }
                        }
                    }
                    let difference = try need(LiveStrokeReference.compare(actual, expected), "tailles comparables")
                    worst = max(worst, difference.maxDifference)
                    beyond += difference.beyondOne
                    compared += actual.count
                    inked += expected.filter { $0 > 0 }.count
                }
            }
        }
        var settled: [(x: Float, y: Float, r: Float)] = []
        var index = 0, checkedMidway = false
        while index < samples.count {
            let batch = Array(samples[index..<min(index + 3, samples.count)])
            index += batch.count
            let tail = Array(samples[index..<min(index + 2, samples.count)])
            _ = try await renderer.update(appending: try batch.map(point), tail: try tail.map(point))
            settled += batch
            if !checkedMidway, index >= samples.count / 2, !tail.isEmpty {
                try compareAll(settled: settled, tail: tail)     // en cours de geste, queue anticipée comprise
                checkedMidway = true
            }
        }
        try compareAll(settled: settled, tail: [])
        try check(checkedMidway && inked > 2_000, "le trait de test couvre la grille (\(inked) pixels)")
        let summary = "écart max \(worst)/255, \(beyond) pixel(s) au-delà d'un niveau sur \(compared)"
        try check(worst <= 3 && Double(beyond) <= 0.005 * Double(compared), "écart avec la référence : \(summary)")
        renderer.reset()
        return summary
    }

    /// RTI-02 · Trait en direct : ajout incrémental et queue provisoire effacée (ancien `testRTI02IncrementalGPUCoverageAndTailRemoval`).
    static func rti02() async throws -> String? {
        guard let device = MTLCreateSystemDefaultDevice(), device.supportsFamily(.metal4),
              device.hasUnifiedMemory else { throw RenderSelfTestSkip.unavailable }
        let grid = try need(RenderTileGrid(width: 256, height: 128, edge: 128), "RenderTileGrid(width: 256, height: 128, edge: 128)")
        let budget = MarkerSurfaceBudget(limit: 16 * 1024 * 1024)
        let incremental = try need(LiveStrokeRenderer(grid: grid, budget: budget, storageMode: .shared), "LiveStrokeRenderer(grid: grid, budget: budget, storageMode: .shared)")
        let reference = try need(LiveStrokeRenderer(grid: grid, budget: budget, storageMode: .shared), "LiveStrokeRenderer(grid: grid, budget: budget, storageMode: .shared)")
        let a = try need(LiveStrokePoint(x: 15, y: 30, radius: 5), "LiveStrokePoint(x: 15, y: 30, radius: 5)")
        let b = try need(LiveStrokePoint(x: 140, y: 30, radius: 5), "LiveStrokePoint(x: 140, y: 30, radius: 5)")
        let c = try need(LiveStrokePoint(x: 180, y: 30, radius: 8), "LiveStrokePoint(x: 180, y: 30, radius: 8)")
        let d = try need(LiveStrokePoint(x: 140, y: 75, radius: 6), "LiveStrokePoint(x: 140, y: 75, radius: 6)")
        let left = RenderTile(x: 0, y: 0), right = RenderTile(x: 1, y: 0)

        func bytes(_ renderer: LiveStrokeRenderer, key: RenderTile) throws -> [UInt8] {
            let coverage = try need(renderer.coverage(for: key), "renderer.coverage(for: key)")
            let texture = coverage.texture
            var result = [UInt8](repeating: 0, count: texture.width * texture.height)
            result.withUnsafeMutableBytes { raw in
                texture.getBytes(raw.baseAddress!, bytesPerRow: texture.width,
                                 from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0)
            }
            return result
        }
        _ = try await incremental.update(appending: [a], tail: [b, c])
        _ = try await incremental.update(appending: [b], tail: [c])
        let first = try bytes(incremental, key: right)
        try check((first[30 * 128 + 50]) > (200), "first[30 * 128 + 50] > 200")
        let submissions = incremental.submissions
        let unchanged = try await incremental.update(appending: [], tail: [c])
        try check(unchanged.isEmpty, "unchanged.isEmpty")
        try checkEqual(incremental.submissions, submissions, "incremental.submissions")
        let unchangedLeft = try need(incremental.coverage(for: left), "incremental.coverage(for: left)")
        let changed = try await incremental.update(appending: [], tail: [d])
        try checkEqual(changed, [right], "changed")
        let retainedLeft = try need(incremental.coverage(for: left), "incremental.coverage(for: left)")
        try check(unchangedLeft.texture === retainedLeft.texture, "unchangedLeft.texture === retainedLeft.texture")
        let second = try bytes(incremental, key: right)
        try checkEqual(second[30 * 128 + 50], 0, "ancienne queue effacée")
        try check((second[65 * 128 + 12]) > (200), "second[65 * 128 + 12] > 200")
        _ = try await reference.update(appending: [a, b], tail: [d])
        for key in [left, right] {
            let expected = try bytes(reference, key: key)
            let actual = try bytes(incremental, key: key)
            try checkEqual(actual, expected, "actual")
        }
        let beforeRemoval = incremental.submissions
        _ = try await incremental.update(appending: [], tail: [])
        try checkEqual(incremental.submissions, beforeRemoval, "réafficher le préfixe sans GPU")
        let remaining = try bytes(incremental, key: right)
        try checkEqual(remaining[65 * 128 + 12], 0, "remaining[65 * 128 + 12]")
        incremental.reset()
        try check((incremental.coverage(for: right)) == nil, "incremental.coverage(for: right) absent")
        try checkEqual(incremental.settledCount, 0, "incremental.settledCount")
        return nil
    }

    /// RG-140 · Trait courbe : incrémental identique au rendu complet (ancien `testRG140CurvedGPUIncrementalPixels`).
    static func rg140() async throws -> String? {
        guard let device = MTLCreateSystemDefaultDevice(), device.supportsFamily(.metal4),
              device.hasUnifiedMemory else { throw RenderSelfTestSkip.unavailable }
        let grid = try need(RenderTileGrid(width: 256, height: 256), "RenderTileGrid(width: 256, height: 256)")
        let budget = MarkerSurfaceBudget(limit: 16 * 1024 * 1024)
        let incremental = try need(LiveStrokeRenderer(grid: grid, budget: budget,
            storageMode: .shared, smoothCurves: true), "LiveStrokeRenderer(grid: grid, budget: budget, storageMode: .shared, smoothCurves: true)")
        let reference = try need(LiveStrokeRenderer(grid: grid, budget: budget,
            storageMode: .shared, smoothCurves: true), "LiveStrokeRenderer(grid: grid, budget: budget, storageMode: .shared, smoothCurves: true)")
        let points = try [(20, 20, 2), (60, 75, 4), (100, 25, 3), (150, 90, 6), (210, 40, 2)].map {
            try need(LiveStrokePoint(x: Float($0.0), y: Float($0.1), radius: Float($0.2)), "LiveStrokePoint(x: Float($0.0), y: Float($0.1), radius: Float($0.2))")
        }
        _ = try await incremental.update(appending: [points[0]], tail: Array(points[1...2]))
        _ = try await incremental.update(appending: Array(points[1...2]), tail: [points[3]])
        _ = try await incremental.update(appending: [points[3]], tail: [points[4]])
        _ = try await reference.update(appending: Array(points.prefix(4)), tail: [points[4]])
        func pixels(_ renderer: LiveStrokeRenderer) throws -> [UInt8] {
            let texture = try need(renderer.coverage(for: .init(x: 0, y: 0)), "renderer.coverage(for: .init(x: 0, y: 0))").texture
            var bytes = [UInt8](repeating: 0, count: texture.width * texture.height)
            bytes.withUnsafeMutableBytes { raw in
                texture.getBytes(raw.baseAddress!, bytesPerRow: texture.width,
                    from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0)
            }
            return bytes
        }
        let result = try pixels(incremental)
        try checkEqual(result, try pixels(reference), "result")
        try check(result.contains(255), "result.contains(255)")
        try check(result.contains { $0 > 0 && $0 < 255 }, "result.contains { $0 > 0 && $0 < 255 }")
        return nil
    }

    /// RTI-03a · Trait fini transféré au cache de page sans copie (ancien `testRTI03FinalCoverageSubtileTransfer`).
    static func rti03a() async throws -> String? {
        guard let compositor = MetalAnnotationCompositor.shared else { throw RenderSelfTestSkip.unavailable }
        let grid = try need(RenderTileGrid(width: 512,height: 512), "RenderTileGrid(width: 512,height: 512)")
        let renderer = try need(LiveStrokeRenderer(grid: grid, storageMode: .shared,smoothCurves: true), "LiveStrokeRenderer(grid: grid, storageMode: .shared,smoothCurves: true)")
        let a = try need(LiveStrokePoint(x: 240,y: 100,radius: 4), "LiveStrokePoint(x: 240,y: 100,radius: 4)")
        let b = try need(LiveStrokePoint(x: 260,y: 100,radius: 4), "LiveStrokePoint(x: 260,y: 100,radius: 4)")
        let c = try need(LiveStrokePoint(x: 290,y: 120,radius: 4), "LiveStrokePoint(x: 290,y: 120,radius: 4)")
        _ = try await renderer.update(appending: [a],tail: [b])
        _ = try await renderer.update(appending: [b,c],tail: [])
        try checkEqual(renderer.settledCount, 3, "renderer.settledCount")
        var layers: [RenderTile: [MetalAnnotationResources.Texture]] = [:]
        let color = SIMD4<Float>(1,0,0,1)
        for key in renderer.visibleTiles {
            let placement = try need(LiveStrokeCacheTransfer.placement(origin: .zero,local: key), "LiveStrokeCacheTransfer.placement(origin: .zero,local: key)")
            let coverage = try need(renderer.coverage(for: key), "renderer.coverage(for: key)")
            let resource = try need(coverage.inkLayer(color: color,tilePlacement: placement.rect), "coverage.inkLayer(color: color,tilePlacement: placement.rect)")
            try check(resource.texture === coverage.texture, "resource.texture === coverage.texture")
            layers[placement.tile,default: []].append(resource)
        }
        renderer.reset() // les leases des ressources transférées survivent
        let cache = try need(MetalInkTileCache(storageMode: .shared), "MetalInkTileCache(storageMode: .shared)")
        let scene = UUID()
        let key = RenderTile(x:0,y:0)
        let snapshot = try await cache.update(.init(scene:scene,layers:layers))
        let output = try need(snapshot.textures[key], "snapshot.textures[key]").texture
        try check(output.device === compositor.device, "output.device === compositor.device")
        func pixel(_ x: Int,_ y: Int) -> [UInt8] {
            var bytes = [UInt8](repeating:0,count:4)
            bytes.withUnsafeMutableBytes { output.getBytes($0.baseAddress!,bytesPerRow:4,
                from:MTLRegionMake2D(x,y,1,1),mipmapLevel:0) }
            return bytes
        }
        try checkEqual(pixel(240,100), [0,0,255,255], "pixel(240,100)")
        try check((pixel(290,120)[3]) > (0), "pixel(290,120)[3] > 0")
        try checkEqual(pixel(10,10), [0,0,0,0], "pixel(10,10)")
        let empty = RenderTile(x:1,y:0)
        let blank = try await cache.update(scene: UUID(),identities:[empty:[UUID()]]) { _,_ in [] }
        let blankTexture = try need(blank.textures[empty], "blank.textures[empty]").texture
        var transparent = [UInt8](repeating:255,count:4)
        transparent.withUnsafeMutableBytes { blankTexture.getBytes($0.baseAddress!,bytesPerRow:4,
            from:MTLRegionMake2D(0,0,1,1),mipmapLevel:0) }
        try checkEqual(transparent, [0,0,0,0], "transparent")
        return nil
    }

    /// RTI-03b · Cache de page : image exacte adoptée sans recomposition (ancien `testRTI03AdoptExactRasterWithoutComposition`).
    static func rti03b() async throws -> String? {
        guard let compositor = MetalAnnotationCompositor.shared else { throw RenderSelfTestSkip.unavailable }
        let edge = 64
        let budget = MarkerSurfaceBudget(limit:4*1024*1024)
        let cache = try need(MetalInkTileCache(edge:edge,budget:budget), "MetalInkTileCache(edge:edge,budget:budget)")
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,
            width:edge,height:edge,mipmapped:false)
        descriptor.storageMode = .shared
        descriptor.usage = .shaderRead
        let texture = try need(compositor.device.makeTexture(descriptor:descriptor), "compositor.device.makeTexture(descriptor:descriptor)")
        let lease = try need(budget.acquire(max(edge*edge*4,texture.allocatedSize)), "budget.acquire(max(edge*edge*4,texture.allocatedSize))")
        let bytes = [UInt8](repeating:255,count:edge*edge*4)
        bytes.withUnsafeBytes { raw in
            if let p = raw.baseAddress {
                texture.replace(region:MTLRegionMake2D(0,0,edge,edge),mipmapLevel:0,withBytes:p,bytesPerRow:edge*4)
            }
        }
        let resource = MetalAnnotationResources.Texture(texture:texture,owner:lease)
        let key = RenderTile(x:0,y:0), scene = UUID(), one = UUID(), two = UUID()
        let first = try await cache.update(scene:scene,identities:[key:[one]],adoptCompleteRaster:true) { _,_ in [resource] }
        try check(first.textures[key] === resource, "first.textures[key] === resource")
        try checkEqual(cache.adoptedTiles, 1, "cache.adoptedTiles")
        try checkEqual(cache.submissions, 0, "cache.submissions")
        let second = try await cache.update(scene:scene,identities:[key:[one,two]],adoptCompleteRaster:true) { _,_ in [resource] }
        try check(!(second.textures[key] === resource), "non second.textures[key] === resource")
        try checkEqual(cache.submissions, 1, "cache.submissions")
        try checkEqual(cache.adoptedTiles, 1, "cache.adoptedTiles")
        return nil
    }

    /// RTI-03c · Cache de page : seules les tuiles modifiées sont rechargées (ancien `testRTI03LazySourceOnlyLoadsChangedTiles`).
    static func rti03c() async throws -> String? {
        guard let device = MTLCreateSystemDefaultDevice(), device.supportsFamily(.metal4),
              device.hasUnifiedMemory,
              let compositor = MetalAnnotationCompositor.shared else { throw RenderSelfTestSkip.unavailable }
        let edge = 64
        let budget = MarkerSurfaceBudget(limit: 4 * 1024 * 1024)
        let cache = try need(MetalInkTileCache(edge: edge, budget: budget), "MetalInkTileCache(edge: edge, budget: budget)")
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: edge, height: edge, mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = .shaderRead
        let texture = try need(compositor.device.makeTexture(descriptor: descriptor), "compositor.device.makeTexture(descriptor: descriptor)")
        let lease = try need(budget.acquire(max(edge * edge * 4, texture.allocatedSize)), "budget.acquire(max(edge * edge * 4, texture.allocatedSize))")
        let bytes = [UInt8](repeating: 255, count: edge * edge * 4)
        bytes.withUnsafeBytes { raw in
            texture.replace(region: MTLRegionMake2D(0, 0, edge, edge), mipmapLevel: 0,
                            withBytes: raw.baseAddress!, bytesPerRow: edge * 4)
        }
        let resource = MetalAnnotationResources.Texture(texture: texture, owner: lease)
        let a = RenderTile(x: 0, y: 0), b = RenderTile(x: 1, y: 0)
        let scene = UUID(), one = UUID(), two = UUID(), three = UUID()
        var loaded: [RenderTile: Int] = [:]
        let first = try await cache.update(scene: scene, identities: [a: [one], b: [two]]) { tile, offset in
            loaded[tile] = offset
            return [resource]
        }
        try checkEqual(loaded, [a: 0, b: 0], "loaded")
        loaded.removeAll()
        let next = try await cache.update(scene: scene, identities: [a: [one, three], b: [two]]) { tile, offset in
            loaded[tile] = offset
            return [resource]
        }
        try checkEqual(loaded, [a: 1], "loaded")
        try check(first.textures[b]?.texture === next.textures[b]?.texture, "first.textures[b]?.texture === next.textures[b]?.texture")
        loaded.removeAll()
        _ = try await cache.update(scene: scene, identities: [a: [three], b: [two]]) { tile, offset in
            loaded[tile] = offset
            return [resource]
        }
        try checkEqual(loaded, [a: 0], "loaded")
        return nil
    }

    /// RTI-03d · Cache de page : ajout identique à la reconstruction, budget respecté (ancien `testRTI03GPUInkTileAppendMatchesRebuild`).
    static func rti03d() async throws -> String? {
        guard let device = MTLCreateSystemDefaultDevice(), device.supportsFamily(.metal4),
              device.hasUnifiedMemory else { throw RenderSelfTestSkip.unavailable }
        let edge = 64
        let budget = MarkerSurfaceBudget(limit: 16 * 1024 * 1024)
        let cache = try need(MetalInkTileCache(edge: edge, budget: budget, storageMode: .shared), "MetalInkTileCache(edge: edge, budget: budget, storageMode: .shared)")
        let rebuilt = try need(MetalInkTileCache(edge: edge, budget: budget, storageMode: .shared), "MetalInkTileCache(edge: edge, budget: budget, storageMode: .shared)")
        func layer(_ bgra: [UInt8]) throws -> MetalAnnotationResources.Texture {
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
                                                                 width: edge, height: edge, mipmapped: false)
            desc.storageMode = .shared
            desc.usage = .shaderRead
            let texture = try need(device.makeTexture(descriptor: desc), "device.makeTexture(descriptor: desc)")
            let lease = try need(budget.acquire(max(edge * edge * 4, texture.allocatedSize)), "budget.acquire(max(edge * edge * 4, texture.allocatedSize))")
            let bytes = (0..<(edge * edge)).flatMap { _ in bgra }
            bytes.withUnsafeBytes { raw in
                texture.replace(region: MTLRegionMake2D(0, 0, edge, edge), mipmapLevel: 0,
                                withBytes: raw.baseAddress!, bytesPerRow: edge * 4)
            }
            return MetalAnnotationResources.Texture(texture: texture, owner: lease)
        }
        func pixel(_ resource: MetalAnnotationResources.Texture) -> [UInt8] {
            var bytes = [UInt8](repeating: 0, count: 4)
            bytes.withUnsafeMutableBytes { raw in
                resource.texture.getBytes(raw.baseAddress!, bytesPerRow: 4,
                    from: MTLRegionMake2D(32, 32, 1, 1), mipmapLevel: 0)
            }
            return bytes
        }
        let red = try layer([0,0,255,255])
        let translucentBlue = try layer([128,0,0,128])
        let green = try layer([0,255,0,255])
        let left = RenderTile(x: -1, y: 0), right = RenderTile(x: 0, y: 0)
        let scene = UUID()
        let initial = MetalInkTileCache.Request(scene: scene, layers: [left: [red], right: [green]])
        let first = try await cache.update(initial)
        let unchanged = try need(first.textures[right], "first.textures[right]")
        let appended = MetalInkTileCache.Request(scene: scene, layers: [left: [red, translucentBlue], right: [green]])
        try check((cache.snapshot(matching: appended)) == nil, "cache.snapshot(matching: appended) absent")
        let second = try await cache.update(appended)
        try check(unchanged === second.textures[right], "unchanged === second.textures[right]")
        try checkEqual(cache.appendedTiles, 1, "cache.appendedTiles")
        try checkEqual(cache.composedTiles, 3, "cache.composedTiles")
        let reference = try await rebuilt.update(appended)
        let actual = pixel(try need(second.textures[left], "second.textures[left]"))
        let expected = pixel(try need(reference.textures[left], "reference.textures[left]"))
        try checkEqual(actual, expected, "actual")
        try checkEqual(actual, [128,0,127,255], "actual")
        // Liaison RTI-02 -> RTI-03 sans copie de la couverture ni
        // colorisation CPU. Le cache ne reçoit que le préfixe stabilisé.
        let grid = try need(RenderTileGrid(width: edge, height: edge, edge: edge), "RenderTileGrid(width: edge, height: edge, edge: edge)")
        let live = try need(LiveStrokeRenderer(grid: grid, budget: budget), "LiveStrokeRenderer(grid: grid, budget: budget)")
        let center = try need(LiveStrokePoint(x: 32, y: 32, radius: 8), "LiveStrokePoint(x: 32, y: 32, radius: 8)")
        _ = try await live.update(appending: [center], tail: [])
        let coverage = try need(live.settledCoverage(for: right), "live.settledCoverage(for: right)")
        let ink = try need(coverage.inkLayer(color: SIMD4(1, 0, 0, 1)), "coverage.inkLayer(color: SIMD4(1, 0, 0, 1))")
        try check(ink.texture === coverage.texture, "ink.texture === coverage.texture")
        let handoff = MetalInkTileCache.Request(scene: UUID(), layers: [right: [ink]])
        let colored = try await rebuilt.update(handoff)
        try checkEqual(pixel(try need(colored.textures[right], "colored.textures[right]")), [0,0,255,255], "pixel(try need(colored.textures[right], \"colored.textures[right]\"))")
        live.reset()
        try checkEqual(pixel(try need(colored.textures[right], "colored.textures[right]")), [0,0,255,255], "pixel(try need(colored.textures[right], \"colored.textures[right]\"))")
        let count = cache.submissions
        _ = try await cache.update(appended)
        try checkEqual(cache.submissions, count, "cache.submissions")
        let erased = MetalInkTileCache.Request(scene: scene, layers: [left: [translucentBlue]])
        let after = try await cache.update(erased)
        try check((after.textures[right]) == nil, "after.textures[right] absent")
        try checkEqual(pixel(try need(after.textures[left], "after.textures[left]")), [128,0,0,128], "pixel(try need(after.textures[left], \"after.textures[left]\"))")
        try check((cache.snapshot(matching: appended)) == nil, "cache.snapshot(matching: appended) absent")
        // Refus de budget : conserver la dernière révision exacte sans
        // publier le résultat partiel ni faire d'allocation non bornée.
        let priorLimit = budget.limit
        budget.setLimit(0)
        do {
            _ = try await cache.update(appended)
            throw RenderSelfTestFailure("Un nouveau résultat doit être refusé sans budget")
        } catch MetalInkTileCache.Failure.budget {
            try check((cache.snapshot(matching: erased)) != nil, "cache.snapshot(matching: erased) présent")
            try check((cache.snapshot(matching: appended)) == nil, "cache.snapshot(matching: appended) absent")
        }
        budget.setLimit(priorLimit)
        cache.reset()
        try check((cache.snapshot(matching: erased)) == nil, "cache.snapshot(matching: erased) absent")
        // Le snapshot externe maintient les textures jusqu'à sa libération.
        try checkEqual(pixel(try need(after.textures[left], "after.textures[left]")), [128,0,0,128], "pixel(try need(after.textures[left], \"after.textures[left]\"))")
        return nil
    }

    /// RTI-04 · Surligneur : couverture du trait colorée par la carte graphique (ancien `testRTI04R8FactorKernel`).
    static func rti04() async throws -> String? {
        guard let backend = Metal4FactorBackend.shared else { throw RenderSelfTestSkip.unavailable }
        let grid = try need(RenderTileGrid(width:256,height:256), "RenderTileGrid(width:256,height:256)")
        let renderer = try need(LiveStrokeRenderer(grid:grid), "LiveStrokeRenderer(grid:grid)")
        let a = try need(LiveStrokePoint(x:40,y:40,radius:12), "LiveStrokePoint(x:40,y:40,radius:12)")
        let b = try need(LiveStrokePoint(x:80,y:40,radius:12), "LiveStrokePoint(x:80,y:40,radius:12)")
        _ = try await renderer.update(appending:[a,b],tail:[])
        let coverage = try need(renderer.coverage(for:.init(x:0,y:0))?.inkLayer(color:SIMD4<Float>(1,1,0,0.5)), "renderer.coverage(for:.init(x:0,y:0))?.inkLayer(color:SIMD4<Float>(1,1,0,0.5))")
        let surface = try need(MarkerSharedSurface(device:backend.device,width:256,height:256), "MarkerSharedSurface(device:backend.device,width:256,height:256)")
        let packet = try need(MetalBufferPool.shared.acquire(device:backend.device,bytes:32), "MetalBufferPool.shared.acquire(device:backend.device,bytes:32)")
        var color = SIMD4<Float>(1,1,0,0.5)
        var flags = SIMD4<UInt32>(0,0,0,0)
        withUnsafeBytes(of:&color) { if let p = $0.baseAddress { packet.buffer.contents().copyMemory(from:p,byteCount:16) } }
        withUnsafeBytes(of:&flags) { if let p = $0.baseAddress { packet.buffer.contents().advanced(by:16).copyMemory(from:p,byteCount:16) } }
        try await backend.compose([],vectors:[.init(base:nil,output:surface.texture,packet:packet,dark:false,coverage:coverage)])
        var pixel = [UInt16](repeating:0,count:4)
        pixel.withUnsafeMutableBytes { raw in
            if let p = raw.baseAddress { surface.texture.getBytes(p,bytesPerRow:8,from:MTLRegionMake2D(60,40,1,1),mipmapLevel:0) }
        }
        try checkNear(half(pixel[0]), 1, accuracy:0.01, "half(pixel[0])")
        try checkNear(half(pixel[2]), 0.5, accuracy:0.01, "half(pixel[2])")
        return nil
    }

    /// RTI-05a · Lasso : objets mélangés (ancien `testRTI05MetalLassoMixedObjects`).
    static func rti05a() async throws -> String? {
        guard let backend = MetalLassoGeometry.shared else { throw RenderSelfTestSkip.unavailable }
        let polygon: [CGPoint] = (0..<96).map { i in
            let a = Double(i) * 2 * Double.pi / 96
            return CGPoint(x: 100 + 50*cos(a), y: 100 + 50*sin(a))
        }
        var objects: [UUID: [CGPoint]] = [:]
        for i in 0..<32 {
            objects[UUID()] = InkHitGeometry.rectangle(CGRect(x: 20+i*6, y: 65, width: 20, height: 45),
                rotation: CGFloat(i) * 0.1)
        }
        objects[UUID()] = InkHitGeometry.rectangle(CGRect(x: 0,y: 0,width: 200,height: 200))
        let expected = Set(objects.compactMap { id, corners in
            InkHitGeometry.polygonsOverlap(corners, polygon) ? id : nil
        })
        let actual = await backend.hits(strokes: [], objects: objects, polygon: polygon)
        try checkEqual(try need(actual, "actual").objects, expected, "try need(actual, \"actual\").objects")
        try check(!(expected.isEmpty), "non expected.isEmpty")
        try check((expected.count) < (objects.count), "expected.count < objects.count")
        return nil
    }

    /// RTI-05b · Lasso : traits identiques à la référence (ancien `testRTI05MetalLassoMatchesReference`).
    static func rti05b() async throws -> String? {
        guard let backend = MetalLassoGeometry.shared else { throw RenderSelfTestSkip.unavailable }
        let polygon: [CGPoint] = (0..<80).map { i in
            let a = Double(i) * 2 * Double.pi / 80
            return CGPoint(x: 100 + 50 * cos(a), y: 100 + 50 * sin(a))
        }
        let strokes = (0..<32).map { i in
            let y = CGFloat(45 + i * 4)
            let x: CGFloat = i.isMultiple(of: 3) ? 148 : 80
            let samples: [(CGPoint, TimeInterval, CGFloat)] = (0..<8).map { j in
                (CGPoint(x: x + CGFloat(j) * 8, y: y), Double(j)*0.01, 4)
            }
            return GPenTEngine.makeStroke(type: .pen, color: .black, samples: samples, created: Date())
        }
        let bounds = GPenTMath.bounds(polygon)
        var expected: Set<Int> = []
        for (i,s) in strokes.enumerated() where s.renderBounds.intersects(bounds) {
            let t = s.transform
            let scale = max(hypot(t.a,t.b),hypot(t.c,t.d))
            let points = s.path.map { $0.location.applying(t) }
            let radii = s.path.map { max($0.size.width,$0.size.height)*scale/2 }
            if InkHitGeometry.touches(points,radii:radii,polygon:polygon) { expected.insert(i) }
        }
        let actual = await backend.hits(strokes:strokes,polygon:polygon)
        try checkEqual(try need(actual, "actual"), expected, "try need(actual, \"actual\")")
        try check(!(expected.isEmpty), "non expected.isEmpty")
        try check((expected.count) < (strokes.count), "expected.count < strokes.count")
        return nil
    }

    /// RTI-05c · Gomme par tracé sans texture de masque (ancien `testRTI05PathErasureWithoutMaskTexture`).
    static func rti05c() async throws -> String? {
        guard let compositor = MetalAnnotationCompositor.shared else { throw RenderSelfTestSkip.unavailable }
        let device = compositor.device
        let budget = MarkerSurfaceBudget(limit: 4*1024*1024)
        func resource(_ usage: MTLTextureUsage) throws -> MetalAnnotationResources.Texture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:64,height:64,mipmapped:false)
            d.storageMode = .shared; d.usage = usage
            let t = try need(device.makeTexture(descriptor:d), "device.makeTexture(descriptor:d)")
            let lease = try need(budget.acquire(max(64*64*4,t.allocatedSize)), "budget.acquire(max(64*64*4,t.allocatedSize))")
            return .init(texture:t,owner:lease)
        }
        let input = try resource(.shaderRead)
        let output = try resource([.renderTarget,.shaderRead])
        let bytes = [UInt8](repeating:255,count:64*64*4)
        bytes.withUnsafeBytes { input.texture.replace(region:MTLRegionMake2D(0,0,64,64),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:64*4) }
        let page = CGRect(x:0,y:0,width:64,height:64)
        let path = CGPath(ellipseIn:CGRect(x:16,y:16,width:32,height:32),transform:nil)
        let mask = try need(MetalAnnotationResources.shared.erasureGeometry(path,page:page,scale:1,device:device), "MetalAnnotationResources.shared.erasureGeometry(path,page:page,scale:1,device:device)")
        try check((mask.0.bytes) < (64*64), "mask.0.bytes < 64*64")
        try await compositor.composeInkTiles([.init(output:output,inputs:[input],pathErasure:mask)],stillCurrent:{true})
        func alpha(_ x:Int,_ y:Int) -> UInt8 {
            var px = [UInt8](repeating:0,count:4)
            px.withUnsafeMutableBytes { output.texture.getBytes($0.baseAddress!,bytesPerRow:4,from:MTLRegionMake2D(x,y,1,1),mipmapLevel:0) }
            return px[3]
        }
        try checkEqual(alpha(32,32), 0, "alpha(32,32)")
        try checkEqual(alpha(2,2), 255, "alpha(2,2)")
        return nil
    }

    /// RTI-05d · Masque de gomme : le trait dessous reste intact (ancien `testRTI05PersistentMaskDoesNotEraseUnderlyingStroke`).
    static func rti05d() async throws -> String? {
        guard let compositor = MetalAnnotationCompositor.shared else { throw RenderSelfTestSkip.unavailable }
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = false
        let rect = CGRect(x: 0,y: 0,width: 64,height: 64)
        func image(_ color: UIColor) -> UIImage {
            UIGraphicsImageRenderer(size: rect.size,format:format).image { context in
                context.cgContext.setFillColor(color.cgColor); context.cgContext.fill(rect)
            }
        }
        let manager = MetalAnnotationResources.shared
        let blue = try need(manager.ink(image(.blue),device:compositor.device), "manager.ink(image(.blue),device:compositor.device)")
        let red = try need(manager.ink(image(.red),device:compositor.device), "manager.ink(image(.red),device:compositor.device)")
        let mask = CGMutablePath()
        mask.move(to: CGPoint(x: 0,y: 0))
        mask.addLines(between: [CGPoint(x: 0,y: 0),CGPoint(x: 32,y: 0),CGPoint(x: 32,y: 64),CGPoint(x: 0,y: 64)])
        mask.closeSubpath()
        // Trou d'orientation inverse : les pixels dessous doivent rester visibles.
        mask.move(to: CGPoint(x: 8,y: 8))
        mask.addLines(between: [CGPoint(x: 8,y: 8),CGPoint(x: 8,y: 24),CGPoint(x: 24,y: 24),CGPoint(x: 24,y: 8)])
        mask.closeSubpath()
        let clipped = try need(manager.persistentlyMasked(red,path:mask,rect:rect,scale:1,device:compositor.device), "manager.persistentlyMasked(red,path:mask,rect:rect,scale:1,device:compositor.device)")
        let cache = try need(MetalInkTileCache(edge:64,storageMode:.shared), "MetalInkTileCache(edge:64,storageMode:.shared)")
        let key = RenderTile(x:0,y:0)
        let result = try await cache.update(.init(scene:UUID(),layers:[key:[blue,clipped]]))
        let texture = try need(result.textures[key], "result.textures[key]").texture
        func pixel(_ x: Int, _ y: Int = 32) -> [UInt8] {
            var bytes = [UInt8](repeating:0,count:4)
            bytes.withUnsafeMutableBytes { texture.getBytes($0.baseAddress!,bytesPerRow:4,from:MTLRegionMake2D(x,y,1,1),mipmapLevel:0) }
            return bytes
        }
        try checkEqual(pixel(16), [0,0,255,255], "pixel(16)")
        try checkEqual(pixel(48), [255,0,0,255], "pixel(48)")
        try checkEqual(pixel(16,16), [255,0,0,255], "pixel(16,16)")
        return nil
    }

    /// RTI-06a · Plan fixe : orientation et transparence (ancien `testRTI06StaticPlanePixelOrientationAndAlpha`).
    static func rti06a() async throws -> String? {
        guard let compositor = MetalAnnotationCompositor.shared else { throw RenderSelfTestSkip.unavailable }
        let view = VStack(spacing: 0) {
            Color(red:1,green:0,blue:0).frame(height: 8)
            Color(red:0,green:0,blue:1).frame(height: 8)
        }.frame(width: 16, height: 16)
        let resources = MetalAnnotationResources.shared
        let plane = try need(resources.staticPlane(view, size: CGSize(width:16,height:16),
            scale:2, opaque:true, device:compositor.device), "resources.staticPlane(view, size: CGSize(width:16,height:16), scale:2, opaque:true, device:compositor.device)")
        func pixel(_ t: any MTLTexture, x:Int, y:Int) -> [UInt8] {
            var bytes = [UInt8](repeating:0,count:4)
            bytes.withUnsafeMutableBytes { raw in
                if let address = raw.baseAddress {
                    t.getBytes(address,bytesPerRow:4,from:MTLRegionMake2D(x,y,1,1),mipmapLevel:0)
                }
            }
            return bytes
        }
        let top = pixel(plane.texture,x:8,y:4)
        let bottom = pixel(plane.texture,x:8,y:28)
        try check((top[2]) > (240), "top[2] > 240")
        try check((top[0]) < (15), "top[0] < 15")
        try check((bottom[0]) > (240), "bottom[0] > 240")
        try check((bottom[2]) < (15), "bottom[2] < 15")
        let transparent = try need(resources.staticPlane(Color.clear.frame(width:16,height:16),
            size:CGSize(width:16,height:16),scale:2,opaque:false,device:compositor.device), "resources.staticPlane(Color.clear.frame(width:16,height:16), size:CGSize(width:16,height:16),scale:2,opaque:false,device:compositor.device)")
        try checkEqual(pixel(transparent.texture,x:8,y:8)[3], 0, "pixel(transparent.texture,x:8,y:8)[3]")
        return nil
    }

    /// RTI-06b · Page composée : ordre des couches et surligneur (clair et sombre) (ancien `testRTI06UnifiedPageLayerOrderAndFactorPixels`).
    static func rti06b() async throws -> String? {
        guard let compositor = MetalAnnotationCompositor.shared else { throw RenderSelfTestSkip.unavailable }
        let device = compositor.device
        let budget = MarkerSurfaceBudget(limit: 1_048_576)
        let extent = CGRect(x:0,y:0,width:16,height:16)
        func texture(_ color: [UInt8], output: Bool = false) throws -> MetalAnnotationResources.Texture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,
                width:16,height:16,mipmapped:false)
            descriptor.storageMode = .shared
            descriptor.usage = output ? [.renderTarget,.shaderRead] : [.shaderRead]
            let t = try need(device.makeTexture(descriptor:descriptor), "device.makeTexture(descriptor:descriptor)")
            let lease = try need(budget.acquire(max(1024,t.allocatedSize)), "budget.acquire(max(1024,t.allocatedSize))")
            if !output {
                let pixels = (0..<256).flatMap { _ in color }
                pixels.withUnsafeBytes { raw in
                    if let p = raw.baseAddress {
                        t.replace(region:MTLRegionMake2D(0,0,16,16),mipmapLevel:0,
                                  withBytes:p,bytesPerRow:64)
                    }
                }
            }
            return .init(texture:t,owner:lease)
        }
        let background = try texture([100,150,200,255])
        let ink = try texture([0,0,0,255])
        let front = try texture([0,0,128,128]) // rouge prémultiplié
        let factor = try texture([255,128,64,255])
        let result = try texture([],output:true)
        func pixel(_ x:Int,_ y:Int) -> [UInt8] {
            var bytes = [UInt8](repeating:0,count:4)
            bytes.withUnsafeMutableBytes { raw in
                if let p = raw.baseAddress {
                    result.texture.getBytes(p,bytesPerRow:4,from:MTLRegionMake2D(x,y,1,1),mipmapLevel:0)
                }
            }
            return bytes
        }
        let first = CGRect(x:0,y:0,width:8,height:16)
        let second = CGRect(x:8,y:0,width:8,height:16)
        let foreground = CGRect(x:0,y:0,width:16,height:8)
        let layers: [MetalAnnotationCompositor.Item] = [
            .init(resource:background,rect:extent),
            .init(resource:ink,rect:first),
            .init(resource:front,rect:foreground)
        ]
        for dark in [false,true] {
            try await compositor.composePage(output:result,size:extent.size,
                clear:MTLClearColorMake(1,1,1,1),items:layers + [
                    .init(resource:factor,rect:second,factorDark:dark),
                    .init(resource:factor,rect:first,factorDark:dark)
                ],stillCurrent:{ true })
            // En haut à gauche, le premier plan rouge recouvre l'encre
            // noire avant Multiply/Screen. En bas, encre et papier seuls.
            let top = pixel(4,4), bottomInk = pixel(4,12), bottomPaper = pixel(12,12)
            try checkNear(Double(top[2]), dark ? 160 : 32, accuracy:2, "Double(top[2])")
            try checkNear(Double(bottomInk[2]), dark ? 64 : 0, accuracy:2, "Double(bottomInk[2])")
            try checkNear(Double(bottomPaper[2]), dark ? 214 : 50, accuracy:2, "Double(bottomPaper[2])")
            try checkNear(Double(bottomPaper[1]), dark ? 203 : 75, accuracy:2, "Double(bottomPaper[1])")
            try checkNear(Double(bottomPaper[0]), dark ? 255 : 100, accuracy:2, "Double(bottomPaper[0])")
            try checkEqual(top[3], 255, "top[3]")
        }
        return nil
    }

    /// RTI-06c · Surligneur vectoriel : superposition et trou (ancien `testRTI06VectorMarkerFactorsAndHole`).
    static func rti06c() async throws -> String? {
        guard let backend = Metal4FactorBackend.shared, backend.prepareVectorPipelines() else { throw RenderSelfTestSkip.unavailable }
        let cache = MarkerMetalPageCache()
        let shape = CGMutablePath()
        shape.move(to:CGPoint(x:8,y:8))
        shape.addLines(between:[CGPoint(x:8,y:8),CGPoint(x:48,y:8),CGPoint(x:48,y:48),CGPoint(x:8,y:48)])
        shape.closeSubpath()
        shape.move(to:CGPoint(x:20,y:20))
        shape.addLines(between:[CGPoint(x:20,y:20),CGPoint(x:20,y:36),CGPoint(x:36,y:36),CGPoint(x:36,y:20)])
        shape.closeSubpath()
        let paint = PageMarkerSource.Paint.vector(shape,UIColor.red.withAlphaComponent(0.5).cgColor)
        let id = UUID()
        func scene(_ revision:UInt64,_ dark:Bool)->MarkerMetalScene {
            .init(page:id,size:CGSize(width:64,height:64),scale:1,dark:dark,revision:revision)
        }
        func pixel(_ scene:MarkerMetalScene,_ x:Int,_ y:Int) throws -> [Float] {
            let tiles = try need(cache.currentTiles(for:scene), "cache.currentTiles(for:scene)")
            let texture = try need(tiles.first, "tiles.first").resource.texture
            var raw = [UInt16](repeating:0,count:4)
            raw.withUnsafeMutableBytes { texture.getBytes($0.baseAddress!,bytesPerRow:8,from:MTLRegionMake2D(x,y,1,1),mipmapLevel:0) }
            return raw.map(half)
        }
        cache.schedule(scene:scene(1,false),paints:[paint],appendedFrom:nil,eligible:true,allowsWork:true)
        await cache.awaitIdle()
        try checkEqual(cache.gpuSubmissions, 1, "cache.gpuSubmissions")
        try checkNear(try pixel(scene(1,false),12,12)[1], 0.5, accuracy:0.002, "try pixel(scene(1,false),12,12)[1]")
        try checkNear(try pixel(scene(1,false),24,24)[1], 1, accuracy:0.002, "try pixel(scene(1,false),24,24)[1]")
        cache.schedule(scene:scene(2,false),paints:[paint,paint],appendedFrom:(1,1),eligible:true,allowsWork:true)
        await cache.awaitIdle()
        try checkNear(try pixel(scene(2,false),12,12)[1], 0.25, accuracy:0.002, "try pixel(scene(2,false),12,12)[1]")
        try checkEqual(cache.gpuSubmissions, 2, "cache.gpuSubmissions")
        cache.schedule(scene:scene(3,true),paints:[paint],appendedFrom:nil,eligible:true,allowsWork:true)
        await cache.awaitIdle()
        try checkNear(try pixel(scene(3,true),12,12)[0], 0.5, accuracy:0.002, "try pixel(scene(3,true),12,12)[0]")
        try checkNear(try pixel(scene(3,true),24,24)[0], 0, accuracy:0.002, "try pixel(scene(3,true),24,24)[0]")
        cache.suspend()
        return nil
    }

    /// RTI-07 · Miniature réduite par la carte graphique (ancien `testRTI07SignedThumbnailReduction`).
    static func rti07() async throws -> String? {
        let plan = try need(InkThumbnailReductionPlan(keys:[.init(x:-1,y:0),.init(x:1,y:1)],scale:4), "plan de réduction")
        guard let compositor = MetalAnnotationCompositor.shared,
              let reducer = MetalInkThumbnailReducer.shared else { throw RenderSelfTestSkip.unavailable }
        let budget = MarkerSurfaceBudget(limit: 8*1024*1024)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:512,height:512,mipmapped:false)
        descriptor.storageMode = .shared; descriptor.usage = .shaderRead
        func tile(_ key:RenderTile,_ bgra:[UInt8]) throws -> MetalInkPageCache.Tile {
            let texture = try need(compositor.device.makeTexture(descriptor:descriptor), "compositor.device.makeTexture(descriptor:descriptor)")
            let lease = try need(budget.acquire(max(512*512*4,texture.allocatedSize)), "budget.acquire(max(512*512*4,texture.allocatedSize))")
            var bytes = [UInt8](repeating:0,count:512*512*4)
            for i in stride(from:0,to:bytes.count,by:4) {
                for j in 0..<4 { bytes[i+j] = bgra[j] }
            }
            bytes.withUnsafeBytes { texture.replace(region:MTLRegionMake2D(0,0,512,512),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:512*4) }
            return .init(key:key,rect:CGRect(x:key.x*128,y:key.y*128,width:128,height:128),
                         resource:.init(texture:texture,owner:lease))
        }
        let snapshot = MetalInkPageCache.Snapshot(scene:.init(scale:4,size:CGSize(width:512,height:512),revision:1),
            tiles:[try tile(.init(x:-1,y:0),[0,0,255,255]),try tile(.init(x:1,y:1),[255,0,0,255])])
        let rendered = await reducer.render(snapshot,stillCurrent:{true})
        let result = try need(rendered, "rendered")
        try checkEqual(result.rect, plan.rect, "result.rect")
        let cg = try need(result.image.cgImage, "result.image.cgImage")
        let data = try need(cg.dataProvider?.data, "cg.dataProvider?.data") as Data
        func px(_ x:Int,_ y:Int)->[UInt8] {
            let i=y*cg.bytesPerRow+x*4
            return Array(data[i..<i+4])
        }
        try checkEqual(px(20,20), [0,0,255,255], "px(20,20)")
        try checkEqual(px(150,90), [255,0,0,255], "px(150,90)")
        try checkEqual(px(90,20), [0,0,0,0], "px(90,20)")
        // Regression : une tuile adoptée par le cache RTI-03 est une
        // texture linéaire issue d'un buffer, pas une texture autonome.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size:CGSize(width:512,height:512),format:format).image { ctx in
            UIColor.red.setFill()
            ctx.fill(CGRect(x:0,y:0,width:512,height:512))
        }
        let linear = try need(MetalAnnotationResources.shared.ink(image,device:compositor.device), "MetalAnnotationResources.shared.ink(image,device:compositor.device)")
        try check((linear.texture.buffer) != nil, "linear.texture.buffer présent")
        let adopted = MetalInkPageCache.Snapshot(scene:snapshot.scene,
            tiles:[.init(key:.init(x:0,y:0),rect:CGRect(x:0,y:0,width:128,height:128),resource:linear)])
        let reducedLinear = await reducer.render(adopted,stillCurrent:{true})
        try check((reducedLinear) != nil, "reducedLinear présent")
        let partial = MetalInkPageCache.Snapshot(scene:snapshot.scene,tiles:adopted.tiles,
            coverage:CGRect(x:0,y:0,width:128,height:128))
        let refused = await reducer.render(partial,stillCurrent:{true})
        try check((refused) == nil, "refused absent")
        return nil
    }

    /// M02 · Facteurs Metal 4 et aucun travail au repos (ancien `testM02Metal4FactorProductAndNoWorkAtIdle`).
    static func m02() async throws -> String? {
        // Sur un ancien GPU, le chemin de référence reste actif.
        // Pas de mesure GPU revendiquée quand cette capacité manque.
        guard let backend = Metal4FactorBackend.shared else {
            try check((Metal4TileRenderer()) == nil, "Metal4TileRenderer() absent")
            throw RenderSelfTestSkip.unavailable
        }
        let base = try need(backend.makeTexture(width: 1, height: 1, storage: .shared), "backend.makeTexture(width: 1, height: 1, storage: .shared)")
        let delta = try need(backend.makeTexture(width: 1, height: 1, storage: .shared), "backend.makeTexture(width: 1, height: 1, storage: .shared)")
        let output = try need(backend.makeTexture(width: 1, height: 1, storage: .shared), "backend.makeTexture(width: 1, height: 1, storage: .shared)")
        let region = MTLRegionMake2D(0, 0, 1, 1)
        let first: [UInt16] = [0.5, 0.25, 1, 1].map(RenderSelfTestHalf.bits)
        let second: [UInt16] = [0.5, 1, 0.75, 1].map(RenderSelfTestHalf.bits)
        first.withUnsafeBytes { base.replace(region: region, mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: 8) }
        second.withUnsafeBytes { delta.replace(region: region, mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: 8) }
        try await backend.compose([.init(base: base, delta: delta, output: output)])
        var actual = [UInt16](repeating: 0, count: 4)
        actual.withUnsafeMutableBytes { output.getBytes($0.baseAddress!, bytesPerRow: 8, from: region, mipmapLevel: 0) }
        try checkEqual(actual.map(half), [0.25, 0.25, 0.75, 1], "produit Multiply")
        try await backend.compose([.init(base: base, delta: delta, output: output, dark: true)])
        actual.withUnsafeMutableBytes { output.getBytes($0.baseAddress!, bytesPerRow: 8, from: region, mipmapLevel: 0) }
        try checkEqual(actual.map(half), [0.75, 1, 1, 1], "produit Screen (sombre)")

        let renderer = try need(Metal4TileRenderer(), "Metal4TileRenderer()")
        let key = RenderTileAddress(page: UUID(), scene: UUID(), tile: .init(x: 0, y: 0))
        let idle = try await renderer.renderPending { _, _, _ in throw RenderSelfTestFailure("Travail au repos") }
        try check(idle.isEmpty, "idle.isEmpty")
        try checkEqual(renderer.submissions, 0, "renderer.submissions")
        renderer.setVisible([key])
        let replaced = try await renderer.renderPending { _, _, _ in .replace(.init(base)) }
        try checkEqual(replaced, [key], "replaced")
        let initial = try need(renderer.texture(for: key), "renderer.texture(for: key)")
        renderer.invalidate([key])
        try check((renderer.texture(for: key)) == nil, "renderer.texture(for: key) absent")
        let appended = try await renderer.renderPending { _, _, old in
            try checkEqual(old, initial.version, "old")
            return .append(baseVersion: initial.version, delta: .init(delta))
        }
        try checkEqual(appended, [key], "appended")
        try checkEqual(renderer.submissions, 1, "renderer.submissions")
        try check((renderer.texture(for: key)) != nil, "renderer.texture(for: key) présent")
        renderer.setActive(false)
        try check(!(renderer.hasWork), "non renderer.hasWork")
        try checkEqual(renderer.cacheBytes, 0, "renderer.cacheBytes")
        try check((renderer.texture(for: key)) == nil, "renderer.texture(for: key) absent")
        return nil
    }

    /// M04a · Surface partagée : mémoire gardée jusqu'à la libération (ancien `testM04SharedSurfaceKeepsBudgetUntilImageReleased`).
    static func m04a() async throws -> String? {
        guard let backend = Metal4FactorBackend.shared, backend.device.hasUnifiedMemory else { throw RenderSelfTestSkip.unavailable }
        let budget = MarkerSurfaceBudget(limit: 4 * 1024 * 1024)
        var surface: MarkerSharedSurface? = try need(MarkerSharedSurface(device: backend.device, width: 64, height: 64, budget: budget), "MarkerSharedSurface(device: backend.device, width: 64, height: 64, budget: budget)")
        try check(try need(surface, "surface").rasterize { context in
            context.setFillColor(CGColor(gray: 0.5, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }, "rasterisation de la surface")
        var image: CGImage? = try need(surface?.image(), "surface?.image()")
        let bytes = budget.bytes
        try check((bytes) > (0), "bytes > 0")
        surface = nil
        try checkEqual(budget.bytes, bytes, "budget.bytes")
        withExtendedLifetime(image) {}
        image = nil
        try checkEqual(budget.bytes, 0, "budget.bytes")
        return nil
    }

    /// M04b · Surligneur de page : publication incrémentale (ancien `testM04VisiblePageIncrementalPublication`).
    static func m04b() async throws -> String? {
        guard let backend = Metal4FactorBackend.shared, backend.device.hasUnifiedMemory else { throw RenderSelfTestSkip.unavailable }
        let cache = MarkerMetalPageCache()
        let page = UUID()
        func scene(_ revision: UInt64) -> MarkerMetalScene {
            .init(page: page, size: CGSize(width: 512, height: 256), scale: 1, dark: false, revision: revision)
        }
        let color = UIColor.yellow.withAlphaComponent(0.5).cgColor
        let first = PageMarkerSource.Paint.vector(CGPath(rect: CGRect(x: 10, y: 10, width: 30, height: 30), transform: nil), color)
        let right = PageMarkerSource.Paint.vector(CGPath(rect: CGRect(x: 300, y: 10, width: 30, height: 30), transform: nil), color)
        let delta = PageMarkerSource.Paint.vector(CGPath(rect: CGRect(x: 20, y: 20, width: 30, height: 30), transform: nil), color)
        cache.schedule(scene: scene(1), paints: [first, right], appendedFrom: nil, eligible: true, allowsWork: true)
        await cache.awaitIdle()
        let initial = try need(cache.currentImages(for: scene(1)), "cache.currentImages(for: scene(1))")
        try checkEqual(initial.count, 2, "initial.count")
        let initialSubmissions = cache.gpuSubmissions
        try checkEqual(initialSubmissions, backend.prepareVectorPipelines() ? 1 : 0, "Facteurs vectoriels en un seul lot GPU ; sinon raster de référence")
        cache.schedule(scene: scene(2), paints: [first, right, delta], appendedFrom: (1, 2), eligible: true, allowsWork: false)
        try check((cache.currentImages(for: scene(2))) == nil, "cache.currentImages(for: scene(2)) absent")
        try checkEqual(cache.gpuSubmissions, initialSubmissions, "cache.gpuSubmissions")
        cache.schedule(scene: scene(2), paints: [first, right, delta], appendedFrom: (1, 2), eligible: true, allowsWork: true)
        await cache.awaitIdle()
        let appended = try need(cache.currentImages(for: scene(2)), "cache.currentImages(for: scene(2))")
        try checkEqual(cache.gpuSubmissions, initialSubmissions + 1, "cache.gpuSubmissions")
        try check(initial[1].image === appended[1].image, "Tuile intacte réutilisée")
        try check(!(initial[0].image === appended[0].image), "non initial[0].image === appended[0].image")
        try check((cache.currentImages(for: scene(1))) == nil, "cache.currentImages(for: scene(1)) absent")
        cache.schedule(scene: scene(3), paints: [right], appendedFrom: nil, eligible: true, allowsWork: true)
        await cache.awaitIdle()
        let erased = try need(cache.currentImages(for: scene(3)), "cache.currentImages(for: scene(3))")
        try checkEqual(erased.count, 1, "erased.count")
        try check(erased[0].image === appended[1].image, "Suppression : pas de recalcul de la tuile voisine")
        cache.schedule(scene: scene(3), paints: [right], appendedFrom: nil, eligible: false, allowsWork: true)
        try check((cache.currentImages(for: scene(3))) == nil, "cache.currentImages(for: scene(3)) absent")
        return nil
    }

    /// M05 · Ressources d'encre partagées et masque (ancien `testM05ResourceIdentityAndMaskCoverage`).
    static func m05() async throws -> String? {
        guard let compositor = MetalAnnotationCompositor.shared else { throw RenderSelfTestSkip.unavailable }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 16), format: format).image {
            $0.cgContext.setFillColor(UIColor.red.withAlphaComponent(0.5).cgColor)
            $0.cgContext.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
        }
        let manager = MetalAnnotationResources.shared
        let first = try need(manager.ink(image, device: compositor.device), "manager.ink(image, device: compositor.device)")
        let reused = try need(manager.ink(image, device: compositor.device), "manager.ink(image, device: compositor.device)")
        try check(first === reused, "first === reused")
        let path = CGPath(rect: CGRect(x: 8, y: 8, width: 8, height: 8), transform: nil)
        let (mask, rect) = try need(manager.mask(path, page: CGRect(x: 0, y: 0, width: 32, height: 32),
                                                     scale: 1, device: compositor.device), "manager.mask(path, page: CGRect(x: 0, y: 0, width: 32, height: 32), scale: 1, device: compositor.device)")
        try checkEqual(rect, CGRect(x: 6, y: 6, width: 12, height: 12), "rect")
        try checkEqual(mask.texture.pixelFormat, .r8Unorm, "mask.texture.pixelFormat")
        var pixel = [UInt8](repeating: 0, count: 1)
        pixel.withUnsafeMutableBytes {
            mask.texture.getBytes($0.baseAddress!, bytesPerRow: 1, from: MTLRegionMake2D(5, 5, 1, 1), mipmapLevel: 0)
        }
        try checkEqual(pixel[0], 255, "pixel[0]")
        pixel.withUnsafeMutableBytes {
            mask.texture.getBytes($0.baseAddress!, bytesPerRow: 1, from: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0)
        }
        try checkEqual(pixel[0], 0, "pixel[0]")
        return nil
    }

    /// M06 · Réserve de tampons : jamais un tampon encore utilisé (ancien `testM06PoolDoesNotRecycleLiveBufferAndReusesReleasedStorage`).
    static func m06() async throws -> String? {
        guard let device = MTLCreateSystemDefaultDevice(), device.hasUnifiedMemory else { throw RenderSelfTestSkip.unavailable }
        let pool = MetalBufferPool()
        pool.setIdleLimit(16_384)
        defer { pool.setIdleLimit(0) }
        var first: MetalBufferPool.Allocation? = try need(pool.acquire(device: device, bytes: 4096), "pool.acquire(device: device, bytes: 4096)")
        let firstID = ObjectIdentifier(try need(first, "first").buffer)
        let second = try need(pool.acquire(device: device, bytes: 4096), "pool.acquire(device: device, bytes: 4096)")
        try check((firstID) != (ObjectIdentifier(second.buffer)), "firstID ≠ ObjectIdentifier(second.buffer)")
        try checkEqual(pool.reuseCount, 0, "pool.reuseCount")
        first = nil
        let reused = try need(pool.acquire(device: device, bytes: 4096), "pool.acquire(device: device, bytes: 4096)")
        try checkEqual(ObjectIdentifier(reused.buffer), firstID, "ObjectIdentifier(reused.buffer)")
        try checkEqual(pool.reuseCount, 1, "pool.reuseCount")
        withExtendedLifetime(second) {}
        return nil
    }
}
#endif
