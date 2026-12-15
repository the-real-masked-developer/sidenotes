import Foundation
import Security

enum SettingsKeys {
    static let flashMode = "flashMode"                 // 0 = désactivé (défaut), 1 = activé, 2 = auto
    static let autoCaptureDefault = "autoCaptureDefault"
    static let enhanceDefault = "enhanceDefault"
    static let chatModel = "openaiChatModel"
    static let imageModel = "openaiImageModel"
    static let apiKey = "openai_api_key"               // stockée dans le trousseau, jamais en clair
    static let aiProvider = "aiProvider"               // "shortcut" (défaut) ou "api"
    static let shortcutName = "shortcutName"
    static let githubToken = "github_token"            // trousseau
    static let githubModel = "githubModel"
    static let defaultGithubModel = "openai/gpt-4.1"

    static var hasGithubToken: Bool { Keychain.get(githubToken) != nil }
    static let geminiKey = "gemini_api_key"            // trousseau
    static let geminiModel = "geminiModel"
    static let defaultGeminiModel = "gemini-3.5-flash-lite"
    static var hasGeminiKey: Bool { Keychain.get(geminiKey) != nil }

    static var hasAPIKey: Bool { Keychain.get(apiKey) != nil }

    // Images : fournisseur et modèle (OpenAI ou Google Gemini)
    static let imageProvider = "imageProvider"         // "openai" (défaut) ou "gemini"
    static let geminiImageModel = "geminiImageModel"
    static let defaultGeminiImageModel = "imagen-4.0-generate-001"
    static let geminiImageFallbacks = ["imagen-4.0-generate-001", "imagen-4.0-fast-generate-001", "imagen-3.0-generate-002"]
    static var imagesUseGemini: Bool { UserDefaults.standard.string(forKey: imageProvider) == "gemini" }

    /// Peut-on générer des images avec les clés enregistrées ?
    static var canGenerateImages: Bool { imagesUseGemini ? hasGeminiKey : hasAPIKey }
    /// La retouche (schéma redessiné à partir de la photo) n'existe que chez OpenAI.
    static var canRedrawImages: Bool { !imagesUseGemini && hasAPIKey }

    static let defaultChatModel = "gpt-5.6-sol"
    static let defaultImageModel = "gpt-image-2.6-flare"

    /// Modèles de secours, essayés dans l'ordre si un modèle est arrêté par son fournisseur.
    /// Le premier qui répond est retenu automatiquement dans les réglages.
    static let chatFallbacks = ["gpt-5.6-sol", "gpt-5.5", "gpt-5.2", "gpt-5.1", "gpt-4.1"]
    static let imageFallbacks = ["gpt-image-2.6-flare", "gpt-image-2.6-sunburst", "gpt-image-2.5-flare", "gpt-image-2"]
    static let githubFallbacks = ["openai/gpt-4.1", "openai/gpt-4o", "openai/gpt-5-mini", "openai/gpt-4.1-mini"]
    static let geminiFallbacks = ["gemini-3.5-flash-lite", "gemini-3.8-flash", "gemini-3.6-flash", "gemini-3.1-flash-lite"]

    static var enhanceByDefault: Bool { UserDefaults.standard.object(forKey: enhanceDefault) as? Bool ?? false }   // couleurs d'origine par défaut
    /// Afficher le texte lu sous la photo (par défaut : non ; il est quand même lu pour la recherche et l'IA).
    static let showSlideTextKey = "photo.showText"
    static var showSlideTextByDefault: Bool { UserDefaults.standard.object(forKey: showSlideTextKey) as? Bool ?? false }
    /// Garder le texte des schémas (étiquettes) dans le texte affiché (par défaut : non ; toujours conservé en mémoire).
    static let schemaTextKey = "ocr.schemaText"
    static var schemaTextByDefault: Bool { CaptureDisplayDefaults.resolvedSchemaText(notebook: nil, device: UserDefaults.standard.object(forKey: schemaTextKey) as? Bool) }

