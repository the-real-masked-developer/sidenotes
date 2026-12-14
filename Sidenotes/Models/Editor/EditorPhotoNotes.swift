import SwiftUI
import PencilKit
import UniformTypeIdentifiers
import Observation

extension NotebookEditorModel {
    // MARK: Notes de l'IA en zone de texte

    /// Page qui porte cette photo (sélectionnée ou posée).
    func pageID(ofPhoto id: UUID) -> UUID? {
        if let sel = selection, sel.photos.contains(where: { $0.id == id }) { return sel.pageID }
        return pagePhotos.first { $0.value.contains { $0.id == id } }?.key
    }

    /// Une zone de texte contient déjà les notes de cette photo ?
    func hasNotesBox(_ id: UUID) -> Bool {
        guard let page = pageID(ofPhoto: id) else { return false }
        return (textBoxes[page] ?? []).contains { $0.sourcePhoto == id && $0.ai == true }
            || (selection?.boxes ?? []).contains { $0.sourcePhoto == id && $0.ai == true }
    }

    /// Affiche ou retire la zone de notes de l'IA d'une photo (les notes restent enregistrées avec la photo).
    func toggleNotesBox(_ id: UUID) {
        guard let page = pageID(ofPhoto: id) else { return }
        if hasNotesBox(id) {
            textBoxes[page] = (textBoxes[page] ?? []).filter { !($0.sourcePhoto == id && $0.ai == true) }
            if var sel = selection { sel.boxes.removeAll { $0.sourcePhoto == id && $0.ai == true }; selection = sel }
        } else {
            placeNotesBox(for: id)
        }
        commit()
        relayout()
    }

    /// RG-173 : « Poser les notes dans la page » (volet IA) : la zone est créée si besoin, puis sélectionnée :
    /// poignées visibles pour la déplacer, la redimensionner (coin : texte compris) et A− / A+ dans la mini-barre.
    func placeAndSelectNotesBox(_ id: UUID) {
        if !hasNotesBox(id) { toggleNotesBox(id) }
        finalizeSelection()
        guard let page = pageID(ofPhoto: id),
              let box = (textBoxes[page] ?? []).first(where: { $0.sourcePhoto == id && $0.ai == true }) else { return }
        if tool == .text { selectedBoxID = nil }      // pas de barre de l'outil Texte en même temps
        selectBox(box.id, on: page)
    }

    /// Texte de la zone de notes : un titre par note, puis ses puces (le gras de l'IA est gardé).
    static func notesText(_ notes: [SideNote]) -> String {
        notes.map { n in
            var lines = ["**✦ \(n.kind.title)**"]
            if n.showsDetailOnPage { lines.append(n.details) } else { lines += n.bullets.map { "• " + $0 } }
            return lines.joined(separator: "\n")
        }.joined(separator: "\n\n")
    }

    /// Notes de l'IA d'une photo → zone de texte juste sous la photo, de sa largeur.
    /// Largeur et position modifiables ; la police ne dépend que de la place restante dans la page.
    func placeNotesBox(for id: UUID) {
        guard let page = pageID(ofPhoto: id) else { return }
        updatePhoto(id) { $0.notesInBox = true; $0.showNotes = true }
        guard let p = photo(id) else { return }
        textBoxes[page] = (textBoxes[page] ?? []).filter { !($0.sourcePhoto == id && $0.ai == true) }
        let text = Self.notesText(p.notes)
        guard !text.isEmpty else { return }
        var box = TextBox(text: text, center: .zero, width: max(p.width - 12, 120),
                          fontSize: (max(SlidePhoto.captionSize * p.scale, 9) * 2).rounded() / 2, colorHex: "#2B2F3A")
        box.autoFit = true
        box.ai = true
        box.sourcePhoto = id
        let r = p.frame.rotatedBounds(p.rotation)
        box.center = CGPoint(x: r.midX, y: r.maxY + 12 + box.height(fontSize: box.fontSize) / 2)
        textBoxes[page, default: []].append(box)
        fitIntoPage(page, only: [box.id])        // photo en bas de page : la zone remonte dans la page
    }

