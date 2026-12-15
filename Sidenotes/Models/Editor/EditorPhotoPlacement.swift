import SwiftUI
import PencilKit
import UniformTypeIdentifiers
import Observation

extension NotebookEditorModel {
    // MARK: Compagnon (le petit trombone)

    /// Nouvelle diapo : le compagnon la retient et, de temps en temps seulement, propose une action dans une bulle.
    func nudgeCompanion(for id: UUID) {
        captureState.nudge(for: id, photo: photo(id), enabled: CompanionSettings.enabled && CompanionSettings.bubbles,
                           automaticNotes: autoAINotes && ReviewModel.aiAvailable,
                           cooldown: CompanionSettings.bubbleCooldown, now: .now)
    }

    /// Va à la diapo et la sélectionne (cadre, poignées, mini-barre).
    func revealPhoto(_ id: UUID) {
        finalizeSelection()
        guard let page = pagePhotos.first(where: { $0.value.contains { $0.id == id } })?.key,
              let photo = pagePhotos[page]?.first(where: { $0.id == id }) else { return }
        if let i = indexOfPage(page) { scrollTo(i) }
        if let list = photosOnPage(page) { setPhotos(list.filter { $0.id != id }, on: page) }
        startSelection(Selection(pageID: page, strokes: [], boxes: [], images: [], photos: [photo], bounds: .zero))
    }

    /// Image simple sélectionnée → diapo : son texte est lu (et les notes en marge écrites), à la même place.
    /// `slot` (RG-162) : l'image lâchée au centre d'un cadre libre devient la diapo de ce cadre.
    @discardableResult
    func convertSelectedImageToSlide(slot: Int? = nil) -> Bool {
        guard let sel = selection, sel.images.count == 1, sel.photos.isEmpty, sel.strokes.isEmpty, sel.boxes.isEmpty,
              sel.tables.isEmpty else { return false }
        let img = sel.images[0]
        let url = store.pageImageURL(docID, img.id)
        guard let ui = UIImage(contentsOfFile: url.path), let data = ui.jpegData(compressionQuality: 0.9) else { return false }
        let id = UUID()
        do { try writeNewPhoto(data, cropped: data, id: id) }
        catch {
            toast = "Conversion impossible : l’image originale est conservée. Réessaie."
            return false
        }
        var photo = SlidePhoto(id: id, origin: CGPoint(x: img.frame.minX, y: img.frame.minY), width: img.width,
                               aspect: img.aspect, quad: .full, detectedQuad: .full, enhance: false)
        photo.text = ""
        photo.showText = showSlideText
        if let slot { fitPhoto(&photo, slot: slot, page: sel.pageID) }
        selection = nil
        setObjectDrag(false)
        // L'image source reste nécessaire à Annuler et aux anciennes versions synchronisées.
        setPhotos((photosOnPage(sel.pageID) ?? []) + [photo], on: sel.pageID)
        pendingOCR.insert(id)
        drawingRevision += 1
        commit()
        relayout()
        Task { await recognizeText(of: id, image: ui) }
        return true
    }

    /// « here » (défaut) : sur la page affichée ; « flow » : sous le contenu, sinon nouvelle page ; « perPage » : une par page.
    static var placement: String { UserDefaults.standard.string(forKey: layoutKey) ?? "here" }
    static var onePerPage: Bool { placement == "perPage" }

