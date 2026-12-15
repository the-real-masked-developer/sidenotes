import Foundation
import CoreGraphics

/// Hauteur de page partagée par le modèle et le rendu : un objet déjà contenu
/// ne crée pas une marge supplémentaire. Une ancienne page qui déborde reste lisible.
enum PageContentExtent {
    static func height(minimum: CGFloat, bottom: CGFloat, margin: CGFloat) -> CGFloat {
        guard bottom.isFinite, bottom > minimum + 1 else { return minimum }
        return max(minimum, ceil(bottom + margin))
    }
}

/// Déplacement minimal pour garder un cadre dans sa page. Un objet plus grand garde son contenu :
/// il s'aligne sur la marge haute/gauche, l'appelant décide du redimensionnement éventuel.
enum PageContainment {
    static func translation(for frame: CGRect, in page: CGSize, inset: CGFloat) -> CGPoint {
        let mx = min(max(inset, 0), max(page.width / 2, 0))
        let my = min(max(inset, 0), max(page.height / 2, 0))
        let x = min(max(frame.minX, mx), max(mx, page.width - mx - frame.width))
        let y = min(max(frame.minY, my), max(my, page.height - my - frame.height))
        return CGPoint(x: x - frame.minX, y: y - frame.minY)
    }
}

/// RG-177 : marges des zones de texte. Page ordinaire : 20 pt autour du cadre et 40 pt en bas avant que
/// la police d'une zone ajustée se réduise (valeurs d'avant, inchangées). Page de cours (diapos posées
/// presque bord à bord, 12 à 20 pt) : le texte se place jusqu'à 4 pt du bord, comme les diapos.
enum TextPlacementMargins {
    static let ordinaryInset: CGFloat = 20     // = PageMetrics.margin / 2
    static let ordinaryBottom: CGFloat = 40    // = PageMetrics.margin
    static let lectureInset: CGFloat = 4
    /// Espace autour du texte dans son cadre (6 pt de chaque côté).
    static let framePadding: CGFloat = 12

    /// Distance minimale entre le cadre d'une zone de texte et les bords de la page.
    static func inset(lecture: Bool) -> CGFloat { lecture ? lectureInset : ordinaryInset }

    /// Marge du bas d'une zone ajustée (sa police se réduit au-delà). nil = règle d'avant (anciennes zones).
    static func fitBottom(stored: CGFloat?) -> CGFloat {
        guard let stored, stored.isFinite else { return ordinaryBottom }
        return min(max(stored, 0), ordinaryBottom)
    }

    /// Marge du bas à enregistrer pour une zone posée ou touchée sur cette page (nil : rien ne change).
    static func bottomToStore(lecture: Bool) -> CGFloat? { lecture ? lectureInset : nil }

    /// Largeur maximale du texte d'une zone (son cadre reste dans les marges).
    static func maxTextWidth(pageWidth: CGFloat, lecture: Bool) -> CGFloat {
        max(pageWidth - 2 * inset(lecture: lecture) - framePadding, 60)
    }

    /// Hauteur maximale choisie à la main (poignée du bas).
    static func maxBoxHeight(pageHeight: CGFloat, lecture: Bool) -> CGFloat {
        max(pageHeight - 2 * inset(lecture: lecture), 30)
    }
}

/// Taille du texte d'une zone de texte (RG-173) : boutons A− / A+ et coins de la sélection.
/// Coins = tout grandit, texte compris (comme l'aperçu pendant le geste) ; côtés = le texte se réorganise.
enum TextBoxSizing {
    static let range: ClosedRange<CGFloat> = 6...72

    /// Taille bornée, arrondie au demi-point.
    static func clamped(_ size: CGFloat) -> CGFloat {
        guard size.isFinite else { return 12 }
        return (min(max(size, range.lowerBound), range.upperBound) * 2).rounded() / 2
    }

    /// Pas suivant : 1 pt sous 12 pt, 2 pt au-dessus (A− / A+).
    static func stepped(_ size: CGFloat, up: Bool) -> CGFloat {
        let base = clamped(size)
        if up { return clamped(base < 12 ? min(12, base.rounded(.down) + 1) : base.rounded(.down) + 2) }
        return clamped(base > 12 ? max(12, base.rounded(.up) - 2) : base.rounded(.up) - 1)
    }

