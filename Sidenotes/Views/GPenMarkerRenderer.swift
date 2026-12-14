import SwiftUI
import UIKit
import PencilKit
import QuartzCore
import Observation

/// Géométrie commune à l'aperçu, au carnet et à l'export.
@MainActor
enum GPenMarkerRenderer {
    static func supports(_ stroke: PKStroke) -> Bool {
        // Même classification avant/après stockage, à l'écran et à l'export.
        // Les masques éventuels sont traités dans geometry, jamais ignorés.
        InkOrder.isGPenMarker(stroke)
    }

    static func roundPath(_ points: [CGPoint], width: CGFloat) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        if points.count == 1 || points.allSatisfy({ GPenTMath.distance(first, $0) < 0.001 }) {
            path.addEllipse(in: CGRect(x: first.x - width / 2, y: first.y - width / 2, width: width, height: width))
            return path
        }
        path.addLines(between: points)
        return path.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 1)
    }

    static func geometry(_ stroke: PKStroke) -> [CGPath] {
        var points: [CGPoint] = []
        points.reserveCapacity(stroke.path.count)
        var widths: CGFloat = 0
        for point in stroke.path {
            points.append(point.location)
            widths += point.size.width
        }
        guard !points.isEmpty else { return [] }
        let ratio = InkCalibration.ratio(.monoline)
        let width = max(0.05, widths / CGFloat(points.count) * ratio)
        var transform = stroke.transform
        // Une seule couverture par geste, même si le chemin repasse sur lui-même.
        // Deux PKStroke distincts gardent chacun leur couverture et leur opacité.
        let coverage = roundPath(points, width: width)
        // Les masques de gomme sont locaux au trait, avant transformation.
        let visible = InkMask.visible(stroke).map { coverage.intersection($0, using: .winding) } ?? coverage
        guard !visible.isEmpty, let path = visible.copy(using: &transform) else { return [] }
        return [path]
    }

    static func render(_ strokes: [PKStroke], rect: CGRect, scale: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: rect.size, format: format).image { context in
            let cg = context.cgContext
            cg.translateBy(x: -rect.minX, y: -rect.minY)
            for s in strokes {
                if supports(s) {
                    cg.setFillColor(s.ink.color.cgColor)
                    for path in geometry(s) {
                        cg.addPath(path)
                        cg.fillPath()
                    }
                } else {
                    let r = MaskedInkRaster.bounds(s).insetBy(dx: -4, dy: -4)
                    guard r.width > 0, r.height > 0 else { continue }
                    MaskedInkRaster.image(PKDrawing(strokes: [s]), rect: r, scale: scale).draw(in: r)
                }
            }
        }
    }

    /// Composition isolée (aperçu de sélection) : même fusion par geste,
    /// sans ajouter de papier opaque dans les zones vides.
    static func composite(_ base: UIImage, marks: [PKStroke], rect: CGRect, dark: Bool, scale: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        let mode: CGBlendMode = dark ? .screen : .multiply
        return UIGraphicsImageRenderer(size: rect.size, format: format).image { context in
            base.draw(in: CGRect(origin: .zero, size: rect.size))
            let cg = context.cgContext
            cg.translateBy(x: -rect.minX, y: -rect.minY)
            for paint in PageMarkerSource.prepare(marks) {
                switch paint {
                case let .vector(path, color):
                    cg.setBlendMode(mode)
                    cg.setFillColor(color)
                    cg.addPath(path)
                    cg.fillPath()
                case let .raster(image, bounds):
                    image.draw(in: bounds, blendMode: mode, alpha: 1)
                }
            }
        }
    }
}

/// Image de l'encre PencilKit, limitée à ses propres bounds (pas une capture
/// de la page). La résolution suit le zoom consolidé dans un budget borné.
struct PageInkRaster {
    let image: UIImage
    let rect: CGRect
    let resolution: CGFloat
    private let memoryLease: MarkerSurfaceBudget.Lease?

    init(image: UIImage, rect: CGRect, resolution: CGFloat, memoryLease: MarkerSurfaceBudget.Lease? = nil) {
        self.image = image
        self.rect = rect
        self.resolution = resolution
        self.memoryLease = memoryLease
    }

