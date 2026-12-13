import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKeys.flashMode) private var flashMode = 0
    @AppStorage(SettingsKeys.autoCaptureDefault) private var autoCapture = true
    @AppStorage(SettingsKeys.enhanceDefault) private var enhance = false
    @AppStorage(SettingsKeys.showSlideTextKey) private var showSlideText = false
    @AppStorage(SettingsKeys.schemaTextKey) private var schemaText = CaptureDisplayDefaults.schemaText
    @AppStorage(SettingsKeys.chatModel) private var chatModel = SettingsKeys.defaultChatModel
    @AppStorage(SettingsKeys.imageModel) private var imageModel = SettingsKeys.defaultImageModel
    @AppStorage(PaperStyle.key) private var paper = PaperStyle.lined.rawValue
    @AppStorage(PaperTone.key) private var paperTone = PaperTone.white.rawValue
    @AppStorage(EnergyProfile.key) private var energy = EnergyProfile.balanced.rawValue
    @State private var confirmReset = false
    @State private var resetMessage: String?
    @AppStorage(SettingsKeys.aiProvider) private var provider = AIProvider.gemini.rawValue
    @AppStorage(SettingsKeys.githubModel) private var githubModel = SettingsKeys.defaultGithubModel
    @State private var githubToken = ""
    @State private var hasGithub = SettingsKeys.hasGithubToken
    @AppStorage(SettingsKeys.geminiModel) private var geminiModel = SettingsKeys.defaultGeminiModel
    @AppStorage(GeminiRouter.modeKey) private var geminiRouting = GeminiRouter.Mode.auto.rawValue
    @AppStorage(GeminiRouter.githubFallbackKey) private var allowGitHubFallback = false
    @State private var geminiKey = ""
    @State private var hasGemini = SettingsKeys.hasGeminiKey
    @AppStorage(SettingsKeys.imageProvider) private var imageProvider = "openai"
    @AppStorage(SideNotes.enabledKey) private var autoNotes = false
    @AppStorage(SideNotes.diagramModeKey) private var diagramMode = SideNotes.DiagramMode.both.rawValue
    @AppStorage(NotebookEditorModel.layoutKey) private var slideLayout = "here"
    @AppStorage(AIPrompts.languageKey) private var notesLanguage = "fr"
    @AppStorage(AIPrompts.fieldKey) private var studyField = ""
    @State private var noteKinds = Set(SideNotes.enabledKinds)
    @AppStorage(SettingsKeys.geminiImageModel) private var geminiImageModel = SettingsKeys.defaultGeminiImageModel
    @AppStorage(SettingsKeys.shortcutName) private var shortcutName = ShortcutBridge.defaultName
    @State private var apiKey = ""
    @State private var hasKey = Keychain.get(SettingsKeys.apiKey) != nil
    @State private var testStatus: String?
    @State private var testing = false
    @AppStorage(BackupManager.enabledKey) private var autoBackup = true
    // Les réglages ouverts depuis un carnet restent accessibles, mais les opérations de données se font à l'accueil.
    var chooseDataFolder: ((DataFolderPurpose) -> Void)?
    @Binding var storageError: String?
    @AppStorage("settings.tab") private var tab: SettingsTab = .capture
    private var storage: StorageManager { StorageManager.shared }
    private var backup: BackupManager { BackupManager.shared }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Rubrique", selection: $tab) {
                        ForEach(SettingsTab.allCases) { Label($0.label, systemImage: $0.icon).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                } footer: {
                    Text(tab.summary)
                }
                if tab == .pages { PenInputSection() }
                #if !targetEnvironment(simulator)
                if tab == .pages, #available(iOS 26.0, macCatalyst 26.0, *) {
                    ExperimentalMetalSettingsSection()
                }
                #endif
                if tab == .pages { EnergyMeasurementSection() }
                if tab == .pages { KeyboardWritingSection() }
                if tab == .pages { PhotoTextSection() }
                if tab == .app {
                CompanionSection()
                UpdateSection()
                AppearanceSection()
                Section {
                    Picker("Profil énergétique", selection: $energy) {
                        ForEach(EnergyProfile.allCases) { profile in
                            Text(profile.title).tag(profile.rawValue)
                        }
                    }
                    Text("Performance : tous les points disponibles, aperçu jusqu’à 120 i/s. Équilibré : cible 120 points/s, aperçu 60 i/s. Autonomie maximale : cible 60 points/s, aperçu 60 i/s. Avec un aperçu Metal 4 actif, la cadence vise jusqu’à 120 i/s quel que soit le profil ; l’échantillonnage reste celui du profil choisi. Les angles et changements de pression importants restent prioritaires. Le moteur natif et la fréquence matérielle ne sont pas modifiés.")
                        .font(.footnote).foregroundStyle(.secondary)
                } header: {
                    Text("Autonomie")
                } footer: {
                    Text("Profils manuels expérimentaux. La fréquence réellement disponible dépend de l’appareil. Les gains de batterie restent à mesurer.")
                }
                Section {
                    Button("Réinitialiser les paramètres par défaut", role: .destructive) { confirmReset = true }
                    if let resetMessage { Text(resetMessage).font(.footnote) }
                } footer: {
                    Text("Les carnets, sauvegardes, palettes, clés API, données financières et dossiers restent intacts.")
                }
                }

                if tab == .capture {
                Section {
                    Picker("Flash", selection: $flashMode) {
                        Text("Désactivé").tag(0)
                        Text("Automatique").tag(2)
                        Text("Activé").tag(1)
                    }
                    Toggle("Capture automatique par défaut", isOn: $autoCapture)
                    Toggle("Retoucher la photo (lumière, contraste)", isOn: $enhance)
                } header: {
                    Text("Appareil photo")
                } footer: {
                    Text("Le flash se reflète sur l'écran de projection : laisse-le désactivé pour les diapos projetées. Retouche désactivée (par défaut) : la photo reste exactement comme prise, seule la perspective est redressée. Activée : lumière et contraste seulement, les couleurs ne changent jamais.")
                }
                GalleryAccessSection()
                }

                if tab == .data {
                if chooseDataFolder == nil {
                    Section {
                        Label("Ferme le carnet puis ouvre Réglages depuis la bibliothèque pour déplacer les données ou lancer une sauvegarde.", systemImage: "info.circle")
                            .font(.footnote)
                    }
                }
                Section {
                    LabeledContent("Emplacement", value: storage.locationDescription)
                    Button(storage.isExternal ? "Changer de dossier…" : "Déplacer vers iCloud Drive / un dossier…") {
                        storageError = nil
                        chooseDataFolder?(.library)
                    }
                    .disabled(backup.isRunning || chooseDataFolder == nil)
                    if storage.isExternal {
                        Button("Ramener sur cet appareil") {
                            do { try BackupManager.shared.store?.moveLibraryToDevice(); storageError = nil }
                            catch { storageError = error.localizedDescription }
                        }
                        .disabled(backup.isRunning || chooseDataFolder == nil)
                    }
                    if let storageError {
                        Text(storageError).font(.footnote)
                            .foregroundStyle(storageError.hasPrefix("✅") ? Color.green : Color.red)
                    }
                } header: {
                    Text("Bibliothèque")
                } footer: {
                    Text(storage.isICloud
                         ? "✅ Synchronisée par iCloud Drive entre ton iPhone et ton iPad, et conservée même si l'app est supprimée. Sur l'autre appareil, choisis le même dossier."
                         : storage.isExternal
                            ? "✅ Hors de l'app : conservée même si l'app est supprimée."
                            : "⚠️ Dans l'app : supprimée si l'app est supprimée. Choisis iCloud Drive pour la synchro iPhone ↔ iPad et une sécurité maximale.")
                    + Text("\n\nPour choisir un dossier : entre dedans (touche-le), puis touche « Ouvrir » en haut à droite. Tes carnets sont rangés directement dans ce dossier. Astuce : crée d'abord un dossier vide « Sidenotes ».")
                }

                Section {
                    LabeledContent("Enregistrement du carnet", value: "20 min")
                    Text("Enregistrement immédiat à la fermeture d'un onglet, à la perte de focus et aux seuils de batterie 5 % et 1 %, si iOS le permet. Clavier et tableaux restent enregistrés rapidement. Une extinction brutale ou un crash peuvent interrompre l'enregistrement.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Toggle("Sauvegarde automatique (.sidenotes)", isOn: $autoBackup)
                        .disabled(chooseDataFolder == nil)
                        .onChange(of: autoBackup) { _, _ in backup.resumePending() }
                    Group {
                        LabeledContent("Dossier", value: backup.folderDescription)
                        Button(backup.usesExternalFolder ? "Changer de dossier" : "Choisir un dossier hors de l'app (recommandé)") {
                            storageError = nil
                            chooseDataFolder?(.backup)
                        }
                        .disabled(backup.isRunning || chooseDataFolder == nil)
                        if backup.usesExternalFolder {
                            Button("Revenir au dossier de l'app") { backup.useInternalFolder() }
                                .disabled(backup.isRunning || chooseDataFolder == nil)
                        }
                        Button {
                            Task { await backup.backupAll() }
                        } label: {
                            HStack {
                                Text("Sauvegarder la bibliothèque")
                                if backup.isRunning { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(backup.isRunning || chooseDataFolder == nil)
                        if let date = backup.lastBackup {
                            LabeledContent("Dernière sauvegarde", value: date.formatted(date: .omitted, time: .shortened))
                        }
                        if let storageError, storageError.contains("Sauvegardes") || !storageError.hasPrefix("✅") {
                            Text(storageError).font(.footnote)
                                .foregroundStyle(storageError.hasPrefix("✅") ? Color.green : Color.red)
                        }
                        if let err = backup.lastError {
                            Text(err).font(.footnote).foregroundStyle(.red)
                        }
                    }
                } header: {
                    Text("Sauvegardes")
                } footer: {
                    Text(backup.usesExternalFolder
                         ? "Archive automatique dans le même cycle de 20 minutes, avec la version précédente. Copies manuelles horodatées, indépendantes de la rotation automatique. Ce dossier est hors de l'app : tes sauvegardes survivent même si l'app est supprimée. Pour restaurer : Mes cahiers › Importer."
                         : "Archive automatique dans le même cycle de 20 minutes, avec la version précédente. Copies manuelles horodatées, indépendantes de la rotation automatique. ⚠️ Ce dossier appartient à l'app : il est supprimé si l'app est supprimée (ce qui peut arriver avec l'installation gratuite). Choisis plutôt un dossier dans iCloud Drive ou ailleurs dans « Sur mon iPhone ». Pour restaurer : Mes cahiers › Importer.")
                }
                LocalShareSection()
                }

                if tab == .pages {
                Section {
                    PaperTypePicker(style: Binding(get: { PaperStyle(rawValue: paper) ?? .lined },
                                                   set: { paper = $0.rawValue }),
                                    tone: PaperTone(rawValue: paperTone) ?? .white)
                    PaperTonePicker(tone: Binding(get: { PaperTone(rawValue: paperTone) ?? .white },
                                                   set: { paperTone = $0.rawValue }))
                } header: {
                    Text("Pages")
                } footer: {
                    Text("Ces valeurs sont les réglages de départ des nouveaux carnets. Les pages existantes conservent leurs réglages. Dans le carnet, le menu Exporter propose Goodnotes (bêta) et PDF avec aperçu.")
                }
                }

                if tab == .ia {
                Section {
                    Picker("Connexion", selection: $provider) {
                        ForEach(AIProvider.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Assistant IA")
                } footer: {
                    switch AIProvider(rawValue: provider) ?? .gemini {
                    case .github:
                        Text("Gratuit. Modèles OpenAI via GitHub, avec un nombre de requêtes limité par jour. Réponses en direct. Pas de génération d'images (payant, via une clé API optionnelle).")
                    case .gemini:
                        Text("Gratuit avec le quota de Google (quelques centaines de requêtes par jour selon le modèle). Réponses en direct, lit les images. Pas de génération d'images. En formule gratuite, Google peut utiliser tes contenus pour améliorer ses modèles.")
                    case .shortcut:
                        Text("Inclus dans ton abonnement ChatGPT, via un raccourci iOS. Les réponses arrivent d'un bloc. Pas de génération d'images (payant, via une clé API optionnelle).")
                    case .api:
                        Text("Payant à l'usage, tout inclus : réponses en direct, génération et retouche d'images. Coût estimé : \(Pricing.format(Pricing.estimateText)) par action texte, \(Pricing.format(Pricing.estimateImage)) par image. Facturé à part de l'abonnement ChatGPT.")
                    }
                }

                if !Keychain.isAvailable {
                    Section {
                        Label("Sur ce Mac, tes clés restent en mémoire jusqu'à la fermeture de l'app", systemImage: "key.slash")
                    } footer: {
                        Text("Le trousseau du Mac n'est pas accessible à une app installée sans compte développeur Apple. Tes clés ne sont jamais écrites sur le disque : ressaisis-les après chaque lancement. Tes carnets et ton dossier iCloud, eux, sont bien retenus.")
                    }
                }

                if provider == AIProvider.github.rawValue {
                    Section {
                        if hasGithub {
                            Label("Jeton GitHub enregistré", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                            Button("Tester la connexion", action: test).disabled(testing)
                            if let testStatus { Text(testStatus).font(.footnote) }
                            Button("Supprimer le jeton", role: .destructive) {
                                Keychain.set("", for: SettingsKeys.githubToken)
                                hasGithub = false
                                testStatus = nil
                            }
                        } else {
                            SecureField("Jeton GitHub (github_pat_…)", text: $githubToken)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                            Button("Enregistrer le jeton") {
                                Keychain.set(githubToken.trimmingCharacters(in: .whitespacesAndNewlines), for: SettingsKeys.githubToken)
                                githubToken = ""
                                hasGithub = SettingsKeys.hasGithubToken
                                Task { await ModelCatalog.shared.refresh() }
                            }
                            .disabled(githubToken.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        ModelPickerRow(label: "Modèle", provider: .github, kind: .text, selection: $githubModel)
                        DisclosureGroup("Obtenir un jeton gratuit (2 minutes)") {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("1. Crée un compte gratuit sur **github.com** (avec ton mail étudiant, tu peux aussi demander le GitHub Student Developer Pack).")
                                Text("2. Va dans **Settings › Developer settings › Personal access tokens › Fine-grained tokens › Generate new token**.")
                                Text("3. Dans **Permissions**, ajoute **Models** en **Read-only**. Rien d'autre n'est nécessaire.")
                                Text("4. Copie le jeton et colle-le ci-dessus.")
                                Link("Ouvrir la page des jetons GitHub",
                                     destination: URL(string: "https://github.com/settings/personal-access-tokens/new")!)
                            }
                            .font(.footnote)
                            .padding(.vertical, 4)
                        }
                    } header: {
                        Text("GitHub Models (gratuit)")
                    } footer: {
                        Text("Le jeton est stocké dans le trousseau de l'appareil. Modèle par défaut : \(SettingsKeys.defaultGithubModel) (lit les images). Si la limite du jour est atteinte, l'app te le dit : réessaie plus tard ou change de mode.")
                    }
                }

                if provider == AIProvider.gemini.rawValue {
                    Section {
                        if hasGemini {
                            Label("Clé Gemini enregistrée", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                            Button("Tester la connexion", action: test).disabled(testing)
                            if let testStatus { Text(testStatus).font(.footnote) }
                            Button("Supprimer la clé", role: .destructive) {
                                Keychain.set("", for: SettingsKeys.geminiKey)
                                hasGemini = false
                                testStatus = nil
                            }
                        } else {
                            SecureField("Clé API Gemini (AIza…)", text: $geminiKey)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                            Button("Enregistrer la clé") {
                                Keychain.set(geminiKey.trimmingCharacters(in: .whitespacesAndNewlines), for: SettingsKeys.geminiKey)
                                geminiKey = ""
                                hasGemini = SettingsKeys.hasGeminiKey
                                Task { await ModelCatalog.shared.refresh() }
                            }
                            .disabled(geminiKey.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        Picker("Choix du modèle", selection: $geminiRouting) {
                            ForEach(GeminiRouter.Mode.allCases) { Text($0.label).tag($0.rawValue) }
                        }
                        if geminiRouting == GeminiRouter.Mode.manual.rawValue {
                            ModelPickerRow(label: "Modèle", provider: .gemini, kind: .text, selection: $geminiModel)
                        }
                        Text(GeminiRouter.usageSummary).font(.footnote).foregroundStyle(.secondary)
                        Toggle("Autoriser GitHub Models en secours", isOn: $allowGitHubFallback)
                        Text("Si activé, le texte et la photo peuvent être envoyés à GitHub Models en cas de limite Gemini. Un jeton GitHub est nécessaire.").font(.footnote).foregroundStyle(.secondary)
                        if geminiRouting == GeminiRouter.Mode.auto.rawValue {
                            Text("**Flash** pour les schémas, les exercices à corriger, les questions de raisonnement et les gros paquets de flashcards ; **Flash-Lite** pour le reste. Les 2 dernières requêtes Flash du jour sont gardées en réserve, et si une limite est rencontrée, l'app réessaie avec l'autre modèle. GitHub Models est utilisé uniquement avec ton autorisation.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        DisclosureGroup("Obtenir une clé gratuite (1 minute)") {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("1. Ouvre **Google AI Studio** et connecte-toi avec ton compte Google.")
                                Text("2. Touche **Get API key › Create API key**.")
                                Text("3. Copie la clé (elle commence par « AIza ») et colle-la ci-dessus.")
                                Text("Ne lie pas de carte bancaire au projet : tu restes ainsi dans la formule gratuite, sans aucun risque de facture.")
                                    .foregroundStyle(.secondary)
                                Link("Ouvrir Google AI Studio", destination: URL(string: "https://aistudio.google.com/apikey")!)
                            }
                            .font(.footnote)
                            .padding(.vertical, 4)
                        }
                    } header: {
                        Text("Google Gemini (gratuit)")
                    } footer: {
                        Text("La clé est stockée dans le trousseau de l'appareil. Modèle par défaut : \(SettingsKeys.defaultGeminiModel) (lit les images). Si Google propose un modèle plus récent, tu peux changer son nom ici.")
                    }
                }

                if provider == AIProvider.shortcut.rawValue {
                    Section {
                        TextField("Nom du raccourci", text: $shortcutName)
                            .autocorrectionDisabled()
                        Button("Tester le raccourci", action: testShortcut).disabled(testing)
                        if let testStatus { Text(testStatus).font(.footnote) }
                        DisclosureGroup("Créer le raccourci (2 minutes)") {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Prérequis : l'app **ChatGPT** installée et connectée à ton compte.")
                                Text("1. Ouvre **Raccourcis** › **+** › nomme-le **\(shortcutName)**.")
                                Text("2. Dans ⓘ (détails) : active **Afficher dans la feuille de partage**, type d'entrée **Texte**.")
                                Text("3. Ajoute **Obtenir le presse-papiers** (c'est la photo de la diapo).")
                                Text("4. Ajoute l'action ChatGPT **Demander à ChatGPT** : message = **Entrée du raccourci**, image/fichier = **Presse-papiers**. Désactive « Ouvrir lors de l'exécution ».")
                                Text("5. Ajoute **Arrêter et produire le résultat** avec la **Réponse** de ChatGPT.")
                                Text("Alternative iOS 26 + Apple Intelligence : à l'étape 4, utilise **Utiliser un modèle** › **ChatGPT** (connecté à ton compte dans Réglages › Apple Intelligence › ChatGPT), avec l'entrée et le presse-papiers.")
                                    .foregroundStyle(.secondary)
                                Text("Au premier lancement, autorise Raccourcis à accéder au presse-papiers (« Toujours autoriser »).")
                                    .foregroundStyle(.secondary)
                            }
                            .font(.footnote)
                            .padding(.vertical, 4)
                        }
                    } header: {
                        Text("Raccourci")
                    } footer: {
                        Text("La génération d'images reste réservée au mode clé API. Tout le reste (décrire, compléments, substituts, idées, questions) fonctionne avec ton compte.")
                    }
                }

                Section {
                    if hasKey {
                        Label("Clé API enregistrée", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                        Button("Tester la connexion", action: test).disabled(testing)
                        if let testStatus { Text(testStatus).font(.footnote) }
                        Button("Supprimer la clé", role: .destructive) {
                            Keychain.set("", for: SettingsKeys.apiKey)
                            hasKey = false
                            testStatus = nil
                        }
                    } else {
                        SecureField("Clé API (sk-…)", text: $apiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("Enregistrer la clé") {
                            Keychain.set(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), for: SettingsKeys.apiKey)
                            apiKey = ""
                            hasKey = Keychain.get(SettingsKeys.apiKey) != nil
                            Task { await ModelCatalog.shared.refresh() }
                        }
                        .disabled(apiKey.trimmingCharacters(in: .whitespaces).isEmpty)
                        Link("Créer une clé API sur platform.openai.com",
                             destination: URL(string: "https://platform.openai.com/api-keys")!)
                    }
                } header: {
                    Text(provider == AIProvider.api.rawValue ? "Clé API OpenAI" : "Clé API OpenAI (optionnelle, payante, pour les images)")
                } footer: {
                    Text("La clé est stockée dans le trousseau de l'appareil. L'abonnement ChatGPT ne donne pas accès à l'API : c'est un compte séparé, facturé à l'usage.")
                }
                }

                if tab == .capture {
                Section {
                    Picker("Placement des diapos", selection: $slideLayout) {
                        Text("Sur la page affichée").tag("here")
                        Text("Sous le contenu, sinon nouvelle page").tag("flow")
                        Text("Une par page, à la suite").tag("perPage")
                    }
                    Toggle("Afficher le texte de la diapo sous la photo", isOn: $showSlideText)
                    Toggle("Garder le texte des schémas", isOn: $schemaText)
                } header: {
                    Text("Photos de diapo")
                } footer: {
                    Text((slideLayout == "here"
                          ? "Chaque photo arrive sur la page affichée : sous ce qui s'y trouve s'il reste de la place, sinon en haut (glisse-la où tu veux)."
                          : slideLayout == "perPage"
                          ? "Chaque photo va à la fin du carnet, sur sa propre page, toujours au même endroit (en haut, pleine largeur). Le reste de la page est libre pour écrire."
                          : "Chaque photo se place sous ce qu'il y a déjà sur la page affichée, ou sur une nouvelle page s'il n'y a plus de place.")
                         + " Le texte de la diapo est toujours lu (recherche, flashcards, IA) ; l'afficher sous la photo est un choix. Texte des schémas : garde ou laisse de côté les étiquettes d'un schéma (diapo avec schéma + texte) dans le texte affiché ; il reste toujours enregistré. Chaque carnet peut avoir ses propres choix (⋯ › Carnet).")
                }
                }

                if tab == .ia {
                Section {
                    Picker("Langue des réponses", selection: $notesLanguage) {
                        Text("Français").tag("fr")
                        Text("Langue de la diapo").tag("slide")
                        Text("Anglais").tag("en")
                    }
                    TextField("Ma filière (ex. : Médecine, 3e année)", text: $studyField)
                } header: {
                    Text("Personnaliser l'IA")
                } footer: {
                    Text("En français, les termes techniques d'origine utiles pour l'examen sont gardés entre parenthèses. Ta filière aide l'IA à choisir le bon niveau et le bon vocabulaire.")
                }

                Section {
                    Toggle("Notes en marge après chaque photo", isOn: $autoNotes)
                    Picker("Quand un schéma est détecté", selection: $diagramMode) {
                        ForEach(SideNotes.DiagramMode.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    if autoNotes {
                        ForEach(SideNote.Kind.allCases) { kind in
                            Toggle(isOn: Binding(get: { noteKinds.contains(kind) },
                                                 set: { on in
                                                     if on { noteKinds.insert(kind) } else { noteKinds.remove(kind) }
                                                     SideNotes.setEnabled(kind, on)
                                                 })) {
                                Label(kind.title, systemImage: kind.icon)
                            }
                        }
                    }
                } header: {
                    Text("Notes en marge (IA)")
                } footer: {
                    Text("Une seule requête IA par photo, quel que soit le nombre de notes. Avec Gemini gratuit, préfère un modèle « Flash-Lite » (≈ 500 requêtes/jour) au modèle « Flash » (≈ 20/jour). Les notes ne sont pas créées automatiquement en mode « Compte ChatGPT » (ça ferait sortir de l'app à chaque photo) : génère-les depuis la photo.")
                }

                CostSection()

                Section {
                    Picker("Fournisseur", selection: $imageProvider) {
                        Text("OpenAI (payant)").tag("openai")
                        Text("Google Gemini").tag("gemini")
                    }
                    if imageProvider == "gemini" {
                        ModelPickerRow(label: "Modèle d'image", provider: .gemini, kind: .image, selection: $geminiImageModel)
                    } else {
                        ModelPickerRow(label: "Modèle d'image", provider: .openai, kind: .image, selection: $imageModel)
                    }
                } header: {
                    Text("Images (illustrations, schémas)")
                } footer: {
                    Text(imageProvider == "gemini"
                         ? "Avec ta clé Gemini. Chez Google, la génération d'images n'est souvent pas comprise dans le quota gratuit : vérifie sur ai.google.dev. « Redessiner un schéma » reste réservé à OpenAI."
                         : "Avec ta clé API OpenAI, facturée à l'usage (≈ \(Pricing.short(Pricing.estimateImage)) par image).")
                }

                Section {
                    ModelPickerRow(label: "Modèle texte", provider: .openai, kind: .text, selection: $chatModel)
                } header: {
                    Text("Modèle OpenAI (mode API)")
                } footer: {
                    Text("Les listes de modèles sont récupérées chez chaque fournisseur avec tes clés et actualisées chaque jour : les nouveaux modèles apparaissent tout seuls.")
                }
                }
            }
            .confirmationDialog("Réinitialiser les paramètres ?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Réinitialiser", role: .destructive) {
                    SettingsKeys.resetDisplayAndInputPreferences()
                    noteKinds = Set(SideNotes.enabledKinds)
                    BackupManager.shared.resumePending()
                    resetMessage = "Paramètres réinitialisés. Rouvre un carnet pour réappliquer ses outils."
                    Task {
                        if let error = await AppIconPreferences.applyPrune() { resetMessage = "Paramètres réinitialisés. " + error }
                    }
                }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text("Aucun carnet, fichier, clé API, signet ou sauvegarde ne sera effacé.")
            }
            .navigationTitle("Réglages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
        }
    }

    private func testShortcut() {
        testing = true
        testStatus = "Ouverture de Raccourcis…"
        Task {
            do {
                let reply = try await ShortcutBridge.shared.ask(prompt: "Réponds uniquement : OK", image: nil)
                testStatus = "✅ Raccourci opérationnel : \(reply.prefix(60))"
            } catch {
                testStatus = "❌ \(error.localizedDescription)"
            }
            testing = false
        }
    }

    private func test() {
        guard let client = OpenAIClient.forTextProvider(AIProvider(rawValue: provider) ?? .gemini) else { return }
        testing = true
        testStatus = "Connexion…"
        Task {
            do {
                var reply = ""
                for try await event in client.streamChat(system: "Réponds en un mot.", prompt: "Dis OK.", image: nil) {
                    if case .text(let chunk) = event { reply += chunk }
                    if case .usage(let i, let o) = event, !client.isFree { CostTracker.add(Pricing.chatCost(input: i, output: o)) }
                }
                testStatus = "✅ Connecté (\(client.chatModel)\(client.isFree ? ", gratuit" : "")) : \(reply.prefix(40))"
            } catch {
                testStatus = "❌ \(error.localizedDescription)"
            }
            testing = false
        }
    }
}


/// Coûts de l'API : estimations par action, dépenses du mois, plafond, tarifs modifiables.
private struct CostSection: View {
    @AppStorage(CostTracker.budgetKey) private var budget = 0.0
    @AppStorage(Pricing.eurRateKey) private var eurRate = 0.86
    @State private var refresh = 0
    @State private var confirmReset = false

    var body: some View {
        Section {
            comparison("GitHub Models", text: "Gratuit (limité par jour)", images: "Non disponible")
            comparison("Google Gemini", text: "Gratuit (quota Google)", images: "Non disponible")
            comparison("Compte ChatGPT", text: "Inclus dans l'abonnement", images: "Non disponible")
            comparison("API OpenAI", text: Pricing.format(Pricing.estimateText) + " / action",
                       images: Pricing.format(Pricing.estimateImage) + " / image")
        } header: {
            Text("Coûts par mode")
        } footer: {
            Text("Avec une clé API, les images (illustrations, schémas redessinés) restent disponibles même en mode GitHub ou ChatGPT, et sont alors les seules actions payantes.")
        }

        Section {
            row("Décrire / compléments / substituts", Pricing.estimateText)
            row("Question libre (sans photo)", Pricing.estimateQuestionNoPhoto)
            row("Générer une illustration", Pricing.estimateImage)
            row("Redessiner un schéma", Pricing.estimateRedraw)
            Text("Exemple : 20 diapos par cours, avec « Décrire » et « Compléments » sur chacune, plus 3 illustrations ≈ \(Pricing.format(40 * Pricing.estimateText + 3 * Pricing.estimateImage)).")
                .font(.footnote).foregroundStyle(.secondary)
        } header: {
            Text("Coût estimé par action (API OpenAI)")
        } footer: {
            Text("Estimations : le coût réel dépend de la longueur de la réponse et du raisonnement du modèle. Il est affiché sous chaque réponse.")
        }

        Section {
            LabeledContent("Ce mois-ci", value: Pricing.format(CostTracker.monthTotal))
            LabeledContent("Requêtes", value: "\(CostTracker.monthCount)")
            HStack {
                Text("Plafond mensuel ($)")
                Spacer()
                TextField("aucun", value: $budget, format: .number.precision(.fractionLength(0...2)))
                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
            }
            if CostTracker.overBudget {
                Label("Plafond atteint : l'IA est suspendue jusqu'au mois prochain ou jusqu'à ce que tu relèves le plafond.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(.orange)
            }
            Button("Remettre le compteur à zéro", role: .destructive) { confirmReset = true }
                .confirmationDialog("Remettre à zéro les dépenses du mois ?", isPresented: $confirmReset) {
                    Button("Remettre à zéro", role: .destructive) { CostTracker.reset(); refresh += 1 }
                }
        } header: {
            Text("Dépenses API")
        } footer: {
            Text("Calculé dans l'app à partir des tokens facturés. La facture qui fait foi est sur platform.openai.com › Usage. Pense aussi à y définir une limite de dépense.")
        }
        .id(refresh)

        Section {
            ForEach(Pricing.all, id: \.key) { rate in RateField(rate: rate) }
            HStack {
                Text("Taux $ → €")
                Spacer()
                TextField("0,86", value: $eurRate, format: .number.precision(.fractionLength(2...3)))
                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
            }
        } header: {
            Text("Tarifs ($ par million de tokens)")
        } footer: {
            Text("Valeurs par défaut : grille publique d'OpenAI (images : gpt-image-2.6 Flare). Les prix changent : vérifie-les sur openai.com/api/pricing et corrige-les ici si besoin.")
        }
    }

    private func comparison(_ name: String, text: String, images: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.subheadline.bold())
            LabeledContent("Texte", value: text).font(.footnote)
            LabeledContent("Images", value: images).font(.footnote)
        }
    }

    private func row(_ title: String, _ usd: Double) -> some View {
        LabeledContent(title, value: Pricing.format(usd))
    }
}

private struct RateField: View {
    let rate: Pricing.Rate
    @State private var value: Double = 0

    var body: some View {
        HStack {
            Text(rate.label)
            Spacer()
            TextField("", value: $value, format: .number.precision(.fractionLength(0...3)))
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
        }
        .onAppear { value = rate.value }
        .onChange(of: value) { _, v in UserDefaults.standard.set(v, forKey: rate.key) }
    }
}


/// Rubriques des réglages (onglets).
enum SettingsTab: String, CaseIterable, Identifiable {
    case capture, pages, ia, data, app
    var id: String { rawValue }
    var label: String {
        switch self {
        case .capture: return "Photo"
        case .pages: return "Pages"
        case .ia: return "IA"
        case .data: return "Données"
        case .app: return "App"
        }
    }
    var icon: String {
        switch self {
        case .capture: return "camera"
        case .pages: return "doc.text"
        case .ia: return "sparkles"
        case .data: return "externaldrive"
        case .app: return "app.badge"
        }
    }
    var summary: String {
        switch self {
        case .capture: return "Appareil photo, flash, capture automatique et placement des diapos."
        case .pages: return "Valeurs par défaut des nouveaux carnets : papier et écriture au clavier."
        case .ia: return "Fournisseur d'IA, clés, notes en marge, images et coûts."
        case .data: return "Emplacement de la bibliothèque (iCloud), sauvegardes et partage avec ton PC."
        case .app: return "Mises à jour, icône et thème de l'app."
        }
    }
}

/// Partage avec le PC : l'appareil se rend visible sur le Wi-Fi pour les PC jumelés (app Sidenotes pour PC).
private struct LocalShareSection: View {
    @State private var share = LocalShareServer.shared
    @State private var name = LocalShareServer.shared.deviceName

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { share.enabled }, set: { share.setEnabled($0) })) {
                Label("Partager avec mes PC (même Wi-Fi)", systemImage: "pc")
            }
            .accessibilityIdentifier("share.toggle")
            if share.enabled {
                Label(statusText, systemImage: statusIcon)
                    .font(.footnote)
                    .foregroundStyle(statusColor)
                TextField("Nom de cet appareil", text: $name)
                    .onSubmit { share.rename(name) }
                    .onDisappear { share.rename(name) }
                if share.paired.isEmpty {
                    Text("Aucun PC jumelé. Sur le PC, ouvre Sidenotes pour PC et clique sur « Jumeler » à côté de « \(share.deviceName) ».")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                ForEach(share.paired) { pc in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pc.name)
                            Text(detail(pc)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Oublier", role: .destructive) { share.forget(pc) }
                            .buttonStyle(.borderless)
                    }
                }
            }
        } header: {
            Text("Partage avec ton PC")
        } footer: {
            Text("Installe « Sidenotes pour PC » sur ton ordinateur Windows (page de la version). Tant que Sidenotes est ouvert ici, le PC trouve cet appareil sur le même Wi-Fi et copie chaque carnet en PDF et en sauvegarde .sidenotes. Jumelage une seule fois, en comparant un code ; rien n'est envoyé à un PC non jumelé, et tout est chiffré. Option coupée : l'appareil est invisible.\(Keychain.isAvailable ? "" : " Sur ce Mac, un jumelage dure jusqu'à la fermeture de l'app (pas de trousseau sans compte développeur Apple).")")
        }
    }

    private var statusText: String {
        switch share.status {
        case .off: return "Visible dès que Sidenotes est ouvert"
        case .starting: return "Démarrage…"
        case .visible: return "Visible sur ton Wi-Fi sous le nom « \(share.deviceName) »"
        case .failed(let reason): return "Invisible : \(reason)"
        }
    }
    private var statusIcon: String {
        switch share.status {
        case .visible: return "wifi"
        case .failed: return "exclamationmark.triangle"
        default: return "hourglass"
        }
    }
    private var statusColor: Color {
        switch share.status {
        case .visible: return .green
        case .failed: return .orange
        default: return .secondary
        }
    }
    private func detail(_ pc: PairedPC) -> String {
        let paired = "Jumelé le " + pc.pairedAt.formatted(date: .abbreviated, time: .omitted)
        guard let seen = pc.lastSeen else { return paired }
        return paired + " · dernière copie " + seen.formatted(.relative(presentation: .named))
    }
}

/// Le compagnon des carnets (petit trombone).
private struct CompanionSection: View {
    @AppStorage(CompanionSettings.enabledKey) private var enabled = true
    @AppStorage(CompanionSettings.bubblesKey) private var bubbles = true
    @AppStorage(CompanionSettings.tricksKey) private var tricks = true

    var body: some View {
        Section {
            Toggle(isOn: $enabled) {
                Label {
                    Text("Afficher le compagnon")
                } icon: {
                    PaperclipBuddy().frame(width: 12, height: 26)
                }
            }
            Toggle("Bulles de temps en temps", isOn: $bubbles)
                .disabled(!enabled)
            Toggle("Petites figures de temps en temps (danse, yoga, chenille)", isOn: $tricks)
                .disabled(!enabled)
        } header: {
            Text("Compagnon")
        } footer: {
            Text("Un petit trombone dans les carnets, à gauche par défaut (dans le vide à côté de la page) : glisse-le où tu veux, il retient sa place. Aussi dans un carnet : ⋯ › Carnet › Compagnon. Après une nouvelle diapo, il propose parfois une action dans une bulle (au plus une toutes les 2 minutes, elle disparaît toute seule). Touche-le, ou touche la bulle, pour les options de la dernière diapo : la décrire, afficher son texte, la corriger, la rogner…")
        }
    }
}

/// Taille du texte sous les photos (texte lu, notes de l'IA).
private struct PhotoTextSection: View {
    @AppStorage(SlidePhoto.captionSizeKey) private var size = 11.0

    var body: some View {
        Section {
            Stepper("Taille : \(Int(size)) pt", value: $size, in: 8...16)
            Text("La cellule est l'unité de base du vivant.")
                .font(.system(size: size))
                .foregroundStyle(.secondary)
        } header: {
            Text("Texte sous les photos")
        } footer: {
            Text("Taille pour une photo pleine largeur. Le texte suit la taille de la photo, et se réduit tout seul s'il est long pour que la photo et son texte tiennent sur une page (jamais en dessous de 6 pt, aucun texte n'est coupé).")
        }
    }
}

/// Police et taille par défaut des pages « écriture clavier ».
private struct KeyboardWritingSection: View {
    @AppStorage("keyboard.font") private var font = NoteFonts.defaultID
    @AppStorage("keyboard.size") private var size = 14.0

    var body: some View {
        Section {
            Picker("Police", selection: $font) {
                ForEach(NoteFonts.all) { f in
                    Text(f.label).font(NoteFonts.font(f.id, size: 17)).tag(f.id)
                }
            }
            Stepper("Taille : \(Int(size)) pt", value: $size, in: 8...36)
            Text("Aperçu : la cellule est l'unité de base du vivant.")
                .font(NoteFonts.font(font, size: size))
                .foregroundStyle(.secondary)
        } header: {
            Text("Écriture au clavier")
        } footer: {
            Text("Style de départ des pages « Écriture clavier ». Tu peux tout changer ensuite dans la barre clavier (police, taille, gras, souligné, interligne, marges, alignement).")
        }
    }
}


enum DataFolderPurpose: String, Identifiable {
    case library, backup
    var id: String { rawValue }
}

/// Applique le dossier choisi : attend la fin d'une sauvegarde en cours plutôt que d'échouer,
/// et renvoie un message clair (succès ou erreur).
@MainActor
enum DataFolderAction {
    static func choose(_ purpose: DataFolderPurpose, store: LibraryStore, done: @escaping (_ message: String, _ ok: Bool) -> Void) {
        NativeDocumentPicker.present(types: [.folder]) { result in
            let url: URL
            switch result {
            case .success(let picked?): url = picked
            case .success(nil): return
            case .failure(let error): done(message(for: error), false); return
            }
            Task { @MainActor in
                // Une sauvegarde automatique peut tourner (elle démarre juste après le choix du dossier de sauvegarde).
                for _ in 0..<120 where BackupManager.shared.isRunning { try? await Task.sleep(for: .milliseconds(500)) }
                store.retryPendingWrites()
                do {
                    switch purpose {
                    case .library:
                        try store.moveLibrary(to: url)
                        done("✅ Bibliothèque : \(StorageManager.shared.locationDescription)", true)
                    case .backup:
                        try BackupManager.shared.setExternalFolder(url)
                        done("✅ Sauvegardes : \(BackupManager.shared.folderDescription)", true)
                    }
                } catch {
                    done(message(for: error), false)
                }
            }
        }
    }

    private static func message(for error: Error) -> String {
        let e = error as NSError
        if e.domain == NSCocoaErrorDomain {
            switch e.code {
            case CocoaError.fileReadNoPermission.rawValue, CocoaError.fileWriteNoPermission.rawValue:
                return "Ce dossier n'est pas accessible. Choisis un dossier dans « Sur mon iPad » ou iCloud Drive, entre dedans, puis touche « Ouvrir »."
            case CocoaError.fileWriteUnknown.rawValue:
                return "Une sauvegarde ou un enregistrement est encore en cours. Réessaie dans quelques secondes."
            default: break
            }
        }
        return e.localizedDescription
    }
}

/// Sensibilité du stylet : pression et inclinaison (rotation) prises en compte ou non.
private struct PenInputSection: View {
    @AppStorage("ink.pressure") private var pressure = true
    @AppStorage("ink.tilt") private var tilt = true
    @AppStorage(PressureCurve.defaultKey) private var curve = PressureCurve.linear.encoded

    var body: some View {
        Section {
            Toggle(isOn: $pressure) { Label("Sensibilité à la pression", systemImage: "hand.point.up.left") }
            Toggle(isOn: $tilt) { Label("Détection de l'inclinaison (rotation du stylet)", systemImage: "pencil.tip") }
            PressureCurveButton(title: "Courbe par défaut des nouveaux carnets", curve: PressureCurve(encoded: curve)) {
                curve = $0.encoded
            }
        } header: {
            Text("Écriture au stylet")
        } footer: {
            Text("Pression coupée : le trait garde la même épaisseur quelle que soit la force d'appui. Inclinaison coupée : le stylo plume garde la même forme de trait quel que soit l'angle du stylet. Ces réglages passent par le moteur d'écriture maison de l'app.")
        }
    }
}
