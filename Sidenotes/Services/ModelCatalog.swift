import Foundation
import Observation

/// Catalogue des modèles d'IA, récupéré directement chez chaque fournisseur (OpenAI, Google Gemini, GitHub Models)
/// avec les clés enregistrées. Mis en cache sur l'appareil et actualisé automatiquement une fois par jour
/// (ou à la demande) : les nouveaux modèles apparaissent sans mise à jour de l'app.
@MainActor @Observable
final class ModelCatalog {
    static let shared = ModelCatalog()

    enum Provider: String, Codable, CaseIterable { case openai, gemini, github }
    enum Kind: String, Codable { case text, image }

    struct Model: Codable, Identifiable, Hashable {
        var id: String               // identifiant à envoyer à l'API
        var name: String             // nom lisible
        var provider: Provider
        var kind: Kind
        var readsImages = false      // modèle texte capable de lire la photo de la diapo
    }

    private(set) var models: [Model] = []
    private(set) var lastUpdate: Date?
    private(set) var providerDates: [Provider: Date] = [:]
    private var lastAttempt: Date?
    func lastSuccess(_ provider: Provider) -> Date? { providerDates[provider] }
    private(set) var isRefreshing = false
    private(set) var errors: [String] = []

    private let cacheKey = "modelCatalog.v1"
    private let dateKey = "modelCatalog.date"

    private init() {
        if let data = UserDefaults.standard.data(forKey: cacheKey),
           let cached = try? JSONDecoder().decode([Model].self, from: data) { models = cached }
        lastUpdate = UserDefaults.standard.object(forKey: dateKey) as? Date
        if let data = UserDefaults.standard.data(forKey: "modelCatalog.providerDates"),
           let dates = try? JSONDecoder().decode([Provider: Date].self, from: data) { providerDates = dates }
    }

    /// Modèles d'un fournisseur ; les modèles connus de l'app sont toujours proposés, même hors ligne.
    func list(_ provider: Provider, _ kind: Kind) -> [Model] {
        var result = models.filter { $0.provider == provider && $0.kind == kind }
        for id in Self.builtIn(provider, kind) where providerDates[provider] == nil && !result.contains(where: { $0.id == id }) {
            result.append(Model(id: id, name: Self.prettyName(id), provider: provider, kind: kind,
                                readsImages: kind == .text))
        }
        return result.sorted { Self.rank($0.id) > Self.rank($1.id) }
    }

    func refreshIfNeeded() {
        let configured: [(Provider, Bool)] = [(.openai, SettingsKeys.hasAPIKey), (.gemini, SettingsKeys.hasGeminiKey), (.github, SettingsKeys.hasGithubToken)]
        guard !isRefreshing, (lastAttempt ?? .distantPast) < Date.now.addingTimeInterval(-300),
              configured.contains(where: { $0.1 && (providerDates[$0.0] ?? .distantPast) < Date.now.addingTimeInterval(-86_400) }) else { return }
        Task { await refresh() }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        lastAttempt = .now
        defer { isRefreshing = false }
        var fetched: [Model] = []
        var errs: [String] = []
        async let openai = Self.fetchOpenAI()
        async let gemini = Self.fetchGemini()
        async let github = Self.fetchGitHub()
        var refreshedProviders = Set<Provider>()
        let results: [(Provider, Result<[Model], Error>)] = [(.openai, await openai), (.gemini, await gemini), (.github, await github)]
        for (provider, result) in results {
            switch result {
            case .success(let list):
                fetched += list
                providerDates[provider] = .now
                refreshedProviders.insert(provider)
            case .failure(let e):
                if let error = e as? FetchError, case .noKey = error { continue }
                errs.append("\(provider.rawValue) : \(e.localizedDescription)")
            }
        }
        errors = errs
        // On garde les anciennes entrées d'un fournisseur si sa liste n'a pas pu être récupérée.
        models = fetched + models.filter { !refreshedProviders.contains($0.provider) }
        if !refreshedProviders.isEmpty { lastUpdate = .now }
        if let dates = try? JSONEncoder().encode(providerDates) { UserDefaults.standard.set(dates, forKey: "modelCatalog.providerDates") }
        if let data = try? JSONEncoder().encode(models) { UserDefaults.standard.set(data, forKey: cacheKey) }
        UserDefaults.standard.set(lastUpdate, forKey: dateKey)
    }

    // MARK: Récupération chez les fournisseurs

    private enum FetchError: LocalizedError {
        case noKey, http(Int)
        var errorDescription: String? {
            switch self {
            case .noKey: return "pas de clé enregistrée"
            case .http(let c): return "erreur \(c)"
            }
        }
    }

