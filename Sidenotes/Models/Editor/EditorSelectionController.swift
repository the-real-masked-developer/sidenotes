import SwiftUI
import PencilKit
import Observation

struct EditorSelection {
    var pageID: UUID
    var strokes: [PKStroke]            // coordonnées de page, retirés de la toile pendant la sélection
    var boxes: [TextBox]
    var images: [PageImage]
    var photos: [SlidePhoto] = []
    var tables: [PageTable] = []
    var originalObjectOrder: [UUID]? = nil
    var lectureSourcePage: UUID? = nil  // emplacement initial, même après passage sur une autre page
    var bounds: CGRect
    var preview: UIImage?
    // Dérivé, jamais sérialisé ni partagé entre sélections.
    var layeredPreview: SelectionLayeredPreview? = nil
}

struct SelectionLayeredPreview {
    let id = UUID()
    let ink: UIImage?
    let files: [UUID: UIImage]
    let marks: [PageMarkerSource.Paint]
    let dark: Bool
    let pageHeight: CGFloat
}

/// Sélection transitoire et geste objet. Les transformations ne dépendent pas du carnet.
@MainActor @Observable
final class EditorSelectionController {
    @ObservationIgnored private var selectionStorage: EditorSelection?
    @ObservationIgnored private var lassoPathStorage: [CGPoint] = []
    @ObservationIgnored private var lassoPageStorage: UUID?
    @ObservationIgnored private let selectionRevisions = PageObservationRevisions()
    @ObservationIgnored private let lassoRevisions = PageObservationRevisions()

    var selection: EditorSelection? {
        get { access(keyPath: \.selection); return selectionStorage }
        set {
            withMutation(keyPath: \.selection) {
                let previous = selectionStorage?.pageID
                selectionStorage = newValue
                if let previous { selectionRevisions.invalidate(previous) }
                if let next = newValue?.pageID, next != previous { selectionRevisions.invalidate(next) }
            }
        }
    }

    func selection(on page: UUID) -> EditorSelection? {
        _ = selectionRevisions.key(for: page)
        return selectionStorage?.pageID == page ? selectionStorage : nil
    }

    @ObservationIgnored private let selectedBox = EditorScopedFocus<UUID>(key: { $0 })
    @ObservationIgnored private let focusedBox = EditorScopedFocus<UUID>(key: { $0 })
    var selectedBoxID: UUID? {
        get { selectedBox.current }
        set { selectedBox.set(newValue) }
    }
    var focusBoxID: UUID? {
        get { focusedBox.current }
        set { focusedBox.set(newValue) }
    }
    func selectedBoxID(in ids: [UUID]) -> UUID? {
        ids.compactMap { selectedBox.value(for: $0) }.first
    }
    func focusBoxID(in ids: [UUID]) -> UUID? {
        ids.compactMap { focusedBox.value(for: $0) }.first
    }
    func retainBoxObservers(_ ids: Set<UUID>) {
        selectedBox.retainKeys(ids)
        focusedBox.retainKeys(ids)
    }
    var lassoPath: [CGPoint] {
        get { access(keyPath: \.lassoPath); return lassoPathStorage }
        set {
            guard newValue != lassoPathStorage else { return }
            withMutation(keyPath: \.lassoPath) {
                lassoPathStorage = newValue
                if let page = lassoPageStorage { lassoRevisions.invalidate(page) }
            }
        }
    }
    var lassoPageID: UUID? {
        get { access(keyPath: \.lassoPageID); return lassoPageStorage }
        set {
            guard newValue != lassoPageStorage else { return }
            withMutation(keyPath: \.lassoPageID) {
                let previous = lassoPageStorage
                lassoPageStorage = newValue
                if let previous { lassoRevisions.invalidate(previous) }
                if let next = newValue { lassoRevisions.invalidate(next) }
            }
        }
    }

    func lassoPath(on page: UUID) -> [CGPoint] {
        _ = lassoRevisions.key(for: page)
        return lassoPageStorage == page ? lassoPathStorage : []
    }

    func retainPages(_ pages: Set<UUID>) {
        selectionRevisions.retainPages(pages)
        lassoRevisions.retainPages(pages)
    }
    @ObservationIgnored var objectDragging = false
    @ObservationIgnored var onObjectDrag: ((Bool) -> Void)?
    var directDragPreview: CGRect?

    func setDragging(_ active: Bool) {
        guard objectDragging != active else { return }
        objectDragging = active
        onObjectDrag?(active)
    }

