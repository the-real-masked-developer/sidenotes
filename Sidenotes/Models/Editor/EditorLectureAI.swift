import SwiftUI

extension NotebookEditorModel {
    /// RG-155 : fermé par défaut, y compris au démarrage du mode cours (demande
    /// utilisateur du 14/12/2026, remplace l'ouverture automatique de RG-137).
    var aiPanelVisible: Bool { aiPanelVisibilityOverride == true }

    func setAIPanelVisible(_ visible: Bool) {
        withAnimation(Motion.snappy) {
            aiPanelVisibilityOverride = visible
            if !visible { aiPanelPhotoID = nil }
        }
    }

    /// Une seule transition par toucher extérieur, indépendante de la sélection d'objet.
    func handleAIOutsideTap() {
        switch LectureAIOutsideTap.action(visible: aiPanelVisible, filtered: aiPanelPhotoID != nil) {
        case .none: break
        case .showAll: aiPanelPhotoID = nil
        case .close: setAIPanelVisible(false)
        }
    }

    /// Les photos temporairement sorties du plan lors d'une sélection restent touchables.
    func isLectureAISlide(at point: CGPoint, on page: UUID) -> Bool {
        if photoTextHit(at: point, on: page) != nil { return true }
        if (photosOnPage(page) ?? []).contains(where: { $0.frame.contains(point) }) { return true }
        if let selected = selection, selected.pageID == page {
            return selected.photos.contains { $0.frame.contains(point) }
        }
        return false
    }

    var lectureAIEntries: [LectureAIEntry] {
        let selected = selection
        var entries: [LectureAIEntry] = []
        var seen = Set<UUID>()
        for (index, page) in pageIDs.enumerated() {
            var photos = photosOnPage(page) ?? []
            if let selected, selected.pageID == page { photos += selected.photos }
            for photo in LectureAIEntry.ordered(photos) where seen.insert(photo.id).inserted {
                entries.append(LectureAIEntry(pageID: page, pageNumber: index + 1,
                                             slideNumber: entries.count + 1, photo: photo))
            }
        }
        return entries
    }

    /// Navigation indépendante du mode objet : ni retrait du modèle, ni changement de cadre.
    func locateLectureAIPhoto(_ id: UUID) {
        guard let page = pageID(ofPhoto: id), let index = indexOfPage(page),
              let photo = photo(id) else { aiPanelPhotoID = nil; return }
        aiPanelPhotoID = id
        let rect = CGRect(origin: photo.origin, size: CGSize(width: photo.width, height: photo.imageHeight))
        layout.scroll(to: index, target: rect)
        updatePageTool()
    }

    func generateMissingLectureAI(_ id: UUID) {
        guard let photo = photo(id) else { return }
        let missing = SideNote.Kind.allCases.filter { kind in
            !photo.notes.contains { $0.kind == kind } && !(kind == .schema && photo.diagram != nil)
        }
        generateNotes(for: id, kinds: missing, includeTranscription: true)
    }

    var canCompileLectureAI: Bool { !inkReadBlocked && !store.newerFormat.contains(docID) }

    @discardableResult
    func compileLectureAI(_ categories: Set<LectureAINoteCategory>) -> Bool {
        guard canCompileLectureAI, !categories.isEmpty else { return false }
        let entries = lectureAIEntries
        guard entries.contains(where: { entry in categories.contains { $0.text(for: entry.photo) != nil } }) else {
            toast = "Aucun contenu IA disponible pour ces catégories"; return false
        }
        flushPendingRichEdit?()
        finalizeSelection()
        saveNow()
        guard !store.hasPendingWrites(for: docID) else {
            toast = "Sauvegarde en attente · réessaie après l'enregistrement"; return false
        }
        let landscape = document?.landscape == true
        let size = RichText.textSize(pageWidth: landscape ? PageMetrics.minHeight : PageMetrics.width,
                                     pageHeight: landscape ? PageMetrics.width : PageMetrics.minHeight)
        let sections = LectureAICompilation.sections(entries: lectureAIEntries, categories: categories)
        guard let pages = LectureAICompilation.paginate(sections, style: notebookTypingStyle, size: size),
              !pages.isEmpty else { toast = "Compilation impossible, aucune page ajoutée"; return false }
        let ids = store.appendCompiledAINotes(to: docID, pages: pages)
        guard let first = ids.first else { toast = "Impossible d'ajouter les pages"; return false }
        reload()
        aiPanelPhotoID = nil
        if let index = indexOfPage(first) { scrollTo(index) }
        toast = store.hasPendingWrites(for: docID)
            ? "Pages ajoutées en mémoire · sauvegarde à réessayer"
            : "\(ids.count) page(s) de notes éditables ajoutée(s)"
        return true
    }
}
