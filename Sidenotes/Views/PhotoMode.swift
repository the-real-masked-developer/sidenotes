import SwiftUI
import Observation

/// Navigation de capture : raccourci déporté à l'accueil et capture locale explicite depuis un carnet.
@MainActor @Observable
final class PhotoMode {
    static let shared = PhotoMode()
    static let lastKey = "photoMode.lastCourse"
    static let shortcutType = "photoMode"

    /// Carnet dont la caméra du cours doit s'ouvrir dès son ouverture.
    var pendingCamera: UUID?
    var pendingCreatedLecture: (UUID, LectureModeSheet.Role)?
    /// Carnet à ouvrir (action rapide de l'icône de l'app).
    var openRequest: UUID?
    /// Fenêtre « Mode photo » (choix du cours) affichée sur l'accueil.
    var showPicker = false

    var lastCourse: UUID? {
        get { UUID(uuidString: UserDefaults.standard.string(forKey: Self.lastKey) ?? "") }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: Self.lastKey) }
    }

    /// Carnet de cours ouvert : il devient « le dernier cours » du mode photo.
    func remember(_ doc: ScanDocument) {
        if doc.lectureTemplate != nil { lastCourse = doc.id }
    }

    /// Ouvre le carnet et sa caméra du cours (rôle « Je photographie seulement » mémorisé sur cet appareil).
    func start(_ id: UUID) {
        UserDefaults.standard.set(LectureModeSheet.Role.both.rawValue, forKey: "lecture.role")
        pendingCamera = id
        openRequest = id
    }

    /// Action rapide de l'icône de l'app : la caméra du dernier cours, sinon le choix du cours.
    @discardableResult
    func handle(_ item: UIApplicationShortcutItem, documents: [ScanDocument]? = nil) -> Bool {
        guard item.type == Self.shortcutType else { return false }
        // Le raccourci ne dépend plus d'un carnet local ou synchronisé.
        showPicker = true
        return true
    }
}

// MARK: - Icône de l'app : action rapide « Mode photo »

/// Reçoit l'action rapide de l'icône (appui long sur Sidenotes › Mode photo), au lancement ou app ouverte.
final class SidenotesAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        CrashDiagnostics.shared.start()     // RG-159 : rapports de plantage d'iOS, gardés en local
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem {
            DispatchQueue.main.async { MainActor.assumeIsolated { _ = PhotoMode.shared.handle(item) } }
        }
        let config = UISceneConfiguration(name: nil, sessionRole: session.role)
        config.delegateClass = QuickActionSceneDelegate.self
        return config
    }
}

final class QuickActionSceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated { completionHandler(PhotoMode.shared.handle(shortcutItem)) }
        }
    }
}
