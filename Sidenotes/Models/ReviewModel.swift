import UIKit
import PencilKit
import Observation

struct AIResult: Identifiable {
    enum Kind { case describe, complements, substitutes, illustrations, question, image }
    let id = UUID()
    let kind: Kind
    var title: String
    var text = ""
    var image: UIImage?
    var isLoading = true
    var error: String?
    var addedToPage = false
    var cost: Double?          // coût réel (mode API)
    var modelNote: String?     // modèle utilisé et pourquoi (Gemini automatique)
}

/// Contenu affiché sur une page (partagé entre l'écran et les exports).
struct PageContent {
    var cropped: UIImage?
    var text: String
    var blocks: [PageBlock]
    var blockImages: [UUID: UIImage]
    var paper: PaperStyle = .defaultStyle
    var tone: PaperTone = .defaultTone
    var cover: CoverInfo? = nil
    var images: [PageImage] = []
    var imageFiles: [UUID: UIImage] = [:]
    var photos: [SlidePhoto] = []
    var photoFiles: [UUID: UIImage] = [:]
    var pendingOCR: Set<UUID> = []
    var pendingNotes: Set<UUID> = []
    var width: CGFloat = PageMetrics.width          // paysage : 842
    var minHeight: CGFloat = PageMetrics.minHeight
    var keyboardMargin: CGFloat = 0
    var richText: NSAttributedString? = nil          // page « écriture clavier »
    var pdfPage: CGPDFPage? = nil                    // page importée d'un PDF (dessinée en vectoriel)
    var pdfDrawnBelow = false                         // à l'écran : la page PDF est dessinée par la page (tuiles), pas ici
    var coverDrawnBelow = false                       // à l'écran : la couverture est dessinée en vectoriel sous le contenu
    var hiddenCaption: UUID? = nil                   // texte de diapo masqué (modifié sur place)
    var tables: [PageTable] = []                     // tableaux de la page
    var editingTables = false                        // tableaux en cours d'édition (affichés par l'éditeur)
    var lecture: LectureTemplate? = nil              // page à cadres du mode cours (cadres et zones de notes)
    var lectureHints = false                         // à l'écran : cadres vides en pointillés, « Diapo suivante »
    var lectureNoteAppearance: LectureNoteAppearance? = nil
    var lectureNoteOverrides: [Int: LectureNoteOverride] = [:]

    /// Bas du contenu libre (photos, images) : la page s'allonge si besoin.
    var elementsBottom: CGFloat {
        (photos.map(\.frame.maxY) + images.map(\.frame.maxY) + tables.map(\.frame.maxY)).max() ?? 0
    }
}

/// Page de couverture d'un carnet.
struct CoverInfo {
    var title: String
    var colorHex: String
    var date: Date
    var font: String? = nil
    var style: String? = nil
    var label: String? = nil       // étiquette du titre (CoverLabel) ; nil = celle du style
}

/// État d'édition d'une page : photo/rognage, texte, notes manuscrites, zones de texte, IA.
@MainActor @Observable
final class ReviewModel: Identifiable {
    let id = UUID()
    var slideID: UUID?
    let originalData: Data?
    let original: CGImage?
    var quad: Quad
    let detectedQuad: Quad
    var enhance: Bool
    var cropped: UIImage?
    var text: String
    var ocrText: String
    var pendingText: String?
    var isProcessing = false
    var isRecognizing = false
    var processingError: String?
    @ObservationIgnored var cropConfirmed = false
    @ObservationIgnored private var cropRevision = UUID()
    @ObservationIgnored private var ocrRevision = UUID()

    // Notes
    var drawing: PKDrawing
    var textBoxes: [TextBox]
    var blocks: [PageBlock]
    var blockImages: [UUID: UIImage]
    var selectedBoxID: UUID?
    var editingBoxID: UUID?
    var drawingRevision = 0
    var dashed = false
    var textColorHex = "#1C1C1E"

    // Historique annuler / rétablir (tracés + zones de texte)
    private struct Snapshot { var drawing: PKDrawing; var boxes: [TextBox] }
    private var undoStack: [Snapshot] = []
    private var redoStack: [Snapshot] = []
    private var current: Snapshot
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    // IA
    var aiResults: [AIResult] = []
    var aiError: String?

