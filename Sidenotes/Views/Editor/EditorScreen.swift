import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

struct EditorScreen: View {
    @Bindable var model: NotebookEditorModel
    let tabs: EditorTabs
    @Environment(LibraryStore.self) var store
    @Environment(\.dismiss) var dismiss
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.horizontalSizeClass) private var hSize

    @State var showCapture = false
    @State var showPages = false
    @State var showSearch = false
    @State var editing: EditSession?
    @State var shareItems: ShareItems?
    @State var exporting = false
    @State private var emergencySave = EmergencySavePolicy.Tracker()
    @State var confirmGoodnotesExport = false
    @State var exportError: String?
    @State var renaming = false
    @State var newTitle = ""
    @State private var editingColor: Int?
    @State var editingWidth: Int?
    @State var showPhotoPicker = false
    @State var showPDFImporter = false
    @State var photoItem: PhotosPickerItem?
    @State var photoAsImage = false          // photo : image libre (true) ou diapo à reconnaître (false)
    @State var gallery: GallerySheet?        // galerie dans Sidenotes (accès à la galerie donné)
    @State var showFlashcards = false
    @State var showPhotoCamera = false
    @State var showRemoteCapture = false            // Mac : photo prise par l'iPhone ou l'iPad
    @State var answering: CaptureRequest?           // iPhone / iPad : photo demandée par le Mac
    @State var showLecture = false
    @State var showLectureCamera = false
    @State var showDirectCamera = false
    @State var photoEdit: PhotoEdit?
    @State var photoAI: PhotoEdit?
    @State var photoText: UUID?
    @State var lastEdit: PhotoEdit?
    @State var lastAI: PhotoEdit?

    struct PhotoEdit: Identifiable {
        let photoID: UUID
        let mediaID: UUID
        let review: ReviewModel
        var id: UUID { review.id }
    }
    @State var confirmDeletePage = false
    @State var chromeHeight: CGFloat = 120
    @State var headerHeight: CGFloat = 90
    @State var showToolOptions = false
    @State var linkLocation: (UUID, CGPoint)?
    @State var linkURL = ""
    @State var linkTitle = ""
    @State var showAddPanel = false
    @State var showMorePanel = false
    @State var showQuickColors = false
    /// Couleur maintenue dans la barre flottante : rangée (tag), position de départ, déplacement horizontal.
    /// (État du geste : remis à zéro tout seul si le geste s'interrompt.)
    @GestureState var colorDrag: (tag: Int, from: Int, dx: CGFloat)?
    @State var closingTab: UUID?
    @State var showTablePicker = false
    @State var undoTaps = 0
    /// Barre flottante (propriétés de l'outil) : toucher l'outil actif de la barre du haut l'affiche ou la masque.
    @AppStorage("editor.floatingBar") var showBar = true
    @State var redoTaps = 0
    @Namespace var toolNS

    var title: String { model.notebookMetadata?.title ?? "" }
    var compact: Bool { hSize == .compact }
    var aiPanelVisible: Bool { model.aiPanelVisible }

    func setAIPanelVisible(_ visible: Bool) {
        model.setAIPanelVisible(visible)
    }
    func aiPanelWidth(_ width: CGFloat) -> CGFloat { min(340, max(120, width * 0.43)) }
    func pagesPanelWidth(_ width: CGFloat) -> CGFloat { aiPanelVisible ? min(300, width * 0.44) : 300 }


    private var inkReadProtection: AnyView {
        AnyView(
            VStack(spacing: 16) {
                Image(systemName: "lock.shield").font(.system(size: 34, weight: .semibold))
                Text("Encre indisponible").font(.title2.bold())
                Text("Une ou plusieurs pages ne sont pas lisibles ou attendent iCloud. L’édition est bloquée pour ne pas écraser tes notes. Réessaie après la synchronisation, sans supprimer le carnet.")
                    .multilineTextAlignment(.center)
                    .font(.subheadline)
                Button("Réessayer") { model.retryInkRead() }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("notebook.retryInkRead")
                Button("Retour à la bibliothèque") { dismiss() }
                    .buttonStyle(.bordered)
            }
            .foregroundStyle(Theme.ink)
            .padding(24)
            .frame(maxWidth: 420)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.panel.ignoresSafeArea())
            .accessibilityIdentifier("notebook.inkReadBlocked")
        )
    }

    var body: some View {
        editorWithPresentations
        .allowsHitTesting(!model.inkReadBlocked)
        .accessibilityHidden(model.inkReadBlocked)
        .overlay {
            if model.inkReadBlocked { inkReadProtection }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willTerminateNotification)) { _ in
            model.flushForSceneChange()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)) { _ in
            saveIfBatteryCritical()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryStateDidChangeNotification)) { _ in
            saveIfBatteryCritical()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.flushForSceneChange() }
            else { saveIfBatteryCritical() }
            // L'ordre des callbacks parent/enfant n'est pas garanti.
            // Un second appel au gestionnaire est sans effet s'il traite déjà le lot.
            if phase == .background { BackupManager.shared.flush() }
        }
        .overlay(alignment: .top) {
            if store.newerFormat.contains(model.docID) {
                Label("Lecture seule : ce carnet vient d'une version plus récente de Sidenotes. Mets à jour l'app sur cet appareil pour le modifier (rien n'est perdu).",
                      systemImage: "lock.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Theme.ink.opacity(0.92), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(.top, 70).padding(.horizontal, 16)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("notebook.readOnlyNewer")
            }
        }
        .onChange(of: model.hasLectureMode) { _, _ in
            // RG-155 : un nouveau cours démarre volet fermé ; l'ouverture choisie
            // reste valable pendant le cours courant, y compris au changement de page.
            model.aiPanelVisibilityOverride = nil
            model.aiPanelPhotoID = nil
        }
        .onAppear {
            model.resumeEditorObservations()
            #if !targetEnvironment(macCatalyst)
            UIDevice.current.isBatteryMonitoringEnabled = true
            #endif
            saveIfBatteryCritical()
            store.openNotebookID = model.docID
            if let doc = model.document { PhotoMode.shared.remember(doc) }
            if let (id, role) = PhotoMode.shared.pendingCreatedLecture, id == model.docID {
                PhotoMode.shared.pendingCreatedLecture = nil
                if !model.inkReadBlocked && !store.newerFormat.contains(id) && model.lectureTemplate != nil {
                    if model.lectureTemplate?.keyboardNotes == true { model.tool = .text }
                    if role == .notes {
                        #if DEBUG
                        if !ProcessInfo.processInfo.arguments.contains("-SidenotesSampleSlides") {
                            DirectCaptureService.shared.startReceiving(model)
                        }
                        #else
                        DirectCaptureService.shared.startReceiving(model)
                        #endif
                    }
                }
            }
            if PhotoMode.shared.pendingCamera == model.docID, !Platform.isMac {
                PhotoMode.shared.pendingCamera = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    if !model.inkReadBlocked { showLectureCamera = true }
                }
            }
        }
        .modifier(DirectCaptureReceiverPrompt(model: model))
        .onDisappear {
            DirectCaptureService.shared.stopReceiving(notebook: model.docID)
            model.leave()
            if store.openNotebookID == model.docID { store.openNotebookID = nil }
        }
        .task {
            // Synchro avec l'autre appareil, économe en batterie : toutes les 4 s seulement quand le carnet est
            // aussi ouvert ailleurs ; sinon toutes les 15 s ; 30 s en mode Économie d'énergie ; rien en arrière-plan.
            await model.runRemotePolling(isActive: { scenePhase == .active })
        }
    }

    private func saveIfBatteryCritical() {
        #if !targetEnvironment(macCatalyst)
        let device = UIDevice.current
        let charging = device.batteryState == .charging || device.batteryState == .full
        if emergencySave.crossed(level: device.batteryLevel, charging: charging) {
            model.flushForSceneChange()
        }
        #endif
    }

}