    /// Trouve où poser la photo selon le réglage (page affichée, sous le contenu, ou une par page).
    func place(_ photo: inout SlidePhoto, preferring page: UUID) -> UUID {
        let m = PageMetrics.margin
        photo.origin = CGPoint(x: m, y: m)
        if Self.onePerPage { return placeOnOwnPage(&photo) }
        if Self.placement == "here", let slide = slide(page), !slide.isCover {
            // Sur la page affichée, toujours : sous le contenu s'il reste de la place, sinon en haut (par-dessus,
            // à replacer). La photo s'adapte à la page.
            let pageH = slide.pageMinHeight, pageW = slide.pageWidth
            photo.width = min(photo.width, pageW - 2 * m)
            if photo.frame.height > pageH - 2 * m {
                photo.width = max(120, photo.width * (pageH - 2 * m) / photo.frame.height)
            }
            var bottom: CGFloat = 0
            bottom = max(bottom, (pagePhotos[page] ?? []).map(\.frame.maxY).max() ?? 0)
            bottom = max(bottom, (pageImages[page] ?? []).map(\.frame.maxY).max() ?? 0)
            bottom = max(bottom, (textBoxes[page] ?? []).map { Self.frame(of: $0, pageHeight: pageH).maxY }.max() ?? 0)
            if let ink = inks[page], !ink.strokes.isEmpty { bottom = max(bottom, ink.bounds.maxY) }
            let y = bottom > 0 ? bottom + 24 : m
            photo.origin.y = y + photo.frame.height <= pageH - m ? y : m
            return page
        }
        guard let slide = slide(page), !slide.isCover else { return newPageFor(&photo, after: page) }
        let legacyContent = slide.hasPhoto || !slide.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if legacyContent { return newPageFor(&photo, after: page) }
        var bottom: CGFloat = 0
        bottom = max(bottom, (pagePhotos[page] ?? []).map(\.frame.maxY).max() ?? 0)
        bottom = max(bottom, (pageImages[page] ?? []).map(\.frame.maxY).max() ?? 0)
        bottom = max(bottom, (textBoxes[page] ?? []).map { Self.frame(of: $0).maxY }.max() ?? 0)
        if let ink = inks[page], !ink.strokes.isEmpty { bottom = max(bottom, ink.bounds.maxY) }
        let y = bottom > 0 ? bottom + 24 : m
        if y + photo.frame.height <= PageMetrics.minHeight - m {
            photo.origin.y = y
            return page
        }
        return newPageFor(&photo, after: page)
    }

    /// Une diapo par page, toujours à la suite (fin du carnet), toujours au même endroit : en haut, pleine largeur.
    /// La dernière page est réutilisée si elle est encore vierge.
    /// La photo s'adapte à la page (et pas l'inverse) : pleine largeur pour une diapo en paysage, plus étroite pour
    /// une photo en hauteur, pour que l'image ne dépasse pas la moitié de la page.
    static func fittedPhotoWidth(aspect: CGFloat, pageHeight: CGFloat = PageMetrics.minHeight) -> CGFloat {
        let maxImageHeight = (pageHeight - 2 * PageMetrics.margin) * 0.5
        return min(SlidePhoto.baseWidth, max(maxImageHeight * max(aspect, 0.25), 120))
    }

    private func placeOnOwnPage(_ photo: inout SlidePhoto) -> UUID {
        photo.origin = CGPoint(x: PageMetrics.margin, y: PageMetrics.margin)
        photo.width = Self.fittedPhotoWidth(aspect: photo.aspect)
        guard let last = pageIDs.last else { return newPageFor(&photo, after: UUID()) }
        if isBlank(last) { return last }
        return newPageFor(&photo, after: last)
    }

    /// Page vierge : pas une couverture, ni diapo, ni texte, ni encre, ni élément posé.
    private func isBlank(_ id: UUID) -> Bool {
        guard let s = slide(id), !s.isCover, !s.hasPhoto,
              s.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, s.blocks.isEmpty else { return false }
        return (pagePhotos[id] ?? []).isEmpty && (pageImages[id] ?? []).isEmpty && (textBoxes[id] ?? []).isEmpty
            && (inks[id]?.strokes.isEmpty ?? true)
    }

    private func newPageFor(_ photo: inout SlidePhoto, after page: UUID) -> UUID {
        saveNow()
        guard let id = store.addPage(to: docID, like: page, after: page) else { return page }
        reload()
        photo.origin = CGPoint(x: PageMetrics.margin, y: PageMetrics.margin)
        return id
    }

    /// Recalcule la hauteur des pages (une photo agrandie peut allonger sa page).
    func relayout() {
        if rebuildPageGeometry() { layout.markChanged() } // l'encre reste par page
    }

    /// Modifie une photo, qu'elle soit posée sur la page ou dans la sélection.
    func updatePhoto(_ id: UUID, _ change: (inout SlidePhoto) -> Void) {
        if var sel = selection, let i = sel.photos.firstIndex(where: { $0.id == id }) {
            change(&sel.photos[i])
            selection = sel
            selection?.bounds = selectionBounds(of: sel)
            renderPreview()
        } else {
            for page in photoPages(id) { updatePlacedPhoto(id, on: page, change) }
        }
        invalidateThumbnails()
        scheduleSave()
    }

