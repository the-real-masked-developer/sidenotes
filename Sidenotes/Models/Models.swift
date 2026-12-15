import Foundation
import CoreGraphics
import UIKit
import os

/// Quadrilatère en coordonnées normalisées (0...1), origine en haut à gauche.
struct Quad: Codable, Equatable, Sendable {
    var topLeft: CGPoint
    var topRight: CGPoint
    var bottomRight: CGPoint
    var bottomLeft: CGPoint

    static let full = Quad(topLeft: CGPoint(x: 0, y: 0), topRight: CGPoint(x: 1, y: 0),
                           bottomRight: CGPoint(x: 1, y: 1), bottomLeft: CGPoint(x: 0, y: 1))

    subscript(i: Int) -> CGPoint {
        get { [topLeft, topRight, bottomRight, bottomLeft][i] }
        set {
            switch i {
            case 0: topLeft = newValue
            case 1: topRight = newValue
            case 2: bottomRight = newValue
            default: bottomLeft = newValue
            }
        }
    }

    var points: [CGPoint] { [topLeft, topRight, bottomRight, bottomLeft] }

    var center: CGPoint {
        CGPoint(x: points.map(\.x).reduce(0, +) / 4, y: points.map(\.y).reduce(0, +) / 4)
    }

    /// Aire (formule du lacet), en unités normalisées.
    var area: CGFloat {
        let p = points
        var s: CGFloat = 0
        for i in 0..<4 {
            let a = p[i], b = p[(i + 1) % 4]
            s += a.x * b.y - b.x * a.y
        }
        return abs(s) / 2
    }

    /// Le point (coordonnées normalisées) est-il dans le quadrilatère ?
    func contains(_ p: CGPoint) -> Bool {
        let pts = points
        var inside = false
        var j = 3
        for i in 0..<4 {
            let a = pts[i], b = pts[j]
            if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
            j = i
        }
        return inside
    }

    /// Rapproche ce quad d'un autre (moyenne glissante, `amount` = part du nouveau).
    func blended(toward o: Quad, amount: CGFloat) -> Quad {
        func mix(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * amount, y: a.y + (b.y - a.y) * amount) }
        return Quad(topLeft: mix(topLeft, o.topLeft), topRight: mix(topRight, o.topRight),
                    bottomRight: mix(bottomRight, o.bottomRight), bottomLeft: mix(bottomLeft, o.bottomLeft))
    }

    /// Plus grand déplacement d'un coin entre deux quads.
    func maxDistance(to o: Quad) -> CGFloat {
        zip(points, o.points).map { hypot($0.x - $1.x, $0.y - $1.y) }.max() ?? 0
    }
}

/// Une page du carnet : photo de diapo (rognée + texte reconnu), page vierge ou couverture, plus les notes.
struct Slide: Codable, Identifiable, Equatable {
    var id: UUID
    var hasPhoto = true
    var quad: Quad
    var detectedQuad: Quad
    var enhance: Bool
    var text: String
    var ocrText: String
    var createdAt: Date
    var version: Int
    var textBoxes: [TextBox] = []
    var blocks: [PageBlock] = []
    var exportedAt: Date?          // ancien suivi d'envoi, conservé pour la compatibilité des carnets
    var paper: String?             // motif (nil = défaut du carnet)
    var tone: String?              // teinte du papier (nil = défaut du carnet)
    var isCover = false            // page de couverture
    var images: [PageImage] = []   // images libres (déplaçables, redimensionnables)
    var photos: [SlidePhoto] = []  // photos de diapo posées sur la page (rognées, avec leur texte)
    // Champs optionnels (lecture tolérante : absents des anciens fichiers).
    var landscape: Bool?           // page en paysage
    var keyboardMargin: CGFloat?   // marge horizontale supplémentaire propre à la page
    var richText: Data?            // page « écriture clavier » : texte mis en forme (JSON)
    var pdfAspect: CGFloat?        // page importée d'un PDF (hauteur / largeur) ; fichier « <id>-page.pdf »
    var bookmarked: Bool?          // page marquée (marque-page)
    var tables: [PageTable]?       // tableaux posés sur la page
    var aiChat: [AIChatMessage]?   // volet IA de la page (mode cours) : notes et questions-réponses
    var lecture: LectureTemplate?  // page « à cadres » du mode cours : diapos dans leurs cadres, notes alignées
    var lectureNoteOverrides: [Int: LectureNoteOverride]? // index de la région, jamais identifiant de la photo

    var isLandscape: Bool { landscape ?? false }
    var isPDF: Bool { pdfAspect != nil }
    var pageWidth: CGFloat { isLandscape ? PageMetrics.minHeight : PageMetrics.width }
    var pageMinHeight: CGFloat {
        if let a = pdfAspect { return (pageWidth * a).rounded() }      // la page garde les proportions du PDF
        return isLandscape ? PageMetrics.width : PageMetrics.minHeight
    }
    var isKeyboard: Bool { paper == PaperStyle.keyboard.rawValue }

    /// Géométrie dérivée du modèle de cours, y compris pour les anciens carnets.
    /// Les collisions historiques et les photos libres restent intactes.
    func aligningLecturePhotos() -> Self {
        guard let lecture else { return self }
        let slots = lecture.frames.slots
        let counts = Dictionary(grouping: photos.compactMap(\.slot), by: { $0 })
        var result = self
        for i in photos.indices {
            guard let slot = photos[i].slot, slots.indices.contains(slot), counts[slot]?.count == 1 else { continue }
            result.photos[i].alignInLectureFrame(slots[slot])
        }
        return result
    }

    /// Tout le texte lisible de la page (diapo, photos, zones de texte, blocs IA) : recherche, flashcards.
    var allText: [String] {
        let photoText = photos.map(\.text) + photos.compactMap(\.aiTranscription)
        return [text] + photoText + photos.flatMap { $0.notes.map(\.text) }
            + textBoxes.map(\.text) + blocks.filter { $0.kind == .text }.map(\.text)
            + (isKeyboard ? [RichText.plainText(richText)] : [])
            + (isPDF ? [ocrText] : [])                     // texte du PDF importé (recherche, flashcards, IA)
    }
}

