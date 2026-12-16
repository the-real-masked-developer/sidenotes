import Foundation
import CoreGraphics

/// Positions et rayons optiques dans le repère pixel du viewport courant.
/// Le modèle PencilKit n'est jamais modifié par ce plan dérivé.
struct LiveStrokePoint: Equatable, Sendable {
    let value: SIMD4<Float>

    init?(x: Float, y: Float, radius: Float) {
        guard x.isFinite, y.isFinite, radius.isFinite, radius > 0,
              abs(x) <= 1_000_000, abs(y) <= 1_000_000, radius <= 16_384 else { return nil }
        value = SIMD4(x, y, radius, 0)
    }

    init?(point: CGPoint, opticalWidth: CGFloat, scale: CGFloat, origin: CGPoint = .zero) {
        guard scale.isFinite, scale > 0 else { return nil }
        self.init(x: Float((point.x - origin.x) * scale),
                  y: Float((point.y - origin.y) * scale),
                  radius: Float(opticalWidth * scale / 2))
    }
}

/// ABI Metal : deux float4, x/y/rayon/padding. Une primitive dégénérée
/// représente un point isolé. Le shader calcule l'union des disques le
/// long du segment, y compris les rayons variables.
struct LiveStrokeSegment: Equatable, Sendable {
    let start: SIMD4<Float>
    let end: SIMD4<Float>

    init(_ a: LiveStrokePoint, _ b: LiveStrokePoint) {
        start = a.value
        end = b.value
    }

    var bounds: CGRect {
        let x0 = min(start.x - start.z, end.x - end.z)
        let y0 = min(start.y - start.z, end.y - end.z)
        let x1 = max(start.x + start.z, end.x + end.z)
        let y1 = max(start.y + start.z, end.y + end.z)
        return CGRect(x: CGFloat(x0), y: CGFloat(y0),
                      width: CGFloat(x1 - x0), height: CGFloat(y1 - y0))
            .insetBy(dx: -1, dy: -1)
    }
}

/// B-spline cubique uniforme convertie en Bézier, puis subdivisée avec
/// une erreur géométrique et radiale bornée en pixels physiques.
/// Les extrémités sont prolongées linéairement (sans rayon négatif).
/// Aucun changement des points canoniques ni dépendance à PencilKit.
enum LiveStrokeSpline {
    static let tolerance: Float = 0.125
    static let maxDepth = 8

    static func segments(before: LiveStrokePoint?, from a: LiveStrokePoint,
                         to b: LiveStrokePoint, after: LiveStrokePoint?) -> [LiveStrokeSegment]? {
        let p = a.value, q = b.value
        let start = before.map { ($0.value + p * 4 + q) / 6 } ?? p
        let end = after.map { (p + q * 4 + $0.value) / 6 } ?? q
        let c1 = (p * 2 + q) / 3
        let c2 = (p + q * 2) / 3
        var result: [LiveStrokeSegment] = []
        func point(_ v: SIMD4<Float>) -> LiveStrokePoint? {
            LiveStrokePoint(x: v.x, y: v.y, radius: v.z)
        }
        // La différence entre Bézier et la corde est elle-même une
        // Bézier dont les contrôles sont les écarts à 1/3 et 2/3.
        // Norme XY + écart de rayon : borne de l'erreur de l'enveloppe.
        func error(_ v: SIMD4<Float>) -> Float {
            (v.x * v.x + v.y * v.y).squareRoot() + abs(v.z)
        }
        func flatten(_ a: SIMD4<Float>, _ b: SIMD4<Float>,
                     _ c: SIMD4<Float>, _ d: SIMD4<Float>, depth: Int) -> Bool {
            let oneThird = (a * 2 + d) / 3
            let twoThirds = (a + d * 2) / 3
            if max(error(b - oneThird), error(c - twoThirds)) <= tolerance {
                guard let first = point(a), let last = point(d) else { return false }
                result.append(LiveStrokeSegment(first, last))
                return true
            }
            guard depth < maxDepth else { return false }
            let ab = (a + b) / 2, bc = (b + c) / 2, cd = (c + d) / 2
            let abc = (ab + bc) / 2, bcd = (bc + cd) / 2
            let mid = (abc + bcd) / 2
            return flatten(a, ab, abc, mid, depth: depth + 1) &&
                flatten(mid, bcd, cd, d, depth: depth + 1)
        }
        return flatten(start, c1, c2, end, depth: 0) ? result : nil
    }
}

