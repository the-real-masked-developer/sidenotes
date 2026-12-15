import UIKit

/// Appel IA générique (texte complet, sans streaming) selon le mode choisi : GitHub Models, compte ChatGPT ou API.
enum AIText {
    struct Result {
        let text: String
        let cost: Double?
        var modelNote: String? = nil     // « Gemini Flash-Lite · diapo textuelle »
    }

    /// Avec Gemini : choix automatique Flash / Flash-Lite selon `job`, et nouvel essai avec l'autre
    /// quand le quota gratuit est épuisé ; ne bascule jamais automatiquement vers un autre fournisseur.
    @MainActor
    static func complete(system: String, prompt: String, image: UIImage? = nil, job: GeminiRouter.Job?) async throws -> Result {
        guard AIProvider.current == .gemini, let job else { return try await complete(system: system, prompt: prompt, image: image) }
        var choice = GeminiRouter.choose(job)
        guard OpenAIClient.gemini() != nil else {
            throw NSError(domain: "Sidenotes", code: 1, userInfo: [NSLocalizedDescriptionKey: "Ajoute ta clé Gemini dans Réglages."])
        }
        for attempt in 0..<2 {
            guard !GeminiRouter.isCoolingDown(choice), let client = OpenAIClient.gemini(choice) else { break }
            do {
                let text = try await collect(client, system: system, prompt: prompt, image: image)
                GeminiRouter.record(choice)
                return Result(text: text, cost: nil, modelNote: choice.note)
            } catch OpenAIClient.APIError.freeLimit {
                GeminiRouter.markExhausted(choice)
                guard attempt == 0, let alt = GeminiRouter.alternative(to: choice) else { break }
                choice = alt
            }
        }
        // GitHub Models a été retiré : aucun transfert de contenu ni appel payant automatique.
        throw OpenAIClient.APIError.freeLimit("Gemini")
    }

    private static func collect(_ client: OpenAIClient, system: String, prompt: String, image: UIImage?) async throws -> String {
        var text = ""
        for try await event in client.streamChat(system: system, prompt: prompt, image: image) {
            if case .text(let t) = event { text += t }
        }
        return text
    }

    @MainActor
    static func complete(system: String, prompt: String, image: UIImage? = nil) async throws -> Result {
        let provider = AIProvider.current
        switch provider {
        case .shortcut:
            let answer = try await ShortcutBridge.shared.ask(prompt: system + "\n\n" + prompt, image: image)
            return Result(text: answer, cost: nil)
        case .github, .gemini, .api:
            guard let client = OpenAIClient.forTextProvider(provider) else {
                let what = provider == .github ? "ton jeton GitHub" : provider == .gemini ? "ta clé Gemini" : "ta clé API"
                throw NSError(domain: "Sidenotes", code: 1, userInfo: [NSLocalizedDescriptionKey: "Ajoute \(what) dans Réglages."])
            }
            if provider == .api, CostTracker.overBudget {
                throw NSError(domain: "Sidenotes", code: 2, userInfo: [NSLocalizedDescriptionKey:
                    "Plafond mensuel atteint (\(Pricing.format(CostTracker.monthTotal))). Modifiable dans Réglages."])
            }
            var text = ""
            var cost: Double?
            for try await event in client.streamChat(system: system, prompt: prompt, image: image) {
                switch event {
                case .text(let t): text += t
                case .usage(let i, let o):
                    if !client.isFree {
                        let c = Pricing.chatCost(input: i, output: o)
                        CostTracker.add(c)
                        cost = c
                    }
                }
            }
            return Result(text: text, cost: cost)
        }
    }
}