/// Photo de diapo posée librement sur une page : image rognée + texte reconnu (affichable ou non).
/// Fichiers : « <id>-photo-original » (photo brute, pour re-rogner) et « <id>-photo.jpg » (rognée).
struct SlidePhoto: Codable, Identifiable, Equatable {
    var id = UUID()
    var origin: CGPoint                 // coin haut-gauche (coordonnées de page)
    var width: CGFloat
    var aspect: CGFloat                 // largeur / hauteur de l'image rognée
    var text = ""
    var ocrText = ""
    var showText = true
    var quad = Quad.full
    var detectedQuad = Quad.full
    var enhance = true
    var version = 0
    var captureWarning: String? = nil  // photo de cours à vérifier ; anciens fichiers compatibles
    // UUID du cadre stable ; chaque révision photo a ses propres fichiers.
    var captureMediaID: UUID? = nil
    var captureMediaHistory: [UUID]? = nil
    // La dérivée affichée utilise les pixels de deux originaux. Les deux sont conservés.
    var captureComposite: Bool? = nil
    var mediaID: UUID { captureMediaID ?? id }
    var retainedMediaIDs: [UUID] {
        var seen = Set<UUID>()
        return ([id] + (captureMediaHistory ?? []) + [mediaID]).filter { seen.insert($0).inserted }
    }
    mutating func clearCaptureRevision() { captureMediaID = nil; captureMediaHistory = nil; captureComposite = nil }

    /// Copier tous les médias avant de publier une nouvelle référence ; le
    /// remappage évite les collisions et conserve la provenance des composites.
    func duplicatingMedia(_ write: (UUID, UUID) throws -> Void) rethrows -> Self {
        var copy = self; copy.id = UUID()
        var ids = [id: copy.id]
        for old in retainedMediaIDs {
            let new = ids[old] ?? UUID()
            ids[old] = new
            try write(old, new)
        }
        copy.captureMediaID = captureMediaID.flatMap { ids[$0] }
        copy.captureMediaHistory = captureMediaHistory?.compactMap { ids[$0] }
        return copy
    }
    var notes: [SideNote] = []          // notes en marge générées par l'IA
    var aiTranscription: String?        // lecture fidèle de l'image par IA, distincte de l'OCR et du texte édité
    var showNotes = true
    var diagram: DiagramSpec?           // schéma refait à neuf (structure + texte exact de la diapo)
    var rotation: Double?               // radians (pivoter)
    var layerOrder: Int?          // ordre facultatif entre objets, anciens fichiers compatibles
    /// Taille choisie à la main pour le texte de la diapo / les notes de l'IA (pt), indépendante de la photo.
    /// nil = automatique (suit la photo et s'ajuste pour tenir sur la page).
    var textSize: CGFloat?
    var notesSize: CGFloat?
    /// Les notes de l'IA sont affichées dans une zone de texte à part (déplaçable, élargissable), plus sous la photo.
    var notesInBox: Bool?
    /// Cadre du mode cours occupé par la photo (page à cadres) ; nil = photo libre.
    var slot: Int?
    /// Rapport du cadre, dérivé du template et recalculable à la lecture.
    /// L'aspect de l'image source reste indépendant ; ancien format accepté.
    var slotFrameAspect: CGFloat? = nil

    mutating func alignInLectureFrame(_ rect: CGRect) {
        guard slot != nil, rect.width > 0, rect.height > 0 else { return }
        origin = rect.origin
        width = rect.width
        slotFrameAspect = rect.width / rect.height
        rotation = nil
    }

    static let baseWidth: CGFloat = PageMetrics.width - 2 * PageMetrics.margin

    var imageHeight: CGFloat { width / max((slot != nil ? slotFrameAspect : nil) ?? aspect, 0.01) }
    var scale: CGFloat { width / Self.baseWidth }
    /// Taille de base du texte sous les photos, pour une photo pleine largeur (Réglages › Pages, 8 à 16 pt).
    static let captionSizeKey = "photo.captionSize"
    static var captionSize: CGFloat {
        let s = UserDefaults.standard.double(forKey: captionSizeKey)
        return s >= 8 ? CGFloat(min(s, 16)) : 11
    }
    /// Taille la plus petite permise quand le texte est long (reste lisible, surtout en zoomant).
    static let minCaptionSize: CGFloat = 6

    /// Taille du texte de la diapo sous la photo : choisie à la main, sinon automatique.
    var fontSize: CGFloat { textSize ?? autoSize }
    /// Taille des notes de l'IA : choisie à la main, sinon automatique.
    var notesFontSize: CGFloat { notesSize ?? autoSize }
    static let manualSizeRange: ClosedRange<CGFloat> = 5...48

    /// Taille automatique (texte lu et notes de l'IA) :
    /// - proportionnelle à la largeur de la photo (une petite photo a un petit texte) ;
    /// - réduite automatiquement si le texte est long, pour que la photo et son texte tiennent sur une page.
    /// Aucun texte n'est jamais coupé : au pire, la taille minimale est gardée et la page s'allonge.
    /// Une partie réglée à la main garde sa taille ; seule la partie automatique s'ajuste.
    var autoSize: CGFloat {
        let base = max(Self.captionSize * scale, Self.minCaptionSize)
        if textSize != nil && notesSize != nil { return base }
        var nh = Hasher()
        if showNotes { for n in notes { nh.combine(n.kind.rawValue); nh.combine(n.text); nh.combine(n.details); nh.combine(n.showsDetailOnPage) } }
        nh.combine(notesInBox ?? false)
        let key = FitKey(text: displayedText, showText: showText, notes: nh.finalize(), width: width,
                         imageHeight: imageHeight, diagram: diagramHeight, base: base, textSize: textSize, notesSize: notesSize)
        if let cached = SlidePhoto.cached(key) { return cached }
        // Place disponible sous l'image : une page (marges comprises), à l'échelle de la photo ; au moins 60 % de l'image.
        let budget = max((PageMetrics.minHeight - 2 * PageMetrics.margin) * scale - imageHeight - diagramHeight,
                         imageHeight * 0.6)
        var size = base
        for _ in 0..<3 {
            let h = extraHeight(fontSize: size)
            guard h > budget, size > Self.minCaptionSize else { break }
            // Hauteur ≈ proportionnelle au carré de la taille (lignes plus hautes ET plus nombreuses).
            size = max(Self.minCaptionSize, size * sqrt(budget / h) * 0.98)
        }
        size = (size * 4).rounded(.down) / 4
        SlidePhoto.store(size, for: key)
        return size
    }