/// Cadence du seul aperçu GPU actif, pas de l'écran entier. Le système
/// reste libre de choisir un rafraîchissement inférieur (ProMotion).
enum LiveStrokeCadence {
    /// RG-151 : « Autonomie maximale » (endurance) est un choix explicite ; le
    /// moteur Metal respecte alors la cadence du profil (60 i/s). Performance et
    /// Équilibré gardent 120 i/s avec Metal pour la fluidité (RG-142).
    static func preferredFPS(metal: Bool, profileFPS: Int, displayFPS: Int, endurance: Bool = false) -> Int {
        max(1, min(metal && !endurance ? 120 : profileFPS, displayFPS))
    }

    /// RG-179 : aperçu natif PencilKit (mode Normal). La cadence de l'écran (120 i/s en ProMotion)
    /// en Performance et Équilibré ; celle du profil en Autonomie maximale, et sur une page
    /// composée (surlignage), où l'aperçu reste rasterisé par le processeur à chaque image.
    static func referenceFPS(profileFPS: Int, displayFPS: Int, endurance: Bool, composite: Bool) -> Int {
        max(1, min(endurance || composite ? profileFPS : 120, displayFPS))
    }

    /// Ne pas ajouter un intervalle écran si aucun lot récent n'a été
    /// remis. Les événements plus rapprochés sont coalescés au VSync.
    static func shouldOfferImmediately(now: TimeInterval, last: TimeInterval?,
                                       displayFPS: Int) -> Bool {
        guard now.isFinite else { return false }
        guard let last else { return true }
        guard last.isFinite, now >= last else { return false }
        let fps = max(1,min(120,displayFPS))
        return now-last >= 1.0/Double(fps)
    }
}

/// Ne reçoit que les points nouvellement stabilisés et la queue actuelle.
/// Une mise à jour sans changement ne produit aucune demande. L'ancienne
/// queue est invalidée séparément ; aucune traversée du préfixe historique.
struct LiveStrokePlan: Sendable {
    struct TileUpdate: Equatable, Sendable {
        let tile: RenderTile
        let append: [LiveStrokeSegment]
        let tail: [LiveStrokeSegment]
    }

    let grid: RenderTileGrid
    private(set) var settledCount = 0
    private(set) var lastStable: LiveStrokePoint?
    private var previousTail: [LiveStrokePoint] = []
    private var tailTiles: Set<RenderTile> = []

    let smoothCurves: Bool
    // Les trois derniers contrôles stables suffisent. Le dernier intervalle
    // reste provisoire jusqu'à l'arrivée de son quatrième contrôle.
    private var splineContext: [LiveStrokePoint] = []

    init(grid: RenderTileGrid, smoothCurves: Bool = false) {
        self.grid = grid
        self.smoothCurves = smoothCurves
    }

    /// En cas de refus, le plan reste identique : le caller peut garder le
    /// rendu de référence, sans accepter un morceau de geste tronqué.
    mutating func update(appending points: [LiveStrokePoint],
                         tail: [LiveStrokePoint]) -> [TileUpdate]? {
        guard points.count <= 4096, tail.count <= 64,
              settledCount <= Int.max - points.count else { return nil }
        if points.isEmpty && tail == previousTail { return [] }
        var stable = lastStable
        var added: [RenderTile: [LiveStrokeSegment]] = [:]
        var provisional: [RenderTile: [LiveStrokeSegment]] = [:]
        var references = 0

        func insert(_ segment: LiveStrokeSegment,
                    into map: inout [RenderTile: [LiveStrokeSegment]]) -> Bool {
            let keys = grid.tiles(intersecting: segment.bounds)
            guard keys.count <= 256, references <= 8192 - keys.count else { return false }
            references += keys.count
            for key in keys {
                guard (map[key]?.count ?? 0) < 1024 else { return false }
                map[key, default: []].append(segment)
                guard map.count <= 256 else { return false }
            }
            return true
        }

        var context = splineContext
        if smoothCurves {
            for point in points {
                context.append(point)
                stable = point
                if context.count >= 3 {
                    let i = context.count - 3
                    guard let segments = LiveStrokeSpline.segments(
                        before: i > 0 ? context[i - 1] : nil,
                        from: context[i], to: context[i + 1], after: context[i + 2]) else { return nil }
                    for segment in segments {
                        guard insert(segment, into: &added) else { return nil }
                    }
                    if context.count > 3 { context.removeFirst() }
                }
            }
            let controls = context + tail
            if controls.count == 1, let point = controls.first {
                guard insert(LiveStrokeSegment(point, point), into: &provisional) else { return nil }
            } else if controls.count >= 2 {
                let first = max(0, context.count - 2)
                for i in first..<(controls.count - 1) {
                    guard let segments = LiveStrokeSpline.segments(
                        before: i > 0 ? controls[i - 1] : nil,
                        from: controls[i], to: controls[i + 1],
                        after: i + 2 < controls.count ? controls[i + 2] : nil) else { return nil }
                    for segment in segments {
                        guard insert(segment, into: &provisional) else { return nil }
                    }
                }
            }
        } else {
            for point in points {
                guard insert(LiveStrokeSegment(stable ?? point, point), into: &added) else { return nil }
                stable = point
            }
            var anchor = stable
            for point in tail {
                guard insert(LiveStrokeSegment(anchor ?? point, point), into: &provisional) else { return nil }
                anchor = point
            }
        }

        let newTail = Set(provisional.keys)
        let dirty = Set(added.keys).union(tailTiles).union(newTail)
        guard dirty.count <= 256 else { return nil }
        let updates = dirty.sorted { ($0.y, $0.x) < ($1.y, $1.x) }.map {
            TileUpdate(tile: $0, append: added[$0] ?? [], tail: provisional[$0] ?? [])
        }
        settledCount += points.count
        lastStable = stable
        splineContext = context
        previousTail = tail
        tailTiles = newTail
        return updates
    }
}


