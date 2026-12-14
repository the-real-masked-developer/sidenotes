import SwiftUI
import PencilKit
import UniformTypeIdentifiers
import Observation
import ImageIO

extension NotebookEditorModel {
    // MARK: Mode cours : pages à cadres

    var lectureNoteAppearance: LectureNoteAppearance {
        get { document?.lectureNoteAppearance ?? LectureTemplate.legacyNoteAppearance }
        set {
            saveNow()
            store.setLectureNoteAppearance(newValue, for: docID)
            mediaCache.clearPreviews()
            invalidateThumbnails()
        }
    }

    func noteRegion(at point: CGPoint, on page: UUID) -> Int? {
        slide(page)?.lecture?.noteRegions.firstIndex { $0.contains(point) }
    }

    func noteOverride(on page: UUID, region: Int) -> LectureNoteOverride? {
        slide(page)?.lectureNoteOverrides?[region]
    }

    func setNoteOverride(_ value: LectureNoteOverride?, on page: UUID, region: Int) {
        saveNow()
        store.setLectureNoteOverride(value, region: region, page: page, in: docID)
        mediaCache.clearPreviews()
        invalidateThumbnails()
    }

    /// Modèle des pages à cadres de ce carnet (nil : ancien mode cours, photos libres).
    var lectureTemplate: LectureTemplate? {
        get { document?.lectureTemplate }
        set { store.setLectureTemplate(newValue, for: docID) }
    }

    /// Convertit la page affichée uniquement, après persistance des notes ; les anciennes pages de cours restent intactes.
    @discardableResult
    func stopLectureAtCurrentPage() -> Bool {
        guard reservedSlots.isEmpty else { toast = "Une photo est en cours de traitement. Réessaie après son insertion."; return false }
        let page = currentPageID
        finalizeSelection()
        flushPendingRichEdit?()
        saveNow()
        guard !store.hasPendingWrites(for: docID) else { toast = "Enregistrement en attente : réessaie après la sauvegarde."; return false }
        guard store.stopLecture(at: page, in: docID) else { return false }
        // Mettre les brouillons locaux en accord avant reload pour ne pas restaurer des cadres anciens.
        if let page, let updated = slide(page) { pagePhotos[page] = updated.photos }
        reload()
        if let page, let i = indexOfPage(page) { scrollTo(i) }
        toast = store.hasPendingWrites(for: docID) ? "Mode cours arrêté · enregistrement à réessayer" : "Mode cours arrêté · les autres pages de cours sont conservées"
        return true
    }

    private func filledSlots(_ page: UUID) -> Set<Int> {
        var filled = Set((pagePhotos[page] ?? slide(page)?.photos ?? []).compactMap(\.slot))
        if let sel = selection, (sel.lectureSourcePage ?? sel.pageID) == page {
            filled.formUnion(sel.photos.compactMap(\.slot))
        }
        return filled.union(reservedSlots[page] ?? [])
    }

    var lecturePaper: PaperStyle {
        let p = PaperStyle(rawValue: document?.defaultPaper ?? "") ?? .defaultStyle
        return p == .keyboard ? .lined : p
    }

    /// Pages vues par le placement des diapos (cadres remplis, réservés ou dans la sélection).
    private var lectureSlotPages: [LectureGrid.PageSlots] {
        let template = lectureTemplate
        return pageIDs.map { page in
            guard let lt = slide(page)?.lecture else { return LectureGrid.PageSlots(count: nil) }
            return LectureGrid.PageSlots(count: lt.count, filled: filledSlots(page), current: lt == template)
        }
    }

    /// Cadre de la prochaine diapo (RG-157) : à la suite de la dernière diapo du carnet, même si
    /// des pages à cadres ont été ajoutées plus loin ; page pleine → page à cadres suivante, sinon
    /// nouvelle page après la dernière page à cadres. `target` : page visée (photo demandée par le Mac).
    func reserveLectureSlot(preferring target: UUID? = nil) -> (page: UUID, slot: Int)? {
        guard let template = lectureTemplate else { return nil }
        let preferred = target.flatMap { indexOfPage($0) }
        let after: UUID?
        switch LectureGrid.placement(pages: lectureSlotPages, preferred: preferred) {
        case .slot(let index, let slot):
            let page = pageIDs[index]
            captureState.reserve(page: page, slot: slot)
            return (page, slot)
        case .newPage(let index):
            after = index.map { pageIDs[$0] } ?? pageIDs.last
        }
        saveNow()
        guard let page = store.addLecturePage(to: docID, after: after, template: template, paper: lecturePaper) else { return nil }
        reload()
        captureState.reserve(page: page, slot: 0)
        return (page, 0)
    }