    private struct FitKey: Hashable, Sendable {
        let text: String
        let showText: Bool
        let notes: Int
        let width: CGFloat
        let imageHeight: CGFloat
        let diagram: CGFloat
        let base: CGFloat
        let textSize: CGFloat?
        let notesSize: CGFloat?
    }
    // Mesures mémorisées (le calcul de mise en page est appelé souvent) ; verrou : l'export peut mesurer en parallèle.
    private static let fitCache = OSAllocatedUnfairLock(initialState: [FitKey: CGFloat]())
    private static func cached(_ key: FitKey) -> CGFloat? {
        fitCache.withLock { $0[key] }
    }
    private static func store(_ size: CGFloat, for key: FitKey) {
        fitCache.withLock { cache in
            if cache.count > 400 { cache.removeAll() }
            cache[key] = size
        }
    }

    /// Hauteur du texte et des notes pour une taille automatique donnée (les tailles choisies à la main restent).
    private func extraHeight(fontSize size: CGFloat) -> CGFloat {
        textHeight(fontSize: textSize ?? size) + notesHeight(fontSize: notesSize ?? size)
    }
    var spacing: CGFloat { 8 * scale }

    /// Le schéma est pris en charge (redessiné ou expliqué en détail) : ses étiquettes brutes ne sont plus affichées.
    var schemaHandled: Bool {
        (diagram != nil && showNotes) || (showNotes && notes.contains { $0.kind == .schema && !$0.details.isEmpty })
    }

    /// Texte affiché sous la photo (le texte complet reste toujours enregistré).
    var displayedText: String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard schemaHandled else { return t }
        return t.components(separatedBy: TextRecognizer.diagramMarker)[0].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Hauteur du schéma refait (carte comprise).
    var diagramHeight: CGFloat {
        guard showNotes, let diagram else { return 0 }
        let inner = width - 2 * SideNoteLayout.padding * scale
        return SideNoteLayout.topGap * scale + DiagramLayout.make(diagram, width: inner, scale: scale).size.height
            + SideNoteLayout.header * scale + 2 * SideNoteLayout.padding * scale
    }

    /// Hauteur du texte affiché sous l'image.
    var textHeight: CGFloat { textHeight(fontSize: fontSize) }

    private func textHeight(fontSize size: CGFloat) -> CGFloat {
        let t = displayedText
        guard showText, !t.isEmpty else { return 0 }
        let rect = (t as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: UIFont.systemFont(ofSize: size)], context: nil)
        return ceil(rect.height * 1.12) + spacing
    }

    /// Hauteur des notes en marge (cartes colorées sous la photo).
    var notesHeight: CGFloat { notesHeight(fontSize: notesFontSize) }

    private func notesHeight(fontSize size: CGFloat) -> CGFloat {
        guard showNotes, !notes.isEmpty, notesInBox != true else { return 0 }
        let font = UIFont.systemFont(ofSize: size * 0.95)
        let bulletWidth = width - 2 * SideNoteLayout.padding * scale - SideNoteLayout.indent * scale
        var total = SideNoteLayout.topGap * scale
        for n in notes {
            var h = SideNoteLayout.header * scale + 2 * SideNoteLayout.padding * scale
            if n.showsDetailOnPage {
                let plain = AIMarkdown.plain(n.details) as NSString
                let r = plain.boundingRect(with: CGSize(width: width - 2 * SideNoteLayout.padding * scale, height: .greatestFiniteMagnitude),
                                           options: [.usesLineFragmentOrigin, .usesFontLeading],
                                           attributes: [.font: font], context: nil)
                total += h + ceil(r.height * 1.18) + SideNoteLayout.cardGap * scale
                continue
            }
            for b in n.bullets {
                let plain = AIMarkdown.plain(b) as NSString
                let r = plain.boundingRect(with: CGSize(width: bulletWidth, height: .greatestFiniteMagnitude),
                                           options: [.usesLineFragmentOrigin, .usesFontLeading],
                                           attributes: [.font: font], context: nil)
                h += ceil(r.height * 1.18) + SideNoteLayout.bulletGap * scale
            }
            total += h + SideNoteLayout.cardGap * scale
        }
        return ceil(total)
    }

    var frame: CGRect {
        CGRect(x: origin.x, y: origin.y, width: width, height: imageHeight + textHeight + diagramHeight + notesHeight)
    }
}

/// Mesures communes à l'affichage des notes et au calcul de leur hauteur (page aérée et régulière).
enum SideNoteLayout {
    static let topGap: CGFloat = 14      // espace entre la diapo (ou son texte) et les notes
    static let cardGap: CGFloat = 12     // espace entre deux notes
    static let padding: CGFloat = 12     // marge intérieure d'une note
    static let header: CGFloat = 22      // titre de la note
    static let indent: CGFloat = 14      // retrait des puces
    static let bulletGap: CGFloat = 5    // espace entre deux puces
}

