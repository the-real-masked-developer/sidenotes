import SwiftUI
import PencilKit
import UniformTypeIdentifiers
import Observation

extension NotebookEditorModel {
    func rotateSelection(by angle: Double) {
        guard var sel = selection, abs(angle) > 0.0001 else { return }
        sel = EditorSelectionController.rotated(sel, by: angle)
        sel.bounds = selectionBounds(of: sel)
        selection = sel
        invalidateThumbnails()
        renderPreview()
        scheduleSave()
    }

    /// Écrire dans le tableau sélectionné : outil Texte, curseur dans la première case.
    func editSelectedTable() {
        guard let t = selection?.tables.first else { return }
        finalizeSelection()
        tool = .text
        focusTableCell = CellRef(table: t.id, row: 0, column: 0)
    }

    /// Tableau sélectionné seul : réglages (en-tête, couleurs, lignes, colonnes).
    /// Modifie la photo sélectionnée (taille de son texte, de ses notes…) ; la sélection suit sa nouvelle taille.
    func updateSelectedPhoto(_ change: (inout SlidePhoto) -> Void) {
        guard var sel = selection, sel.photos.count == 1 else { return }
        let before = sel.photos[0]
        change(&sel.photos[0])
        guard sel.photos[0] != before else { return }
        sel.bounds = selectionBounds(of: sel)
        selection = sel
        renderPreview()
        scheduleSave()
    }

    func updateSelectedTable(_ change: (inout PageTable) -> Void) {
        guard var sel = selection, sel.tables.count == 1 else { return }
        change(&sel.tables[0])
        sel.bounds = selectionBounds(of: sel)
        selection = sel
        renderPreview()
        scheduleSave()
    }

    func startSelection(_ sel: Selection) {
        var s = sel
        if s.originalObjectOrder != nil, s.photos.contains(where: { $0.slot != nil }) { s.lectureSourcePage = s.pageID }
        s.bounds = selectionBounds(of: s)
        selection = s
        if hasLectureMode || aiInPanel {
            aiPanelPhotoID = s.photos.count == 1 ? s.photos.first?.id : nil
        }
        // Une sélection d'objets existants conserve sa géométrie exacte.
        // Collage et duplication gardent leur placement ajusté.
        if s.originalObjectOrder == nil { keepSelectionInPage() }
        invalidateThumbnails()
        renderPreview()
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func frame(of box: TextBox, pageHeight: CGFloat = PageMetrics.minHeight) -> CGRect {
        EditorSelectionController.frame(of: box, pageHeight: pageHeight)
    }

    static func unfittedBoxFrame(_ box: TextBox) -> CGRect { EditorSelectionController.unfittedBoxFrame(box) }

    func selectionBounds(of selection: Selection) -> CGRect {
        EditorSelectionController.bounds(of: selection, pageHeight: slide(selection.pageID)?.pageMinHeight ?? PageMetrics.minHeight)
    }

    /// Aperçu de la sélection (encre + textes + images) affiché pendant les manipulations.
    func renderPreview() {
        guard let sel = selection, sel.bounds.width > 0, sel.bounds.height > 0 else { return }
        var inkImage = UIImage()
        let writing = PKDrawing(strokes: sel.strokes.filter { !InkOrder.isHighlight($0) })
        let marks = sel.strokes.filter(InkOrder.isHighlight)
        if !writing.strokes.isEmpty {
            UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
                inkImage = writing.image(from: sel.bounds, scale: 2)
            }
        }
        var files: [UUID: UIImage] = [:]
        for img in sel.images { files[img.id] = UIImage(contentsOfFile: store.pageImageURL(docID, img.id).path) }
        for ph in sel.photos { files[ph.id] = UIImage(contentsOfFile: store.paths.photoCropped(docID, ph.mediaID).path) }
        let pageHeight = slide(sel.pageID)?.pageMinHeight ?? PageMetrics.minHeight
        let ink = writing.strokes.isEmpty ? nil : inkImage
        #if !targetEnvironment(simulator)
        if #available(iOS 26.0, macCatalyst 26.0, *),
           UserDefaults.standard.bool(forKey:"render.metal4.experimental"),
           MetalAnnotationCompositor.hardwareSupported,
           RenderEnergyEnvironment.shared.profile.allowed,
           sel.bounds.width.isFinite, sel.bounds.height.isFinite,
           sel.bounds.width <= 2048, sel.bounds.height <= 2048,
           sel.bounds.width * sel.bounds.height <= 2_000_000 {
            // Les objets, l'encre et les marques restent des couches
            // réutilisables. Aucun ImageRenderer de la sélection entière.
            // Le PNG inter-app reste calculé seulement lors d'une copie.
            let dark = document.flatMap { doc in slide(sel.pageID).map { PaperSpec.of($0, in:doc).tone.isDark } } ?? false
            var next = sel
            next.preview = nil
            next.layeredPreview = SelectionLayeredPreview(ink:ink,files:files,
                marks:PageMarkerSource.prepare(marks),dark:dark,pageHeight:pageHeight)
            selection = next
            return
        }
        #endif
        var next = sel
        next.layeredPreview = nil
        next.preview = referenceSelectionPreview(sel,ink:ink,files:files,pageHeight:pageHeight)
        selection = next
    }