    /// Redimensionnement par un coin : largeur et hauteur changent dans le même rapport.
    static func isProportional(sx: CGFloat, sy: CGFloat) -> Bool {
        guard sx.isFinite, sy.isFinite, sx > 0, sy > 0 else { return false }
        return abs(sx - sy) <= 0.01 * max(sx, sy) && (abs(sx - 1) > 0.001 || abs(sy - 1) > 0.001)
    }

    static func scaled(_ size: CGFloat, by scale: CGFloat) -> CGFloat {
        guard scale.isFinite, scale > 0 else { return clamped(size) }
        return clamped(size * scale)
    }
}

/// Insérer dans la suite des cadres : les éléments intermédiaires se décalent
/// et les cadres vides restent des emplacements. Aucun objet ne disparaît.
enum LectureSlotInsertion {
    static func moving<T>(_ values: [T?], from: Int, to: Int) -> [T?]? {
        guard values.indices.contains(from), values.indices.contains(to), let value = values[from] else { return nil }
        var result = values
        result.remove(at: from)
        result.insert(value, at: to)
        return result
    }
}


enum PagePullMath {
    static func overscroll(offset: CGFloat, viewport: CGFloat, content: CGFloat,
                           leading: CGFloat, trailing: CGFloat) -> CGFloat {
        let end = max(-leading, content - viewport + trailing)
        return max(0, offset - end)
    }

    static func progress(armed: Bool, overscroll: CGFloat, forward: CGFloat,
                         cross: CGFloat, threshold: CGFloat) -> CGFloat {
        guard armed, threshold > 0, forward > abs(cross) else { return 0 }
        return min(1, max(0, min(overscroll, forward) / threshold))
    }
}


/// Mode cours : cadres des diapos et zones de notes alignées sur une page « à cadres ».
/// Portrait : diapos à gauche (en colonne), notes à droite, rangée par rangée.
/// Paysage : diapos en haut (en rangée), notes en dessous, colonne par colonne.
/// Marges réduites dès 2 diapos : les diapos sont aussi grandes que possible (on zoome pour lire).
enum LectureGrid {
    struct Frames: Equatable {
        var slots: [CGRect]      // cadre de chaque diapo (la photo s'y ajuste)
        var notes: [CGRect]      // zone de notes alignée sur chaque diapo
        var extra: CGRect?       // place en plus pour écrire (une seule diapo)
    }

    static func margin(count: Int) -> CGFloat { count >= 2 ? 12 : 20 }
    static let gap: CGFloat = 8

    /// Rectangle d'un format donné, le plus grand possible dans `box` (centré horizontalement ;
    /// en haut de la boîte, ou centré si `centered`).
    static func fit(aspect: CGFloat, in box: CGRect, centered: Bool = true) -> CGRect {
        let a = max(aspect, 0.05)
        var w = box.width, h = w / a
        if h > box.height { h = box.height; w = h * a }
        return CGRect(x: box.minX + (box.width - w) / 2, y: centered ? box.minY + (box.height - h) / 2 : box.minY,
                      width: w, height: h)
    }