/// Note en marge d'une diapo : complément, réexplication, schéma, correction.
struct SideNote: Codable, Identifiable, Equatable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case complement, reexplain, schema, correction
        var id: String { rawValue }
        var title: String {
            switch self {
            case .complement: return "Complément d'information"
            case .reexplain: return "Réexpliqué simplement"
            case .schema: return "Le schéma expliqué"
            case .correction: return "Correction"
            }
        }
        var icon: String {
            switch self {
            case .complement: return "plus.magnifyingglass"
            case .reexplain: return "lightbulb"
            case .schema: return "chart.bar.doc.horizontal"
            case .correction: return "checkmark.seal"
            }
        }
        var colorHex: String {
            switch self {
            case .complement: return "#0A5BD7"
            case .reexplain: return "#C77700"
            case .schema: return "#5856D6"
            case .correction: return "#1F9D48"
            }
        }
    }
    var id = UUID()
    var kind: Kind
    var text: String                    // l'essentiel : 2 à 4 puces courtes, affichées sur la page
    var details = ""                    // l'explication complète, dans la fiche de la photo

    /// L'explication du schéma s'affiche en entier sur la page (réglage « explication détaillée »).
    var showsDetailOnPage: Bool { kind == .schema && !details.isEmpty && SideNotes.diagramMode != .redraw }

    /// Puces de l'essentiel, sans les marqueurs « • » / « - ».
    var bullets: [String] {
        text.split(separator: "\n").map {
            $0.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "•-–*· "))
        }.filter { !$0.isEmpty }
    }
}

extension SideNote {
    private enum CodingKeys: String, CodingKey { case id, kind, text, details }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(UUID.self, forKey: .id), kind: try c.decode(Kind.self, forKey: .kind),
                  text: try c.decode(String.self, forKey: .text))
        details = try c.decodeIfPresent(String.self, forKey: .details) ?? ""
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(kind, forKey: .kind)
        try c.encode(text, forKey: .text); try c.encode(details, forKey: .details)
    }
}

/// Lecture tolérante : les photos enregistrées avant l'ajout des notes restent lisibles.
extension SlidePhoto {
    private enum CodingKeys: String, CodingKey {
        case id, origin, width, aspect, text, ocrText, showText, quad, detectedQuad, enhance, version, notes, showNotes, diagram, rotation
        case textSize, notesSize, notesInBox, slot, slotFrameAspect, aiTranscription
        // RG-150 : métadonnées de capture facultatives (RG-146/147/148) ; absentes des anciens fichiers.
        case captureWarning, captureMediaID, captureMediaHistory, captureComposite
        // RG-154 : ordre de superposition entre objets (#40) ; absent des anciens fichiers.
        case layerOrder
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(UUID.self, forKey: .id),
                  origin: try c.decode(CGPoint.self, forKey: .origin),
                  width: try c.decode(CGFloat.self, forKey: .width),
                  aspect: try c.decode(CGFloat.self, forKey: .aspect))
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        ocrText = try c.decodeIfPresent(String.self, forKey: .ocrText) ?? ""
        showText = try c.decodeIfPresent(Bool.self, forKey: .showText) ?? true
        quad = try c.decodeIfPresent(Quad.self, forKey: .quad) ?? .full
        detectedQuad = try c.decodeIfPresent(Quad.self, forKey: .detectedQuad) ?? .full
        enhance = try c.decodeIfPresent(Bool.self, forKey: .enhance) ?? true
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 0
        notes = try c.decodeIfPresent([SideNote].self, forKey: .notes) ?? []
        aiTranscription = try c.decodeIfPresent(String.self, forKey: .aiTranscription)
        showNotes = try c.decodeIfPresent(Bool.self, forKey: .showNotes) ?? true
        diagram = try c.decodeIfPresent(DiagramSpec.self, forKey: .diagram)
        rotation = try c.decodeIfPresent(Double.self, forKey: .rotation)
        textSize = try c.decodeIfPresent(CGFloat.self, forKey: .textSize)
        notesSize = try c.decodeIfPresent(CGFloat.self, forKey: .notesSize)
        notesInBox = try c.decodeIfPresent(Bool.self, forKey: .notesInBox)
        slot = try? c.decodeIfPresent(Int.self, forKey: .slot)
        // Valeur dérivée facultative : un ancien fichier ou une valeur invalide
        // reste lisible et le cadre sera recalculé depuis le template.
        if let ratio = try? c.decodeIfPresent(CGFloat.self, forKey: .slotFrameAspect),
           ratio.isFinite, ratio > 0, slot != nil {
            slotFrameAspect = ratio
        }
        // RG-150 : lecture tolérante ; une valeur illisible n'empêche jamais d'ouvrir la photo.
        captureWarning = (try? c.decodeIfPresent(String.self, forKey: .captureWarning)) ?? nil
        captureMediaID = (try? c.decodeIfPresent(UUID.self, forKey: .captureMediaID)) ?? nil
        if let history = (try? c.decodeIfPresent([UUID].self, forKey: .captureMediaHistory)) ?? nil, !history.isEmpty {
            captureMediaHistory = history
        }
        if (try? c.decodeIfPresent(Bool.self, forKey: .captureComposite)) == true { captureComposite = true }
        layerOrder = (try? c.decodeIfPresent(Int.self, forKey: .layerOrder)) ?? nil
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(origin, forKey: .origin)
        try c.encode(width, forKey: .width); try c.encode(aspect, forKey: .aspect)
        try c.encode(text, forKey: .text); try c.encode(ocrText, forKey: .ocrText)
        try c.encode(showText, forKey: .showText); try c.encode(quad, forKey: .quad)
        try c.encode(detectedQuad, forKey: .detectedQuad); try c.encode(enhance, forKey: .enhance)
        try c.encode(version, forKey: .version); try c.encode(notes, forKey: .notes)
        try c.encodeIfPresent(aiTranscription, forKey: .aiTranscription)
        try c.encode(showNotes, forKey: .showNotes)
        try c.encodeIfPresent(diagram, forKey: .diagram)
        try c.encodeIfPresent(rotation, forKey: .rotation)
        try c.encodeIfPresent(textSize, forKey: .textSize)
        try c.encodeIfPresent(notesSize, forKey: .notesSize)
        try c.encodeIfPresent(notesInBox, forKey: .notesInBox)
        try c.encodeIfPresent(slot, forKey: .slot)
        if slot != nil, let ratio = slotFrameAspect, ratio.isFinite, ratio > 0 {
            try c.encode(ratio, forKey: .slotFrameAspect)
        }
        // RG-150 : écrites seulement si présentes ; un carnet sans révision garde exactement l'ancien JSON.
        try c.encodeIfPresent(captureWarning, forKey: .captureWarning)
        try c.encodeIfPresent(captureMediaID, forKey: .captureMediaID)
        if let history = captureMediaHistory, !history.isEmpty { try c.encode(history, forKey: .captureMediaHistory) }
        if captureComposite == true { try c.encode(true, forKey: .captureComposite) }
        try c.encodeIfPresent(layerOrder, forKey: .layerOrder)
    }
}