    func releaseSlot(_ slot: Int, on page: UUID) {
        captureState.release(page: page, slot: slot)
    }

    /// Le cadre fixe la géométrie ; l'image est ajustée à l'intérieur sans déformation.
    func fitPhoto(_ photo: inout SlidePhoto, slot: Int, page: UUID) {
        guard let lt = slide(page)?.lecture else { return }
        let frames = lt.frames
        guard frames.slots.indices.contains(slot) else { return }
        photo.slot = slot
        photo.alignInLectureFrame(frames.slots[slot])
        photo.showText = false
        photo.showNotes = false
    }

    /// Nouvelle diapo dans le cadre réservé : fichiers écrits, photo posée, texte lu ensuite (pour l'IA et la recherche).
    @discardableResult
    func placeInSlot(_ reserved: (page: UUID, slot: Int), data: Data, cropped: UIImage, quad: Quad, enhance: Bool,
                             afterPlaced: (() -> Void)? = nil, onInserted: ((UUID?) -> Void)? = nil,
                             directPhoto: DirectCapturePhoto? = nil, captureID: UUID? = nil,
                              captureWarning: String? = nil) async -> Bool {
        let id = directPhoto?.id ?? captureID ?? UUID()
        do {
            guard let template = slide(reserved.page)?.lecture,
                  template.frames.slots.indices.contains(reserved.slot),
                  reservedSlots[reserved.page]?.contains(reserved.slot) == true,
                  !(pagePhotos[reserved.page] ?? []).contains(where: { $0.slot == reserved.slot })
            else { throw CocoaError(.fileWriteUnknown) }
            try await writeNewPhotoOffMain(data, cropped: cropped.jpegData(compressionQuality: 0.9), id: id)
            if directPhoto != nil {
                guard await waitForDirectCaptureIdle(), lectureTemplate != nil else { throw CocoaError(.userCancelled) }
            }
            guard slide(reserved.page)?.lecture == template,
                  reservedSlots[reserved.page]?.contains(reserved.slot) == true,
                  !(pagePhotos[reserved.page] ?? []).contains(where: { $0.slot == reserved.slot }),
                  !(selection?.pageID == reserved.page && selection?.photos.contains(where: { $0.slot == reserved.slot }) == true)
            else { throw CocoaError(.fileWriteUnknown) }
        } catch {
            releaseSlot(reserved.slot, on: reserved.page)
            toast = "Photo non enregistrée : " + error.localizedDescription
            onInserted?(nil)
            return false
        }
        let aspect = max(cropped.size.width / max(cropped.size.height, 1), 0.25)
        var photo = SlidePhoto(id: id, origin: .zero, width: 100, aspect: aspect, quad: quad, detectedQuad: quad, enhance: enhance)
        photo.captureWarning = directPhoto?.revision != nil ? "Vue complémentaire : révision non appliquée au cadre initial." : (directPhoto?.captureWarning ?? captureWarning)
        if let warning = photo.captureWarning { toast = warning }
        fitPhoto(&photo, slot: reserved.slot, page: reserved.page)
        releaseSlot(reserved.slot, on: reserved.page)
        pagePhotos[reserved.page, default: []].append(photo)
        pendingOCR.insert(id)
        commit()
        relayout()
        if let directPhoto {
            // Le réseau n'impose jamais de déplacement de la page affichée.
            // La photo est confirmée uniquement après la persistance du modèle.
            let saved = await confirmDirectPhotoPersistence(directPhoto)
            Task { [weak self] in
                guard let self else { return }
                await self.recognizeText(of: id, image: cropped)
                self.scheduleSave()
            }
            return saved
        }
        if let i = indexOfPage(reserved.page) { scrollTo(i) }
        saveNow()                                          // l'autre appareil la reçoit au plus vite
        afterPlaced?()
        onInserted?(id)
        await recognizeText(of: id, image: cropped)
        saveNow()
        return true
    }