    var paper: PaperStyle = .defaultStyle
    var tone: PaperTone = .defaultTone
    var hasPhoto: Bool { original != nil }
    var hasNotes: Bool { !drawing.strokes.isEmpty || !textBoxes.isEmpty }
    var pageContent: PageContent {
        PageContent(cropped: cropped, text: text, blocks: blocks, blockImages: blockImages, paper: paper, tone: tone)
    }

    init(slideID: UUID? = nil, originalData: Data?, original: CGImage?, quad: Quad = .full, detectedQuad: Quad = .full,
         enhance: Bool = true, cropped: UIImage?, text: String = "", ocrText: String = "",
         drawing: PKDrawing = PKDrawing(), textBoxes: [TextBox] = [], blocks: [PageBlock] = [],
         blockImages: [UUID: UIImage] = [:]) {
        self.slideID = slideID
        self.originalData = originalData
        self.original = original
        self.quad = quad
        self.detectedQuad = detectedQuad
        self.enhance = enhance
        self.cropped = cropped
        self.text = text
        self.ocrText = ocrText
        self.drawing = drawing
        self.textBoxes = textBoxes
        self.blocks = blocks
        self.blockImages = blockImages
        self.current = Snapshot(drawing: drawing, boxes: textBoxes)
    }

    static func blank() -> ReviewModel { ReviewModel(originalData: nil, original: nil, cropped: nil) }

    /// Photo → image droite → détection → recadrage. L'OCR est lancé juste après.
    /// `chosen` : zone choisie à la main (mode Sélection) ; sinon détection automatique.
    static func fromCapture(_ data: Data, chosen: Quad? = nil) async -> ReviewModel? {
        let enhance = SettingsKeys.enhanceByDefault
        let result = await Task.detached(priority: .userInitiated) { () -> (CGImage, Quad, UIImage)? in
            guard let cg = ImageProcessor.uprightImage(from: data) else { return nil }
            let quad = chosen ?? QuadDetector.detect(in: cg) ?? .full
            guard let crop = ImageProcessor.crop(cg, quad: quad, enhance: enhance) else { return nil }
            return (cg, quad, crop)
        }.value
        guard let r = result else { return nil }
        let model = ReviewModel(originalData: data, original: r.0, quad: r.1, detectedQuad: r.1, enhance: enhance, cropped: r.2)
        model.isRecognizing = true
        Task { await model.runOCR() }
        return model
    }

    static func fromSlide(_ slide: Slide, store: LibraryStore, docID: UUID) async -> ReviewModel {
        let originalURL = store.originalURL(docID, slide.id)
        let croppedURL = store.croppedURL(docID, slide.id)
        let drawingURL = store.drawingURL(docID, slide.id)
        let blockURLs = slide.blocks.filter { $0.kind == .image }.map { ($0.id, store.blockImageURL(docID, $0.id)) }
        let hasPhoto = slide.hasPhoto
        let loaded = await Task.detached(priority: .userInitiated) { () -> (Data?, CGImage?, UIImage?, PKDrawing, [UUID: UIImage]) in
            var data: Data?, cg: CGImage?, crop: UIImage?
            if hasPhoto {
                data = try? Data(contentsOf: originalURL)
                cg = data.flatMap(ImageProcessor.uprightImage(from:))
                crop = UIImage(contentsOfFile: croppedURL.path)
                if crop == nil, let cg { crop = ImageProcessor.crop(cg, quad: slide.quad, enhance: slide.enhance) }
            }
            let drawing = (try? Data(contentsOf: drawingURL)).flatMap { try? PKDrawing(data: $0) } ?? PKDrawing()
            var images: [UUID: UIImage] = [:]
            for (id, url) in blockURLs { images[id] = UIImage(contentsOfFile: url.path) }
            return (data, cg, crop, drawing, images)
        }.value
        let model = ReviewModel(slideID: slide.id, originalData: loaded.0, original: loaded.1, quad: slide.quad,
                                detectedQuad: slide.detectedQuad, enhance: slide.enhance, cropped: loaded.2,
                                text: slide.text, ocrText: slide.ocrText, drawing: loaded.3,
                                textBoxes: slide.textBoxes, blocks: slide.blocks, blockImages: loaded.4)
        let spec = PaperSpec.of(slide, in: store.document(docID))
        model.paper = spec.style
        model.tone = spec.tone
        return model
    }

