import SwiftUI

@main
struct SidenotesApp: App {
    @UIApplicationDelegateAdaptor(SidenotesAppDelegate.self) private var appDelegate
    @AppStorage(AppTheme.key) private var theme = AppTheme.system.rawValue
    @State private var store = LibraryStore()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        #if targetEnvironment(macCatalyst)
        MacSelfTest.runIfRequested()     // seulement pour la vérification automatique sur GitHub
        #endif
    }

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environment(store)
                .tint(.indigo)
                .preferredColorScheme(AppTheme(rawValue: theme)?.colorScheme)
                .overlay(alignment: .top) { EnergyFinishedBanner() }   // fin de la mesure d'énergie
                .overlay { EnergyBenchOverlay() }                      // mesure automatique en cours
                .onOpenURL { url in
                    // Réponse d'un raccourci ChatGPT…
                    if ShortcutBridge.shared.handle(url) { return }
                    // …ou ouverture d'un fichier .sidenotes depuis Fichiers, AirDrop, Mail.
                    if url.isFileURL {
                        do { _ = try store.importNotebook(from: url) }
                        catch { store.reportError("Import impossible : " + error.localizedDescription) }
                    }
                }
                .onAppear {
                    BackupManager.shared.store = store
                    LocalShareServer.shared.store = store       // partage avec le PC (si activé, app ouverte)
                    LocalShareServer.shared.setForeground(scenePhase == .active)
                    DirectCaptureService.shared.setForeground(scenePhase != .background)
                    #if targetEnvironment(macCatalyst)
                    MacSelfTest.startShareTestIfRequested(store: store)   // seulement pour la vérification sur GitHub
                    #endif
                    SettingsMirror.restoreIfNeeded()        // réinstallation : réglages retrouvés
                    BackupManager.shared.resumePending()
                    AppUpdater.shared.verifyAfterUpdate()
                    ModelCatalog.shared.refreshIfNeeded()   // liste des modèles d'IA à jour (1×/jour)
                }
                .alert("Données Sidenotes", isPresented: Binding(get: { store.persistenceError != nil }, set: { if !$0 { store.dismissError() } })) {
                    Button("Réessayer") { store.retryPendingWrites() }
                    Button("Fermer", role: .cancel) { store.dismissError() }
                } message: { Text(store.persistenceError ?? "") }
                .task { await AppUpdater.shared.checkIfNeeded() }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .inactive:
                        BackupManager.shared.flush()
                    case .background:
                        LocalShareServer.shared.setForeground(false)
                        DirectCaptureService.shared.setForeground(false)
                        BackupManager.shared.flush()
                        SettingsMirror.save()
                    case .active:
                        // Récupère les changements faits sur l'autre appareil (iCloud Drive).
                        if store.openNotebookID == nil { store.load() }
                        BackupManager.shared.resumePending()
                        LocalShareServer.shared.setForeground(true)
                        DirectCaptureService.shared.setForeground(true)
                        Task { await AppUpdater.shared.checkIfNeeded() }
                    default: break
                    }
                }
        }
    }
}
