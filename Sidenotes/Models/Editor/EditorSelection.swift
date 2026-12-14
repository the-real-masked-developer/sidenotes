import SwiftUI
import PencilKit
import UniformTypeIdentifiers
import Observation

extension NotebookEditorModel {
    // MARK: Images libres

    /// Insère une image sur la page courante et la sélectionne (pour la placer / redimensionner).
    func insertImage(_ image: UIImage, offset: CGFloat = 0) {
        guard let page = currentPageID else { return }      // n'importe quelle page, couverture comprise
        let id = UUID()
        do { try store.writePageImage(image, id: id, in: docID) }
        catch {
            toast = "Image non ajoutée : écriture impossible. Réessaie."
            return
        }
        finalizeSelection()
        let aspect = image.size.width / max(image.size.height, 1)
        let width = min(320, PageMetrics.width - 80)
        let img = PageImage(id: id, center: CGPoint(x: PageMetrics.width / 2 + offset, y: 300 + offset), width: width, aspect: aspect)
        setImages((imagesOnPage(page) ?? []) + [img], on: page)
        fitIntoPage(page, only: [id])            // image très haute : réduite à la page
        commit()
        // Image ajoutée : l'outil ne change pas (rien à voir avec l'ajout d'une diapo). Touche-la du doigt pour ses options.
        toast = "Image ajoutée · touche-la pour la déplacer"
    }

    // MARK: Sélection (lasso) : déplacer, redimensionner (épaisseur conservée), recolorer, dupliquer, supprimer

    private func objectOrder(_ page: UUID) -> [UUID] {
        let t = tables(page).map { ($0.id, $0.layerOrder) }
        let i = (pageImages[page] ?? []).map { ($0.id, $0.layerOrder) }
        let p = (pagePhotos[page] ?? []).map { ($0.id, $0.layerOrder) }
        let b = (textBoxes[page] ?? []).map { ($0.id, $0.layerOrder) }
        let order = ObjectLayerOrder.sorted(t + i + p + b)
        let planes = Dictionary(uniqueKeysWithValues: (pageImages[page] ?? []).map { ($0.id, $0.plane) })
        return order.filter { planes[$0] == 0 } + [ObjectLayerOrder.keyboardBoundary]
            + order.filter { (planes[$0] ?? 1) == 1 } + [ObjectLayerOrder.inkBoundary]
            + order.filter { planes[$0] == 2 }
    }