    /// Le PNG et le repli Normal gardent exactement le rendu historique.
    func referenceSelectionPreview(_ sel: Selection, ink: UIImage?, files: [UUID: UIImage],
                                   pageHeight: CGFloat) -> UIImage? {
        let view = SelectionPreviewContent(selection:sel,ink:ink,files:files,pageHeight:pageHeight)
        let renderer = ImageRenderer(content:view)
        renderer.scale = 2
        let marks = sel.strokes.filter(InkOrder.isHighlight)
        if let base = renderer.uiImage, !marks.isEmpty {
            let dark = document.flatMap { doc in slide(sel.pageID).map { PaperSpec.of($0,in:doc).tone.isDark } } ?? false
            return GPenMarkerRenderer.composite(base,marks:marks,rect:sel.bounds,dark:dark,scale:2)
        }
        return renderer.uiImage
    }

    func selectionPNG(_ sel: Selection) -> Data? {
        if let preview = sel.preview { return preview.pngData() }
        guard let layers = sel.layeredPreview else { return nil }
        return referenceSelectionPreview(sel,ink:layers.ink,files:layers.files,
                                         pageHeight:layers.pageHeight)?.pngData()
    }

    /// Applique le nouveau cadre (déplacement + mise à l'échelle uniforme). L'épaisseur des traits est conservée.
    /// `dropped` : fin d'un glissé (pas d'un redimensionnement) ; un objet libre
    /// lâché au centre d'un cadre libre y entre (RG-162).
    func transformSelection(to rect: CGRect, dropped: Bool = false) {
        guard selection != nil else { return }
        applySelectionTransform(to: rect)
        relocateSelectionIfNeeded()
        if var s = selection {
            s.bounds = selectionBounds(of: s)
            selection = s
        }
        keepSelectionInPage()
        if var s = selection {
            s.bounds = selectionBounds(of: s)
            selection = s
            if dropped, insertDroppedSelectionIntoFrame() { return }
            // Une diapo seule se réinsère au lâcher, pas au prochain toucher.
            if s.photos.count == 1, s.boxes.isEmpty, s.images.isEmpty, s.tables.isEmpty, s.strokes.isEmpty,
               let source = s.lectureSourcePage, let slot = s.photos[0].slot {
                let photo = s.photos[0]
                let center = CGPoint(x: photo.origin.x + photo.width / 2, y: photo.origin.y + photo.imageHeight / 2)
                let destinationSlot = slide(s.pageID)?.lecture.flatMap { LectureGrid.slot(at: center, in: $0.frames) }
                if s.pageID != source || (destinationSlot != nil && destinationSlot != slot) {
                    finalizeSelection()
                    relayout()
                    return
                }
            }
        }
        invalidateThumbnails()
        renderPreview()
        scheduleSave()
        if let s = selection, let pi = indexOfPage(s.pageID), s.bounds.maxY > heights[pi] { relayout() }
    }

    /// Page de taille fixe : la sélection (déplacée, agrandie, collée) reste dans sa page ;
    /// plus grande que la page, elle est réduite. Une page déjà plus longue (ancienne version) garde sa longueur.
    func keepSelectionInPage() {
        guard let sel = selection, let s = slide(sel.pageID) else { return }
        let b = sel.bounds
        guard b.width > 0, b.height > 0 else { return }
        let W = s.pageWidth
        let H = max(s.pageMinHeight, displaySize(of: sel.pageID).height)
        let inset: CGFloat = 2
        let k = min(1, (W - 2 * inset) / b.width, (H - 2 * inset) / b.height)
        var r = b
        if k < 0.999 {
            r = CGRect(x: b.midX - b.width * k / 2, y: b.midY - b.height * k / 2, width: b.width * k, height: b.height * k)
        }
        r.origin.x = min(max(r.minX, inset), W - inset - r.width)
        r.origin.y = min(max(r.minY, inset), H - inset - r.height)
        guard k < 0.999 || abs(r.minX - b.minX) > 0.5 || abs(r.minY - b.minY) > 0.5 else { return }
        applySelectionTransform(to: r)
    }

    /// Applique un nouveau cadre à la sélection. Coins : proportionnel. Côtés : largeur OU hauteur seulement
    /// (photo / image étirée, zone de texte plus large ou plus haute : le texte se réorganise, sa taille ne change pas).
    private func applySelectionTransform(to rect: CGRect) {
        guard let selection else { return }
        selectionState.transform(to: rect, pageHeight: slide(selection.pageID)?.pageMinHeight ?? PageMetrics.minHeight)
    }

    static func textHeight(of box: TextBox) -> CGFloat { EditorSelectionController.textHeight(of: box) }

    static func place(_ box: inout TextBox, top: CGFloat, midX: CGFloat) {
        EditorSelectionController.place(&box, top: top, midX: midX)
    }

