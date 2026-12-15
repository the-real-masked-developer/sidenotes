import SwiftUI
import PencilKit
import UniformTypeIdentifiers
import Observation

extension NotebookEditorModel {
    // MARK: Contenu des pages

    func content(for id: UUID) -> PageContent {
        guard let slide = slide(id), let doc = store.pagePresentation(docID, cover: slide.isCover, owner: observationOwner) else {
            return PageContent(cropped: nil, text: "", blocks: [], blockImages: [:])
        }
        var live = slide
        live.keyboardMargin = explicitPageMargin(id)
        live.images = imagesOnPage(id) ?? slide.images          // positions en cours d'édition
        live.photos = photosOnPage(id) ?? slide.photos
        let versions = live.photos.reduce(slide.version) { $0 &+ $1.version }
        let load: (URL) -> UIImage? = { url in
            self.mediaCache.image(page: id, version: versions, url: url)
        }
        var c = store.paths.content(live, in: doc, loadPDF: PDFPageCache.page, load: load)
        if slide.isKeyboard { c.richText = richText(id) }      // texte en cours d'édition (pas encore enregistré)
        if let t = draftTablesOnPage(id) { c.tables = t }
        let photoIDs = live.photos.map(\.id)
        c.pendingOCR = Set(photoIDs.filter { captureState.isRecognizing($0) })
        c.pendingNotes = Set(photoIDs.filter { captureState.isWritingNotes($0) })
        c.lectureHints = c.lecture != nil
        return c
    }

    /// Libère seulement le compartiment de la page sortie de l'écran.
    func releaseImages(for id: UUID) { mediaCache.releaseImages(for: id) }