    @MainActor static func make(_ drawing: PKDrawing, scale: CGFloat, pixelBudget: CGFloat = 12_000_000) -> Self? {
        guard !drawing.strokes.isEmpty else { return nil }
        let rect = MaskedInkRaster.bounds(drawing).insetBy(dx: -4, dy: -4)
        guard let resolution = effectiveResolution(rect: rect, scale: scale, pixelBudget: pixelBudget) else { return nil }
        let image = MaskedInkRaster.image(drawing, rect: rect, scale: resolution)
        return .init(image: image, rect: rect, resolution: resolution)
    }

    /// La résolution réelle peut rester identique quand le plafond de pixels
    /// ou de dimensions est atteint, même si le zoom nominal augmente.
    static func effectiveResolution(rect: CGRect, scale: CGFloat, pixelBudget: CGFloat = 12_000_000) -> CGFloat? {
        guard rect.width.isFinite, rect.height.isFinite, rect.width > 0, rect.height > 0 else { return nil }
        let resolution = min(scale, 4096 / max(rect.width, rect.height),
                             sqrt(pixelBudget / (rect.width * rect.height)))
        return resolution.isFinite && resolution > 0 ? resolution : nil
    }

    var view: some View {
        Image(uiImage: image).resizable()
            .frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
    }
}

/// Une seule source de composition par page. Les anciennes répliques par
/// image sont supprimées. Les traits restent des PKStroke dans le carnet.
/// L'encre opaque n'est rasterisée que lorsqu'une composition est nécessaire.
@MainActor @Observable
final class PageMarkerSource {
    enum Paint {
        case vector(CGPath, CGColor)
        case raster(UIImage, CGRect)
    }

    let experimentalMetal: Bool
    init(experimentalMetal: Bool = false) { self.experimentalMetal = experimentalMetal }