/// Motif du papier.
enum PaperStyle: String, CaseIterable, Identifiable, Codable {
    case blank, lined, grid, dotted, keyboard
    static let key = "paperStyle"
    var id: String { rawValue }

    static var defaultStyle: PaperStyle {
        PaperStyle(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .lined
    }

    var icon: String {
        switch self {
        case .blank: return "doc"
        case .lined: return "line.3.horizontal"
        case .grid: return "grid"
        case .dotted: return "circle.grid.3x3"
        case .keyboard: return "keyboard"
        }
    }
    var label: String {
        switch self {
        case .blank: return "Vierge"
        case .lined: return "Ligné"
        case .grid: return "Quadrillé"
        case .dotted: return "Pointillé"
        case .keyboard: return "Écriture clavier"
        }
    }
}

/// Teinte / texture du papier.
enum PaperTone: String, CaseIterable, Identifiable, Codable {
    case white, grain, cream, night
    static let key = "paperTone"
    var id: String { rawValue }

    static var defaultTone: PaperTone {
        PaperTone(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .white
    }

    var label: String {
        switch self {
        case .white: return "Blanc"
        case .grain: return "Granuleux"
        case .cream: return "Crème"
        case .night: return "Nuit"
        }
    }
    /// Papier sombre (motifs et texte clairs).
    var isDark: Bool { self == .night }

    var hex: String {
        switch self {
        case .white: return "#FFFFFF"
        case .grain: return "#F7F5F0"
        case .cream: return "#FBF4DF"
        case .night: return "#1C1B22"       // presque noir : écrire en couleurs claires
        }
    }
}

/// Papier effectif d'une page (page > carnet > réglage général).
struct PaperSpec: Equatable {
    var style: PaperStyle
    var tone: PaperTone

    static func of(_ slide: Slide, in doc: ScanDocument?) -> PaperSpec {
        PaperSpec(style: slide.paper.flatMap(PaperStyle.init(rawValue:))
                        ?? doc?.defaultPaper.flatMap(PaperStyle.init(rawValue:)) ?? .defaultStyle,
                  tone: slide.tone.flatMap(PaperTone.init(rawValue:))
                        ?? doc?.defaultTone.flatMap(PaperTone.init(rawValue:)) ?? .defaultTone)
    }
}

/// Zone de texte libre posée sur la page (coordonnées de page, en points).
struct TextBox: Codable, Identifiable, Equatable {
    var id = UUID()
    var text = ""
    var center: CGPoint
    var width: CGFloat = 220
    var fontSize: CGFloat = 14
    var fontFamily: String?        // nil = police système (anciens carnets)
    var colorHex = "#1C1C1E"
    var rotation: Double?          // radians (pivoter)
    var layerOrder: Int?          // ordre facultatif entre objets, anciens fichiers compatibles
    /// Police ajustée à la page : `fontSize` est la taille souhaitée, réduite si la zone dépasserait le bas de la page.
    var autoFit: Bool?
    /// Ancienne zone écrite par l'IA (avant RG-176) : texte en markdown (gras en **…**), fond léger.
    /// Convertie en texte normal dès qu'on la touche avec l'outil Texte.
    var ai: Bool?
    /// RG-176 : zone posée depuis l'IA, en texte normal (sans markdown), modifiable comme une autre.
    /// Sert seulement à la reconnaître (notes d'une photo, texte exclu du contexte envoyé à l'IA).
    var fromAI: Bool?
    /// Photo dont cette zone contient les notes de l'IA (pour la remplacer si on les régénère).
    var sourcePhoto: UUID?
    /// Hauteur choisie à la main (poignées du haut / du bas), marges comprises. nil = la hauteur du texte.
    /// Jamais plus petite que le texte : rien n'est caché.
    var boxHeight: CGFloat?
    var linkURL: String?           // URL facultative, anciens fichiers compatibles
    var lectureNoteLayout: LectureNoteLayout?  // texte lié à une position fixe de cours, indépendant des diapos
    /// RG-177 : marge du bas avant que la police d'une zone ajustée se réduise. nil = 40 pt (pages ordinaires,
    /// anciennes zones) ; 4 pt pour une zone posée ou déplacée sur une page de cours.
    var fitBottom: CGFloat?
}

extension TextBox {
    static let minFitSize: CGFloat = 6

    /// Texte tel qu'affiché (sans les marques markdown des anciennes zones de l'IA, RG-170).
    var plainText: String { ai == true ? AIMarkdown.plain(text) : text }

    /// Zone venue de l'IA, quel que soit son format (ancienne en markdown ou texte normal, RG-176).
    var isFromAI: Bool { ai == true || fromAI == true }

    /// RG-176 : une ancienne zone markdown de l'IA devient une zone de texte normal (aucun mot retiré,
    /// seuls les marqueurs de mise en forme disparaissent). Sans effet sur les autres zones.
    mutating func convertAIMarkdownToPlainText() {
        guard ai == true else { return }
        text = AIMarkdown.plain(text)
        ai = nil
        fromAI = true
    }