    /// Hauteur d'une page : FIXE (format de la page). Ce sont les objets qui s'adaptent à la page
    /// (`fitIntoPage`, `keepSelectionInPage`). Pour ne jamais rien cacher, une page reste plus longue seulement si
    /// elle l'était déjà : ancienne page « diapo » (texte en colonne), objet ou encre posés plus bas par une ancienne version.
    func measure(_ id: UUID) -> CGFloat {
        guard let s = slide(id) else { return PageMetrics.minHeight }
        let pageH = s.pageMinHeight
        var h = pageH
        let legacy = s.hasPhoto || !s.blocks.isEmpty || (!s.isPDF && !s.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        if legacy {
            let c = content(for: id)
            let host = UIHostingController(rootView: PageContentView(content: c))
            let size = host.sizeThatFits(in: CGSize(width: c.width, height: .greatestFiniteMagnitude))
            releaseImages(for: id)
            h = max(h, ceil(size.height))
        }
        var bottom: CGFloat = 0
        for p in pagePhotos[id] ?? [] { bottom = max(bottom, p.frame.rotatedBounds(p.rotation).maxY) }
        for i in pageImages[id] ?? [] { bottom = max(bottom, i.frame.rotatedBounds(i.rotation).maxY) }
        for t in tables(id) { bottom = max(bottom, t.frame.rotatedBounds(t.rotation).maxY) }
        for b in textBoxes[id] ?? [] { bottom = max(bottom, Self.frame(of: b, pageHeight: pageH).rotatedBounds(b.rotation).maxY) }
        h = PageContentExtent.height(minimum: h, bottom: bottom, margin: PageMetrics.margin)
        if let ink = inks[id], !ink.strokes.isEmpty {
            let inkBottom = ink.bounds.maxY
            if inkBottom > h + 1 { h = ceil(inkBottom + 8) }
        }
        return h
    }

    /// Page de taille fixe : les objets indiqués (tous si `only` est nil) sont gardés dans la page.
    /// Un objet qui dépasse revient dans la page ; plus grand que la page, il est réduit. Rien n'est supprimé.
    /// `keepFontSize` : une zone de texte neuve (collée, notes posées, texte allongé) remonte pour garder sa police ;
    /// `false` (RG-173) : une zone placée par l'utilisateur reste où il l'a lâchée, une zone ajustée réduit
    /// plutôt sa police (jusqu'à 6 pt) et ne remonte que si cela ne suffit pas.
    @discardableResult
    func fitIntoPage(_ page: UUID, only: Set<UUID>? = nil, keepFontSize: Bool = true) -> Bool {
        guard let s = slide(page) else { return false }
        // Hauteur de la page (une page déjà plus longue, d'une ancienne version, garde sa longueur).
        let W = s.pageWidth, H = max(s.pageMinHeight, displaySize(of: page).height), m = PageMetrics.margin / 2
        var changed = false
        func wanted(_ id: UUID) -> Bool { only?.contains(id) ?? true }
        func shift(_ f: CGRect) -> CGPoint {
            var d = CGPoint.zero
            if f.maxX > W - m { d.x = (W - m) - f.maxX }
            if f.minX + d.x < m { d.x = m - f.minX }
            if f.maxY > H - m { d.y = (H - m) - f.maxY }
            if f.minY + d.y < m { d.y = m - f.minY }
            return d
        }
        if var list = pagePhotos[page] {
            for i in list.indices where wanted(list[i].id) {
                var p = list[i]
                // Le template garantit déjà la position et les marges des cadres.
                if let slot = p.slot, let lecture = s.lecture, lecture.frames.slots.indices.contains(slot) { continue }
                for _ in 0..<4 {                    // le texte sous la photo dépend de sa largeur : quelques passes
                    let f = p.frame.rotatedBounds(p.rotation)
                    let k = min(1, (W - 2 * m) / max(f.width, 1), (H - 2 * m) / max(f.height, 1))
                    guard k < 0.995, p.width > 60 else { break }
                    p.width = max(60, (p.width * k).rounded(.down))
                }
                let d = shift(p.frame.rotatedBounds(p.rotation))
                p.origin = CGPoint(x: p.origin.x + d.x, y: p.origin.y + d.y)
                if p != list[i] { list[i] = p; changed = true }
            }
            setPhotos(list, on: page)
        }
        if var list = pageImages[page] {
            for i in list.indices where wanted(list[i].id) {
                var img = list[i]
                let f0 = img.frame.rotatedBounds(img.rotation)
                let k = min(1, (W - 2 * m) / max(f0.width, 1), (H - 2 * m) / max(f0.height, 1))
                if k < 0.995 { img.width = max(20, img.width * k) }
                let d = shift(img.frame.rotatedBounds(img.rotation))
                img.center = CGPoint(x: img.center.x + d.x, y: img.center.y + d.y)
                if img != list[i] { list[i] = img; changed = true }
            }
            setImages(list, on: page)
        }
        if var list = textBoxes[page] {
            // RG-177 : page de cours : le texte se place presque au bord, comme les diapos.
            let lecture = s.lecture != nil
            let tm = TextPlacementMargins.inset(lecture: lecture)
            for i in list.indices where wanted(list[i].id) {
                var b = list[i]
                guard b.lectureNoteLayout == nil else { continue } // ancrée à son emplacement de cours
                if let bottom = TextPlacementMargins.bottomToStore(lecture: lecture) { b.fitBottom = bottom }
                b.width = min(b.width, TextPlacementMargins.maxTextWidth(pageWidth: W, lecture: lecture))
                if let bh = b.boxHeight { b.boxHeight = min(bh, TextPlacementMargins.maxBoxHeight(pageHeight: H, lecture: lecture)) }
                // Mesurer à taille souhaitée avant l'ajustement près du bord inférieur (zone neuve),
                // ou tel qu'affiché (zone placée à la main : ce qu'on voit sélectionné reste en place).
                let f = (keepFontSize ? Self.unfittedBoxFrame(b) : Self.frame(of: b, pageHeight: s.pageMinHeight))
                    .rotatedBounds(b.rotation)
                let d = PageContainment.translation(for: f, in: CGSize(width: W, height: H), inset: tm)
                b.center = CGPoint(x: b.center.x + d.x, y: b.center.y + d.y)
                if b != list[i] { list[i] = b; changed = true }
            }
            setBoxes(list, on: page)
        }
        let tbs = tables(page)
        if tbs.contains(where: { wanted($0.id) }) {
            let fitted = tbs.map { t -> PageTable in
                guard wanted(t.id) else { return t }
                var c = t
                let k = min(1, (W - 2 * m) / max(t.width, 1))
                if k < 0.995 { c.columnWidths = t.columnWidths.map { max(24, $0 * k) } }
                let d = shift(c.frame.rotatedBounds(c.rotation))
                c.origin = CGPoint(x: c.origin.x + d.x, y: c.origin.y + d.y)
                return c
            }
            if fitted != tbs { setTables(fitted, on: page); changed = true }
        }
        return changed
    }

}