/// Coalescence du producteur interactif et du GPU : les segments stabilisés
/// ne sont jamais perdus ni doublés quand plusieurs frames arrivent pendant
/// le même envoi. Seule la dernière queue compte. Le caller possède le
/// fallback et appelle complete uniquement après la confirmation GPU.
struct LiveStrokeFeed: Sendable {
    struct Batch: Equatable, Sendable {
        let id: UUID
        let settled: [LiveStrokePoint]
        let tail: [LiveStrokePoint]
    }

    private var pending: [LiveStrokePoint] = []
    private var latestTail: [LiveStrokePoint] = []
    private var confirmedTail: [LiveStrokePoint] = []
    private var inFlight: Batch?
    private(set) var confirmedCount = 0
    private(set) var failed = false

    var hasWork: Bool {
        !failed && inFlight == nil && (!pending.isEmpty || latestTail != confirmedTail)
    }

    /// Une saturation impose le repli du geste entier, jamais un échantillonnage
    /// dégradé. Aucune relance ni accumulation infinie en cas de GPU bloqué.
    mutating func offer(appending points: [LiveStrokePoint], tail: [LiveStrokePoint]) -> Bool {
        guard !failed else { return false }
        guard points.count <= 4096, pending.count <= 4096 - points.count, tail.count <= 64 else {
            fail()
            return false
        }
        pending.append(contentsOf: points)
        latestTail = tail
        return true
    }

    mutating func begin() -> Batch? {
        guard hasWork else { return nil }
        let batch = Batch(id: UUID(), settled: pending, tail: latestTail)
        pending.removeAll(keepingCapacity: true)
        inFlight = batch
        return batch
    }

    @discardableResult
    mutating func complete(_ batch: Batch, succeeded: Bool) -> Bool {
        guard !failed, inFlight?.id == batch.id else { return false }
        guard succeeded, confirmedCount <= Int.max - batch.settled.count else {
            fail()
            return false
        }
        inFlight = nil
        confirmedCount += batch.settled.count
        confirmedTail = batch.tail
        return true
    }

    mutating func reset() { self = Self() }

    private mutating func fail() {
        failed = true
        pending.removeAll()
        latestTail.removeAll()
        confirmedTail.removeAll()
        inFlight = nil
    }
}


/// Présentation limitée au trait, dans le repère pixel fixe du viewport.
/// Une marge d'une tuile évite les réallocations à chaque franchissement
/// de frontière. Ne rétrécit pas pendant le geste (pas de flash de resize).
enum LiveStrokePresentationCrop {
    static func rect(for tiles: [RenderTile], grid: RenderTileGrid,
                     previous: CGRect?) -> CGRect? {
        var needed = CGRect.null
        for key in tiles {
            guard let rect = grid.rect(for: key) else { return nil }
            needed = needed.union(rect)
        }
        if needed.isNull { return previous }
        if let previous, previous.contains(needed) { return previous }
        let edge = CGFloat(grid.edge)
        let expanded = needed.insetBy(dx: -edge, dy: -edge).intersection(grid.extent)
        return previous.map { $0.union(expanded) } ?? expanded
    }
}


