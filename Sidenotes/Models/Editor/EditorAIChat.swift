import SwiftUI
import PencilKit
import UniformTypeIdentifiers
import Observation

extension NotebookEditorModel {
    // MARK: Volet IA (par page)

    func chat(_ page: UUID) -> [AIChatMessage] { slide(page)?.aiChat ?? [] }

    /// Ce que l'IA sait de la page : texte des diapos (ou du PDF), notes déjà rédigées, textes posés.
    func aiContext(_ page: UUID) -> String {
        guard let s = slide(page) else { return "" }
        var parts: [String] = []
        for p in pagePhotos[page] ?? s.photos {
            let evidence = AIPrompts.slideEvidence(displayed: p.text, ocr: p.ocrText, transcription: p.aiTranscription)
            if !evidence.isEmpty { parts.append(evidence) }
            for n in p.notes {
                parts.append("Note IA — \(n.kind.title) (à vérifier) : " + AIMarkdown.plain(n.text + "\n" + n.details))
            }
        }
        let pdf = s.ocrText.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isPDF, !pdf.isEmpty { parts.append(pdf) }
        for b in textBoxes[page] ?? s.textBoxes where !b.isFromAI { parts.append(b.plainText) }
        return parts.joined(separator: "\n\n")
    }

    /// Question à l'IA sur la page : la question et la réponse sont enregistrées dans le volet de la page.
    func askAI(_ question: String, page: UUID) {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !chatBusy.contains(page) else { return }
        guard ReviewModel.aiAvailable else { toast = "Configure l'assistant IA dans Réglages"; return }
        guard captureState.beginChat(page: page) else { return }
        saveNow()
        store.appendChat(AIChatMessage(role: .user, text: q), page: page, in: docID)
        let context = aiContext(page)
        let messages = chat(page)
        let image = (pagePhotos[page]?.first).flatMap { UIImage(contentsOfFile: store.paths.photoCropped(docID, $0.mediaID).path) }
        Task {
            let response = await captureState.answerChat(page: page, question: q, context: context,
                                                         messages: messages, image: image, system: Self.chatSystem)
            store.appendChat(response, page: page, in: docID)
        }
    }

    /// Réponse de l'IA posée sur la page, dans une zone de texte normal (RG-176 : modifiable comme une autre,
    /// sans marqueurs markdown) ; sélectionnée : on la place où on veut.
    func insertAIText(_ text: String, page: UUID) {
        guard let s = slide(page) else { return }
        finalizeSelection()
        var box = TextBox(text: AIMarkdown.plain(text), center: .zero, width: min(360, s.pageWidth - 2 * PageMetrics.margin),
                          fontSize: 11, colorHex: "#2B2F3A")
        box.autoFit = true
        box.fromAI = true
        box.center = CGPoint(x: s.pageWidth / 2, y: s.pageMinHeight * 0.6)
        startSelection(Selection(pageID: page, strokes: [], boxes: [box], images: [], bounds: .zero))
        commit()
        toast = "Posé dans la page · glisse pour placer"
    }

    func clearChat(_ page: UUID) {
        saveNow()
        store.clearChat(page: page, in: docID)
    }

    /// Tout le volet d'une page en texte (copier, exporter).
    func panelText(_ page: UUID) -> String {
        var out: [String] = []
        let n = (indexOfPage(page) ?? 0) + 1
        out.append("Page \(n)")
        for p in pagePhotos[page] ?? [] where !p.notes.isEmpty {
            out.append(AIMarkdown.plain(Self.notesText(p.notes)))
        }
        for m in chat(page) {
            out.append((m.role == .user ? "❓ " : "💬 ") + AIMarkdown.plain(m.text))
        }
        return out.joined(separator: "\n\n")
    }

    /// Lecture du texte d'une diapo en arrière-plan, puis notes en marge automatiques.
    func recognizeText(of id: UUID, image: UIImage) async {
        guard let source = photo(id) else { return }
        guard let text = await captureState.recognize(photo: id, image: image),
              let current = photo(id), current.mediaID == source.mediaID, current.version == source.version else { return }
        // Le texte complet reste toujours enregistré (`ocrText` : recherche, IA, flashcards) ; le texte affiché peut
        // laisser de côté les étiquettes des schémas si on l'a choisi.
        let keep = keepSchemaText
        let shown = keep ? text : text.components(separatedBy: TextRecognizer.diagramMarker)[0]
            .trimmingCharacters(in: .whitespacesAndNewlines)
        updatePhoto(id) { p in
            if p.text == source.text { p.text = shown }
            p.ocrText = text
        }
        relayout()
        // Notes en marge automatiques (pas en mode Raccourcis : il ferait sortir de l'app à chaque photo).
        if autoAINotes, AIProvider.current != .shortcut, ReviewModel.aiAvailable {
            generateNotes(for: id)
        }
        nudgeCompanion(for: id)
    }

}
