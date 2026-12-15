import SwiftUI
import PencilKit
import UniformTypeIdentifiers
import Observation

extension NotebookEditorModel {
    // MARK: Zones de texte

    func boxesBinding(_ page: UUID) -> Binding<[TextBox]> {
        Binding(get: { self.boxesOnPage(page) ?? [] },
                set: { boxes in
                    let previous = self.boxesOnPage(page) ?? []
                    self.setBoxes(boxes, on: page)
                    if let id = self.selectedBoxID, let before = previous.first(where: { $0.id == id }),
                       let after = boxes.first(where: { $0.id == id }) {
                        let font = before.fontFamily != after.fontFamily ? after.fontFamily : nil
                        let size = before.fontSize != after.fontSize ? after.fontSize : nil
                        if font != nil || size != nil { self.setNotebookTypography(font: font, size: size) }
                    }
                    self.scheduleSave()
                })
    }

    func addBox(on page: UUID, at point: CGPoint) {
        let color = penColors[penColorIndex]
        let pageWidth = slide(page)?.pageWidth ?? PageMetrics.width
        var box = TextBox(center: CGPoint(x: min(max(point.x, 80), pageWidth - 80), y: point.y), colorHex: color)
        box.autoFit = true                       // page de taille fixe : la police s'ajuste si le texte arrive en bas
        box.fontFamily = notebookTypingStyle.font
        box.fontSize = notebookTypingStyle.size
        // En portrait, une zone clavier par emplacement, indépendante de la photo qui le remplit.
        if let lt = slide(page)?.lecture, !lt.landscape,
           let index = lt.noteRegions.firstIndex(where: { $0.contains(point) }) {
            if let existing = textBoxes[page]?.first(where: { $0.lectureNoteLayout?.index == index }) {
                selectedBoxID = existing.id
                focusBoxID = existing.id
                return
            }
            let layout = LectureNoteLayout(index: index, region: lt.noteRegions[index])
            box.lectureNoteLayout = layout
            box.autoFit = nil
            box.width = layout.innerSize.width
            box.center = CGPoint(x: layout.bounds.midX, y: layout.bounds.midY)
            // Réutiliser une unique zone libre ancienne entièrement contenue dans le bloc,
            // sans fusionner les textes ou supprimer les anciens objets.
            let candidates = (textBoxes[page] ?? []).filter { old in
                guard old.lectureNoteLayout == nil, !old.isFromAI, old.linkURL == nil,
                      abs(old.rotation ?? 0) < 0.0001 else { return false }
                let rect = Self.frame(of: old, pageHeight: slide(page)?.pageMinHeight ?? PageMetrics.minHeight)
                return layout.bounds.contains(rect) && [CGPoint(x: rect.minX, y: rect.minY),
                    CGPoint(x: rect.midX, y: rect.midY),
                    CGPoint(x: rect.maxX - 0.01, y: rect.maxY - 0.01)].allSatisfy(layout.contains)
            }
            if candidates.count == 1, var existing = candidates.first {
                existing.lectureNoteLayout = layout
                existing.center = box.center
                existing.width = box.width
                existing.autoFit = nil
                existing.boxHeight = nil
                updateBox(existing.id, on: page) { $0 = existing }
                selectedBoxID = existing.id
                focusBoxID = existing.id
                commit()
                return
            }
        // Paysage historique : les zones de texte gardent leur fonctionnement.
        } else if let lt = slide(page)?.lecture {
            let f = lt.frames
            if let zone = (f.notes + (f.extra.map { [$0] } ?? [])).first(where: { $0.contains(point) }) {
                box.width = max(60, zone.width - 24)
                box.center = CGPoint(x: zone.midX, y: max(point.y, zone.minY + 20))
            }
        }
        setBoxes((boxesOnPage(page) ?? []) + [box], on: page)
        fitIntoPage(page, only: [box.id])
        selectedBoxID = box.id
        focusBoxID = box.id
        commit()
    }

