import SwiftUI
import PencilKit

extension NotebookCanvas {
    // UIEditMenuInteraction est MainActor ; son protocole Objective-C ne
    // porte pas encore cette annotation dans le SDK. Vérification dynamique
    // à cette seule frontière, sans rendre le modèle nonisolated.
    @MainActor
    final class Coordinator: NSObject, UIScrollViewDelegate, UIPencilInteractionDelegate, UIGestureRecognizerDelegate, @preconcurrency UIEditMenuInteractionDelegate {
        let model: NotebookEditorModel
        weak var scroll: NotebookScrollView?
        weak var container: UIView?
        var cells: [UUID: PageCell] = [:]
        let gpen = GPenTEngine()
        let eraserGesture = GPenTGesture()
        let lassoGesture = LassoInputGesture()
        struct EraseSession {
            let page: UUID
            let original: PKDrawing
            var working: PKDrawing
            let partial: Bool
            let width: CGFloat
            var points: [CGPoint]
            var changed = false
            var objectIndex: InkEraser.ObjectIndex? = nil
        }
        var erasing: EraseSession?
        var lassoOrigin: CGPoint?
        var lassoSelectionTask: Task<Void, Never>?
        var pencilInContact = false
        /// RG-175 : dernier relevé du Pencil (horloge monotone), pour ignorer la paume.
        var lastPencilLift: TimeInterval?
        /// RG-161 : après un contact, l'ancien point de survol (celui d'avant
        /// le contact) n'est plus valable. Attendre un nouveau survol.
        var hoverAwaitingFreshSample = false
        weak var fingerTap: UITapGestureRecognizer?
        // Si le host de sélection reçoit le doigt, SelectionLayer possède ce tap.
        // Le recognizer parent ne doit pas effectuer une seconde transition IA.
        var fingerTapOwnedBySelectionLayer = false
        weak var pagePress: UILongPressGestureRecognizer?
        /// RG-163 : second doigt qui fait défiler pendant qu'un objet est tenu.
        weak var objectScrollPan: UIPanGestureRecognizer?
        weak var pageMenu: UIEditMenuInteraction?
        weak var pencilHover: UIHoverGestureRecognizer?
        let hoverCursor = PencilHoverCursorView(frame: .zero)
        var hoverEnabled = true
        var menuPage: (UUID, CGPoint)?
        var menuSession: UUID?
        var usesNativePagePaste = false
        var directMediaPress: (page: UUID, start: CGPoint)?
        var toolOptionsOpen = false
        var onDismissToolOptions: (() -> Void)?
        var pagesPanelOpen = false
        var onDismissPagesPanel: (() -> Void)?
        var onAddLink: ((UUID, CGPoint) -> Void)?
        var defaultPanTypes: [NSNumber] = []
        var drawingRevision: Int
        var layoutRevision: Int
        var scrollToken = 0
        var topInset: CGFloat = 0
        var headerBottom: CGFloat = 0
        var viewportUpdateScheduled = false
        var programmaticScrollToken: Int?
        var blocksInk = false
        /// Échelle d'affichage des pages (en dehors d'un pincement en cours).
        var zoom: CGFloat = 1
        var minZoom: CGFloat = 0.5
        var maxZoom: CGFloat = 5
        var fittedWidth: CGFloat = 0
        var fittedPage: CGFloat = 0
        var isLayingOut = false
        var baking = false
        // Un pincement invalide le tirage jusqu'au prochain glissement volontaire.
        var pagePullArmed = false

        init(model: NotebookEditorModel) {
            self.model = model
            drawingRevision = model.drawingRevision
            layoutRevision = model.layoutRevision
            super.init()
        }

        /// Échelle effective (pendant un pincement, le carnet est momentanément agrandi par une transformation).
        var effectiveZoom: CGFloat { zoom * (scroll?.zoomScale ?? 1) }


        // MARK: Constantes du coordinateur
        static let pullDistance: CGFloat = 110

    }
}