    /// Hauteur de la zone (marges comprises) pour une taille de police donnée.
    func height(fontSize size: CGFloat) -> CGFloat {
        let t = plainText.isEmpty ? " " : plainText
        let r = (t as NSString).boundingRect(with: CGSize(width: max(width, 10), height: .greatestFiniteMagnitude),
                                              options: [.usesLineFragmentOrigin, .usesFontLeading],
                                              attributes: [.font: NoteFonts.uiFont(fontFamily, size: size)], context: nil)
        return ceil(r.height * 1.06) + 12
    }

    /// Mise en page d'une zone « ajustée à la page » : le haut de la zone reste en place ; si le texte descendrait
    /// sous la marge du bas, la police est réduite (jusqu'à 6 pt). La largeur ne change jamais la taille de police.
    func fitted(pageHeight: CGFloat) -> (fontSize: CGFloat, frame: CGRect) {
        if let lectureNoteLayout { return (fontSize, lectureNoteLayout.bounds) }
        let base = height(fontSize: fontSize)
        let top = center.y - base / 2
        let available = pageHeight - TextPlacementMargins.fitBottom(stored: fitBottom) - top
        var size = fontSize
        var h = base
        if autoFit == true, h > available {
            for _ in 0..<4 {
                guard h > available, size > Self.minFitSize else { break }
                size = max(Self.minFitSize, size * sqrt(max(available, 1) / h) * 0.98)
                h = height(fontSize: size)
            }
            size = (size * 4).rounded(.down) / 4
            h = height(fontSize: size)
        }
        return (size, CGRect(x: center.x - width / 2 - 6, y: top, width: width + 12, height: max(h, boxHeight ?? 0)))
    }
}

/// Tableau posé sur la page (coordonnées de page) : cellules de texte, lignes qui s'agrandissent avec le texte.
struct PageTable: Codable, Identifiable, Equatable {
    var id = UUID()
    var origin: CGPoint
    var columnWidths: [CGFloat]
    var cells: [[String]]                 // [ligne][colonne]
    var fontSize: CGFloat = 12
    var headerRow = true
    var colorHex = "#544575"          // bordure
    var headerHex: String?            // couleur de l'en-tête (sinon celle de la bordure)
    var rotation: Double?             // radians (pivoter)
    var layerOrder: Int?          // ordre facultatif entre objets, anciens fichiers compatibles

    static let padding: CGFloat = 6
    static let minRow: CGFloat = 26

    var rows: Int { cells.count }
    var columns: Int { columnWidths.count }
    var width: CGFloat { columnWidths.reduce(0, +) }

    /// Hauteur de chaque ligne (la plus haute de ses cellules).
    var rowHeights: [CGFloat] {
        cells.enumerated().map { r, row in
            let font = UIFont.systemFont(ofSize: fontSize, weight: (headerRow && r == 0) ? .semibold : .regular)
            let h = row.enumerated().map { c, text -> CGFloat in
                let w = (columnWidths.indices.contains(c) ? columnWidths[c] : 80) - 2 * Self.padding
                let rect = ((text.isEmpty ? " " : text) as NSString).boundingRect(
                    with: CGSize(width: max(w, 10), height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font], context: nil)
                return ceil(rect.height) + 2 * Self.padding
            }.max() ?? Self.minRow
            return max(h, Self.minRow)
        }
    }
    var height: CGFloat { rowHeights.reduce(0, +) }
    var frame: CGRect { CGRect(origin: origin, size: CGSize(width: width, height: height)) }

    static func make(rows: Int, columns: Int, at origin: CGPoint, width: CGFloat) -> PageTable {
        PageTable(origin: origin, columnWidths: Array(repeating: (width / CGFloat(max(columns, 1))).rounded(), count: columns),
                  cells: Array(repeating: Array(repeating: "", count: columns), count: rows))
    }
}

/// Image libre posée sur la page (fichier « <id>-img.jpg »).
struct PageImage: Codable, Identifiable, Equatable {
    var id = UUID()
    var center: CGPoint
    var width: CGFloat
    var aspect: CGFloat            // largeur / hauteur
    var rotation: Double?          // radians (pivoter)
    var layerOrder: Int?          // ordre facultatif entre objets, anciens fichiers compatibles
    /// 0 sous texte et encre ; 1 au-dessus du clavier, sous encre (ancien format) ; 2 devant les deux.
    /// Une nouvelle image est au premier plan ; un ancien JSON sans clé reste au plan historique.
    var writingPlane: Int? = 2
    var plane: Int { min(2, max(0, writingPlane ?? 1)) }
    var height: CGFloat { width / max(aspect, 0.01) }
    var frame: CGRect { CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height) }
}

/// Bloc ajouté sous le texte de la diapo (réponse ou image de l'assistant IA).
struct PageBlock: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case text, image }
    var id = UUID()
    var kind: Kind
    var title: String
    var text = ""
}

enum PageMetrics {
    static let width: CGFloat = 595      // largeur A4 en points
    static let minHeight: CGFloat = 842  // hauteur A4 : taille fixe, les objets s'adaptent à la page
    static let margin: CGFloat = 40
}

struct Flashcard: Codable, Identifiable, Equatable {
    var id = UUID()
    var question: String
    var answer: String
    var known: Bool?
}

struct FlashcardDeck: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var createdAt = Date()
    var cards: [Flashcard]
}