    /// Modèle d'édition (rognage, IA) pour une photo posée sur une page.
    static func fromPhoto(_ p: SlidePhoto, originalURL: URL, croppedURL: URL) async -> ReviewModel? {
        let loaded = await Task.detached(priority: .userInitiated) { () -> (Data, CGImage, UIImage?)? in
            guard let data = try? Data(contentsOf: originalURL), let cg = ImageProcessor.uprightImage(from: data) else { return nil }
            return (data, cg, UIImage(contentsOfFile: croppedURL.path))
        }.value
        guard let l = loaded else { return nil }
        return ReviewModel(originalData: l.0, original: l.1, quad: p.quad, detectedQuad: p.detectedQuad,
                           enhance: p.enhance, cropped: l.2, text: p.text, ocrText: p.ocrText)
    }

    // MARK: Photo & texte

    func runOCR() async {
        guard let cg = cropped?.cgImage else { isRecognizing = false; return }
        isRecognizing = true
        processingError = nil
        let revision = UUID()
        ocrRevision = revision
        let startText = text, previousOCR = ocrText
        do {
            let result = try await TextRecognizer.recognizeChecked(cg)
            guard ocrRevision == revision else { return }
            isRecognizing = false
            let userEdited = text != startText || startText != previousOCR
            guard !result.isEmpty || previousOCR.isEmpty else {
                processingError = "Aucun texte reconnu. L'ancienne lecture est conservée."
                return
            }
            ocrText = result
            if userEdited {
                if result != text { pendingText = result }
            } else { text = result }
        } catch {
            guard ocrRevision == revision else { return }
            isRecognizing = false
            processingError = "Lecture du texte impossible : " + error.localizedDescription
        }
    }

    @discardableResult
    func recrop(thenOCR: Bool = true) async -> Bool {
        guard let cg = original else { return false }
        isProcessing = true
        processingError = nil
        let revision = UUID()
        cropRevision = revision
        ocrRevision = UUID()
        isRecognizing = false
        let q = quad, e = enhance
        let img = await Task.detached(priority: .userInitiated) { ImageProcessor.crop(cg, quad: q, enhance: e) }.value
        guard cropRevision == revision else { return false }
        isProcessing = false
        guard let img else { processingError = "Recadrage impossible. La photo précédente est conservée."; return false }
        cropped = img
        if thenOCR { await runOCR() }
        return cropRevision == revision
    }

    func toggleEnhance() {
        enhance.toggle()
        Task { await recrop(thenOCR: false) }
    }

    func acceptPending() {
        if let p = pendingText { text = p }
        pendingText = nil
    }

    func mergeLines() { text = TextRecognizer.mergeLines(text) }

    // MARK: Notes & historique

    private func commit() {
        undoStack.append(current)
        if undoStack.count > 80 { undoStack.removeFirst() }
        redoStack.removeAll()
        current = Snapshot(drawing: drawing, boxes: textBoxes)
    }

    private func apply(_ s: Snapshot) {
        drawing = s.drawing
        textBoxes = s.boxes
        current = s
        selectedBoxID = nil
        editingBoxID = nil
        drawingRevision += 1
    }

    func undo() {
        guard let prev = undoStack.popLast() else { return }
        redoStack.append(Snapshot(drawing: drawing, boxes: textBoxes))
        apply(prev)
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(Snapshot(drawing: drawing, boxes: textBoxes))
        apply(next)
    }

    func drawingChanged(_ d: PKDrawing) {
        drawing = d
        commit()
    }

    func clearNotes() {
        drawing = PKDrawing()
        textBoxes = []
        drawingRevision += 1
        commit()
    }

    func addTextBox(at point: CGPoint) {
        let box = TextBox(center: point, colorHex: textColorHex)
        textBoxes.append(box)
        selectedBoxID = box.id
        editingBoxID = box.id
        commit()
    }

