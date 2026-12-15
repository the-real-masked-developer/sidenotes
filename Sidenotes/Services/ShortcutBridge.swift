import UIKit

enum AIProvider: String, CaseIterable, Identifiable {
    case gemini     // Google Gemini : quota gratuit (clé Google AI Studio) — mode par défaut
    case github     // GitHub Models : modèles OpenAI, gratuit avec limites quotidiennes
    case shortcut   // compte ChatGPT via l'app Raccourcis (inclus dans l'abonnement)
    case api        // API OpenAI : tout, y compris les images (payant)
    var id: String { rawValue }

    var label: String {
        switch self {
        case .github: return "GitHub Models — ancien service retiré"
        case .gemini: return "Google Gemini — gratuit (quota Google)"
        case .shortcut: return "Mon compte ChatGPT — inclus dans l'abonnement"
        case .api: return "API OpenAI — payant, tout inclus"
        }
    }

    /// Ce que coûte une action texte avec ce mode.
    var textCostLabel: String {
        switch self {
        case .github: return "Service retiré"
        case .gemini: return "Free Tier (selon projet)"
        case .shortcut: return "Inclus"
        case .api: return Pricing.short(Pricing.estimateText)
        }
    }

    static var current: AIProvider {
        AIProvider(rawValue: UserDefaults.standard.string(forKey: SettingsKeys.aiProvider) ?? "") ?? .gemini
    }
}

/// Fait passer une question à ChatGPT via un raccourci iOS, puis récupère la réponse par x-callback-url.
///
/// Sidenotes → shortcuts://x-callback-url/run-shortcut?name=…&input=text&text=<consigne>
/// (la photo de la diapo est placée dans le presse-papiers)
/// Raccourci → « Demander à ChatGPT » → renvoie le texte → sidenotes://ai-result?id=…&result=…
@MainActor
final class ShortcutBridge {
    static let shared = ShortcutBridge()
    static let defaultName = "Sidenotes ChatGPT"

    private var pending: [String: CheckedContinuation<String, Error>] = [:]
    private var timeouts: [String: Task<Void, Never>] = [:]

    enum BridgeError: LocalizedError {
        case busy, cancelled, cannotOpen, failed(String), empty, timeout
        var errorDescription: String? {
            switch self {
            case .busy: return "Une demande à ChatGPT est déjà en cours."
            case .timeout: return "Aucune réponse du raccourci après 3 minutes. Tu peux réessayer."
            case .cancelled: return "Demande annulée dans Raccourcis."
            case .cannotOpen: return "Impossible d'ouvrir l'app Raccourcis."
            case .failed(let m):
                return "Le raccourci a échoué : \(m)\nVérifie qu'il existe bien sous le nom indiqué dans Réglages."
            case .empty: return "ChatGPT n'a rien renvoyé. Vérifie que le raccourci se termine par « Arrêter et produire le résultat »."
            }
        }
    }

    var shortcutName: String {
        let n = UserDefaults.standard.string(forKey: SettingsKeys.shortcutName)?.trimmingCharacters(in: .whitespaces) ?? ""
        return n.isEmpty ? Self.defaultName : n
    }

    func ask(prompt: String, image: UIImage?) async throws -> String {
        guard pending.isEmpty else { throw BridgeError.busy }

        // La photo passe par le presse-papiers (le raccourci la lit avec « Obtenir le presse-papiers »).
        if let image, let jpeg = OpenAIClient.jpegData(image), let small = UIImage(data: jpeg) {
            UIPasteboard.general.setObjects([small], localOnly: true, expirationDate: Date.now.addingTimeInterval(180))
        } else {
            UIPasteboard.general.items = []
        }

        let id = UUID().uuidString
        func enc(_ s: String) -> String {
            var allowed = CharacterSet.alphanumerics
            allowed.insert(charactersIn: "-._~")
            return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
        }
        let query = [
            "name=\(enc(shortcutName))",
            "input=text",
            "text=\(enc(prompt))",
            "x-success=\(enc("sidenotes://ai-result?id=\(id)"))",
            "x-error=\(enc("sidenotes://ai-error?id=\(id)"))",
            "x-cancel=\(enc("sidenotes://ai-cancel?id=\(id)"))"
        ].joined(separator: "&")
        guard let url = URL(string: "shortcuts://x-callback-url/run-shortcut?\(query)") else { throw BridgeError.cannotOpen }

        let answer: String = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<String, Error>) in
                if Task.isCancelled { cont.resume(throwing: CancellationError()); return }
                pending[id] = cont
                timeouts[id] = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(180)) } catch { return }
                    self?.finish(id, .failure(BridgeError.timeout))
                }
                UIApplication.shared.open(url) { ok in
                    if !ok { Task { @MainActor in self.finish(id, .failure(BridgeError.cannotOpen)) } }
                }
            }
        } onCancel: {
            Task { @MainActor in self.finish(id, .failure(CancellationError())) }
        }
        let trimmed = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { throw BridgeError.empty }
        return trimmed
    }

    /// Appelé par onOpenURL. Renvoie true si l'URL était une réponse de raccourci.
    @discardableResult
    func handle(_ url: URL) -> Bool {
        guard url.scheme == "sidenotes" else { return false }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ k: String) -> String? { items.first { $0.name == k }?.value }
        guard let id = value("id") else { return true }
        switch url.host {
        case "ai-result": finish(id, .success(value("result") ?? ""))
        case "ai-error": finish(id, .failure(BridgeError.failed(value("errorMessage") ?? "erreur inconnue")))
        default: finish(id, .failure(BridgeError.cancelled))
        }
        return true
    }

    private func finish(_ id: String, _ result: Result<String, Error>) {
        timeouts.removeValue(forKey: id)?.cancel()
        pending.removeValue(forKey: id)?.resume(with: result)
    }
}