    static func frames(page: CGSize, landscape: Bool, count rawCount: Int, aspect: CGFloat, large: Bool) -> Frames {
        let n = min(max(rawCount, 1), 4)
        let m = margin(count: n), g = gap
        let inner = CGRect(x: m, y: m, width: page.width - 2 * m, height: page.height - 2 * m)
        if n == 1 && large {
            // Grande : la diapo prend la moitié haute de la page (au plus), les notes le reste.
            let slot = fit(aspect: aspect, in: CGRect(x: inner.minX, y: inner.minY, width: inner.width, height: (inner.height - g) / 2),
                           centered: false)
            return Frames(slots: [slot], notes: [],
                          extra: CGRect(x: inner.minX, y: slot.maxY + g, width: inner.width, height: inner.maxY - slot.maxY - g))
        }
        if n == 1 {
            // Compacte : un cadre normal en haut à gauche, les notes à côté puis sur toute la largeur.
            let half = landscape ? (inner.height - g) / 2 : inner.height / 2
            let slot = fit(aspect: aspect, in: CGRect(x: inner.minX, y: inner.minY, width: (inner.width - g) / 2, height: half),
                           centered: false)
            let slotRect = CGRect(x: inner.minX, y: inner.minY, width: slot.width, height: slot.height)
            let note = CGRect(x: slotRect.maxX + g, y: inner.minY, width: inner.maxX - slotRect.maxX - g, height: slotRect.height)
            return Frames(slots: [slotRect], notes: [note],
                          extra: CGRect(x: inner.minX, y: slotRect.maxY + g, width: inner.width, height: inner.maxY - slotRect.maxY - g))
        }
        var slots: [CGRect] = [], notes: [CGRect] = []
        if !landscape {
            // Rangées de même hauteur ; la colonne des diapos ne prend que la largeur utile.
            let rowH = (inner.height - CGFloat(n - 1) * g) / CGFloat(n)
            let colW0 = (inner.width - g) / 2
            let w = min(colW0, rowH * aspect), h = w / aspect
            for i in 0..<n {
                let y = inner.minY + CGFloat(i) * (rowH + g)
                slots.append(CGRect(x: inner.minX, y: y, width: w, height: h))
                notes.append(CGRect(x: inner.minX + w + g, y: y, width: inner.maxX - inner.minX - w - g, height: rowH))
            }
        } else {
            // Colonnes de même largeur ; la rangée des diapos ne prend que la hauteur utile.
            let colW = (inner.width - CGFloat(n - 1) * g) / CGFloat(n)
            let rowH0 = (inner.height - g) / 2
            let h = min(rowH0, colW / aspect), w = h * aspect
            for i in 0..<n {
                let x = inner.minX + CGFloat(i) * (colW + g)
                slots.append(CGRect(x: x + (colW - w) / 2, y: inner.minY, width: w, height: h))
                notes.append(CGRect(x: x, y: inner.minY + h + g, width: colW, height: inner.maxY - inner.minY - h - g))
            }
        }
        return Frames(slots: slots, notes: notes, extra: nil)
    }

    /// Les blocs de notes du portrait sont des unions de rectangles disjoints.
    /// Les cadres historiques restent la référence de placement des photos.
    struct NoteRegion: Equatable {
        var rectangles: [CGRect]
        var outline: [CGPoint]

        init(rectangle: CGRect) {
            rectangles = [rectangle]
            outline = [CGPoint(x: rectangle.minX, y: rectangle.minY),
                       CGPoint(x: rectangle.maxX, y: rectangle.minY),
                       CGPoint(x: rectangle.maxX, y: rectangle.maxY),
                       CGPoint(x: rectangle.minX, y: rectangle.maxY)]
        }

        init(upper: CGRect, lower: CGRect) {
            rectangles = [upper, lower]
            outline = [CGPoint(x: upper.minX, y: upper.minY),
                       CGPoint(x: upper.maxX, y: upper.minY),
                       CGPoint(x: lower.maxX, y: lower.maxY),
                       CGPoint(x: lower.minX, y: lower.maxY),
                       CGPoint(x: lower.minX, y: lower.minY),
                       CGPoint(x: upper.minX, y: lower.minY)]
        }

        func contains(_ point: CGPoint) -> Bool {
            rectangles.contains { $0.contains(point) }
        }
    }

    /// Une région par emplacement en portrait ; les rectangles historiques
    /// de paysage restent inchangés (le cas compact conserve ses deux zones).
    static func noteRegions(page: CGSize, landscape: Bool, count: Int, aspect: CGFloat, large: Bool) -> [NoteRegion] {
        let f = frames(page: page, landscape: landscape, count: count, aspect: aspect, large: large)
        let historical = f.notes + (f.extra.map { [$0] } ?? [])
        guard !landscape else { return historical.map { NoteRegion(rectangle: $0) } }

        let m = margin(count: f.slots.count)
        let right = page.width - m
        let bottom = page.height - m
        return f.slots.enumerated().map { index, slot in
            let rowBottom = index + 1 < f.slots.count ? f.slots[index + 1].minY - gap : bottom
            let split = min(rowBottom, slot.maxY + gap)
            let upper = CGRect(x: slot.maxX + gap, y: slot.minY,
                               width: max(0, right - slot.maxX - gap), height: max(0, split - slot.minY))
            let lower = CGRect(x: m, y: split, width: max(0, right - m), height: max(0, rowBottom - split))
            if upper.width > 0 && upper.height > 0 && lower.width > 0 && lower.height > 0 {
                return NoteRegion(upper: upper, lower: lower)
            }
            return NoteRegion(rectangle: upper.width > 0 && upper.height > 0 ? upper : lower)
        }
    }