    func photo(_ id: UUID) -> SlidePhoto? {
        selection?.photos.first { $0.id == id } ?? photoPages(id).first.flatMap { photo(id, on: $0) }
    }

    /// Notes en marge (complément, réexplication, schéma, correction) : une seule requête IA par photo.
    func generateNotes(for id: UUID, kinds: [SideNote.Kind] = SideNotes.enabledKinds,
                       includeTranscription: Bool? = nil) {
        guard !inkReadBlocked, !store.newerFormat.contains(docID),
              !pendingNotes.contains(id), let p = photo(id) else { return }
        let panel = hasLectureMode || aiInPanel || includeTranscription == true
        let wantsTranscription = (includeTranscription ?? panel) && p.aiTranscription == nil
        guard !kinds.isEmpty || wantsTranscription else { return }
        guard ReviewModel.aiAvailable else { toast = "Configure l'assistant IA dans Réglages pour les notes en marge"; return }
        let image = UIImage(contentsOfFile: store.paths.photoCropped(docID, p.mediaID).path)
        guard !wantsTranscription || image != nil else { toast = "Image indisponible pour la retranscription IA"; return }
        guard captureState.beginNotes(photo: id) else { return }
        invalidateThumbnails()
        let sourceText = p.ocrText.isEmpty ? p.text : p.ocrText
        let prompt = SideNotes.prompt(slideText: sourceText, kinds: kinds,
                                      includeTranscription: wantsTranscription, detailed: panel)
        let system = AIPrompts.sideNotesSystem + (wantsTranscription
            ? " Exception à la langue et à la concision des notes : le champ transcription reproduit intégralement le texte de la photo dans la langue originale. Ne le traduis ni ne le résume." : "")
        Task {
            defer { captureState.finishNotes(photo: id); invalidateThumbnails() }
            do {
                let r = try await AIText.complete(system: system, prompt: prompt, image: image,
                                                  job: .sideNotes(slideText: sourceText))
                if let note = r.modelNote, GeminiRouter.mode == .auto { toast = "Notes en marge · \(note)" }
                guard let current = photo(id), current.version == p.version,
                      !inkReadBlocked, !store.newerFormat.contains(docID) else { return }
                var notes = SideNotes.parse(r.text, kinds: kinds)
                if panel, kinds.contains(.correction), !notes.contains(where: { $0.kind == .correction }),
                   SideNotes.explicitlyNoCorrection(r.text) {
                    notes.append(SideNote(kind: .correction, text: "Aucune correction proposée par l'IA."))
                }
                let diagram = kinds.contains(.schema) && SideNotes.diagramMode != .explain ? SideNotes.parseDiagram(r.text) : nil
                let transcription = wantsTranscription ? SideNotes.parseTranscription(r.text) : nil
                guard !notes.isEmpty || diagram != nil || transcription != nil else { toast = "Réponse IA illisible : réessaie depuis le volet"; return }
                updatePhoto(id) { photo in
                    for note in notes {
                        photo.notes.removeAll { $0.kind == note.kind }
                        photo.notes.append(note)
                    }
                    if let diagram { photo.diagram = diagram }
                    if let transcription { photo.aiTranscription = transcription }
                    if !notes.isEmpty || diagram != nil { photo.showNotes = true }
                }
                if panel {
                    // Préserver la présentation d'anciennes notes lors d'une transcription seule.
                    if p.notes.isEmpty && p.diagram == nil { updatePhoto(id) { $0.showNotes = false } }
                } else if !notes.isEmpty {
                    // Les notes vont dans une zone de texte sous la photo (déplaçable, élargissable, police ajustée à la page).
                    placeNotesBox(for: id, replacing: p.notes)
                }
                commit()
                relayout()
                if wantsTranscription && transcription == nil {
                    toast = "Notes reçues · retranscription manquante, réessaie depuis le volet"
                }
            } catch {
                toast = "Notes IA : \(error.localizedDescription)"
            }
        }
    }

}