    /// Une photo distante n'interrompt pas un geste Pencil/lasso/tableau.
    /// Si le carnet reste occupé, l'émetteur garde la photo et réessaie.
    func waitForDirectCaptureIdle() async -> Bool {
        let until = ProcessInfo.processInfo.systemUptime + 12
        while !Task.isCancelled {
            guard !inkReadBlocked, !store.newerFormat.contains(docID),
                  let doc = document, doc.deletedAt == nil, lectureTemplate != nil,
                  DirectCaptureService.shared.receiverDoc == docID else { return false }
            if inkGestureActive?() != true && !objectDragging && selection == nil && activeTextView?.isFirstResponder != true {
                return true
            }
            if ProcessInfo.processInfo.systemUptime >= until { return false }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return false
    }

    private func confirmDirectPhotoPersistence(_ photo: DirectCapturePhoto) async -> Bool {
        guard await waitForDirectCaptureIdle() else { return false }
        let saved = await saveNowOffMain()
        return saved && !store.hasPendingWrites(for: docID) &&
            document?.slides.contains(where: { $0.photos.contains(where: { $0.id == photo.id }) }) == true
    }

    /// UUID réseau = UUID de la photo : une retransmission après interruption
    /// entre écriture et ACK ne peut pas créer un deuxième cadre.
    func receiveDirectLecturePhoto(_ photo: DirectCapturePhoto) async -> Bool {
        guard photo.notebook == docID, await waitForDirectCaptureIdle() else { return false }
        if let revision = photo.revision {
            let result = await applyCourseMediaRevision(data: photo.data, packetID: photo.id, revision: revision,
                                                        chosen: photo.chosen, warning: photo.captureWarning,
                                                        autoCrop: photo.autoCrop, remote: true)
            if result == .applied { return true }
            if result == .retry { return false }
            // Identité/recadrage incertains ou modification manuelle : garder
            // le nouveau cliché séparé plutôt que détruire une information.
        }
        if document?.slides.contains(where: { $0.photos.contains(where: { $0.id == photo.id }) }) == true ||
            pageIDs.contains(where: { pagePhotos[$0]?.contains(where: { $0.id == photo.id }) == true }) {
            // Refuser une collision d'UUID avec un original différent.
            let original = store.paths.photoOriginal(docID, photo.id)
            guard let digest = try? await StorageIOWorker.perform({ ShareCrypto.sha256(try Data(contentsOf: original)) }),
                  ShareCrypto.same(digest, photo.digest) else { return false }
            return await confirmDirectPhotoPersistence(photo)
        }
        // Borner les dimensions avant décodage (les photos iPhone jusqu'à 48 MP restent admissibles).
        let bounded = await Task.detached(priority: .utility) {
            guard let source = CGImageSourceCreateWithData(photo.data as CFData, nil),
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
                  let height = properties[kCGImagePropertyPixelHeight] as? NSNumber else { return false }
            let w = width.doubleValue, h = height.doubleValue
            return w > 0 && h > 0 && w <= 12000 && h <= 12000 && w * h <= 64_000_000
        }.value
        guard bounded else { toast = "Photo distante illisible ou trop grande"; return false }
        let enhance = SettingsKeys.enhanceByDefault
        guard let result = await EditorCaptureController.prepare(data: photo.data, chosen: photo.autoCrop ? photo.chosen : .full,
                                                                  autoCrop: photo.autoCrop, enhance: enhance, thorough: true),
              await waitForDirectCaptureIdle(), let reserved = reserveLectureSlot() else { return false }
        return await placeInSlot(reserved, data: photo.data, cropped: result.1, quad: result.0,
                                 enhance: enhance, directPhoto: photo)
    }

    /// Photos validées dans la galerie : insertion strictement dans l'ordre, une à la fois.
    func insertQueuedLecturePhoto(_ url: URL) async -> Bool {
        guard lectureTemplate != nil else { return false }
        let enhance = SettingsKeys.enhanceByDefault
        let result = await Task.detached(priority: .userInitiated) { () -> (Data, Quad, UIImage)? in
            guard let data = try? Data(contentsOf: url), let cg = ImageProcessor.uprightImage(from: data) else { return nil }
            let quad = QuadDetector.detect(in: cg) ?? .full
            guard let image = ImageProcessor.crop(cg, quad: quad, enhance: enhance) else { return nil }
            return (data, quad, image)
        }.value
        guard let result, let reserved = reserveLectureSlot() else { return false }
        return await placeInSlot(reserved, data: result.0, cropped: result.2, quad: result.1, enhance: enhance)
    }

    /// Retire uniquement la photo identifiée (les notes libres, les autres diapos et l’encre restent).
    func removeCapturedLecturePhoto(_ id: UUID) {
        finalizeSelection()
        guard let page = pageIDs.first(where: { pagePhotos[$0]?.contains(where: { $0.id == id }) == true }) else { return }
        pagePhotos[page]?.removeAll { $0.id == id }
        pendingOCR.remove(id)
        if companionPhoto == id { companionPhoto = nil }
        commit(); relayout(); saveNow()
    }

    private func lectureSlots() -> [LectureSlotAddress] {
        pageIDs.flatMap { page in
            (0..<(slide(page)?.lecture?.count ?? 0)).map { LectureSlotAddress(page: page, slot: $0) }
        }
    }

    /// Une diapo unique est insérée dans la suite des cadres, et non échangée.
    /// Les autres objets des pages (notes, texte, encre) ne sont jamais modifiés.
    /// L'intervalle est préparé intégralement avant la moindre mutation.
    @discardableResult
    func insertFramedPhoto(_ photo: SlidePhoto, from source: UUID, toward destination: UUID) -> Bool {
        guard let oldSlot = photo.slot else { return false }
        let addresses = lectureSlots()
        let old = LectureSlotAddress(page: source, slot: oldSlot)
        guard let from = addresses.firstIndex(of: old) else { return false }
        let center = CGPoint(x: photo.origin.x + photo.width / 2, y: photo.origin.y + photo.imageHeight / 2)
        let target = slide(destination)?.lecture.flatMap { LectureGrid.slot(at: center, in: $0.frames) }
            .map { LectureSlotAddress(page: destination, slot: $0) } ?? old
        guard let to = addresses.firstIndex(of: target) else { return false }

        func restoreSource() -> Bool {
            guard reservedSlots[source]?.contains(oldSlot) != true,
                  !(pagePhotos[source] ?? []).contains(where: { $0.slot == oldSlot }) else { return false }
            var restored = photo
            fitPhoto(&restored, slot: oldSlot, page: source)
            pagePhotos[source, default: []].append(restored)
            return true
        }
        let lo = min(from, to), hi = max(from, to)
        let range = Array(addresses[lo...hi])
        var photos: [SlidePhoto?] = []
        for address in range {
            // Les prises de vue asynchrones gardent leur réservation.
            if reservedSlots[address.page]?.contains(address.slot) == true {
                toast = "Une photo est en cours de traitement · diapo remise dans son cadre"
                return restoreSource()
            }
            let matches = (pagePhotos[address.page] ?? []).filter { $0.slot == address.slot }
            guard matches.count <= 1, address != old || matches.isEmpty else {
                // Ancien carnet incohérent : ne jamais écraser les photos existantes.
                toast = "Cadre déjà occupé · diapo conservée"
                return restoreSource()
            }
            photos.append(address == old ? photo : matches.first)
        }
        guard let moved = LectureSlotInsertion.moving(photos, from: from - lo, to: to - lo) else { return restoreSource() }
        // Les photos déplacées entre pages gardent leur ID et leurs fichiers.
        let originalPages = Dictionary(photos.enumerated().compactMap { i, value in value.map { ($0.id, range[i].page) } },
                                       uniquingKeysWith: { first, _ in first })
        let affected = Set(photos.compactMap { $0?.id })
        for page in Set(range.map(\.page)) {
            pagePhotos[page]?.removeAll { affected.contains($0.id) }
        }
        for (address, value) in zip(range, moved) {
            guard var item = value else { continue }
            if originalPages[item.id] != address.page { item.layerOrder = nil }
            fitPhoto(&item, slot: address.slot, page: address.page)
            pagePhotos[address.page, default: []].append(item)
        }
        return true
    }

    /// RG-162 : une photo libre (collée, sortie d'un cadre) ou une image,
    /// lâchée au centre d'un cadre libre, y entre. L'image devient une diapo
    /// (texte lu) ; son fichier reste disponible pour Annuler.
    func insertDroppedSelectionIntoFrame() -> Bool {
        guard let s = selection, s.strokes.isEmpty, s.boxes.isEmpty, s.tables.isEmpty,
              s.photos.count + s.images.count == 1, let lt = slide(s.pageID)?.lecture else { return false }
        let filled = filledSlots(s.pageID)
        if var photo = s.photos.first {
            let center = CGPoint(x: photo.origin.x + photo.width / 2, y: photo.origin.y + photo.imageHeight / 2)
            guard photo.slot == nil,
                  let slot = LectureGrid.centralFreeSlot(at: center, in: lt.frames, filled: filled) else { return false }
            fitPhoto(&photo, slot: slot, page: s.pageID)
            var next = s
            next.photos = [photo]
            // Même chemin qu'une diapo encadrée lâchée sur sa page.
            next.lectureSourcePage = s.pageID
            selection = next
            finalizeSelection()
            relayout()
            toast = "Diapo placée dans le cadre"
            return true
        }
        guard let image = s.images.first, (image.rotation ?? 0) == 0,
              let slot = LectureGrid.centralFreeSlot(at: image.center, in: lt.frames, filled: filled),
              convertSelectedImageToSlide(slot: slot) else { return false }
        toast = "Image placée dans le cadre · lecture du texte"
        return true
    }

    /// Cadre visé pendant le glissé d'un objet libre (aperçu de l'insertion).
    func freeDropFrame(center: CGPoint, on page: UUID) -> CGRect? {
        guard let frames = slide(page)?.lecture?.frames,
              let slot = LectureGrid.centralFreeSlot(at: center, in: frames, filled: filledSlots(page)) else { return nil }
        return frames.slots[slot]
    }

    /// Sélection mixte : garder les photos visibles sans écraser un cadre.
    func snapToSlots(_ photos: inout [SlidePhoto], page: UUID, source: UUID?) {
        guard let lt = slide(page)?.lecture else {
            for i in photos.indices { photos[i].slot = nil }
            return
        }
        var taken = filledSlots(page)
        for k in photos.indices {
            guard let from = photos[k].slot else { continue }
            // Une sélection mixte déplacée entre pages reste libre : pas de collision de cadres.
            guard source == page else { photos[k].slot = nil; continue }
            let center = CGPoint(x: photos[k].origin.x + photos[k].width / 2, y: photos[k].origin.y + photos[k].imageHeight / 2)
            let proposed = LectureGrid.slot(at: center, in: lt.frames) ?? from
            let slot = !taken.contains(proposed) ? proposed : from
            if lt.frames.slots.indices.contains(slot), !taken.contains(slot) {
                fitPhoto(&photos[k], slot: slot, page: page)
                taken.insert(slot)
            } else {
                photos[k].slot = nil
            }
        }
    }

    /// « Sortir du cadre » : la diapo devient une photo libre (déplaçable, redimensionnable), décalée pour le montrer.
    func releaseFromSlot(_ id: UUID) {
        updatePhoto(id) { p in
            p.slot = nil
            p.origin = CGPoint(x: p.origin.x + 16, y: p.origin.y + 16)
        }
        commit()
        relayout()
        toast = "Diapo sortie de son cadre"
    }

    /// « Mettre dans un cadre » : photo libre d'une page à cadres → premier cadre libre de la page.
    func putInSlot(_ id: UUID) {
        guard let page = pageID(ofPhoto: id), let lt = slide(page)?.lecture else { return }
        let filled = filledSlots(page)
        guard let slot = (0..<lt.count).first(where: { !filled.contains($0) }) else { toast = "Tous les cadres de la page sont pris"; return }
        updatePhoto(id) { fitPhoto(&$0, slot: slot, page: page) }
        commit()
        relayout()
    }

    /// « Commencer le cours » : une page à cadres prête (cadres vides, « Diapo suivante »), affichée.
    func prepareLecturePage() {
        guard let template = lectureTemplate else { return }
        // RG-157 : la page affichée est celle où ira la prochaine diapo.
        if case .slot(let index, _) = LectureGrid.placement(pages: lectureSlotPages) {
            scrollTo(index)
            return
        }
        saveNow()
        guard let page = store.addLecturePage(to: docID, after: pageIDs.last, template: template, paper: lecturePaper) else { return }
        reload()
        if let i = indexOfPage(page) { scrollTo(i) }
    }

    #if DEBUG
    /// Tests de l'interface (simulateur sans caméra) : diapos d'exemple envoyées comme par la caméra du cours.
    func insertSampleSlides(_ n: Int) {
        let titles = ["La membrane plasmique", "Transport passif", "Pompe Na+/K+", "Endocytose"]
        for i in 0..<n {
            let size = CGSize(width: 1600, height: 900)
            let img = UIGraphicsImageRenderer(size: size).image { ctx in
                UIColor(red: 0.24, green: 0.2, blue: 0.38, alpha: 1).setFill()
                ctx.fill(CGRect(origin: .zero, size: size))
                NSAttributedString(string: titles[i % titles.count],
                                   attributes: [.font: UIFont.boldSystemFont(ofSize: 92), .foregroundColor: UIColor.white])
                    .draw(at: CGPoint(x: 100, y: 110))
                for j in 0..<3 {
                    NSAttributedString(string: "• Point \(j + 1) de la diapo \(i + 1)",
                                       attributes: [.font: UIFont.systemFont(ofSize: 62), .foregroundColor: UIColor(white: 0.92, alpha: 1)])
                        .draw(at: CGPoint(x: 120, y: 330 + CGFloat(j) * 120))
                }
            }
            if let data = img.jpegData(compressionQuality: 0.9) { addLectureSlide(data, autoCrop: false) }
        }
    }
    #endif

    /// La photo est sur une page à cadres (pour proposer « Mettre dans un cadre »).
    func isOnLecturePage(_ photoID: UUID) -> Bool {
        pageID(ofPhoto: photoID).flatMap { slide($0)?.lecture } != nil
    }

}
