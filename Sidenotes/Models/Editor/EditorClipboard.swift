import SwiftUI
import PencilKit
import UniformTypeIdentifiers
import Observation

extension NotebookEditorModel {
    // MARK: Copier / couper / coller

    static var pasteTypes: [UTType] { [UTType(exportedAs: clipType), .image, .plainText] }

    /// Copie la sélection : pour Sidenotes (tout le contenu), et pour les autres apps (image + texte).
    func copySelection() { _ = copySelectionToPasteboard() }

    /// Le couper-coller ne supprime la sélection qu'après une copie complète.
    private func copySelectionToPasteboard() -> Bool {
        guard let sel = selection else { return false }
        var clip = ClipPayload(bounds: sel.bounds)
        if !sel.strokes.isEmpty { clip.drawing = PKDrawing(strokes: sel.strokes).dataRepresentation() }
        clip.boxes = sel.boxes
        clip.images = sel.images
        clip.photos = sel.photos
        if clip.photos.contains(where: { $0.retainedMediaIDs.count > 1 || $0.captureComposite == true }) { clip.version = 2 }
        clip.tables = sel.tables
        let p = store.paths
        let encoded: Data
        do {
            for img in sel.images {
                clip.files["\(img.id.uuidString)-img"] = try SyncIO.readRequiredMedia(at: store.pageImageURL(docID, img.id))
            }
            for ph in sel.photos {
                for media in ph.retainedMediaIDs {
                    clip.files["\(media.uuidString)-photo"] = try SyncIO.readRequiredMedia(at: p.photoCropped(docID, media))
                    clip.files["\(media.uuidString)-photo-original"] = try SyncIO.readRequiredMedia(at: p.photoOriginal(docID, media))
                }
            }
            try clip.validateMedia()
            encoded = try JSONEncoder().encode(clip)
        } catch {
            toast = "Copie impossible : un média est indisponible. Réessaie après synchronisation."
            return false
        }
        var item: [String: Any] = [Self.clipType: encoded]
        if let png = selectionPNG(sel) { item[UTType.png.identifier] = png }
        let texts = sel.boxes.map(\.plainText) + sel.photos.map(\.displayedText)
            + sel.tables.map { $0.cells.map { $0.joined(separator: "\t") }.joined(separator: "\n") }
        let text = texts.filter { !$0.isEmpty }.joined(separator: "\n\n")
        if !text.isEmpty { item[UTType.utf8PlainText.identifier] = text }
        UIPasteboard.general.setItems([item], options: [:])
        toast = "Copié"
        return true
    }

    func cutSelection() {
        guard !inkReadBlocked, !store.newerFormat.contains(docID),
              selection != nil, copySelectionToPasteboard() else { return }
        deleteSelection()
        toast = "Coupé"
    }

