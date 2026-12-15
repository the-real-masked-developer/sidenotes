import Foundation

/// Choix automatique entre Gemini Flash et Flash-Lite selon la complexité de la tâche,
/// pour économiser les requêtes du projet. Les plafonds Google varient selon le modèle, le projet et la période.
@MainActor
enum GeminiRouter {
    enum Mode: String, CaseIterable, Identifiable {
        case auto, lite, flash, manual
        var id: String { rawValue }
        var label: String {
            switch self {
            case .auto: return "Automatique (recommandé)"
            case .lite: return "Toujours Flash-Lite"
            case .flash: return "Toujours Flash"
            case .manual: return "Modèle choisi ci-dessous"
            }
        }
    }

    enum Tier: String { case lite, flash
        var label: String { self == .lite ? "Flash-Lite" : "Flash" }
    }

    /// Ce que l'IA doit faire (sert à estimer la complexité).
    enum Job {
        case sideNotes(slideText: String)
        case action(AIResult.Kind, slideText: String, question: String?)
        case flashcards(contentLength: Int, count: Int)
    }

    struct Choice {
        let model: String
        let tier: Tier?            // nil en mode « modèle choisi »
        let reason: String
        var note: String { "Gemini \(tier?.label ?? model) · \(reason)" }
    }

    static let modeKey = "geminiRouting"
    static let githubFallbackKey = "gemini.allowGitHubFallback"
    // La clé de préférence historique reste lisible ; l'ancien service GitHub Models n'est plus un secours.
    static var mode: Mode { Mode(rawValue: UserDefaults.standard.string(forKey: modeKey) ?? "") ?? .auto }

    // MARK: Complexité

    static func hasDiagram(_ text: String) -> Bool {
        guard let r = text.range(of: TextRecognizer.diagramMarker) else { return false }
        return text[r.upperBound...].split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count >= 3
    }

    static func hasExercise(_ text: String) -> Bool {
        let t = text.lowercased()
        let words = ["exercice", "exercise", "question", "calcul", "calculate", "résou", "solve", "qcm", "quiz",
                     "vrai ou faux", "true or false", "compute", "détermin", "determine", "démontr", "prove", "cas clinique", "case study"]
        if words.contains(where: { t.contains($0) }) { return true }
        return text.split(separator: "\n").contains { $0.trimmingCharacters(in: .whitespaces).hasSuffix("?") }
    }

    // Heuristiques locales, non des limites du fournisseur.
    static let denseSlideLength = 2_500
    static let flashSoftTarget = 18

    static func needs(_ job: Job) -> (Tier, String) {
        switch job {
        case .sideNotes(let text):
            if hasDiagram(text) { return (.flash, "schéma détecté") }
            if hasExercise(text) { return (.flash, "exercice à corriger") }
            if text.count > denseSlideLength { return (.flash, "diapo dense") }
            return (.lite, "diapo textuelle")
        case .action(let kind, let text, let question):
            switch kind {
            case .describe:
                return hasDiagram(text) || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? (.flash, "visuel à analyser") : (.lite, "description simple")
            case .complements, .substitutes:
                return hasDiagram(text) || hasExercise(text) || text.count > denseSlideLength
                    ? (.flash, "explication approfondie") : (.lite, "tâche textuelle")
            case .question:
                let q = (question ?? "").lowercased()
                let deep = ["pourquoi", "why", "démontr", "calcul", "compar", "mécanisme", "mechanism", "pathogen", "physiopath", "case study", "cas clinique", "diagnostic", "raisonnement"].contains { q.contains($0) }
                return deep || q.count > 220 || hasDiagram(text) || text.count > 8_000 ? (.flash, "question de raisonnement") : (.lite, "question simple")
            default: return (.lite, "tâche textuelle")
            }
        case .flashcards(let length, let count):
            return length > 8_000 || count > 30 ? (.flash, "gros volume de cours") : (.lite, "paquet standard")
        }
    }