    func finishBox(_ id: UUID, on page: UUID) {
        guard let box = textBoxes[page]?.first(where: { $0.id == id }) else { return }   // déjà terminée
        if box.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, box.lectureNoteLayout == nil {
            if let list = boxesOnPage(page) { setBoxes(list.filter { $0.id != id }, on: page) }
        } else {
            fitIntoPage(page, only: [id])
        }
        if selectedBoxID == id { selectedBoxID = nil }
        commit()
    }

    func deleteBox(_ id: UUID, on page: UUID) {
        if let list = boxesOnPage(page) { setBoxes(list.filter { $0.id != id }, on: page) }
        if selectedBoxID == id { selectedBoxID = nil }
        commit()
    }

    func deselectBox() {
        guard let id = selectedBoxID else { return }
        if let page = boxPages(id).first { finishBox(id, on: page) }
        selectedBoxID = nil
    }

    /// Accès à la zone sélectionnée (barre de style).
    var selectedBoxBinding: Binding<TextBox>? {
        guard let id = selectedBoxID,
              let page = boxPages(id).first else { return nil }
        return Binding(get: { self.box(id, on: page) ?? TextBox(center: .zero) },
                       set: { new in
                           guard self.box(id, on: page) != nil else { return }
                           self.updateBox(id, on: page) { $0 = new }
                           self.scheduleSave()
                       })
    }

    func deleteSelectedBox() {
        guard let id = selectedBoxID,
              let page = boxPages(id).first else { return }
        deleteBox(id, on: page)
    }

    // MARK: Taille du texte (RG-173)

    /// Taille affichée de la zone en cours d'écriture (outil Texte).
    var editedBoxShownFontSize: CGFloat? {
        guard let id = selectedBoxID, let page = boxPages(id).first, let box = box(id, on: page) else { return nil }
        return EditorSelectionController.shownFontSize(box, pageHeight: slide(page)?.pageMinHeight ?? PageMetrics.minHeight)
    }

    /// A− / A+ de la barre de l'outil Texte : part de la taille affichée, la zone remonte si besoin.
    func stepEditedBoxFont(up: Bool) {
        guard let id = selectedBoxID, let page = boxPages(id).first, let box = box(id, on: page),
              let s = slide(page) else { return }
        let size = TextBoxSizing.stepped(EditorSelectionController.shownFontSize(box, pageHeight: s.pageMinHeight), up: up)
        let next = EditorSelectionController.resized(box, fontSize: size, pageWidth: s.pageWidth,
                                                     pageHeight: s.pageMinHeight, displayHeight: displaySize(of: page).height,
                                                     lecture: s.lecture != nil)
        guard next != box else { return }
        updateBox(id, on: page) { $0 = next }
        invalidateThumbnails()
        commit()
    }

    /// Taille affichée commune des zones sélectionnées (nil : aucune zone, ou tailles différentes).
    var selectedBoxesShownFontSize: CGFloat? {
        guard let sel = selection, !sel.boxes.isEmpty else { return nil }
        let h = slide(sel.pageID)?.pageMinHeight ?? PageMetrics.minHeight
        let sizes = Set(sel.boxes.map { EditorSelectionController.shownFontSize($0, pageHeight: h) })
        return sizes.count == 1 ? sizes.first : nil
    }

    /// A− / A+ de la mini-barre (mode objet) : chaque zone sélectionnée change de taille de texte.
    func stepSelectedTextSize(up: Bool) {
        guard var sel = selection, !sel.boxes.isEmpty, let s = slide(sel.pageID) else { return }
        let display = displaySize(of: sel.pageID).height
        sel.boxes = sel.boxes.map { b in
            let size = TextBoxSizing.stepped(EditorSelectionController.shownFontSize(b, pageHeight: s.pageMinHeight), up: up)
            return EditorSelectionController.resized(b, fontSize: size, pageWidth: s.pageWidth,
                                                     pageHeight: s.pageMinHeight, displayHeight: display,
                                                     lecture: s.lecture != nil)
        }
        sel.bounds = selectionBounds(of: sel)
        selection = sel
        invalidateThumbnails()
        renderPreview()
        scheduleSave()
    }