    /// Le bouton système livre uniquement les objets explicitement autorisés par le toucher.
    /// Les chargements asynchrones ne bloquent pas le fil UI pendant le transfert inter-apps.
    func paste(providers: [NSItemProvider], on requestedPage: UUID? = nil, at point: CGPoint? = nil) {
        guard let page = requestedPage ?? currentPageID, slide(page) != nil else {
            toast = "Ouvre une page pour coller"
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            for provider in providers {
                if provider.hasItemConformingToTypeIdentifier(Self.clipType) {
                    let data: Data? = await withCheckedContinuation { continuation in
                        provider.loadDataRepresentation(forTypeIdentifier: Self.clipType) { data, _ in
                            continuation.resume(returning: data)
                        }
                    }
                    if let data, let clip = try? JSONDecoder().decode(ClipPayload.self, from: data) {
                        self.insertPasted(clip: clip, on: page, at: point)
                        return
                    }
                }
            }
            for provider in providers where provider.canLoadObject(ofClass: UIImage.self) {
                let image: UIImage? = await withCheckedContinuation { continuation in
                    provider.loadObject(ofClass: UIImage.self) { image, _ in
                        continuation.resume(returning: image as? UIImage)
                    }
                }
                if let image { self.insertPasted(image: image, on: page, at: point); return }
            }
            for provider in providers {
                if provider.canLoadObject(ofClass: NSString.self) {
                    let text: String? = await withCheckedContinuation { continuation in
                        provider.loadObject(ofClass: NSString.self) { text, _ in
                            continuation.resume(returning: (text as? NSString).map { $0 as String })
                        }
                    }
                    if let text, !text.isEmpty { self.insertPasted(text: text, on: page, at: point); return }
                }
                // Certains fournisseurs exposent le texte comme données UTF-8 plutôt que NSString.
                for type in [UTType.utf8PlainText, UTType.plainText] where provider.hasItemConformingToTypeIdentifier(type.identifier) {
                    let data: Data? = await withCheckedContinuation { continuation in
                        provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, _ in
                            continuation.resume(returning: data)
                        }
                    }
                    if let data, let text = String(data: data, encoding: .utf8), !text.isEmpty {
                        self.insertPasted(text: text, on: page, at: point)
                        return
                    }
                }
            }
            self.toast = "Rien à coller"
        }
    }

    /// Menu contextuel existant : lecture seulement après un geste explicite.
    func paste(on requestedPage: UUID? = nil, at point: CGPoint? = nil) {
        guard let page = requestedPage ?? currentPageID, slide(page) != nil else { toast = "Ouvre une page pour coller"; return }
        let pb = UIPasteboard.general
        if let data = pb.data(forPasteboardType: Self.clipType), let clip = try? JSONDecoder().decode(ClipPayload.self, from: data) {
            insertPasted(clip: clip, on: page, at: point)
        } else if let image = pb.image {
            insertPasted(image: image, on: page, at: point)
        } else if let text = pb.string, !text.isEmpty {
            insertPasted(text: text, on: page, at: point)
        } else { toast = "Rien à coller" }
    }

    private func insertPasted(clip: ClipPayload? = nil, image: UIImage? = nil, text: String? = nil,
                              on page: UUID, at point: CGPoint?) {
        guard !inkReadBlocked, !store.newerFormat.contains(docID),
              let slide = slide(page) else { toast = "La page n'est plus disponible"; return }
        let pageSize = CGSize(width: slide.pageWidth, height: slide.pageMinHeight)
        let center = point ?? CGPoint(x: pageSize.width / 2, y: pageSize.height / 2)
        if let clip {
            pasteClip(clip, on: page, pageSize: pageSize, at: point)
        } else if let image {
            let id = UUID()
            do { try store.writePageImage(image, id: id, in: docID) }
            catch {
                toast = "Image non collée : écriture impossible. Réessaie."
                return
            }
            finalizeSelection()
            let aspect = image.size.width / max(image.size.height, 1)
            let w = min(pageSize.width - 2 * PageMetrics.margin, 360)
            let img = PageImage(id: id, center: center, width: w, aspect: aspect)
            startSelection(Selection(pageID: page, strokes: [], boxes: [], images: [img], bounds: .zero))
            commit()
            toast = "Image collée"
        } else if let text, !text.isEmpty {
            finalizeSelection()
            let full = pageSize.width - 2 * PageMetrics.margin
            var box = TextBox(text: text, center: center, width: text.count > 280 ? full - 12 : min(360, full), fontSize: 13)
            box.autoFit = true
            Self.place(&box, top: point?.y ?? PageMetrics.margin, midX: center.x)
            startSelection(Selection(pageID: page, strokes: [], boxes: [box], images: [], bounds: .zero))
            commit()
            toast = "Texte collé"
        }
    }

    private func pasteClip(_ clip: ClipPayload, on page: UUID, pageSize: CGSize, at point: CGPoint? = nil) {
        // Même page et encore visible à sa place : décalé (comme « Dupliquer ») ; sinon au centre de la page.
        let inPage = CGRect(origin: .zero, size: pageSize).contains(clip.bounds)
        let target: CGRect
        if let point { target = CGRect(origin: point, size: clip.bounds.size) }
        else if inPage { target = clip.bounds.offsetBy(dx: 24, dy: 24) }
        else { target = CGRect(x: (pageSize.width - clip.bounds.width) / 2, y: (pageSize.height - clip.bounds.height) / 2,
                               width: clip.bounds.width, height: clip.bounds.height) }
        let dx = target.minX - clip.bounds.minX, dy = target.minY - clip.bounds.minY
        let shift = CGAffineTransform(translationX: dx, y: dy)
        var strokes: [PKStroke] = []
        do {
            guard [1, 2].contains(clip.version) else { throw CocoaError(.fileReadUnsupportedScheme) }
            try clip.validateMedia()
            if let data = clip.drawing {
                let d = try SyncIO.verifiedDrawing(data, expectedHash: "")
                strokes = d.strokes.map { var c = $0; c.transform = $0.transform.concatenating(shift); return c }
            }
        } catch {
            toast = "Collage impossible : contenu incomplet ou illisible."
            return
        }
        let boxes = clip.boxes.map { b -> TextBox in
            var c = b; c.id = UUID(); c.sourcePhoto = nil
            c.center = CGPoint(x: b.center.x + dx, y: b.center.y + dy); return c
        }
        let images: [PageImage]
        let photos: [SlidePhoto]
        do {
            images = try clip.images.map { img in
                let data = try SyncIO.requireMedia(clip.files["\(img.id.uuidString)-img"])
                var c = img; c.id = UUID()
                try SyncIO.writeMedia(data, to: store.pageImageURL(docID, c.id))
                c.center = CGPoint(x: img.center.x + dx, y: img.center.y + dy); return c
            }
            photos = try clip.photos.map { ph in
                var c = try ph.duplicatingMedia { old, new in
                    let original = try SyncIO.requireMedia(clip.files["\(old.uuidString)-photo-original"])
                    let cropped = try SyncIO.requireMedia(clip.files["\(old.uuidString)-photo"])
                    try writeNewPhoto(original, cropped: cropped, id: new)
                }
                c.slot = nil
                c.origin = CGPoint(x: ph.origin.x + dx, y: ph.origin.y + dy); return c
            }
        } catch {
            toast = "Collage impossible : aucun objet ajouté. Réessaie."
            return
        }
        let tables = clip.tables.map { t -> PageTable in
            var c = t; c.id = UUID(); c.origin = CGPoint(x: t.origin.x + dx, y: t.origin.y + dy); return c
        }
        guard !strokes.isEmpty || !boxes.isEmpty || !images.isEmpty || !photos.isEmpty || !tables.isEmpty else {
            toast = "Rien à coller"; return
        }
        finalizeSelection()
        startSelection(Selection(pageID: page, strokes: strokes, boxes: boxes, images: images, photos: photos, tables: tables, bounds: .zero))
        commit()
        toast = "Collé · glisse pour placer"
    }

    func insertLink(_ address: String, title: String, on page: UUID, at point: CGPoint) {
        guard slide(page) != nil else { return }
        let raw = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidate = raw.contains("://") ? raw : "https://" + raw
        guard let url = URL(string: candidate), let scheme = url.scheme?.lowercased(),
              ["https", "http"].contains(scheme), let host = url.host, !host.isEmpty else {
            toast = "Adresse de lien invalide"; return
        }
        finalizeSelection()
        let label = title.trimmingCharacters(in: .whitespacesAndNewlines)
        var box = TextBox(text: label.isEmpty ? url.absoluteString : label, center: point,
                          width: 240, fontSize: 14, colorHex: "#295DC4")
        box.linkURL = url.absoluteString
        setBoxes((boxesOnPage(page) ?? []) + [box], on: page)
        fitIntoPage(page, only: [box.id])
        commit()
        toast = "Lien ajouté · sélectionne-le pour l'ouvrir"
    }

    func deleteSelection() {
        guard selection != nil else { return }
        selection = nil
        invalidateThumbnails()
        commit()
    }

    /// Repose la sélection sur la page.
    func finalizeSelection(commitHistory: Bool = true) {
        guard let sel = selection else { return }
        selection = nil
        setObjectDrag(false)
        if let pi = indexOfPage(sel.pageID) {
            if !sel.strokes.isEmpty {
                var drawing = self.drawing(on: sel.pageID) ?? PKDrawing()
                drawing.strokes.append(contentsOf: sel.strokes)
                setDrawing(drawing, on: sel.pageID)
            }
            setBoxes((boxesOnPage(sel.pageID) ?? []) + sel.boxes, on: sel.pageID)
            setImages((imagesOnPage(sel.pageID) ?? []) + sel.images, on: sel.pageID)
            var photos = sel.photos
            if photos.count == 1, let source = sel.lectureSourcePage, photos[0].slot != nil {
                if insertFramedPhoto(photos[0], from: source, toward: sel.pageID) { photos = [] }
            }
            // Les sélections mixtes, copies et photos libérées ne doivent jamais écraser un cadre.
            snapToSlots(&photos, page: sel.pageID, source: sel.lectureSourcePage)
            setPhotos((photosOnPage(sel.pageID) ?? []) + photos, on: sel.pageID)
            if !sel.tables.isEmpty { setTables(tables(sel.pageID) + sel.tables, on: sel.pageID) }
            if let order = sel.originalObjectOrder { restoreObjectOrder(order, on: sel.pageID) }
            // Page de taille fixe : ce qui a été agrandi (texte d'une photo compris) reste dans la page.
            // RG-173 : une zone de texte reste où on l'a vue sélectionnée (pas de saut au toucher suivant).
            let ids = sel.boxes.map { $0.id } + sel.photos.map { $0.id } + sel.images.map { $0.id } + sel.tables.map { $0.id }
            if !ids.isEmpty { fitIntoPage(sel.pageID, only: Set(ids), keepFontSize: false) }
        }
        drawingRevision += 1
        invalidateThumbnails()
        if commitHistory { commit() }
    }

}
