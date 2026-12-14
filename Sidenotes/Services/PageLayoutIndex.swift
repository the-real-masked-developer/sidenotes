import Foundation
import CoreGraphics

/// Index immuable d'un layout de pages, reconstruit uniquement quand le layout change.
/// Les origines et les fins sont monotones sur l'axe de défilement.
struct PageLayoutIndex {
    private let starts: [CGFloat]
    private let ends: [CGFloat]

    init(origins: [CGPoint] = [], lengths: [CGFloat] = [], horizontal: Bool = false) {
        let pairs = zip(origins, lengths).map { point, length in
            let start = horizontal ? point.x : point.y
            return (start, start + length)
        }
        starts = pairs.map { $0.0 }
        ends = pairs.map { $0.1 }
    }

    private func firstTrue(_ count: Int, _ predicate: (Int) -> Bool) -> Int {
        var lo = 0, hi = count
        while lo < hi {
            let mid = lo + (hi - lo) / 2
            if predicate(mid) { hi = mid } else { lo = mid + 1 }
        }
        return lo
    }

    /// Même convention que l'ancien parcours inversé : le milieu de l'espace
    /// entre deux pages appartient à la page suivante.
    func page(at coordinate: CGFloat, gap: CGFloat) -> Int {
        guard !starts.isEmpty, !coordinate.isNaN else { return 0 }
        return max(0, firstTrue(starts.count) { starts[$0] - gap / 2 > coordinate } - 1)
    }

    /// Intervalle candidat conservateur, filtré ensuite par CGRect.intersects
    /// afin de préserver les pages décentrées et les limites exactes.
    func candidates(minimum: CGFloat, maximum: CGFloat) -> Range<Int> {
        guard minimum <= maximum else { return 0..<0 }
        let lo = firstTrue(ends.count) { ends[$0] >= minimum }
        let hi = firstTrue(starts.count) { starts[$0] > maximum }
        return lo..<max(lo, hi)
    }
}

/// Index UUID séparé du contenu des pages : les valeurs restent dans le stockage.
struct PageIDIndex {
    private let indices: [UUID: Int]
    init(_ ids: [UUID] = []) {
        indices = Dictionary(ids.enumerated().map { ($0.element, $0.offset) },
                             uniquingKeysWith: { first, _ in first })
    }
    subscript(_ id: UUID) -> Int? { indices[id] }
}

 /// Révisions de miniatures : un trait ne change que la page concernée.
struct PageThumbnailRevisions {
    private var epoch = 0
    private var revisions: [UUID: Int] = [:]

    func key(for id: UUID) -> String { "\(epoch)-\(revisions[id] ?? 0)" }

    mutating func invalidate(_ id: UUID) {
        revisions[id, default: 0] += 1
    }

    mutating func invalidateAll() {
        epoch += 1
        revisions.removeAll(keepingCapacity: true)
    }
}


extension PageLayoutIndex {
    static func viewportCenter(offset: CGPoint, viewport: CGSize, occludedTop: CGFloat, zoom: CGFloat) -> CGPoint {
        let top = min(max(occludedTop, 0), max(viewport.height, 0))
        let z = max(zoom, 0.01)
        return CGPoint(x: (offset.x + viewport.width / 2) / z,
                       y: (offset.y + (top + viewport.height) / 2) / z)
    }
}

/// RG-171 : la largeur du carnet change (volet IA ou des pages ouvert/fermé, rotation) :
/// ni saut de zoom, ni défilement. Le zoom garde le même rapport à la largeur ajustée et
/// le point de page lu juste sous la barre du haut reste au même endroit de l'écran.
extension PageLayoutIndex {
    static func resizedZoom(current: CGFloat, oldFit: CGFloat, newFit: CGFloat,
                            minZoom: CGFloat, maxZoom: CGFloat) -> CGFloat {
        guard current.isFinite, current > 0, oldFit.isFinite, oldFit > 0, newFit.isFinite, newFit > 0 else { return newFit }
        let ratio = current / oldFit
        // Ajusté à la largeur (à 1 % près) : reste exactement ajusté.
        if abs(ratio - 1) < 0.01 { return newFit }
        let lower = minZoom.isFinite && minZoom > 0 ? minZoom : newFit
        let upper = maxZoom.isFinite && maxZoom >= lower ? maxZoom : newFit
        return min(max(newFit * ratio, lower), upper)
    }

    /// Décalage qui garde sous `newAnchor` (point de l'écran) le point de page qui était sous `oldAnchor`.
    static func anchoredOffset(offset: CGPoint, oldZoom: CGFloat, newZoom: CGFloat,
                               oldAnchor: CGPoint, newAnchor: CGPoint) -> CGPoint {
        let values = [offset.x, offset.y, oldZoom, newZoom, oldAnchor.x, oldAnchor.y, newAnchor.x, newAnchor.y]
        guard values.allSatisfy({ $0.isFinite }), oldZoom > 0, newZoom > 0 else { return offset }
        let x = (offset.x + oldAnchor.x) / oldZoom, y = (offset.y + oldAnchor.y) / oldZoom
        return CGPoint(x: x * newZoom - newAnchor.x, y: y * newZoom - newAnchor.y)
    }

    /// Décalage borné aux limites du défilement (contenu plus petit que la vue : position de départ).
    static func clampedOffset(_ offset: CGPoint, content: CGSize, viewport: CGSize,
                              insetTop: CGFloat, insetLeft: CGFloat, insetBottom: CGFloat, insetRight: CGFloat) -> CGPoint {
        let maxX = max(content.width - viewport.width + insetRight, -insetLeft)
        let maxY = max(content.height - viewport.height + insetBottom, -insetTop)
        let x = offset.x.isFinite ? min(max(offset.x, -insetLeft), maxX) : -insetLeft
        let y = offset.y.isFinite ? min(max(offset.y, -insetTop), maxY) : -insetTop
        return CGPoint(x: x, y: y)
    }
}