    // MARK: Diapo touchée au doigt, texte reconnu modifié sur place

    /// Doigt sur une diapo : son texte → modification sur place ; son image → sélection et mini-barre d'options.
    func hasPhotoOrImage(at p: CGPoint, on page: UUID) -> Bool {
        (pagePhotos[page] ?? []).contains { $0.frame.contains(p) }
            || (pageImages[page] ?? []).contains { $0.frame.contains(p) }
    }

    func hasObject(at p: CGPoint, on page: UUID, includeLectureNotes: Bool = true) -> Bool {
        hasPhotoOrImage(at: p, on: page)
            || tables(page).contains { $0.frame.contains(p) }
            || (textBoxes[page] ?? []).contains {
                if let layout = $0.lectureNoteLayout { return includeLectureNotes && layout.contains(p) }
                return Self.frame(of: $0, pageHeight: slide(page)?.pageMinHeight ?? PageMetrics.minHeight).contains(p)
            }
    }

    func touchPhoto(at p: CGPoint, on page: UUID) {
        // Un nouveau toucher hors de la diapo retire le filtre ; une nouvelle
        // sélection de photo ou légende le rétablit avec son propre UUID.
        aiPanelPhotoID = nil
        if (pageImages[page] ?? []).contains(where: { $0.plane == 2 && $0.frame.rotatedBounds($0.rotation).contains(p) }) {
            selectElement(at: p, on: page)
            return
        }
        if let id = photoTextHit(at: p, on: page) {
            beginCaptionEdit(id, page: page, at: p)
            return
        }
        let onPhoto = (pagePhotos[page] ?? []).contains(where: { $0.frame.contains(p) })
        let onImage = (pageImages[page] ?? []).contains(where: { $0.frame.contains(p) })
        let onTable = tables(page).contains(where: { $0.frame.contains(p) })
        // Zone de texte (de l'IA, texte d'une diapo, ou écrite au clavier) : touchée, elle se sélectionne aussi
        // (déplacer, élargir, allonger, pivoter).
        let pageH = slide(page)?.pageMinHeight ?? PageMetrics.minHeight
        let onBox = (textBoxes[page] ?? []).contains { ($0.lectureNoteLayout?.contains(p) ?? Self.frame(of: $0, pageHeight: pageH).contains(p)) }
        guard onPhoto || onImage || onTable || onBox else { return }
        selectElement(at: p, on: page)            // mode objet : l'outil ne change pas
    }

    /// Fin de sélection voulue par l'utilisateur (toucher ailleurs, ✓) : on revient à l'outil d'avant.
    func dismissSelection() {
        aiPanelPhotoID = nil
        finalizeSelection()
    }

    func beginCaptionEdit(_ id: UUID, page: UUID, at p: CGPoint) {
        if hasLectureMode { aiPanelPhotoID = id }
        finalizeSelection()
        captionEdit = CaptionEdit(photo: id, page: page, point: p)
    }

    /// Texte affiché sous la photo (sans la partie « schéma » masquée).
    func captionText(_ id: UUID) -> String { photo(id)?.displayedText ?? "" }

    func setCaption(_ id: UUID, _ new: String) {
        updatePhoto(id) { p in
            let parts = p.text.components(separatedBy: TextRecognizer.diagramMarker)
            if p.schemaHandled, parts.count > 1 {
                // Rien n'est perdu : la partie « Texte du schéma » masquée est conservée telle quelle.
                p.text = new + "\n\n" + TextRecognizer.diagramMarker + parts.dropFirst().joined(separator: TextRecognizer.diagramMarker)
            } else {
                p.text = new
            }
        }
    }

    func endCaptionEdit() {
        guard let edit = captionEdit else { return }
        captionEdit = nil
        fitIntoPage(edit.page, only: [edit.photo])   // texte allongé : la photo reste dans la page
        commit()
        relayout()
    }

}