    /// Cadre visé quand on lâche une diapo : celui qui contient le point (centre de la photo), sinon aucun.
    static func slot(at point: CGPoint, in frames: Frames) -> Int? {
        frames.slots.firstIndex { $0.insetBy(dx: -6, dy: -6).contains(point) }
    }

    /// RG-162 : objet libre (photo, image) lâché au centre d'un cadre libre.
    /// « Au centre » : la moitié centrale du cadre, pour ne pas avaler un
    /// objet simplement posé à côté ou à cheval sur un bord.
    static func centralFreeSlot(at point: CGPoint, in frames: Frames, filled: Set<Int>) -> Int? {
        guard point.x.isFinite, point.y.isFinite else { return nil }
        return frames.slots.indices.first { i in
            let r = frames.slots[i]
            return !filled.contains(i) && r.width > 0 && r.height > 0 &&
                r.insetBy(dx: r.width / 4, dy: r.height / 4).contains(point)
        }
    }

    /// Prochain cadre libre après le dernier rempli (on ne revient pas boucher un trou plus haut).
    static func nextSlot(filled: Set<Int>, count: Int) -> Int? {
        let start = (filled.max() ?? -1) + 1
        return start < count ? start : nil
    }

    /// Une page du carnet vue par le placement des diapos (nil : page sans cadres).
    struct PageSlots: Equatable {
        let count: Int?
        let filled: Set<Int>
        /// Cadres au modèle actuel du carnet (une page d'un ancien réglage n'est pas complétée).
        let current: Bool
        init(count: Int?, filled: Set<Int> = [], current: Bool = true) {
            self.count = count; self.filled = filled; self.current = current
        }
    }

    enum Placement: Equatable {
        case slot(page: Int, slot: Int)
        /// Nouvelle page à cadres insérée après cet index (nil : en fin de carnet).
        case newPage(after: Int?)
    }

    /// RG-157 : cadre de la prochaine diapo, « à la suite » de la dernière diapo du carnet.
    /// Les pages à cadres ajoutées plus loin (pages vides, notes) ne passent jamais avant
    /// le cadre libre qui suit la dernière diapo. `preferred` : page visée explicitement.
    static func placement(pages: [PageSlots], preferred: Int? = nil) -> Placement {
        func free(_ i: Int, anyModel: Bool = false) -> Int? {
            guard pages.indices.contains(i), let count = pages[i].count, anyModel || pages[i].current else { return nil }
            return nextSlot(filled: pages[i].filled, count: count)
        }
        if let preferred, let slot = free(preferred, anyModel: true) { return .slot(page: preferred, slot: slot) }
        let lecture = pages.indices.filter { pages[$0].count != nil }
        guard let lastLecture = lecture.last else { return .newPage(after: nil) }
        // Dernière page qui contient déjà une diapo ; sans diapo, depuis la première page à cadres.
        let anchor = lecture.last { !pages[$0].filled.isEmpty } ?? lecture[0]
        for i in lecture where i >= anchor {
            if let slot = free(i) { return .slot(page: i, slot: slot) }
        }
        return .newPage(after: lastLecture)
    }
}

/// Géométrie persistante d'une zone clavier liée à un emplacement, jamais à une photo.
struct LectureNoteLayout: Codable, Equatable {
    let index: Int
    let bounds: CGRect
    /// Coin supérieur gauche exclu, dans les coordonnées locales du bloc.
    let cutout: CGRect?

    init(index: Int, region: LectureGrid.NoteRegion) {
        self.index = index
        let union = region.rectangles.reduce(CGRect.null) { $0.union($1) }
        bounds = union
        if region.rectangles.count == 2, let top = region.rectangles.first {
            cutout = CGRect(x: 0, y: 0, width: top.minX - union.minX, height: top.height)
        } else {
            cutout = nil
        }
    }

    var inset: CGFloat { min(6, max(0, min(bounds.width, bounds.height) / 8)) }
    /// RG-178 : taille de l'éditeur clavier : exactement le bloc, quel que soit le texte tapé.
    var editorSize: CGSize {
        CGSize(width: bounds.width.isFinite ? max(1, bounds.width) : 1, height: bounds.height.isFinite ? max(1, bounds.height) : 1)
    }
    var innerSize: CGSize {
        CGSize(width: max(1, bounds.width - 2 * inset), height: max(1, bounds.height - 2 * inset))
    }
    var textExclusion: CGRect? {
        guard let cutout else { return nil }
        // La marge intérieure est aussi appliquée au bord concave.
        return CGRect(x: 0, y: 0, width: min(innerSize.width, cutout.width),
                      height: min(innerSize.height, cutout.height))
    }