    private func setObjectOrder(_ order: [UUID], on page: UUID) {
        let ranks = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($0.element, $0.offset) })
        if var list = textBoxes[page] {
            for i in list.indices { list[i].layerOrder = ranks[list[i].id] }
            setBoxes(list, on: page)
        }
        if var list = pageImages[page] {
            let keyboard = ranks[ObjectLayerOrder.keyboardBoundary]
            let ink = ranks[ObjectLayerOrder.inkBoundary]
            for i in list.indices {
                let rank = ranks[list[i].id]
                list[i].layerOrder = rank
                if let rank, let keyboard, let ink {
                    list[i].writingPlane = rank < keyboard ? 0 : (rank > ink ? 2 : 1)
                }
            }
            setImages(list, on: page)
        }
        if var list = pagePhotos[page] {
            for i in list.indices { list[i].layerOrder = ranks[list[i].id] }
            setPhotos(list, on: page)
        }
        var list = tables(page)
        for i in list.indices { list[i].layerOrder = ranks[list[i].id] }
        if list != tables(page) { setTables(list, on: page) }
    }

    /// Rétablir l'ordre de chaque liste après une simple sélection sans
    /// modifier les rangs ni créer un pas d'historique fictif.
    func restoreObjectOrder(_ order: [UUID], on page: UUID) {
        let ranks = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($0.element, $0.offset) })
        func sorted<T: Identifiable>(_ list: [T]) -> [T] where T.ID == UUID {
            list.enumerated().sorted {
                let a = ranks[$0.element.id] ?? Int.max, b = ranks[$1.element.id] ?? Int.max
                return a == b ? $0.offset < $1.offset : a < b
            }.map { $0.element }
        }
        if let list = boxesOnPage(page) { setBoxes(sorted(list), on: page) }
        if let list = imagesOnPage(page) { setImages(sorted(list), on: page) }
        if let list = photosOnPage(page) { setPhotos(sorted(list), on: page) }
        let t = sorted(tables(page))
        if t != tables(page) { setTables(t, on: page) }
    }

    func reorderSelectedObjects(_ action: ObjectLayerOrder.Action) {
        guard let s = selection, s.strokes.isEmpty else { return }
        let picked = Set(s.boxes.map(\.id) + s.images.map(\.id) + s.photos.map(\.id) + s.tables.map(\.id))
        guard !picked.isEmpty else { return }
        finalizeSelection(commitHistory: false)
        let order = objectOrder(s.pageID)
        let imagesOnly = s.images.count == picked.count
        let moved: [UUID]
        if imagesOnly {
            // Les deux repères de texte sont de vraies étapes du déplacement.
            moved = ObjectLayerOrder.move(order, selected: picked, action: action)
        } else {
            // Une sélection mixte ne change pas les plans de ses éléments.
            moved = ObjectLayerOrder.moveWithinPlanes(order, selected: picked, action: action)
        }
        guard moved != order else { commit(); return }
        setObjectOrder(moved, on: s.pageID)
        invalidateThumbnails()
        commit()
        toast = "Ordre des objets modifié"
    }

    /// Géométrie partagée avec le backend Metal. Aucun média n'est chargé
    /// pour le test de contact ; les notes de cours restent exclues.
    func lassoObjectPolygons(on page: UUID) -> [UUID: [CGPoint]] {
        var result: [UUID: [CGPoint]] = [:]
        func add(_ id: UUID, _ rect: CGRect, _ rotation: Double?) {
            result[id] = InkHitGeometry.rectangle(rect, rotation: CGFloat(rotation ?? 0))
        }
        for box in textBoxes[page] ?? [] where box.lectureNoteLayout == nil {
            add(box.id, Self.frame(of: box, pageHeight: slide(page)?.pageMinHeight ?? PageMetrics.minHeight), box.rotation)
        }
        for image in pageImages[page] ?? [] { add(image.id, image.frame, image.rotation) }
        for photo in pagePhotos[page] ?? [] { add(photo.id, photo.frame, photo.rotation) }
        for table in tables(page) { add(table.id, table.frame, table.rotation) }
        return result
    }

    /// Sélection au lasso (polygone en coordonnées de page).
    func select(polygon: [CGPoint], on page: UUID, gpuStrokeHits: Set<Int>? = nil,
                gpuObjectHits: Set<UUID>? = nil) {
        finalizeSelection()
        guard polygon.count > 2, pageIDs.contains(page) else { return }
        let originalOrder = objectOrder(page)
        let lassoBounds = GPenTMath.bounds(polygon)
        var keep: [PKStroke] = []
        var picked: [PKStroke] = []
        for (index, stroke) in (inks[page]?.strokes ?? []).enumerated() {
            if let gpuStrokeHits {
                if gpuStrokeHits.contains(index) { picked.append(stroke) } else { keep.append(stroke) }
                continue
            }
            guard stroke.renderBounds.intersects(lassoBounds) else { keep.append(stroke); continue }
            let scale = max(hypot(stroke.transform.a, stroke.transform.b), hypot(stroke.transform.c, stroke.transform.d))
            let points = stroke.path.map { $0.location.applying(stroke.transform) }
            let radii = stroke.path.map { max($0.size.width, $0.size.height) * scale / 2 }
            if InkHitGeometry.touches(points, radii: radii, polygon: polygon) { picked.append(stroke) }
            else { keep.append(stroke) }
        }
        func hit(_ id: UUID, _ frame: CGRect, _ rotation: Double?) -> Bool {
            if let gpuObjectHits { return gpuObjectHits.contains(id) }
            return InkHitGeometry.polygonsOverlap(InkHitGeometry.rectangle(frame, rotation: CGFloat(rotation ?? 0)), polygon)
        }
        let boxes = (textBoxes[page] ?? []).filter { $0.lectureNoteLayout == nil && hit($0.id, Self.frame(of: $0, pageHeight: slide(page)?.pageMinHeight ?? PageMetrics.minHeight), $0.rotation) }
        let images = (pageImages[page] ?? []).filter { hit($0.id, $0.frame, $0.rotation) }
        let photos = (pagePhotos[page] ?? []).filter { hit($0.id, $0.frame, $0.rotation) }
        let tbls = tables(page).filter { hit($0.id, $0.frame, $0.rotation) }
        guard !picked.isEmpty || !boxes.isEmpty || !images.isEmpty || !photos.isEmpty || !tbls.isEmpty else { return }
        let photoIDs = Set(photos.map(\.id))
        if let list = photosOnPage(page) { setPhotos(list.filter { !photoIDs.contains($0.id) }, on: page) }
        if !tbls.isEmpty { setTables(tables(page).filter { t in !tbls.contains { $0.id == t.id } }, on: page) }

        let boxIDs = Set(boxes.map(\.id)), imageIDs = Set(images.map(\.id))
        if let list = boxesOnPage(page) { setBoxes(list.filter { !boxIDs.contains($0.id) }, on: page) }
        if let list = imagesOnPage(page) { setImages(list.filter { !imageIDs.contains($0.id) }, on: page) }
        setDrawing(PKDrawing(strokes: keep), on: page)
        drawingRevision += 1
        startSelection(Selection(pageID: page, strokes: picked, boxes: boxes, images: images, photos: photos, tables: tbls, originalObjectOrder: originalOrder, bounds: .zero))
    }

    /// Toucher une image ou une zone de texte la sélectionne seule.
    /// Photo de diapo dont le **texte reconnu** (sous l'image) est à cet endroit.
    func photoTextHit(at p: CGPoint, on page: UUID) -> UUID? {
        var all = pagePhotos[page] ?? []
        if let sel = selection, sel.pageID == page { all += sel.photos }
        return all.last {
            let top = $0.origin.y + $0.imageHeight
            return $0.showText && !$0.displayedText.isEmpty && $0.frame.contains(p) && p.y > top && p.y < top + $0.textHeight + 6
        }?.id
    }

    /// Le geste direct ne sélectionne que le média au premier plan, jamais une cellule ou un texte.
    func directMedia(at point: CGPoint, on page: UUID) -> UUID? {
        let height = slide(page)?.pageMinHeight ?? PageMetrics.minHeight
        for id in objectOrder(page).reversed() {
            if let p = pagePhotos[page]?.first(where: { $0.id == id }), p.frame.contains(point) { return id }
            if let image = pageImages[page]?.first(where: { $0.id == id }), image.frame.contains(point) { return id }
            if tables(page).contains(where: { $0.id == id && $0.frame.contains(point) }) {
                // Dans le mode Texte, les cellules conservent leur édition native.
                return tool == .text ? nil : id
            }
            if (textBoxes[page] ?? []).contains(where: { $0.id == id && ($0.lectureNoteLayout?.contains(point) ?? Self.frame(of: $0, pageHeight: height).contains(point)) }) { return nil }
        }
        return nil
    }

    func beginDirectMediaDrag(at point: CGPoint, on page: UUID) -> Bool {
        guard selection == nil, let id = directMedia(at: point, on: page) else { return false }
        let order = objectOrder(page)
        var s: Selection
        if let photo = pagePhotos[page]?.first(where: { $0.id == id }) {
            if let list = photosOnPage(page) { setPhotos(list.filter { $0.id != id }, on: page) }
            s = Selection(pageID: page, strokes: [], boxes: [], images: [], photos: [photo],
                          originalObjectOrder: order, bounds: .zero)
            if photo.slot != nil { s.lectureSourcePage = page }
        } else if let image = pageImages[page]?.first(where: { $0.id == id }) {
            if let list = imagesOnPage(page) { setImages(list.filter { $0.id != id }, on: page) }
            s = Selection(pageID: page, strokes: [], boxes: [], images: [image],
                          originalObjectOrder: order, bounds: .zero)
        } else if let table = tables(page).first(where: { $0.id == id }) {
            setTables(tables(page).filter { $0.id != id }, on: page)
            tableSaveTask?.cancel()
            s = Selection(pageID: page, strokes: [], boxes: [], images: [], tables: [table],
                          originalObjectOrder: order, bounds: .zero)
        } else { return false }
        s.bounds = selectionBounds(of: s)
        directDragPreview = s.bounds
        selection = s
        setObjectDrag(true)
        invalidateThumbnails()
        renderPreview()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        return true
    }

    func updateDirectMediaDrag(dx: CGFloat, dy: CGFloat) {
        guard let selection, directDragPreview != nil else { return }
        directDragPreview = selection.bounds.offsetBy(dx: dx, dy: dy)
    }

    func directInsertionFrame(on page: UUID) -> CGRect? {
        if let preview = directDragPreview, let selection, selection.lectureSourcePage == nil,
           selection.pageID == page, selection.photos.count + selection.images.count == 1 {
            // RG-162 : objet libre glissé ; même page (le lâcher se fait sur sa page).
            let base: CGPoint
            if let photo = selection.photos.first {
                base = CGPoint(x: photo.origin.x + photo.width / 2, y: photo.origin.y + photo.imageHeight / 2)
            } else if let image = selection.images.first, (image.rotation ?? 0) == 0 {
                base = image.center
            } else { return nil }
            return freeDropFrame(center: CGPoint(x: base.x + preview.minX - selection.bounds.minX,
                                                 y: base.y + preview.minY - selection.bounds.minY), on: page)
        }
        guard let preview = directDragPreview, let selection,
              let source = selection.lectureSourcePage, let photo = selection.photos.first,
              let a = indexOfPage(source), let b = indexOfPage(page),
              let from = pageFrame(a), let to = pageFrame(b),
              let frames = slide(page)?.lecture?.frames else { return nil }
        let point = CGPoint(x: from.minX - to.minX + photo.origin.x + photo.width / 2 + preview.minX - selection.bounds.minX,
                            y: from.minY - to.minY + photo.origin.y + photo.imageHeight / 2 + preview.minY - selection.bounds.minY)
        guard let slot = LectureGrid.slot(at: point, in: frames) else { return nil }
        return frames.slots[slot]
    }

    func finishDirectMediaDrag(cancelled: Bool) {
        guard let s = selection, let preview = directDragPreview else { setObjectDrag(false); directDragPreview = nil; return }
        let moved = hypot(preview.minX - s.bounds.minX, preview.minY - s.bounds.minY) > 3
        if cancelled || !moved {
            // Annulation : restituer les données exactes, sans reclamp, insertion ni historique.
            selection = nil
            setPhotos((photosOnPage(s.pageID) ?? []) + s.photos, on: s.pageID)
            setImages((imagesOnPage(s.pageID) ?? []) + s.images, on: s.pageID)
            if !s.tables.isEmpty { setTables(tables(s.pageID) + s.tables, on: s.pageID) }
            if let order = s.originalObjectOrder { restoreObjectOrder(order, on: s.pageID) }
            invalidateThumbnails()
        } else {
            // Même chemin que sélectionner puis glisser, avec insertion des diapos encadrées.
            withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .easeInOut(duration: 0.16)) {
                transformSelection(to: preview, dropped: true)
                finalizeSelection()
            }
        }
        directDragPreview = nil
        setObjectDrag(false)
    }

    func selectElement(at point: CGPoint, on page: UUID) {
        finalizeSelection()
        let order = objectOrder(page)
        let height = slide(page)?.pageMinHeight ?? PageMetrics.minHeight
        for id in order.reversed() {
            if let photo = pagePhotos[page]?.first(where: { $0.id == id && $0.frame.contains(point) }) {
                if let list = photosOnPage(page) { setPhotos(list.filter { $0.id != id }, on: page) }
                startSelection(Selection(pageID: page, strokes: [], boxes: [], images: [], photos: [photo],
                                         originalObjectOrder: order, bounds: .zero))
                return
            }
            if let image = pageImages[page]?.first(where: { $0.id == id && $0.frame.contains(point) }) {
                if let list = imagesOnPage(page) { setImages(list.filter { $0.id != id }, on: page) }
                startSelection(Selection(pageID: page, strokes: [], boxes: [], images: [image],
                                         originalObjectOrder: order, bounds: .zero))
                return
            }
            if let table = tables(page).first(where: { $0.id == id && $0.frame.contains(point) }) {
                guard tool != .text else { return }  // ABC : édition des cellules, pas déplacement.
                setTables(tables(page).filter { $0.id != id }, on: page)
                startSelection(Selection(pageID: page, strokes: [], boxes: [], images: [], tables: [table],
                                         originalObjectOrder: order, bounds: .zero))
                return
            }
            if let box = textBoxes[page]?.first(where: { $0.id == id && ($0.lectureNoteLayout?.contains(point) ?? Self.frame(of: $0, pageHeight: height).contains(point)) }) {
                if box.lectureNoteLayout != nil {
                    tool = .text
                    selectedBoxID = box.id
                    focusBoxID = box.id
                    return
                }
                if let list = boxesOnPage(page) { setBoxes(list.filter { $0.id != id }, on: page) }
                startSelection(Selection(pageID: page, strokes: [], boxes: [box], images: [],
                                         originalObjectOrder: order, bounds: .zero))
                return
            }
        }
    }

    /// RG-173 : sélectionne une zone de texte précise (mode objet : déplacer, redimensionner, A− / A+).
    func selectBox(_ id: UUID, on page: UUID) {
        finalizeSelection()
        guard let box = textBoxes[page]?.first(where: { $0.id == id }), box.lectureNoteLayout == nil else { return }
        let order = objectOrder(page)
        if let list = boxesOnPage(page) { setBoxes(list.filter { $0.id != id }, on: page) }
        startSelection(Selection(pageID: page, strokes: [], boxes: [box], images: [],
                                 originalObjectOrder: order, bounds: .zero))
    }

    /// Mode objet : une image, une diapo, un tableau ou un texte touché est sélectionné SANS changer d'outil
    /// (rien à voir avec le lasso) ; il se manipule, puis on retrouve son outil en touchant ailleurs.
    var objectMode: Bool { selection != nil && tool != .lasso }

    /// Pivote la sélection autour de son centre (radians). Tout se pivote : encre, images, diapos, textes, tableaux.
}