/// RTI-02/03 : sous-tuiles physiques de 256 px dans le cache de 512 px.
enum LiveStrokeCacheTransfer {
    static let liveEdge = 256
    static let cacheEdge = 512
    static func aligned(_ visible: CGRect, scale: CGFloat) -> CGRect? {
        guard scale.isFinite, scale >= 0.125, scale <= 8,
              !visible.isNull, !visible.isEmpty else { return nil }
        let edge = CGFloat(liveEdge)
        let x = floor(visible.minX * scale / edge) * edge
        let y = floor(visible.minY * scale / edge) * edge
        let w = ceil(visible.maxX * scale / edge) * edge - x
        let h = ceil(visible.maxY * scale / edge) * edge - y
        guard [x,y,w,h].allSatisfy({ $0.isFinite && abs($0) <= 25_600_000 }),
              w >= edge, h >= edge, w <= 4096, h <= 4096 else { return nil }
        return CGRect(x: x, y: y, width: w, height: h)
    }
    struct Placement: Equatable, Sendable {
        let tile: RenderTile
        let rect: CGRect
    }
    static func placement(origin: CGPoint, local: RenderTile) -> Placement? {
        let edge = CGFloat(liveEdge)
        let ox = origin.x / edge, oy = origin.y / edge
        guard ox.isFinite, oy.isFinite, abs(ox) <= 100_000, abs(oy) <= 100_000,
              abs(ox.rounded()-ox) < 0.00001, abs(oy.rounded()-oy) < 0.00001,
              (0..<16).contains(local.x), (0..<16).contains(local.y) else { return nil }
        let x = Int(ox.rounded()) + local.x, y = Int(oy.rounded()) + local.y
        let tx = Int(floor(Double(x)/2)), ty = Int(floor(Double(y)/2))
        return Placement(tile: RenderTile(x: tx, y: ty),
                         rect: CGRect(x: (x-2*tx)*liveEdge, y: (y-2*ty)*liveEdge,
                                      width: liveEdge, height: liveEdge))
    }
    // Les contrôles B-spline sont des combinaisons convexes des disques.
    static func containsAll(_ points: [LiveStrokePoint], in grid: RenderTileGrid) -> Bool {
        !points.isEmpty && points.allSatisfy {
            let p = $0.value
            let r = CGFloat(p.z) + 1
            return grid.extent.contains(CGRect(x: CGFloat(p.x)-r, y: CGFloat(p.y)-r,
                                               width: 2*r, height: 2*r))
        }
    }
    static func validPlacement(_ rect: CGRect, width: Int, height: Int, edge: Int) -> Bool {
        !rect.isNull && !rect.isEmpty && rect.origin.x.isFinite && rect.origin.y.isFinite &&
        rect.origin.x.rounded() == rect.origin.x && rect.origin.y.rounded() == rect.origin.y &&
        rect.width == CGFloat(width) && rect.height == CGFloat(height) &&
        CGRect(x: 0,y: 0,width: edge,height: edge).contains(rect)
    }
}


/// Autorise la conservation du rendu précédent uniquement pour un ajout
/// vérifié, jamais pour une suppression ou une transformation. Le reçu
/// appartient à la révision et au repère courants.
struct InkAppendPresentationState: Equatable, Sendable {
    private(set) var displayed: UInt64?
    private(set) var pending: UInt64?
    private(set) var pendingCount = 0

    mutating func begin(revision: UInt64, empty: Bool) -> Bool {
        // Au plus quatre overlays en attente. Un nouveau contact
        // admissible prolonge exactement la chaîne d'ajouts.
        if let pending {
            guard pending == revision, pendingCount < 4 else { return false }
        } else {
            guard empty || displayed == revision else { return false }
        }
        pending = revision &+ 1
        pendingCount += 1
        return true
    }
    func retainsPrevious(revision: UInt64) -> Bool {
        pending == revision && displayed != nil && displayed != revision
    }
    func isExact(revision: UInt64) -> Bool { displayed == revision && pending == nil }
    @discardableResult
    mutating func acknowledge(_ revision: UInt64, current: UInt64) -> Bool {
        guard revision == current, pending == nil || pending == revision else { return false }
        displayed = revision
        pending = nil
        pendingCount = 0
        return true
    }
    mutating func invalidate() {
        displayed = nil
        pending = nil
        pendingCount = 0
    }
}