    private(set) var paints: [Paint] = []
    private(set) var markerRevision: UInt64 = 0
    // Seules les mutations non additives changent l'époque. Un ancien
    // facteur de même époque est un préfixe valide, jamais après gomme/undo.
    private(set) var markerEpoch: UInt64 = 0
    @ObservationIgnored private(set) var appendedFrom: (revision: UInt64, index: Int)?
    private(set) var markerScale: CGFloat = 2
    private(set) var metalInkScale: CGFloat = 2
    private(set) var markerVisible = false
    private(set) var markerViewport: CGRect = .null
    private(set) var markerWorkAllowed = true
    func setMarkerVisible(_ value: Bool, viewport: CGRect = .null) {
        let changed = markerVisible != value
        if changed {
            markerVisible = value
            updateExperimentalInteraction()
        }
        if experimentalMetal, markerViewport != viewport {
            markerViewport = viewport
            if value, (metalInkExact || metalAppendPending),
               !RenderViewportRegion.covers(metalInkCoverage,viewport:viewport) {
                // Une région incomplète hors du viewport ne doit jamais
                // masquer PencilKit lors d'un défilement rapide.
                invalidateMetalInk()
            }
        }
        if !value, changed {
            unifiedMarkerBaseReady = false
            setNativeMetalReady(false)
            clearMetalStrokeTransfers()
            #if !targetEnvironment(simulator)
            if #available(iOS 26.0, macCatalyst 26.0, *) {
                (inkCacheStorage as? MetalInkPageCache)?.suspend()
            }
            #endif
        }
    }
    func updateExperimentalInteraction() {
        if experimentalMetal {
            RenderEnergyScheduler.shared.setInteraction(interactionID, active: markerVisible && !markerWorkAllowed)
            RenderEnergyScheduler.drawableAdmission.setInteraction(interactionID, active: markerVisible && !markerWorkAllowed)
        }
    }
    func endExperimentalInteraction() {
        if experimentalMetal {
            RenderEnergyScheduler.shared.setInteraction(interactionID, active: false)
            RenderEnergyScheduler.drawableAdmission.setInteraction(interactionID, active: false)
        }
    }
    @ObservationIgnored private var liveGestureActive = false
    private(set) var liveGestureIsMarker = false
    // Reçu de la présentation opaque déjà visible, pas une promesse
    // de texture. Lu uniquement à l'admission d'un nouveau contact.
    @ObservationIgnored var unifiedMarkerBaseReady = false

    /// Une page native ne produit plus de previewRaster. Le contact GPen T
    /// doit néanmoins suspendre le travail Metal secondaire des autres pages.
    func setLiveGestureActive(_ value: Bool, marker: Bool = false) {
        guard experimentalMetal else { return }
        let nextMarker = value && marker
        guard liveGestureActive != value || liveGestureIsMarker != nextMarker else { return }
        liveGestureIsMarker = nextMarker
        liveGestureActive = value
        refreshMarkerWork()
    }

    private func refreshMarkerWork() {
        let allowed = !liveGestureActive && active.isEmpty && previewRaster == nil && erasure == nil
        if allowed != markerWorkAllowed {
            markerWorkAllowed = allowed
            updateExperimentalInteraction()
        }
    }
    private(set) var active: [Paint] = []
    private(set) var writingRevision: UInt64 = 0
    var committedWriting: PKDrawing { writing }
    private(set) var writingRaster: PageInkRaster?
    private(set) var writingTiles: [InkRasterTile]?
    @ObservationIgnored private var inkRegions: RegionalInkRasterCache?
    var hasRegionalInkCache: Bool { inkRegions != nil }
    @ObservationIgnored private let interactionID = UUID()
    private(set) var previewRaster: PageInkRaster?
    #if !targetEnvironment(simulator)
    @ObservationIgnored private var strokeTransferStorage: AnyObject?
    @ObservationIgnored private var markerTransferStorage: AnyObject?
    @ObservationIgnored weak var markerCacheStorage: AnyObject?
    @available(iOS 26.0, macCatalyst 26.0, *)
    var committedMarkerSnapshot: MarkerMetalPageCache.Snapshot? {
        (markerCacheStorage as? MarkerMetalPageCache)?.snapshot
    }
    @available(iOS 26.0, macCatalyst 26.0, *)
    var metalMarkerTransfers: MetalCommittedStrokeStore {
        if let store = markerTransferStorage as? MetalCommittedStrokeStore { return store }
        let store = MetalCommittedStrokeStore()
        markerTransferStorage = store
        return store
    }

    @available(iOS 26.0, macCatalyst 26.0, *)
    func markerTransfersByPaint() -> [Int: MetalCommittedStrokeTransfer] {
        // Chaque trait produit au plus un Paint. Une géométrie vide rend
        // la correspondance ambiguë : conserver le facteur de référence.
        guard let store = markerTransferStorage as? MetalCommittedStrokeStore,
              let strokes = markers?.strokes, strokes.count == paints.count else { return [:] }
        var result: [Int: MetalCommittedStrokeTransfer] = [:]
        for (i,stroke) in strokes.enumerated() {
            if let entry = store.matching(stroke,scale:markerScale) { result[i] = entry }
        }
        return result
    }
    // Une page possède un seul cache d'encre, quel que soit le montage
    // natif ou composé. Le passage à la gomme ne le reconstruit pas.
    @ObservationIgnored private var inkCacheStorage: AnyObject?
    @ObservationIgnored weak var thumbnailInkCache: AnyObject?
    @available(iOS 26.0, macCatalyst 26.0, *)
    var metalInkPageCache: MetalInkPageCache {
        if let cache = inkCacheStorage as? MetalInkPageCache { return cache }
        let cache = MetalInkPageCache()
        inkCacheStorage = cache
        return cache
    }
    @available(iOS 26.0, macCatalyst 26.0, *)
    var metalStrokeTransfers: MetalCommittedStrokeStore {
        if let store = strokeTransferStorage as? MetalCommittedStrokeStore { return store }
        let store = MetalCommittedStrokeStore()
        strokeTransferStorage = store
        return store
    }

    struct LiveMetalPlacement {
        let view: UIView
        let rect: CGRect
    }
    private(set) var liveMetalPreviews: [LiveMetalPlacement] = []
    private(set) var liveMetalMarker: LiveMetalPlacement?
    private(set) var liveMetalMarkerReady = false
    private(set) var liveMetalCombinedRevision: UInt64?
    func markLiveMetalMarkerReady(_ view: UIView, combinedRevision: UInt64? = nil) {
        guard liveMetalMarker?.view === view else { return }
        liveMetalCombinedRevision = combinedRevision
        liveMetalMarkerReady = true
        setActive(nil)
    }
    func addLiveMetalPreview(_ value: LiveMetalPlacement, marker: Bool = false) {
        if marker {
            liveMetalMarkerReady = false
            liveMetalCombinedRevision = nil
            liveMetalMarker = value
            refresh()
        } else {
            liveMetalPreviews.append(value)
        }
    }
    func removeLiveMetalPreview(_ view: UIView) {
        if liveMetalMarker?.view === view {
            liveMetalMarkerReady = false
            liveMetalCombinedRevision = nil
            liveMetalMarker = nil
            refresh()
        } else {
            liveMetalPreviews.removeAll { $0.view === view }
        }
    }
    #endif

    private var hasLiveMetalMarker: Bool {
        #if !targetEnvironment(simulator)
        return liveMetalMarker != nil
        #else
        return false
        #endif
    }
    func clearMetalStrokeTransfers() {
        #if !targetEnvironment(simulator)
        if #available(iOS 26.0, macCatalyst 26.0, *) {
            (strokeTransferStorage as? MetalCommittedStrokeStore)?.reset()
            strokeTransferStorage = nil
            (markerTransferStorage as? MetalCommittedStrokeStore)?.reset()
            markerTransferStorage = nil
        }
        #endif
    }

    private(set) var erasure: CGPath?
    private(set) var committedCount = 0
    private(set) var holdsObjectErasePresentation = false
    private(set) var hasMaskedWriting = false
    @ObservationIgnored private var writing = PKDrawing()
    @ObservationIgnored private var lastDrawing: PKDrawing?
    @ObservationIgnored private var markers: PKDrawing?
    @ObservationIgnored private var rasterScale: CGFloat = 2
    @ObservationIgnored var onPresentationChanged: (() -> Void)?
    @ObservationIgnored var onCompositeFallbackMounted: (() -> Void)?

    // Une transition de présentation est rare ; les points du geste ne doivent
    // pas invalider le corps SwiftUI de la page entière.
    // La toile native reste la référence tant qu'un drawable de la
    // révision exacte n'a pas été présenté. Ne jamais cacher l'encre
    // sur la seule confirmation de calcul du cache.
    private(set) var inkPresentation = InkAppendPresentationState()
    private(set) var metalInkCoverage: CGRect?
    var metalAppendPending: Bool { inkPresentation.pending != nil }
    var metalInkExact: Bool { inkPresentation.isExact(revision: writingRevision) }
    var nativeMetalReady: Bool { !needsComposite && metalInkExact }

    /// Appelé avant setDrawing, après admission du transfert final.
    func beginMetalAppend(expected: PKDrawing) -> Bool {
        guard experimentalMetal, markerVisible, erasure == nil, active.isEmpty,
              let old = lastDrawing, expected.strokes.count == old.strokes.count + 1,
              EditorInkEquality.sameRendering(old.strokes, expected.strokes.prefix(old.strokes.count)),
              let last = expected.strokes.last, !InkOrder.isHighlight(last),
              !MaskedInkRaster.hasMask(last) else { return false }
        return inkPresentation.begin(revision: writingRevision, empty: writing.strokes.isEmpty)
    }

    /// Le présentateur appelle ceci dans la même CATransaction qui révèle
    /// son nouveau drawable. Aucun acquittement d'une révision ancienne.
    @discardableResult
    func acknowledgeMetalInk(revision: UInt64, scale: CGFloat, native: Bool, coverage: CGRect? = nil) -> Bool {
        guard experimentalMetal, markerVisible, scale == metalInkScale,
              native != needsComposite, RenderViewportRegion.covers(coverage,viewport:markerViewport),
              inkPresentation.acknowledge(revision, current: writingRevision) else { return false }
        metalInkCoverage = coverage
        writingRaster = nil
        writingTiles = nil
        inkRegions = nil
        onPresentationChanged?()
        return true
    }

    func invalidateMetalInk() {
        guard inkPresentation.displayed != nil || inkPresentation.pending != nil else { return }
        inkPresentation.invalidate()
        metalInkCoverage = nil
        refresh()
        onPresentationChanged?()
    }

    // Compatibilité des invalidations existantes (zoom, détachement).
    func setNativeMetalReady(_ value: Bool, revision: UInt64? = nil, scale: CGFloat? = nil) {
        if value, let revision, let scale {
            _ = acknowledgeMetalInk(revision: revision, scale: scale, native: true)
        } else if !value { invalidateMetalInk() }
    }

    private(set) var needsComposite = false
    private var requiresComposite: Bool {
        // Metal ne justifie pas à lui seul un raster d'encre opaque.
        // Le même chemin PencilKit natif reste disponible tant qu'aucune
        // fusion, aucun masque ni handoff de gomme ne l'interdit.
        hasMaskedWriting || committedCount > 0 || !active.isEmpty || hasLiveMetalMarker || erasure != nil || holdsObjectErasePresentation
    }

    static func prepare(_ strokes: [PKStroke]) -> [Paint] {
        strokes.flatMap { stroke -> [Paint] in
            if GPenMarkerRenderer.supports(stroke) {
                return GPenMarkerRenderer.geometry(stroke).map { .vector($0, stroke.ink.color.cgColor) }
            }
            // Les anciens marqueurs PencilKit restent lisibles. Seule leur
            // couverture est rasterisée ; ils utilisent la même fusion finale.
            let rect = MaskedInkRaster.bounds(stroke).insetBy(dx: -4, dy: -4)
            guard rect.width > 0, rect.height > 0, rect.width.isFinite, rect.height.isFinite else { return [] }
            let scale = min(3, 2048 / max(rect.width, rect.height))
            return [.raster(GPenMarkerRenderer.render([stroke], rect: rect, scale: scale), rect)]
        }
    }

    private func refresh() {
        let next = requiresComposite
        if next {
            if !metalAppendPending, !metalInkExact,
               writingRaster == nil, writingTiles == nil, !writing.strokes.isEmpty {
                if experimentalMetal {
                    let cache = inkRegions ?? RegionalInkRasterCache()
                    inkRegions = cache
                    if let tiles = cache.update(writing, scale: rasterScale) {
                        writingTiles = tiles
                    } else {
                        // Une limite ou une géométrie refusée ne laisse aucun
                        // cache régional inutile en plus du raster de repli.
                        inkRegions = nil
                        writingRaster = PageInkRaster.make(writing, scale: rasterScale)
                    }
                } else {
                    writingRaster = PageInkRaster.make(writing, scale: rasterScale)
                }
            }
        } else {
            if writingRaster != nil { writingRaster = nil }
            if writingTiles != nil { writingTiles = nil }
            // setDrawing peut avoir invalidé writingTiles juste avant ce
            // handoff. Libérer le cache même dans ce cas, sans l'initialiser.
            if inkRegions != nil { inkRegions = nil }
            if previewRaster != nil { previewRaster = nil; refreshMarkerWork() }
        }
        if needsComposite != next {
            needsComposite = next
            if inkPresentation.displayed != nil || metalAppendPending {
                inkPresentation.invalidate()
                // Si le plan change, l'ancien drawable n'est plus une
                // référence de présentation valable. Préparer le repli.
                refresh()
            }
            onPresentationChanged?()
        }
    }

    func setDrawing(_ drawing: PKDrawing, holdingObjectErase: Bool = false) {
        if holdingObjectErase && !holdsObjectErasePresentation { holdsObjectErasePresentation = true }
        // Un dessin identique ne requiert pas de nouveau raster, sauf lors
        // de l'entrée en composition. Ne pas perdre cette transition.
        if let lastDrawing, EditorInkEquality.sameRendering(lastDrawing.strokes, drawing.strokes) {
            // Conserver la version canonique reçue même si le raster est identique.
            self.lastDrawing = drawing
            if needsComposite != requiresComposite { refresh() }
            return
        }
        lastDrawing = drawing
        var marks: [PKStroke] = [], opaque: [PKStroke] = []
        for stroke in drawing.strokes {
            if InkOrder.isHighlight(stroke) { marks.append(stroke) }
            else { opaque.append(stroke) }
        }
        let nextMarkers = PKDrawing(strokes: marks)
        if markers.map({ !EditorInkEquality.sameRendering($0.strokes, marks) }) ?? true {
            // Un ajout strictement en fin de dessin ne change pas les anciens
            // masques, couleurs, transforms ni l'ordre. Comparaison exacte,
            // jamais un hash approximatif. Undo, gomme et modifications
            // non additives gardent le chemin intégral de référence.
            if let previous = markers, previous.strokes.count < marks.count,
               EditorInkEquality.sameRendering(previous.strokes, marks.prefix(previous.strokes.count)) {
                appendedFrom = (markerRevision, paints.count)
                paints.append(contentsOf: Self.prepare(Array(marks.dropFirst(previous.strokes.count))))
            } else {
                appendedFrom = nil
                markerEpoch &+= 1
                paints = Self.prepare(marks)
            }
            markerRevision &+= 1
            markers = nextMarkers
            committedCount = marks.count
        }
        let ink = PKDrawing(strokes: opaque)
        if !EditorInkEquality.sameRendering(writing.strokes, opaque) {
            let deferred = inkPresentation.pending == writingRevision &+ 1 &&
                opaque.count == writing.strokes.count + 1 &&
                EditorInkEquality.sameRendering(writing.strokes, opaque.prefix(writing.strokes.count))
            writing = ink
            writingRevision &+= 1
            if !deferred { inkPresentation.invalidate() }
            hasMaskedWriting = opaque.contains(where: MaskedInkRaster.hasMask)
            if writingRaster != nil { writingRaster = nil }
            if writingTiles != nil { writingTiles = nil }
            if ink.strokes.isEmpty { inkRegions = nil }
        }
        refresh()
    }

    func setActive(_ stroke: PKStroke?) {
        if stroke == nil && active.isEmpty { return }
        active = Self.prepare(stroke.map { [$0] } ?? [])
        refreshMarkerWork()
        refresh()
    }

    func setPreviewInk(_ stroke: PKStroke?) {
        let next = stroke.flatMap {
            PageInkRaster.make(PKDrawing(strokes: [$0]), scale: rasterScale, pixelBudget: 2_000_000)
        }
        if next != nil || previewRaster != nil { previewRaster = next }
        refreshMarkerWork()
    }

    /// Valider d'abord le dessin définitif, puis retirer le masque transitoire.
    /// La composition reste en place même si le dernier trait a disparu.
    func commitErasure(_ drawing: PKDrawing) {
        setDrawing(drawing, holdingObjectErase: true)
        setErasure(nil)
    }

    func matchesCommittedDrawing(_ drawing: PKDrawing) -> Bool {
        lastDrawing.map { EditorInkEquality.same($0, drawing) } ?? false
    }

    /// La gomme objet garde le résultat composé entre les gestes. La toile
    /// native masquée ne peut pas réafficher un ancien dessin à chaque levée.
    func releaseObjectErasePresentation() {
        guard holdsObjectErasePresentation else { return }
        holdsObjectErasePresentation = false
        refresh()
    }

    func setErasure(_ path: CGPath?) {
        if path == nil && erasure == nil { return }
        if metalAppendPending || metalInkExact { invalidateMetalInk() }
        erasure = path
        refreshMarkerWork()
        refresh()
    }

    func setDisplayScale(_ scale: CGFloat) {
        if experimentalMetal, scale.isFinite, scale > 0, metalInkScale != scale {
            metalInkScale = scale
            if !metalInkExact || erasure != nil { invalidateMetalInk() }
            clearMetalStrokeTransfers()
        }
        let next = min(8, max(2, ceil(scale)))
        guard next != rasterScale else { return }
        rasterScale = next
        markerScale = next
        if !experimentalMetal || !metalInkExact { setNativeMetalReady(false) }
        if writingTiles != nil { writingTiles = nil }
        if let raster = writingRaster {
            if PageInkRaster.effectiveResolution(rect: raster.rect, scale: next) == raster.resolution {
                return
            }
            writingRaster = nil
        }
        if needsComposite { refresh() }
    }
}

