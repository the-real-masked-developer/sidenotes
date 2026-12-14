import UIKit

/// Transition pure utilisée par les deux propriétaires exclusifs du toucher.
enum LectureAIOutsideTap: Equatable {
    case none, showAll, close

    static func action(visible: Bool, filtered: Bool) -> Self {
        guard visible else { return .none }
        return filtered ? .showAll : .close
    }
}

enum LectureAINoteCategory: String, CaseIterable, Identifiable {
    case transcription, explanation, complement, correction
    var id: String { rawValue }
    var title: String {
        switch self {
        case .transcription: return "Retranscription texte"
        case .explanation: return "Explication détaillée et pédagogique"
        case .complement: return "Compléments d'informations utiles"
        case .correction: return "Correction"
        }
    }
    var shortTitle: String {
        switch self {
        case .transcription: return "Retranscription"
        case .explanation: return "Explication détaillée"
        case .complement: return "Compléments"
        case .correction: return "Correction"
        }
    }
    var kinds: [SideNote.Kind] {
        switch self {
        case .transcription: return []
        case .explanation: return [.reexplain, .schema]
        case .complement: return [.complement]
        case .correction: return [.correction]
        }
    }

    func text(for photo: SlidePhoto) -> String? {
        if self == .transcription { return photo.aiTranscription }
        var blocks = photo.notes.filter { kinds.contains($0.kind) }.map { note in
            ([note.kind.title, note.text, note.details]).filter { !$0.isEmpty }.joined(separator: "\n")
        }
        if self == .explanation, let diagram = photo.diagram {
            let nodes = Dictionary(diagram.nodes.map { ($0.id, $0.label) }, uniquingKeysWith: { first, _ in first })
            let links = diagram.edges.map { edge in
                (nodes[edge.from] ?? edge.from) + " → " + (nodes[edge.to] ?? edge.to)
                    + (edge.label.map { " : " + $0 } ?? "")
            }
            blocks.append(([diagram.title ?? "Schéma"] + diagram.nodes.map(\.label) + links).joined(separator: "\n"))
        }
        let result = blocks.joined(separator: "\n\n")
        return result.isEmpty ? nil : result
    }
}

struct LectureAIEntry: Identifiable {
    let pageID: UUID
    let pageNumber: Int
    let slideNumber: Int
    let photo: SlidePhoto
    var id: UUID { photo.id }
    var title: String { "Page \(pageNumber) · Diapo \(slideNumber)" }

    static func ordered(_ photos: [SlidePhoto]) -> [SlidePhoto] {
        photos.sorted { a, b in
            if a.slot != b.slot { return (a.slot ?? Int.max) < (b.slot ?? Int.max) }
            if a.origin.y != b.origin.y { return a.origin.y < b.origin.y }
            if a.origin.x != b.origin.x { return a.origin.x < b.origin.x }
            return a.id.uuidString < b.id.uuidString
        }
    }
}

@MainActor
enum LectureAICompilation {
    static func sections(entries: [LectureAIEntry], categories: Set<LectureAINoteCategory>) -> [String] {
        entries.map { entry in
            let blocks = LectureAINoteCategory.allCases.filter { categories.contains($0) }.map { category in
                // RG-170 : pages compilées sans symboles markdown (texte brut, aucun mot retiré).
                category.title + "\n" + (category.text(for: entry.photo).map(AIMarkdown.plain) ?? "[Contenu non généré]")
            }
            return ([entry.title] + blocks).joined(separator: "\n\n") + "\n\n"
        }
    }

    /// Même moteur TextKit que les notes clavier ; mesure par section, encodage vérifié.
    static func paginate(_ sections: [String], style: RichStyle, size: CGSize) -> [Data]? {
        var result: [Data] = []
        var pending = NSAttributedString()
        func append(_ page: NSAttributedString) -> Bool {
            let data = RichText.encode(page)
            guard !data.isEmpty, RichText.plainText(data) == page.string else { return false }
            result.append(data)
            return true
        }
        for section in sections {
            let combined = NSMutableAttributedString(attributedString: pending)
            combined.append(NSAttributedString(string: section, attributes: style.attributes))
            pending = combined
            while pending.length > 0 {
                let (fit, rest) = RichText.split(pending, size: size)
                if rest.length == 0 { break }
                guard fit.length > 0, rest.length < pending.length, append(fit) else { return nil }
                pending = rest
            }
        }
        if pending.length > 0, !append(pending) { return nil }
        return result
    }
}