    func updateBox(_ id: UUID, commit shouldCommit: Bool = true, _ change: (inout TextBox) -> Void) {
        guard let i = textBoxes.firstIndex(where: { $0.id == id }) else { return }
        change(&textBoxes[i])
        textColorHex = textBoxes[i].colorHex
        if shouldCommit { commit() }
    }

    func finishEditing(_ id: UUID) {
        if let box = textBoxes.first(where: { $0.id == id }),
           box.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            textBoxes.removeAll { $0.id == id }
        }
        if textBoxes != current.boxes { commit() }
    }

    func deleteBox(_ id: UUID) {
        textBoxes.removeAll { $0.id == id }
        if selectedBoxID == id { selectedBoxID = nil }
        commit()
    }

    func deselectBox() {
        if let id = selectedBoxID { finishEditing(id) }
        selectedBoxID = nil
        editingBoxID = nil
    }

    // MARK: Assistant IA (ChatGPT)

    private func client() -> OpenAIClient? {
        if CostTracker.overBudget {
            aiError = "Plafond mensuel atteint (\(Pricing.format(CostTracker.monthTotal))). Tu peux le modifier dans Réglages."
            return nil
        }
        guard let c = OpenAIClient.fromSettings() else {
            aiError = "Les images ne sont pas disponibles gratuitement : elles passent par l'API OpenAI (payant, \(Pricing.short(Pricing.estimateImage)) par image). Ajoute une clé API dans Réglages pour les activer."
            return nil
        }
        aiError = nil
        return c
    }

    /// Client pour les images (OpenAI payant, ou Google Gemini selon Réglages › Images).
    private func imageClient() -> OpenAIClient? {
        if !SettingsKeys.imagesUseGemini, CostTracker.overBudget {
            aiError = "Plafond mensuel atteint (\(Pricing.format(CostTracker.monthTotal))). Tu peux le modifier dans Réglages."
            return nil
        }
        guard let c = OpenAIClient.forImages() else {
            aiError = SettingsKeys.imagesUseGemini
                ? "Ajoute ta clé Gemini dans Réglages pour générer des images avec Google."
                : "Les images passent par l'API OpenAI (payant, \(Pricing.short(Pricing.estimateImage)) par image) ou par Gemini : choisis dans Réglages › Images."
            return nil
        }
        aiError = nil
        return c
    }

    private func update(_ id: UUID, _ f: (inout AIResult) -> Void) {
        if let i = aiResults.firstIndex(where: { $0.id == id }) { f(&aiResults[i]) }
    }

    /// L'IA est utilisable : via le compte ChatGPT (Raccourcis) ou via une clé API.
    static var aiAvailable: Bool {
        switch AIProvider.current {
        case .github: return SettingsKeys.hasGithubToken
        case .gemini: return SettingsKeys.hasGeminiKey
        case .shortcut: return true
        case .api: return SettingsKeys.hasAPIKey
        }
    }

    func runAI(_ kind: AIResult.Kind, question: String? = nil) {
        let provider = AIProvider.current
        var apiClient: OpenAIClient?
        var geminiChoice: GeminiRouter.Choice?
        switch provider {
        case .shortcut:
            break
        case .github:
            guard let c = OpenAIClient.githubModels() else {
                aiError = "Ajoute ton jeton GitHub dans Réglages pour utiliser GitHub Models (gratuit)."
                return
            }
            apiClient = c
        case .gemini:
            guard OpenAIClient.gemini() != nil else {
                aiError = "Ajoute ta clé Gemini dans Réglages pour utiliser Google Gemini (gratuit)."
                return
            }
            let choice = GeminiRouter.choose(.action(kind, slideText: ocrText.isEmpty ? text : ocrText, question: question))
            guard !GeminiRouter.isCoolingDown(choice) else {
                aiError = OpenAIClient.APIError.freeLimit("Gemini").localizedDescription
                return
            }
            geminiChoice = choice
            apiClient = OpenAIClient.gemini(choice)
        case .api:
            guard let c = client() else { return }
            apiClient = c
        }
        aiError = nil
        let result = AIResult(kind: kind, title: AIPrompts.title(kind, question: question))
        aiResults.insert(result, at: 0)
        let id = result.id
        let prompt = AIPrompts.prompt(kind, slideText: AIPrompts.slideEvidence(displayed: text, ocr: ocrText), question: question)
        let image = cropped
        Task {
            do {
                if var client = apiClient {
                    var attempt = 0
                    while true {
                        do {
                            for try await event in client.streamChat(system: AIPrompts.system, prompt: prompt, image: image) {
                                switch event {
                                case .text(let chunk):
                                    update(id) { $0.text += chunk }
                                case .usage(let input, let output):
                                    guard !client.isFree else { break }
                                    let cost = Pricing.chatCost(input: input, output: output)
                                    CostTracker.add(cost)
                                    update(id) { $0.cost = cost }
                                }
                            }
                            if let c = geminiChoice {
                                GeminiRouter.record(c)
                                if GeminiRouter.mode == .auto { update(id) { $0.modelNote = c.note } }
                            }
                            break
                        } catch OpenAIClient.APIError.freeLimit where geminiChoice != nil {
                            // Quota Gemini épuisé pour ce modèle : on réessaie avec l'autre.
                            GeminiRouter.markExhausted(geminiChoice!)
                            guard attempt == 0, let alt = GeminiRouter.alternative(to: geminiChoice!), let c = OpenAIClient.gemini(alt) else {
                                throw OpenAIClient.APIError.freeLimit("Gemini")
                            }
                            geminiChoice = alt
                            client = c
                            attempt += 1
                            update(id) { $0.text = "" }
                        }
                    }
                } else {
                    let full = AIPrompts.system + "\n\n" + prompt
                        + (image != nil ? "\n\nLa photo de la diapositive est jointe." : "")
                    let answer = try await ShortcutBridge.shared.ask(prompt: full, image: image)
                    update(id) { $0.text = answer }
                }
                update(id) { $0.isLoading = false }
            } catch {
                update(id) { $0.isLoading = false; $0.error = error.localizedDescription }
            }
        }
    }

    func generateIllustration(idea: String) {
        guard let client = imageClient() else { return }
        let result = AIResult(kind: .image, title: "Illustration : \(idea)")
        aiResults.insert(result, at: 0)
        let id = result.id
        let prompt = AIPrompts.illustration(idea: idea, slideText: AIPrompts.slideEvidence(displayed: text, ocr: ocrText))
        Task {
            do {
                let r = try await client.generateImage(prompt: prompt)
                if r.cost > 0 { CostTracker.add(r.cost) }
                update(id) { $0.image = r.image; $0.cost = r.cost > 0 ? r.cost : nil; $0.isLoading = false }
            } catch {
                update(id) { $0.isLoading = false; $0.error = error.localizedDescription }
            }
        }
    }

    /// Substitut visuel : la diapo redessinée au propre.
    func redrawSubstitute() {
        guard let image = cropped, let client = imageClient() else { return }
        let result = AIResult(kind: .image, title: "Schéma redessiné au propre")
        aiResults.insert(result, at: 0)
        let id = result.id
        Task {
            do {
                let r = try await client.editImage(image, prompt: AIPrompts.redraw)
                CostTracker.add(r.cost)
                update(id) { $0.image = r.image; $0.cost = r.cost; $0.isLoading = false }
            } catch {
                update(id) { $0.isLoading = false; $0.error = error.localizedDescription }
            }
        }
    }

    func addToPage(_ id: UUID) {
        guard let r = aiResults.first(where: { $0.id == id }) else { return }
        if let img = r.image {
            let block = PageBlock(kind: .image, title: r.title)
            blockImages[block.id] = img
            blocks.append(block)
        } else {
            blocks.append(PageBlock(kind: .text, title: r.title,
                                    text: r.text.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        update(id) { $0.addedToPage = true }
    }

    func removeBlock(_ id: UUID) {
        blocks.removeAll { $0.id == id }
        blockImages[id] = nil
    }

    func removeResult(_ id: UUID) { aiResults.removeAll { $0.id == id } }
}