/// Masque de prévisualisation : exactement la surface parcourue par la gomme.
/// N'affecte ni le papier ni les images/objets ; seules les annotations disparaissent.
struct InkVisibilityMask: View {
    let erasure: CGPath
    var body: some View {
        Canvas { context, size in
            var cg = context
            cg.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
            cg.blendMode = .destinationOut
            cg.fill(Path(erasure), with: .color(.black))
        }
        .allowsHitTesting(false)
    }
}

struct ErasableInkLayer<Content: View>: View {
    let erasure: CGPath?
    @ViewBuilder let content: () -> Content
    var body: some View {
        if let erasure {
            content().mask { InkVisibilityMask(erasure: erasure) }
        } else {
            content()
        }
    }
}

/// Une image de facteur déjà validée, dans le repère logique de la page.
struct MarkerFactorImage {
    let image: UIImage
    let rect: CGRect
}

/// Facteur de fusion agrégé dans un seul Canvas, sur le contenu FINAL d'une
/// page opaque. Multiply : produit des facteurs de chaque geste sur blanc.
/// Screen : produit de leurs compléments sur noir. Ces opérations sont
/// équivalentes à appliquer chaque geste, dans l'ordre, directement à la page.
/// Un seul plan de fusion ; uniquement des API publiques.
@MainActor
struct PageMarkerOverlay: View {
    let paints: [PageMarkerSource.Paint]
    let dark: Bool
    var erasure: CGPath? = nil
    var activePaints: [PageMarkerSource.Paint] = []
    var committedTiles: [MarkerFactorImage]? = nil