    func togglePhotoNotes(_ id: UUID) {
        updatePhoto(id) { $0.showNotes.toggle() }
        commit()
        relayout()
    }

    func togglePhotoText(_ id: UUID) {
        updatePhoto(id) { $0.showText.toggle() }
        commit()
    }

    /// Après un nouveau rognage : nouvelle image, nouvelles proportions, texte relu si l'utilisateur ne l'avait pas modifié.
    func applyRecrop(_ id: UUID, from review: ReviewModel) {
        guard !inkReadBlocked, !store.newerFormat.contains(docID),
              let current = photo(id), let cropped = review.cropped else { return }
        do {
            try SyncIO.writeMedia(cropped.jpegData(compressionQuality: 0.88),
                                  to: store.paths.photoCropped(docID, current.mediaID))
        } catch {
            toast = "Rognage non enregistré : la photo précédente est conservée."
            return
        }
        updatePhoto(id) { p in
            p.quad = review.quad
            // Une correction manuelle ne doit plus être écrasée par une prise automatique.
            p.captureWarning = current.captureComposite == true ? "Recadrage sur un seul cliché source ; les autres originaux sont conservés." : nil
            p.captureComposite = nil
            p.enhance = review.enhance
            p.aspect = cropped.size.width / max(cropped.size.height, 1)
            p.version += 1
            if p.text == p.ocrText { p.text = review.text }
            p.ocrText = review.ocrText
        }
        if let page = pageID(ofPhoto: id), let slot = photo(id)?.slot {
            if let lecture = slide(page)?.lecture, lecture.frames.slots.indices.contains(slot) {
                updatePhoto(id) { $0.alignInLectureFrame(lecture.frames.slots[slot]) }
            }
        }
        commit()
        relayout()
    }

    /// Réponses IA « ajoutées à la page » : posées sous la photo (zones de texte / images, déplaçables).
    func addAIBlocks(_ review: ReviewModel, below photoID: UUID) {
        guard let photo = self.photo(photoID),
              let page = pagePhotos.first(where: { $0.value.contains { $0.id == photoID } })?.key ?? selection?.pageID else { return }
        // Préparer tous les fichiers avant de modifier les objets de la page.
        // En cas d'échec, les fichiers déjà créés (UUID neufs) restent non référencés ;
        // aucune suppression risquée ni publication d'un lot partiel.
        var preparedImages: [UUID: UUID] = [:]
        do {
            for block in review.blocks where block.kind == .image {
                guard let img = review.blockImages[block.id] else { continue }
                let id = UUID()
                try store.writePageImage(img, id: id, in: docID)
                preparedImages[block.id] = id
            }
        } catch {
            toast = "Notes IA non ajoutées : enregistrement d’une image impossible. Réessaie."
            return
        }
        var y = photo.frame.maxY + 16
        var added: Set<UUID> = []
        for block in review.blocks {
            if block.kind == .image, let img = review.blockImages[block.id],
               let id = preparedImages[block.id] {
                let w = min(photo.width, 360)
                let aspect = img.size.width / max(img.size.height, 1)
                pageImages[page, default: []].append(PageImage(id: id, center: CGPoint(x: photo.origin.x + w / 2, y: y + w / aspect / 2),
                                                               width: w, aspect: aspect))
                added.insert(id)
                y += w / aspect + 16
            } else {
                var box = TextBox(text: "**✦ \(block.title)**\n\(block.text)", center: .zero, width: photo.width - 12,
                                  fontSize: 11, colorHex: "#2B2F3A")
                box.autoFit = true                   // police ajustée pour tenir dans la page
                box.ai = true
                let h = Self.frame(of: box).height
                box.center = CGPoint(x: photo.origin.x + photo.width / 2, y: y + h / 2)
                textBoxes[page, default: []].append(box)
                added.insert(box.id)
                y += h + 12
            }
        }
        if !review.blocks.isEmpty { fitIntoPage(page, only: added); commit(); relayout() }
    }

}
