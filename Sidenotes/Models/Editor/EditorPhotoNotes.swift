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
        return (textBoxes[page] ?? []).contains { Self.isNotesBox($0, of: id) }
            || (selection?.boxes ?? []).contains { Self.isNotesBox($0, of: id) }
    }

    /// Zone qui porte les notes de l'IA de cette photo (ancienne en markdown ou texte normal, RG-176).
    /// La zone de texte d'une diapo (`sourcePhoto` sans IA) n'en est pas une.
    static func isNotesBox(_ box: TextBox, of id: UUID) -> Bool { box.sourcePhoto == id && box.isFromAI }

    /// Affiche ou retire la zone de notes de l'IA d'une photo (les notes restent enregistrées avec la photo).
    func toggleNotesBox(_ id: UUID) {
        guard let page = pageID(ofPhoto: id) else { return }
        if hasNotesBox(id) {
            textBoxes[page] = (textBoxes[page] ?? []).filter { !Self.isNotesBox($0, of: id) }
            if var sel = selection { sel.boxes.removeAll { Self.isNotesBox($0, of: id) }; selection = sel }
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
              let box = (textBoxes[page] ?? []).first(where: { Self.isNotesBox($0, of: id) }) else { return }
        if tool == .text { selectedBoxID = nil }      // pas de barre de l'outil Texte en même temps
        selectBox(box.id, on: page)
    }

    /// Notes d'une photo en markdown, telles que l'IA les écrit : un titre par note, puis ses puces.
    static func notesText(_ notes: [SideNote]) -> String {
        notes.map { n in
            var lines = ["**✦ \(n.kind.title)**"]
            if n.showsDetailOnPage { lines.append(n.details) } else { lines += n.bullets.map { "• " + $0 } }
            return lines.joined(separator: "\n")
        }.joined(separator: "\n\n")
    }

    /// RG-176 : texte posé dans la page : les mêmes notes en texte normal (titres et puces gardés, sans marqueurs).
    static func notesPlainText(_ notes: [SideNote]) -> String { AIMarkdown.plain(notesText(notes)) }

    /// RG-176 : la zone a-t-elle gardé le texte posé pour ces notes ? Sinon elle a été modifiée à la main.
    static func notesBoxUnchanged(_ box: TextBox, notes: [SideNote]) -> Bool {
        box.ai == true ? box.text == notesText(notes) : box.text == notesPlainText(notes)
    }

    /// Notes de l'IA d'une photo → zone de texte normal juste sous la photo, de sa largeur.
    /// Largeur et position modifiables ; la police ne dépend que de la place restante dans la page.
    /// `previous` : notes remplacées par une nouvelle génération. La zone déjà posée est mise à jour là où
    /// elle se trouve si son texte n'a pas été touché ; modifiée à la main, elle n'est jamais écrasée (RG-176).
    func placeNotesBox(for id: UUID, replacing previous: [SideNote]? = nil) {
        guard let page = pageID(ofPhoto: id) else { return }
        if selection?.boxes.contains(where: { Self.isNotesBox($0, of: id) }) == true { finalizeSelection() }
        updatePhoto(id) { $0.notesInBox = true; $0.showNotes = true }
        guard let p = photo(id) else { return }
        let text = Self.notesPlainText(p.notes)
        let linked = (textBoxes[page] ?? []).filter { Self.isNotesBox($0, of: id) }
        if let previous, !linked.isEmpty {
            guard linked.allSatisfy({ Self.notesBoxUnchanged($0, notes: previous) }) else {
                toast = "Nouvelles notes dans le volet IA · ta zone modifiée reste telle quelle"
                return
            }
            if linked.count == 1, var box = linked.first, !text.isEmpty {
                // Même place, même largeur, même police : seul le texte change (le haut de la zone ne bouge pas).
                let top = Self.frame(of: box, pageHeight: slide(page)?.pageMinHeight ?? PageMetrics.minHeight).minY
                box.text = text
                box.ai = nil
                box.fromAI = true
                box.center.y = top + box.height(fontSize: box.fontSize) / 2
                updateBox(box.id, on: page) { $0 = box }
                fitIntoPage(page, only: [box.id])
                return
            }
        }
        textBoxes[page] = (textBoxes[page] ?? []).filter { !Self.isNotesBox($0, of: id) }
        guard !text.isEmpty else { return }
        var box = TextBox(text: text, center: .zero, width: max(p.width - 12, 120),
                          fontSize: (max(SlidePhoto.captionSize * p.scale, 9) * 2).rounded() / 2, colorHex: "#2B2F3A")
        box.autoFit = true
        box.fromAI = true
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
                // RG-176 : texte normal, modifiable comme une autre zone (sans marqueurs markdown).
                var box = TextBox(text: AIMarkdown.plain("**✦ \(block.title)**\n\(block.text)"), center: .zero,
                                  width: photo.width - 12, fontSize: 11, colorHex: "#2B2F3A")
                box.autoFit = true                   // police ajustée pour tenir dans la page
                box.fromAI = true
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