    var body: some View {
        if !paints.isEmpty || !activePaints.isEmpty {
            ErasableInkLayer(erasure: erasure) {
                Canvas(opaque: true, colorMode: .nonLinear) { context, size in
                    var cg = context
                    cg.fill(Path(CGRect(origin: .zero, size: size)), with: .color(dark ? .black : .white))
                    // Les tuiles opaques portent le facteur agrégé (neutre
                    // en dehors des marques). L'aperçu garde la fusion native.
                    if let committedTiles {
                        for tile in committedTiles { cg.draw(Image(uiImage: tile.image), in: tile.rect) }
                    }
                    cg.blendMode = dark ? .screen : .multiply
                    for sequence in [committedTiles == nil ? paints : [], activePaints] {
                        for paint in sequence {
                            switch paint {
                            case let .vector(path, color):
                                cg.fill(Path(path), with: .color(Color(cgColor: color)))
                            case let .raster(image, rect):
                                cg.draw(Image(uiImage: image), in: rect)
                            }
                        }
                    }
                }
            }
            // RG-160 : le Canvas opaque (blanc/noir) porte TOUJOURS sa
            // propre fusion. Un parent peut en ajouter une (drawable Metal),
            // jamais la remplacer : sans elle, un rectangle blanc recouvre
            // la page autour des surlignages pendant la gomme.
            .blendMode(dark ? .screen : .multiply)
            .allowsHitTesting(false)
        }
    }
}

/// Repli d'un drawable de facteur : le Canvas de référence recadré sur la
/// zone du drawable (repère de page → repère local). Partagé par le moteur
/// Metal et les tests ; la fusion reste celle de `PageMarkerOverlay`.
struct PageMarkerFactorCrop: View {
    let paints: [PageMarkerSource.Paint]
    let dark: Bool
    var erasure: CGPath? = nil
    var committedTiles: [MarkerFactorImage]? = nil
    let page: CGSize
    let bounds: CGRect

    var body: some View {
        PageMarkerOverlay(paints: paints, dark: dark, erasure: erasure, committedTiles: committedTiles)
            .frame(width: page.width, height: page.height, alignment: .topLeading)
            .offset(x: -bounds.minX, y: -bounds.minY)
            .frame(width: bounds.width, height: bounds.height, alignment: .topLeading)
            .clipped()
    }
}