    // MARK: Modèles — texte/vision stables avec offre Free Tier vérifiée le 15/12/2026

    /// Une liste du catalogue ne prouve ni le tarif ni le quota de la clé. Ne pas choisir automatiquement
    /// un modèle expérimental, image, audio ou payant uniquement en fonction de son nom.
    static func fallbacks(for tier: Tier) -> [String] {
        tier == .lite ? ["gemini-3.5-flash-lite", "gemini-3.1-flash-lite"]
                      : ["gemini-3.8-flash", "gemini-3.6-flash"]
    }

    static func preferredModel(for tier: Tier, available: [String]) -> String {
        let known = fallbacks(for: tier)
        return known.first { available.contains($0) } ?? known[0]
    }

    static func model(for tier: Tier) -> String {
        preferredModel(for: tier, available: ModelCatalog.shared.list(.gemini, .text).map(\.id))
    }

    static func isCoolingDown(_ choice: Choice) -> Bool {
        choice.tier.map { exhausted($0) } ?? false
    }

    // MARK: Choix

    static func choose(_ job: Job) -> Choice {
        switch mode {
        case .lite: return Choice(model: model(for: .lite), tier: .lite, reason: "réglage « toujours Flash-Lite »")
        case .flash: return Choice(model: model(for: .flash), tier: .flash, reason: "réglage « toujours Flash »")
        case .manual:
            let m = UserDefaults.standard.string(forKey: SettingsKeys.geminiModel) ?? SettingsKeys.defaultGeminiModel
            return Choice(model: m, tier: nil, reason: "modèle choisi")
        case .auto:
            let (tier, reason) = needs(job)
            if tier == .flash, !exhausted(.lite), exhausted(.flash) || used(.flash) >= flashSoftTarget {
                return Choice(model: model(for: .lite), tier: .lite, reason: "\(reason), réserve Flash locale")
            }
            if tier == .lite, exhausted(.lite), !exhausted(.flash) {
                return Choice(model: model(for: .flash), tier: .flash, reason: "limite Flash-Lite temporaire")
            }
            return Choice(model: model(for: tier), tier: tier, reason: reason)
        }
    }

    /// Autre modèle à essayer quand le quota du premier est épuisé (erreur 429).
    static func alternative(to choice: Choice) -> Choice? {
        guard mode == .auto, let tier = choice.tier else { return nil }
        let other: Tier = tier == .flash ? .lite : .flash
        guard !exhausted(other) else { return nil }
        return Choice(model: model(for: other), tier: other, reason: "limite \(tier.label) rencontrée")
    }

    // MARK: Compteurs du jour (remise à zéro à minuit, heure du Pacifique, comme chez Google)

    private static var dayKey: String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .current
        let c = cal.dateComponents([.year, .month, .day], from: .now)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    static func used(_ tier: Tier) -> Int { UserDefaults.standard.integer(forKey: "gemini.used.\(tier.rawValue).\(dayKey)") }
    static func exhausted(_ tier: Tier) -> Bool {
        (UserDefaults.standard.object(forKey: "gemini.cooldown.\(tier.rawValue)") as? Date ?? .distantPast) > .now
    }

    static func record(_ choice: Choice) {
        guard let tier = choice.tier else { return }
        let k = "gemini.used.\(tier.rawValue).\(dayKey)"
        UserDefaults.standard.set(used(tier) + 1, forKey: k)
    }

    static func markExhausted(_ choice: Choice) {
        guard let tier = choice.tier else { return }
        UserDefaults.standard.set(Date.now.addingTimeInterval(60), forKey: "gemini.cooldown.\(tier.rawValue)")
    }

    /// Compteurs des réponses réussies sur cet appareil, pas le quota du projet.
    static var usageSummary: String {
        "Réponses sur cet appareil aujourd'hui : Flash \(used(.flash)) · Flash-Lite \(used(.lite)). Quotas réels : Google AI Studio."
    }
}