    func contains(_ point: CGPoint) -> Bool {
        guard bounds.contains(point) else { return false }
        let local = CGPoint(x: point.x - bounds.minX, y: point.y - bounds.minY)
        return cutout?.contains(local) != true
    }
}

/// Aspect des notes : le masque global ne détruit pas les choix fins.
struct LectureNoteAppearance: Codable, Equatable {
    var visible = true
    var fill = true
    var border = true

    func resolved(_ local: LectureNoteOverride? = nil) -> LectureNoteAppearance {
        LectureNoteAppearance(visible: visible, fill: local?.fill ?? fill, border: local?.border ?? border)
    }

    var drawsFill: Bool { visible && fill }
    var drawsBorder: Bool { visible && border }

    static func merged(base: Self?, ours: Self?, theirs: Self?) -> Self? {
        guard let ours, let theirs else { return ours == base ? theirs : ours }
        let b = base ?? Self()
        return Self(visible: ours.visible != b.visible ? ours.visible : theirs.visible,
                    fill: ours.fill != b.fill ? ours.fill : theirs.fill,
                    border: ours.border != b.border ? ours.border : theirs.border)
    }
}

struct LectureNoteOverride: Codable, Equatable {
    var fill: Bool? = nil
    var border: Bool? = nil

    static func merged(base: [Int: Self]?, ours: [Int: Self]?, theirs: [Int: Self]?) -> [Int: Self]? {
        let b = base ?? [:], o = ours ?? [:], t = theirs ?? [:]
        var result: [Int: Self] = [:]
        for index in Set(b.keys).union(o.keys).union(t.keys) {
            let fill = o[index]?.fill != b[index]?.fill ? o[index]?.fill : t[index]?.fill
            let border = o[index]?.border != b[index]?.border ? o[index]?.border : t[index]?.border
            if fill != nil || border != nil { result[index] = Self(fill: fill, border: border) }
        }
        return result.isEmpty ? nil : result
    }
}


/// Nouvelle page : par défaut, elle ressemble à la page d'avant (papier, teinte, orientation, marge clavier,
/// cadres du mode cours). Après une couverture, une page de PDF ou s'il n'y a rien avant : réglages du carnet.
/// `L` : le modèle de page à cadres (copié tel quel).
enum NewPageRule {
    struct Look<L: Equatable>: Equatable {
        var paper: String?
        var tone: String?
        var landscape: Bool
        var keyboardMargin: CGFloat? = nil
        var lecture: L? = nil
        var isCover = false
        var isPDF = false
    }

    static func next<L: Equatable>(after previous: Look<L>?, notebook: Look<L>, lectureActive: Bool = true) -> Look<L> {
        guard let p = previous, !p.isCover, !p.isPDF else {
            return Look(paper: notebook.paper, tone: nil, landscape: notebook.landscape)
        }
        return Look(paper: p.paper ?? notebook.paper, tone: p.tone, landscape: p.landscape,
                    keyboardMargin: p.keyboardMargin, lecture: lectureActive ? p.lecture : nil)
    }
}


/// Traversée d'une case par un segment de balayage, même entre deux événements espacés.
enum SweepMath {
    static func crosses(_ rect: CGRect, from a: CGPoint, to b: CGPoint) -> Bool {
        guard !rect.isNull, !rect.isEmpty, [a.x, a.y, b.x, b.y].allSatisfy({ $0.isFinite }) else { return false }
        var lo: CGFloat = 0, hi: CGFloat = 1
        let axes: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (a.x, b.x - a.x, rect.minX, rect.maxX),
            (a.y, b.y - a.y, rect.minY, rect.maxY)
        ]
        for (start, delta, minimum, maximum) in axes {
            if abs(delta) < 0.000001 {
                if start < minimum || start > maximum { return false }
            } else {
                let t1 = (minimum - start) / delta, t2 = (maximum - start) / delta
                lo = max(lo, min(t1, t2)); hi = min(hi, max(t1, t2))
                if lo > hi { return false }
            }
        }
        return true
    }
}