struct ScanDocument: Codable, Identifiable, Equatable {
    var id: UUID
    var title: String
    var createdAt: Date
    var updatedAt: Date
    var slides: [Slide]
    var coverHex: String?
    var folderID: UUID?
    var defaultPaper: String?
    var defaultTone: String?
    var deletedAt: Date?           // dans la corbeille depuis…
    var decks: [FlashcardDeck] = []
    var horizontal: Bool?          // pages côte à côte (défilement horizontal)
    var landscape: Bool?           // orientation des nouvelles pages
    var favorite: Bool?            // carnet favori (accueil)
    var coverFont: String?         // police du titre de la couverture
    var coverStyle: String?        // style de la page de garde (CoverStyle)
    var aiNotes: Bool?             // notes de l'IA automatiques après une photo (nil = réglage général)
    var lectureLayout: String?     // mode cours : « stack » (photo au-dessus) ou « side » (photo à gauche, texte à droite)
    var aiInPanel: Bool?           // notes de l'IA dans le volet à côté de la page (et non sur la page)
    var showSlideText: Bool?       // texte lu affiché sous la photo (nil = réglage général)
    var schemaText: Bool?          // garder le texte des schémas (nil = réglage général)
    var keyboardFingerLasso: Bool? // nil = lasso au stylet uniquement
    var coverLabel: String?        // étiquette du titre de la couverture (CoverLabel) ; nil = celle du style
    var captureRequest: CaptureRequest?   // photo demandée par un appareil (le Mac) à un autre (iPhone, iPad)
    var lectureTemplate: LectureTemplate? // mode cours : modèle des nouvelles pages à cadres (nil = ancien mode cours)
    var pressureCurve: [Double]? // nil : réponse historique linéaire
    var lectureNoteAppearance: LectureNoteAppearance?
    var typingFont: String? = nil
    var typingSize: CGFloat? = nil
}

/// Mode cours : modèle d'une page « à cadres ». Les diapos vont dans des cadres (1 à 4), les notes dans des
/// zones alignées : à droite en portrait, en dessous en paysage. Lecture tolérante (champs absents = défaut).
struct LectureTemplate: Codable, Equatable {
    var landscape = false
    var count = 2                   // diapos par page (1 à 4)
    var ratio = "16:9"              // « 16:9 », « 4:3 » ou « 3:4 » (diapo en portrait)
    var large = true                // une seule diapo : grande (moitié de page) ou compacte
    var keyboardNotes = false       // notes au clavier (zones de texte calées dans les zones de notes)

    static let ratios = ["16:9", "4:3", "3:4"]
    /// Encadré (teinte violette et bord) autour des zones de notes des pages de cours : préférence de l'appareil,
    /// appliquée à toutes les pages de cours (rien n'est enregistré dans les carnets).
    static let noteFramesKey = "lecture.noteFrames"
    static var legacyNoteAppearance: LectureNoteAppearance {
        LectureNoteAppearance(visible: UserDefaults.standard.object(forKey: noteFramesKey) as? Bool ?? true)
    }
    var aspect: CGFloat { ratio == "4:3" ? 4.0 / 3.0 : ratio == "3:4" ? 3.0 / 4.0 : 16.0 / 9.0 }
    var pageSize: CGSize {
        landscape ? CGSize(width: PageMetrics.minHeight, height: PageMetrics.width)
                  : CGSize(width: PageMetrics.width, height: PageMetrics.minHeight)
    }
    var frames: LectureGrid.Frames {
        LectureGrid.frames(page: pageSize, landscape: landscape, count: count, aspect: aspect, large: large)
    }

    var noteRegions: [LectureGrid.NoteRegion] {
        LectureGrid.noteRegions(page: pageSize, landscape: landscape, count: count, aspect: aspect, large: large)
    }

    init() {}

    private enum CodingKeys: String, CodingKey { case landscape, count, ratio, large, keyboardNotes }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        landscape = (try? c.decodeIfPresent(Bool.self, forKey: .landscape)) ?? false
        count = min(max((try? c.decodeIfPresent(Int.self, forKey: .count)) ?? 2, 1), 4)
        let r = (try? c.decodeIfPresent(String.self, forKey: .ratio)) ?? "16:9"
        ratio = Self.ratios.contains(r) ? r : "16:9"
        large = (try? c.decodeIfPresent(Bool.self, forKey: .large)) ?? true
        keyboardNotes = (try? c.decodeIfPresent(Bool.self, forKey: .keyboardNotes)) ?? false
    }
}

/// Photo demandée par un appareil sans caméra utile (le Mac) : l'iPhone ou l'iPad qui a ce carnet ouvert la prend,
/// et elle arrive sur la page affichée par l'appareil qui l'a demandée.
struct CaptureRequest: Codable, Equatable {
    var id: UUID
    var page: UUID?          // page affichée sur l'appareil qui demande
    var from: String         // « Mac », « iPad »…
    var device: String       // appareil qui demande (on ne se répond pas à soi-même)
    var date: Date
}

/// Message du volet IA d'une page : question de l'étudiant ou réponse de l'IA.
struct AIChatMessage: Codable, Identifiable, Equatable {
    enum Role: String, Codable { case user, ai }
    var id = UUID()
    var role: Role
    var text: String
    var date = Date()
}

/// Dossier de la bibliothèque, avec icône personnalisable (symbole ou emoji) au centre.
struct LibraryFolder: Codable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var name: String
    var icon = "book.closed.fill"  // nom de symbole SF, ou un emoji
    var colorHex = "#4F6D8F"
    var parentID: UUID?
    var createdAt = Date()
    var favorite: Bool?
    var deletedAt: Date? = nil       // racine d'un dossier mis à la corbeille, sans déplacer ses enfants
    /// Forme du dossier (`Collection2026.folderStyles`) ; nil = dossier classique. Une ancienne version
    /// ignore ce champ et affiche le dossier classique.
    var style: String? = nil

    /// Les noms de symboles SF sont en ASCII ; un emoji ne l'est pas.
    var iconIsEmoji: Bool { !icon.isEmpty && !icon.allSatisfy(\.isASCII) }
}


/// Schéma refait à neuf : boîtes (texte exact de la diapo), niveaux de haut en bas, flèches.
struct DiagramSpec: Codable, Equatable {
    struct Node: Codable, Equatable { var id: String; var label: String; var level: Int; var kind: String? }
    struct Edge: Codable, Equatable { var from: String; var to: String; var label: String? }
    var title: String?
    var nodes: [Node]
    var edges: [Edge]
}