    static func rotated(_ value: EditorSelection, by angle: Double) -> EditorSelection {
        var sel = value
        let c = CGPoint(x: sel.bounds.midX, y: sel.bounds.midY)
        let t = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: angle).translatedBy(x: -c.x, y: -c.y)
        sel.strokes = sel.strokes.map { var s = $0; s.transform = $0.transform.concatenating(t); return s }
        sel.boxes = sel.boxes.map { var b = $0; b.center = b.center.applying(t); b.rotation = (b.rotation ?? 0) + angle; return b }
        sel.images = sel.images.map { var i = $0; i.center = i.center.applying(t); i.rotation = (i.rotation ?? 0) + angle; return i }
        sel.photos = sel.photos.map { p in
            var q = p
            let center = CGPoint(x: p.frame.midX, y: p.frame.midY).applying(t)
            q.origin = CGPoint(x: center.x - p.frame.width / 2, y: center.y - p.frame.height / 2)
            q.rotation = (p.rotation ?? 0) + angle
            return q
        }
        sel.tables = sel.tables.map { tb in
            var q = tb
            let center = CGPoint(x: tb.frame.midX, y: tb.frame.midY).applying(t)
            q.origin = CGPoint(x: center.x - tb.frame.width / 2, y: center.y - tb.frame.height / 2)
            q.rotation = (tb.rotation ?? 0) + angle
            return q
        }
        return sel
    }
    static func frame(of box: TextBox, pageHeight: CGFloat = PageMetrics.minHeight) -> CGRect {
        if let layout = box.lectureNoteLayout { return layout.bounds }
        if box.autoFit == true || box.ai == true { return box.fitted(pageHeight: pageHeight).frame }
        let charsPerLine = max(box.width / (box.fontSize * 0.52), 1)
        let lines = box.text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { max(1, Int(ceil(CGFloat($0.count) / charsPerLine))) }.reduce(0, +)
        let h = max(CGFloat(max(lines, 1)) * box.fontSize * 1.3 + 12, box.boxHeight ?? 0)
        return CGRect(x: box.center.x - box.width / 2 - 6, y: box.center.y - h / 2, width: box.width + 12, height: h)
    }

    /// Taille de police réellement affichée (une zone ajustée près du bas de la page la réduit).
    static func shownFontSize(_ box: TextBox, pageHeight: CGFloat) -> CGFloat {
        box.lectureNoteLayout == nil ? box.fitted(pageHeight: pageHeight).fontSize : box.fontSize
    }

    /// RG-173 : nouvelle taille de texte d'une zone. Le haut reste en place ; si la zone dépasserait
    /// le bas de la page à cette taille, elle remonte (la taille choisie est respectée).
    /// `lecture` : page de cours, marges réduites (RG-177).
    static func resized(_ box: TextBox, fontSize: CGFloat, pageWidth: CGFloat, pageHeight: CGFloat,
                        displayHeight: CGFloat, lecture: Bool = false) -> TextBox {
        var c = box
        c.fontSize = TextBoxSizing.clamped(fontSize)
        guard box.lectureNoteLayout == nil else { return c }     // bloc de cours : cadre fixe
        let f = frame(of: box, pageHeight: pageHeight)
        if let bottom = TextPlacementMargins.bottomToStore(lecture: lecture) { c.fitBottom = bottom }
        place(&c, top: f.minY, midX: f.midX)
        let wanted = unfittedBoxFrame(c).rotatedBounds(c.rotation)
        let m = TextPlacementMargins.inset(lecture: lecture)
        let d = PageContainment.translation(for: wanted, in: CGSize(width: pageWidth, height: max(pageHeight, displayHeight)), inset: m)
        // Une zone ajustée réduit sa police sous sa marge du bas : remonter jusque-là pour garder la taille choisie.
        let bottom = (c.autoFit == true) ? pageHeight - TextPlacementMargins.fitBottom(stored: c.fitBottom) - 0.5
                                         : max(pageHeight, displayHeight) - m
        var dy = d.y
        if wanted.maxY + dy > bottom { dy = max(m - wanted.minY, bottom - wanted.maxY) }
        c.center.x += d.x
        c.center.y += dy
        return c
    }

    /// Cadre avant ajustement à la page : préserve la taille de police voulue lors du déplacement.
    static func unfittedBoxFrame(_ b: TextBox) -> CGRect {
        if let layout = b.lectureNoteLayout { return layout.bounds }
        let natural = b.height(fontSize: b.fontSize)
        if b.autoFit == true || b.ai == true {
            return CGRect(x: b.center.x - b.width / 2 - 6, y: b.center.y - natural / 2,
                          width: b.width + 12, height: max(natural, b.boxHeight ?? 0))
        }
        return frame(of: b)
    }

    static func bounds(of s: EditorSelection, pageHeight height: CGFloat) -> CGRect {
        var r = CGRect.null
        for st in s.strokes { r = r.union(st.renderBounds) }
        for b in s.boxes { r = r.union(Self.frame(of: b, pageHeight: height).rotatedBounds(b.rotation)) }
        for i in s.images { r = r.union(i.frame.rotatedBounds(i.rotation)) }
        for p in s.photos { r = r.union(p.frame.rotatedBounds(p.rotation)) }
        for t in s.tables { r = r.union(t.frame.rotatedBounds(t.rotation)) }
        return r.isNull ? .zero : r.insetBy(dx: -4, dy: -4)
    }

    func transform(to rect: CGRect, pageHeight: CGFloat) {
        guard var sel = selection, sel.bounds.width > 0, sel.bounds.height > 0 else { return }
        let sx = rect.width / sel.bounds.width, sy = rect.height / sel.bounds.height
        let moveOnly = abs(sx - 1) < 0.001 && abs(sy - 1) < 0.001
        let o = sel.bounds.origin, n = rect.origin
        func map(_ p: CGPoint) -> CGPoint { CGPoint(x: n.x + (p.x - o.x) * sx, y: n.y + (p.y - o.y) * sy) }

        sel.strokes = sel.strokes.map { stroke in
            if moveOnly || stroke.mask != nil {
                // Simple déplacement (ou trait gommé partiellement) : on garde le tracé tel quel.
                var c = stroke
                c.transform = stroke.transform
                    .concatenating(CGAffineTransform(translationX: -o.x, y: -o.y))
                    .concatenating(CGAffineTransform(scaleX: sx, y: sy))
                    .concatenating(CGAffineTransform(translationX: n.x, y: n.y))
                return c
            }
            // Redimensionnement : on recalcule la position des points SANS toucher à leur épaisseur.
            let pts = stroke.path.map { p in
                PKStrokePoint(location: map(p.location.applying(stroke.transform)), timeOffset: p.timeOffset,
                              size: p.size, opacity: p.opacity, force: p.force, azimuth: p.azimuth, altitude: p.altitude)
            }
            return PKStroke(ink: stroke.ink, path: PKStrokePath(controlPoints: pts, creationDate: stroke.path.creationDate),
                            transform: .identity, mask: nil)
        }
        let proportional = TextBoxSizing.isProportional(sx: sx, sy: sy)
        sel.boxes = sel.boxes.map { b in
            guard !moveOnly else { var c = b; c.center = map(b.center); return c }
            let f = Self.frame(of: b, pageHeight: pageHeight)
            if proportional {
                // RG-173 : coin tiré = tout grandit, texte compris (comme l'aperçu pendant le geste).
                // Base : la taille affichée (une zone ajustée près du bas a pu réduire sa police).
                let shown = Self.shownFontSize(b, pageHeight: pageHeight)
                let topLeft = map(CGPoint(x: f.minX, y: f.minY))
                var c = b
                c.fontSize = TextBoxSizing.scaled(shown, by: sx)
                c.width = max(40, b.width * sx)
                if let bh = b.boxHeight {
                    let h = bh * sy
                    c.boxHeight = h > Self.textHeight(of: c) + 1 ? h : nil
                }
                Self.place(&c, top: topLeft.y, midX: topLeft.x + (c.width + 12) / 2)
                return c
            }
            // Côté tiré : la police garde sa taille, la zone change de largeur / hauteur et le texte se réorganise.
            let topLeft = map(CGPoint(x: f.minX, y: f.minY))
            var c = b
            c.width = max(40, f.width * sx - 12)
            let h = f.height * sy
            if abs(sy - 1) > 0.001 { c.boxHeight = h > Self.textHeight(of: c) + 1 ? h : nil }
            Self.place(&c, top: topLeft.y, midX: topLeft.x + (c.width + 12) / 2)
            return c
        }
        sel.photos = sel.photos.map { p in
            var c = p
            c.origin = map(p.origin)
            c.width = max(60, p.width * sx)
            // Photo étirée (sauf une diapo dans son cadre : elle garde ses proportions et se réajuste au cadre).
            if abs(sx - sy) > 0.001 && p.slot == nil { c.aspect = c.width / max(p.imageHeight * sy, 1) }
            return c
        }
        sel.images = sel.images.map { i in
            var c = i
            c.center = map(i.center)
            c.width = max(20, i.width * sx)
            if abs(sx - sy) > 0.001 { c.aspect = c.width / max(i.height * sy, 1) }        // image étirée
            return c
        }
        sel.tables = sel.tables.map { t in
            var c = t
            c.origin = map(t.origin)
            if abs(sx - 1) > 0.001 { c.columnWidths = t.columnWidths.map { max(24, $0 * sx) } }   // la police garde sa taille
            return c
        }
        sel.bounds = moveOnly ? rect : Self.bounds(of: sel, pageHeight: pageHeight)
        selection = sel
    }

    /// Hauteur du texte seul d'une zone (sans la hauteur choisie à la main).
    static func textHeight(of box: TextBox) -> CGFloat {
        var b = box
        b.boxHeight = nil
        return frame(of: b).height
    }

    /// Place une zone de texte par son bord haut et son milieu horizontal.
    static func place(_ box: inout TextBox, top: CGFloat, midX: CGFloat) {
        if box.autoFit == true || box.ai == true {
            box.center = CGPoint(x: midX, y: top + box.height(fontSize: box.fontSize) / 2)
        } else {
            box.center = CGPoint(x: midX, y: top + frame(of: box).height / 2)
        }
    }


}