    /// Sélection glissée sur une autre page (au-dessus ou en dessous) : elle appartient désormais à cette page,
    /// où elle reste visible et sélectionnable.
    private func relocateSelectionIfNeeded() {
        guard var sel = selection, let pi = indexOfPage(sel.pageID), let from = pageFrame(pi) else { return }
        let center = CGPoint(x: from.minX + sel.bounds.midX, y: from.minY + sel.bounds.midY)
        let ti = pageIndex(at: center)
        guard ti != pi, pageIDs.indices.contains(ti), let to = pageFrame(ti),
              slide(pageIDs[ti])?.isCover == false else { return }
        let dx = from.minX - to.minX, dy = from.minY - to.minY
        let shift = CGAffineTransform(translationX: dx, y: dy)
        sel.strokes = sel.strokes.map { var c = $0; c.transform = $0.transform.concatenating(shift); return c }
        sel.boxes = sel.boxes.map { var c = $0; c.center = c.center.applying(shift); return c }
        sel.images = sel.images.map { var c = $0; c.center = c.center.applying(shift); return c }
        sel.photos = sel.photos.map { var c = $0; c.origin = c.origin.applying(shift); return c }
        sel.tables = sel.tables.map { var c = $0; c.origin = c.origin.applying(shift); return c }
        sel.bounds = sel.bounds.offsetBy(dx: dx, dy: dy)
        sel.pageID = pageIDs[ti]
        sel.originalObjectOrder = nil
        for i in sel.boxes.indices { sel.boxes[i].layerOrder = nil }
        for i in sel.images.indices { sel.images[i].layerOrder = nil }
        for i in sel.photos.indices { sel.photos[i].layerOrder = nil }
        for i in sel.tables.indices { sel.tables[i].layerOrder = nil }
        selection = sel
        if directDragPreview == nil { UISelectionFeedbackGenerator().selectionChanged() }
    }

    func recolorSelection(_ hex: String) {
        guard var sel = selection else { return }
        let color = UIColor(Color(hex: hex))
        sel.strokes = sel.strokes.map { st in
            var c = st
            // Un surligneur garde sa transparence (et reste donc sous l'écriture).
            let alpha: CGFloat = InkOrder.isHighlight(st) ? st.ink.color.cgColor.alpha : 1
            c.ink = PKInk(st.ink.inkType, color: color.withAlphaComponent(alpha))
            return c
        }
        sel.boxes = sel.boxes.map { var c = $0; c.colorHex = hex; return c }
        sel.tables = sel.tables.map { var c = $0; c.colorHex = hex; return c }
        selection = sel
        renderPreview()
    }

    /// Duplique : l'original reste en place, la copie (sélectionnée) est décalée.
    func duplicateSelection() {
        guard !inkReadBlocked, !store.newerFormat.contains(docID),
              let sel = selection, pageIDs.contains(sel.pageID) else { return }
        var copy = sel
        copy.originalObjectOrder = nil
        copy.lectureSourcePage = nil
        copy.tables = sel.tables.map { var c = $0; c.id = UUID(); c.layerOrder = nil; return c }
        copy.boxes = sel.boxes.map { var c = $0; c.id = UUID(); c.layerOrder = nil; return c }
        do {
            // Les nouveaux fichiers sont préparés avant de toucher à la sélection ou à l'original.
            copy.photos = try sel.photos.map { ph in
                let paths = store.paths
                var c = try ph.duplicatingMedia { old, new in
                    let original = try SyncIO.readRequiredMedia(at: paths.photoOriginal(docID, old))
                    let cropped = try SyncIO.readRequiredMedia(at: paths.photoCropped(docID, old))
                    try writeNewPhoto(original, cropped: cropped, id: new)
                }
                c.layerOrder = nil
                c.slot = nil
                return c
            }
            copy.images = try sel.images.map { img in
                var c = img
                c.id = UUID()
                let bytes = try SyncIO.readRequiredMedia(at: store.pageImageURL(docID, img.id))
                try SyncIO.writeMedia(bytes, to: store.pageImageURL(docID, c.id))
                return c
            }
        } catch {
            toast = "Duplication impossible : la sélection originale est conservée."
            return
        }
        var drawing = self.drawing(on: sel.pageID) ?? PKDrawing()
        drawing.strokes.append(contentsOf: sel.strokes)
        setDrawing(drawing, on: sel.pageID)
        setBoxes((boxesOnPage(sel.pageID) ?? []) + sel.boxes, on: sel.pageID)
        setImages((imagesOnPage(sel.pageID) ?? []) + sel.images, on: sel.pageID)
        setPhotos((photosOnPage(sel.pageID) ?? []) + sel.photos, on: sel.pageID)
        if !sel.tables.isEmpty { setTables(tables(sel.pageID) + sel.tables, on: sel.pageID) }
        drawingRevision += 1
        selection = copy
        commit()
        transformSelection(to: sel.bounds.offsetBy(dx: 24, dy: 24))
    }

}