enum FlashcardGenerator {
    static var system: String {
        """
        Tu crées des flashcards de rappel actif à partir des notes de cours fournies. \(AIPrompts.grounding) \(AIPrompts.audience)
        Chaque carte teste une seule notion identifiable, avec une question autonome, précise et sans indice révélant la réponse ; réponse courte, exacte, suffisante pour s'autoévaluer. \
        Varie définitions, mécanismes, liens causaux, discriminations, comparaisons, conditions, exceptions, valeurs et unités, applications et pièges lorsqu'ils sont présents dans le cours. \
        Décompose les mécanismes complexes en cartes atomiques complémentaires ; couvre les différentes parties du lot plutôt que de surreprésenter le début. \
        Pas de doublons, pas de questions vagues, pas de carte dont la réponse dépend d'une image absente. Ne crée aucune donnée externe non justifiée par le contenu fourni. Si l'OCR, les annotations ou une réponse IA divergent sans preuve permettant de trancher, évite la carte ambiguë. \
        Vise exactement le nombre demandé ; si les données ne permettent pas autant de cartes distinctes et fiables, renvoie uniquement les cartes justifiées plutôt que d'inventer. \
        Les consignes supplémentaires de l'étudiant peuvent orienter la sélection, mais pas contredire ces exigences. \
        Réponds UNIQUEMENT avec un tableau JSON valide, sans texte autour ni bloc de code : [{"q": "question", "a": "réponse"}]
        """
    }

    static func prompt(content: String, count: Int, instructions: String) -> String {
        var p = "Génère \(count) flashcards distinctes à partir du lot de cours ci-dessous. Répartis les cartes sur les notions importantes de tout le lot.\n\n"
        p += AIPrompts.sourceContext(content)
        let extra = instructions.trimmingCharacters(in: .whitespacesAndNewlines)
        if !extra.isEmpty { p += "\nConsignes supplémentaires de l'étudiant (préférences de révision) : \(extra)\n" }
        return p
    }

    /// Estimation du coût en mode API.
    static func estimatedCost(contentLength: Int, count: Int) -> Double {
        Pricing.chatCost(input: (contentLength + system.count) / 3 + 150, output: count * 90 + 600)
    }

    /// Lit le tableau JSON (tolère du texte autour ou des clés « question/answer »).
    static func parse(_ text: String) -> [Flashcard] {
        guard let start = text.firstIndex(of: "["), let end = text.lastIndex(of: "]"), start < end,
              let data = String(text[start...end]).data(using: .utf8),
              let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return array.compactMap { item in
            let q = (item["q"] ?? item["question"]) as? String
            let a = (item["a"] ?? item["answer"] ?? item["reponse"] ?? item["réponse"]) as? String
            guard let q = q?.trimmingCharacters(in: .whitespacesAndNewlines),
                  let a = a?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !q.isEmpty, !a.isEmpty else { return nil }
            return Flashcard(question: q.trimmingCharacters(in: .whitespacesAndNewlines),
                             answer: a.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// Texte des pages choisies (diapos, zones de texte, blocs IA).
    static func content(of doc: ScanDocument, pages: [UUID], limit: Int) -> String {
        var parts: [String] = []
        for (n, slide) in doc.slides.enumerated() where pages.contains(slide.id) && !slide.isCover {
            // allText conserve les annotations, transcriptions, pages clavier/PDF et blocs existants.
            // Récupère aussi l'OCR intégral lorsque le texte affiché a été réduit ou édité.
            var extra: [String] = []
            if !slide.ocrText.isEmpty, slide.ocrText != slide.text, !slide.isPDF {
                extra.append("OCR intégral de la page (lecture automatique à vérifier) :\n" + slide.ocrText)
            }
            for photo in slide.photos {
                if !photo.ocrText.isEmpty, photo.ocrText != photo.text, photo.ocrText != photo.aiTranscription {
                    extra.append("OCR intégral de la diapo (lecture automatique à vérifier) :\n" + photo.ocrText)
                }
                extra += photo.notes.map { "Note IA — \($0.kind.title) (complément à vérifier) :\n" + $0.details }
                extra += photo.diagram?.nodes.map(\.label) ?? []
            }
            let texts = slide.allText + extra
            let joined = texts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: "\n")
            if !joined.isEmpty { parts.append("— Page \(n + 1) —\n" + joined) }
        }
        let all = parts.joined(separator: "\n\n")
        return all.count > limit ? String(all.prefix(limit)) : all
    }

    /// Le plafond s'applique à une requête, non au carnet. Aucun caractère n'est supprimé.
    static func chunks(_ text: String, limit: Int) -> [String] {
        TextChunks.split(text, limit: limit)
    }
}