    /// Liste positive de préférences, jamais de suppression de domaine entier.
    @MainActor static func resetDisplayAndInputPreferences() {
        let keys = [flashMode, autoCaptureDefault, enhanceDefault, showSlideTextKey, schemaTextKey,
                    PaperStyle.key, PaperTone.key, SideNotes.enabledKey, SideNotes.diagramModeKey,
                    NotebookEditorModel.layoutKey, PressureCurve.defaultKey, EnergyProfile.key,
                    AppTheme.key, "keyboard.font", "keyboard.size", "ink.pressure", "ink.tilt",
                    "ink.scribbleErase", "fingerDrawing", "gesture.tapUndo", "editor.floatingBar",
                    SlidePhoto.captionSizeKey, LectureTemplate.noteFramesKey, "lecture.manual", "lecture.autoCrop",
                    CompanionSettings.enabledKey, CompanionSettings.bubblesKey, CompanionSettings.tricksKey,
                    chatModel, imageModel, aiProvider, shortcutName, githubModel, geminiModel, geminiImageModel,
                    imageProvider, SideNotes.kindsKey, "geminiRouting", "githubFallback", "notesLanguage", "studyField",
                    BackupManager.enabledKey, "lecture.role",
                    "tool.penStyle", "tool.penColors", "tool.penColorIndex", "tool.penWidthIndex",
                    "tool.hlColors", "tool.hlColorIndex", "tool.hlWidthIndex", "tool.eraserPartial",
                    "tool.eraserWidthIndex", "tool.shapeSnap", "tool.penStab", "tool.penEngine", "tool.penEngineChoice",
                    "tool.gpenWidths", "tool.penStraight", "tool.hlStab", "tool.hlStraight", "tool.hlOpacity",
                    "tool.lassoShape", "tool.penPalette", "tool.hlPalette", "tool.penWidths", "tool.hlWidths", "tool.eraserWidths"]
        for key in keys { UserDefaults.standard.removeObject(forKey: key) }
        SettingsMirror.save()
    }
}

enum Keychain {
    private static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "Sidenotes",
         kSecAttrAccount as String: key]
    }

    /// Le trousseau accepte-t-il l'app ? Toujours oui sur iPhone et iPad.
    /// Sur Mac, une app installée sans compte développeur Apple n'y a pas droit (erreur -34018) :
    /// voir `SecretPlacement` pour ce qui est gardé à la place (préférences ou mémoire seulement).
    /// Testé par une vraie écriture : sur Mac, la lecture peut répondre « rien trouvé » alors que l'écriture est refusée.
    static let isAvailable: Bool = {
        #if targetEnvironment(macCatalyst)
        let probe = query("sidenotes.availability")
        var add = probe
        add[kSecValueData as String] = Data([1])
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess || status == errSecDuplicateItem else { return false }
        SecItemDelete(probe as CFDictionary)
        return true
        #else
        return true
        #endif
    }()

    /// Secrets gardés en mémoire quand le trousseau est indisponible (oubliés à la fermeture de l'app).
    private final class MemoryVault: @unchecked Sendable {
        private let lock = NSLock()
        private var items: [String: Data] = [:]
        func get(_ key: String) -> Data? { lock.lock(); defer { lock.unlock() }; return items[key] }
        func set(_ data: Data?, _ key: String) { lock.lock(); items[key] = data; lock.unlock() }
    }
    private static let vault = MemoryVault()
    private static let preferencesPrefix = "keychainFallback."

    /// `secret: false` : donnée sans secret (signet d'un dossier, drapeau), qui peut aller dans les préférences
    /// si le trousseau est indisponible. Par défaut, tout est traité comme un secret.
    @discardableResult
    static func set(_ value: String, for key: String, secret: Bool = true) -> Bool {
        setData(value.isEmpty ? nil : Data(value.utf8), for: key, secret: secret)
    }

    @discardableResult
    static func setData(_ data: Data?, for key: String, secret: Bool = true) -> Bool {
        switch SecretPlacement.choose(keychainAvailable: isAvailable, secret: secret) {
        case .memory:
            vault.set(data, key)
            return true
        case .preferences:
            if let data { UserDefaults.standard.set(data, forKey: preferencesPrefix + key) }
            else { UserDefaults.standard.removeObject(forKey: preferencesPrefix + key) }
            return true
        case .keychain:
            break
        }
        let q = query(key) as CFDictionary
        guard let data else {
            let status = SecItemDelete(q)
            return status == errSecSuccess || status == errSecItemNotFound
        }
        // Mettre à jour sans supprimer l'ancien secret avant d'avoir écrit le nouveau.
        let status = SecItemUpdate(q, [kSecValueData as String: data] as CFDictionary)
        if status == errSecSuccess { return true }
        guard status == errSecItemNotFound else { return false }
        var add = query(key)
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    static func data(_ key: String, secret: Bool = true) -> Data? {
        switch SecretPlacement.choose(keychainAvailable: isAvailable, secret: secret) {
        case .memory: return vault.get(key)
        case .preferences: return UserDefaults.standard.data(forKey: preferencesPrefix + key)
        case .keychain: break
        }
        var q = query(key)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }

    static func get(_ key: String, secret: Bool = true) -> String? {
        data(key, secret: secret).flatMap { String(data: $0, encoding: .utf8) }
    }
}