    private static func get(_ url: URL, bearer: String? = nil, googleKey: String? = nil) async throws -> Any {
        var r = URLRequest(url: url)
        r.timeoutInterval = 20
        if let bearer { r.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization") }
        if let googleKey { r.setValue(googleKey, forHTTPHeaderField: "x-goog-api-key") }
        let (data, response) = try await URLSession.shared.data(for: r)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 { throw FetchError.http(http.statusCode) }
        return try JSONSerialization.jsonObject(with: data)
    }

    private static func fetchOpenAI() async -> Result<[Model], Error> {
        guard let key = Keychain.get(SettingsKeys.apiKey), !key.isEmpty else { return .failure(FetchError.noKey) }
        do {
            let json = try await get(URL(string: "https://api.openai.com/v1/models")!, bearer: key) as? [String: Any]
            let ids = (json?["data"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
            let excluded = ["audio", "realtime", "tts", "transcribe", "embedding", "search", "moderation", "instruct", "codex", "computer"]
            var out: [Model] = []
            for id in ids {
                if id.contains("image") || id.hasPrefix("dall-e") {
                    out.append(Model(id: id, name: prettyName(id), provider: .openai, kind: .image))
                } else if id.hasPrefix("gpt-"), !excluded.contains(where: { id.contains($0) }) {
                    out.append(Model(id: id, name: prettyName(id), provider: .openai, kind: .text, readsImages: true))
                }
            }
            return .success(out)
        } catch { return .failure(error) }
    }

    private static func fetchGemini() async -> Result<[Model], Error> {
        guard let key = Keychain.get(SettingsKeys.geminiKey), !key.isEmpty else { return .failure(FetchError.noKey) }
        do {
            var comps = URLComponents(string: "https://generativelanguage.googleapis.com/v1beta/models")!
            comps.queryItems = [URLQueryItem(name: "pageSize", value: "200")]
            let json = try await get(comps.url!, googleKey: key) as? [String: Any]
            var out: [Model] = []
            for m in json?["models"] as? [[String: Any]] ?? [] {
                guard let full = m["name"] as? String else { continue }
                let id = full.replacingOccurrences(of: "models/", with: "")
                let display = (m["displayName"] as? String) ?? prettyName(id)
                let methods = m["supportedGenerationMethods"] as? [String] ?? []
                if id.hasPrefix("imagen") || (id.contains("image") && !id.contains("embedding")) {
                    out.append(Model(id: id, name: display, provider: .gemini, kind: .image))
                } else if id.hasPrefix("gemini"), methods.contains("generateContent"),
                          !["tts", "embedding", "live", "audio", "native"].contains(where: { id.contains($0) }) {
                    out.append(Model(id: id, name: display, provider: .gemini, kind: .text, readsImages: true))
                }
            }
            return .success(out)
        } catch { return .failure(error) }
    }

    private static func fetchGitHub() async -> Result<[Model], Error> {
        guard let token = Keychain.get(SettingsKeys.githubToken), !token.isEmpty else { return .failure(FetchError.noKey) }
        do {
            let array = try await get(URL(string: "https://models.github.ai/catalog/models")!, bearer: token) as? [[String: Any]] ?? []
            let out: [Model] = array.compactMap { m in
                guard let id = m["id"] as? String else { return nil }
                let outputs = m["supported_output_modalities"] as? [String] ?? ["text"]
                guard outputs.contains("text") else { return nil }
                let inputs = m["supported_input_modalities"] as? [String] ?? []
                return Model(id: id, name: (m["name"] as? String) ?? prettyName(id), provider: .github, kind: .text,
                             readsImages: inputs.contains("image"))
            }
            return .success(out)
        } catch { return .failure(error) }
    }

    // MARK: Présentation

    static func builtIn(_ p: Provider, _ k: Kind) -> [String] {
        switch (p, k) {
        case (.openai, .text): return SettingsKeys.chatFallbacks
        case (.openai, .image): return SettingsKeys.imageFallbacks
        case (.gemini, .text): return SettingsKeys.geminiFallbacks
        case (.gemini, .image): return SettingsKeys.geminiImageFallbacks
        case (.github, _): return SettingsKeys.githubFallbacks
        }
    }

    static func prettyName(_ id: String) -> String {
        let base = id.split(separator: "/").last.map(String.init) ?? id
        return base.split(separator: "-").map { part in
            let s = String(part)
            if s.lowercased() == "gpt" { return "GPT" }
            return s.prefix(1).uppercased() + s.dropFirst()
        }.joined(separator: " ")
    }

    /// Tri : versions les plus récentes d'abord, variantes « preview/expérimentales » après.
    static func rank(_ id: String) -> Double {
        let numbers = id.split(whereSeparator: { !"0123456789.".contains($0) }).compactMap { Double($0) }
        var score = (numbers.first ?? 0) * 100 + (numbers.dropFirst().first ?? 0)
        if id.contains("preview") || id.contains("exp") { score -= 50 }
        if id.contains("mini") || id.contains("nano") || id.contains("lite") { score -= 1 }
        return score
    }

    /// Prix affiché sous chaque modèle.
    static func priceLabel(_ m: Model) -> String {
        switch (m.provider, m.kind) {
        case (.openai, .text): return "Payant · " + Pricing.short(Pricing.estimateText) + " / action (indicatif)"
        case (.openai, .image): return "Payant · " + Pricing.short(Pricing.estimateImage) + " / image (indicatif)"
        case (.gemini, .text): return "Selon modèle et projet · voir quota Google"
        case (.gemini, .image): return "Souvent payant chez Google · prix sur ai.google.dev"
        case (.github, _): return "Gratuit (quota GitHub)"
        }
    }
}