/// Mise en page du schéma (partagée entre l'affichage et le calcul de hauteur de la page).
struct DiagramLayout {
    struct Box { let id: String; let label: String; let rect: CGRect; let kind: String? }
    struct Arrow { let from: CGPoint; let to: CGPoint; let label: String? }
    let boxes: [Box]
    let arrows: [Arrow]
    let size: CGSize
    let titleHeight: CGFloat

    static func fontSize(_ scale: CGFloat) -> CGFloat { max(6, 9.5 * scale) }

    static func textSize(_ s: String, width: CGFloat, font: UIFont) -> CGSize {
        let r = (s as NSString).boundingRect(with: CGSize(width: max(width, 10), height: .greatestFiniteMagnitude),
                                             options: [.usesLineFragmentOrigin, .usesFontLeading],
                                             attributes: [.font: font], context: nil)
        return CGSize(width: ceil(r.width), height: ceil(r.height * 1.1))
    }

    static func make(_ spec: DiagramSpec, width: CGFloat, scale: CGFloat) -> DiagramLayout {
        let font = UIFont.systemFont(ofSize: fontSize(scale), weight: .semibold)
        let pad = 7 * scale, hGap = 10 * scale, vGap = 30 * scale
        var titleH: CGFloat = 0
        if let t = spec.title, !t.isEmpty {
            titleH = textSize(t, width: width, font: .systemFont(ofSize: 10.5 * scale, weight: .bold)).height + 10 * scale
        }
        let levels = Array(Set(spec.nodes.map(\.level))).sorted()
        var y = titleH
        var boxes: [Box] = []
        for lv in levels {
            let row = spec.nodes.filter { $0.level == lv }
            let n = CGFloat(row.count)
            let maxW = max(54 * scale, min(width * 0.48, (width - hGap * (n - 1)) / n))
            let sizes = row.map { node -> CGSize in
                let t = textSize(node.label, width: maxW - 2 * pad, font: font)
                return CGSize(width: min(maxW, t.width + 2 * pad), height: t.height + 2 * pad)
            }
            let rowH = sizes.map(\.height).max() ?? 0
            let total = sizes.map(\.width).reduce(0, +) + hGap * (n - 1)
            var x = max(0, (width - total) / 2)
            for (i, node) in row.enumerated() {
                boxes.append(Box(id: node.id, label: node.label,
                                 rect: CGRect(x: x, y: y + (rowH - sizes[i].height) / 2, width: sizes[i].width, height: sizes[i].height),
                                 kind: node.kind))
                x += sizes[i].width + hGap
            }
            y += rowH + vGap
        }
        let height = boxes.isEmpty ? titleH : y - vGap
        var arrows: [Arrow] = []
        for e in spec.edges {
            guard let a = boxes.first(where: { $0.id == e.from })?.rect, let b = boxes.first(where: { $0.id == e.to })?.rect else { continue }
            if b.minY >= a.maxY {
                arrows.append(Arrow(from: CGPoint(x: a.midX, y: a.maxY), to: CGPoint(x: b.midX, y: b.minY), label: e.label))
            } else if a.minY >= b.maxY {
                arrows.append(Arrow(from: CGPoint(x: a.midX, y: a.minY), to: CGPoint(x: b.midX, y: b.maxY), label: e.label))
            } else if b.minX >= a.maxX {
                arrows.append(Arrow(from: CGPoint(x: a.maxX, y: a.midY), to: CGPoint(x: b.minX, y: b.midY), label: e.label))
            } else {
                arrows.append(Arrow(from: CGPoint(x: a.minX, y: a.midY), to: CGPoint(x: b.maxX, y: b.midY), label: e.label))
            }
        }
        return DiagramLayout(boxes: boxes, arrows: arrows, size: CGSize(width: width, height: height), titleHeight: titleH)
    }
}

extension CGRect {
    /// Cadre englobant ce rectangle tourné de `angle` (radians) autour de son centre.
    func rotatedBounds(_ angle: Double?) -> CGRect {
        guard let a = angle, abs(a) > 0.0001 else { return self }
        let c = CGPoint(x: midX, y: midY)
        let t = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: a).translatedBy(x: -c.x, y: -c.y)
        return applying(t)
    }
}


extension ScanDocument {
    /// Figer les anciens papiers implicites avant de modifier le modèle des futures pages.
    /// Les pages déjà explicites, notamment clavier, ne changent jamais.
    mutating func rememberPaperForNewPages(_ paper: PaperStyle) {
        guard defaultPaper != paper.rawValue else { return }
        let previous = defaultPaper.flatMap(PaperStyle.init(rawValue:)) ?? .defaultStyle
        for i in slides.indices where slides[i].paper == nil {
            // Les anciens carnets clavier sont réparés à l'ouverture. Une page
            // non clavier encore implicite ne doit pas devenir éditable par surprise.
            slides[i].paper = (previous == .keyboard ? PaperStyle.blank : previous).rawValue
        }
        defaultPaper = paper.rawValue
    }

    /// Une action sur une page conserve le papier effectif des autres.
    @discardableResult
    mutating func changePagePaper(_ paper: PaperStyle?, tone: PaperTone?, pageID: UUID,
                                  rememberForNewPages: Bool) -> Bool {
        guard let i = slides.firstIndex(where: { $0.id == pageID }) else { return false }
        let before = self
        if let paper {
            if rememberForNewPages { rememberPaperForNewPages(paper) }
            slides[i].paper = paper.rawValue
        }
        if let tone { slides[i].tone = tone.rawValue }
        return self != before
    }
}


extension ScanDocument {
    /// Uniquement un changement d'ordre, pas un conflit de contenu ou de réglage.
    func differsOnlyByPageOrder(from other: Self) -> Bool {
        guard slides.count == other.slides.count else { return false }
        let pages = Dictionary(other.slides.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        guard pages.count == slides.count, Set(slides.map(\.id)).count == slides.count else { return false }
        var normalized = other
        normalized.slides = slides.compactMap { pages[$0.id] }
        normalized.updatedAt = updatedAt
        return normalized == self
    }
}
