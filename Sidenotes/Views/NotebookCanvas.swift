import SwiftUI
import PencilKit

/// Carnet : pages à la suite (vers le bas ou sur le côté), une toile d'encre par page visible.
struct NotebookCanvas: UIViewRepresentable {
    let model: NotebookEditorModel
    var topInset: CGFloat
    var headerBottom: CGFloat = 0
    var blocksInk: Bool = false
    var toolOptionsOpen = false
    /// RG-156 : volet des pages ouvert ; un toucher simple au doigt sur le carnet le ferme.
    var pagesPanelOpen = false
    var hoverEnabled = true
    var onDismissToolOptions: (() -> Void)?
    var onDismissPagesPanel: (() -> Void)?
    var onAddLink: ((UUID, CGPoint) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> NotebookScrollView {
        let c = context.coordinator
        let scroll = NotebookScrollView()
        scroll.accessibilityIdentifier = "editor.canvas"
        scroll.backgroundColor = .clear
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.alwaysBounceVertical = true
        scroll.showsHorizontalScrollIndicator = false
        scroll.delaysContentTouches = false
        scroll.delegate = c
        scroll.minimumZoomScale = 0.5
        scroll.maximumZoomScale = 5

        let container = UIView()
        container.backgroundColor = .clear
        scroll.addSubview(container)

        let pencil = UIPencilInteraction()
        pencil.delegate = c
        scroll.addInteraction(pencil)

        c.scroll = scroll
        c.blocksInk = blocksInk
        c.toolOptionsOpen = toolOptionsOpen
        c.hoverEnabled = hoverEnabled
        c.onDismissToolOptions = onDismissToolOptions
        c.pagesPanelOpen = pagesPanelOpen
        c.onDismissPagesPanel = onDismissPagesPanel
        c.onAddLink = onAddLink
        c.container = container
        c.defaultPanTypes = scroll.panGestureRecognizer.allowedTouchTypes
        // Tracé stabilisé en temps réel (stabilisation > 0 %) : un seul geste pour tout le carnet,
        // le trait est rendu puis ajouté à la toile de la page touchée.
        scroll.addGestureRecognizer(c.gpen.gesture)
        c.lassoGesture.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        c.lassoGesture.cancelsTouchesInView = true
        c.lassoGesture.delaysTouchesBegan = false
        c.lassoGesture.delaysTouchesEnded = false
        c.lassoGesture.begin = { [weak c] touch, _ in c?.beginLasso(touch) ?? false }
        c.lassoGesture.move = { [weak c] touch, _ in c?.moveLasso(touch) }
        c.lassoGesture.end = { [weak c] touch, _ in c?.endLasso(touch) }
        c.lassoGesture.cancel = { [weak c] in c?.cancelLasso() }
        c.lassoGesture.isEnabled = false
        scroll.addGestureRecognizer(c.lassoGesture)
        scroll.panGestureRecognizer.require(toFail: c.lassoGesture)
        let hover = UIHoverGestureRecognizer(target: c, action: #selector(Coordinator.pencilHoverChanged(_:)))
        hover.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        hover.cancelsTouchesInView = false
        hover.delegate = c
        scroll.addGestureRecognizer(hover)
        c.pencilHover = hover
        c.gpen.beforeBegin = { [weak c] touch in
            c?.hideHover()
            return c?.prepareInkContact(touch) ?? false
        }
        c.gpen.configuration = { [weak c] in c?.gpenConfig() }
        c.gpen.destination = { [weak c] touch in c?.gpenTarget(under: touch) }
        c.gpen.onFinish = { [weak c] stroke, canvas, isShape in
            _ = c?.finishLive(stroke, on: canvas, isShape: isShape)
        }
        c.gpen.onFinishMetal = { [weak c] stroke, canvas, isShape, session in
            c?.finishLive(stroke, on: canvas, isShape: isShape, metalHandoff: session) ?? false
        }
        // La gomme possède le même repère que le moteur d'écriture. Elle ne
        // dépend plus d'une toile native cachée pendant le contact.
        c.eraserGesture.cancelsTouchesInView = false
        c.eraserGesture.delaysTouchesBegan = false
        c.eraserGesture.delaysTouchesEnded = false
        c.eraserGesture.delegate = c
        c.eraserGesture.begin = { [weak c] touch, _ in c?.beginErase(touch) ?? false }
        c.eraserGesture.move = { [weak c] touch, event in c?.moveErase(touch, event: event) }
        c.eraserGesture.end = { [weak c] touch, event in c?.endErase(touch, event: event) }
        c.eraserGesture.cancel = { [weak c] in c?.cancelErase() }
        c.eraserGesture.isEnabled = false
        scroll.addGestureRecognizer(c.eraserGesture)
        // Toucher une diapo du doigt (sans faire défiler) : sa sélection et ses options réapparaissent.
        let tap = UITapGestureRecognizer(target: c, action: #selector(Coordinator.fingerTap(_:)))
        tap.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        tap.cancelsTouchesInView = false
        tap.delegate = c
        scroll.addGestureRecognizer(tap)
        c.fingerTap = tap
        let editMenu = UIEditMenuInteraction(delegate: c)
        scroll.addInteraction(editMenu)
        c.pageMenu = editMenu
        let press = UILongPressGestureRecognizer(target: c, action: #selector(Coordinator.pageLongPress(_:)))
        press.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        press.minimumPressDuration = 0.55
        press.allowableMovement = 8
        press.numberOfTouchesRequired = 1
        press.delegate = c
        scroll.addGestureRecognizer(press)
        c.pagePress = press
        // RG-163 : objet tenu d'un doigt, un autre doigt fait défiler le carnet.
        let objectPan = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.objectScrollPan(_:)))
        objectPan.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        objectPan.maximumNumberOfTouches = 1
        objectPan.cancelsTouchesInView = false
        objectPan.delaysTouchesBegan = false
        objectPan.delaysTouchesEnded = false
        objectPan.delegate = c
        scroll.addGestureRecognizer(objectPan)
        c.objectScrollPan = objectPan
        tap.require(toFail: press)
        // Deux tapes à deux doigts : annuler ; à trois doigts : rétablir (désactivable dans le menu ⋯).
        for (fingers, action) in [(2, #selector(Coordinator.undoTap(_:))), (3, #selector(Coordinator.redoTap(_:)))] {
            let t = UITapGestureRecognizer(target: c, action: action)
            t.numberOfTouchesRequired = fingers
            t.numberOfTapsRequired = 2
            t.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
            t.cancelsTouchesInView = false
            t.delaysTouchesEnded = false
            t.delegate = c
            scroll.addGestureRecognizer(t)
        }
        // Repère qu'un Apple Pencil est utilisé (masque ✋ Naviguer), sans rien intercepter.
        let pencilSeen = PencilSeenGesture(onPencil: { [weak c] in c?.pencilDetected() },
                                           onLift: { [weak c] in c?.pencilLifted() })
        pencilSeen.cancelsTouchesInView = false
        pencilSeen.delaysTouchesBegan = false
        pencilSeen.delaysTouchesEnded = false
        pencilSeen.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        pencilSeen.delegate = c
        scroll.addGestureRecognizer(pencilSeen)
        scroll.onLayout = { [weak c] in c?.layout() }
        // Doigt sur un objet sélectionné : l'objet bouge, le carnet ne défile pas (deux doigts : zoom toujours possible).
        // RG-163 : pendant ce maintien, un second doigt fait défiler (pas de zoom).
        model.onObjectDrag = { [weak scroll] on in
            scroll?.panGestureRecognizer.isEnabled = !on
            scroll?.pinchGestureRecognizer?.isEnabled = !on
        }
        model.inkGestureActive = { [weak c] in
            guard let c else { return false }
            @MainActor func active(_ recognizer: UIGestureRecognizer) -> Bool {
                recognizer.state == .began || recognizer.state == .changed
            }
            return active(c.gpen.gesture) || active(c.eraserGesture) || c.cells.values.contains {
                active($0.ink.drawingGestureRecognizer)
            }
        }
        // Mesure d'énergie automatique : seulement pendant une mesure (sinon aucun effet).
        if EnergyBenchRunner.shared.isRunning { EnergyBenchRunner.shared.canvasAppeared(c) }
        return scroll
    }

    func updateUIView(_ scroll: NotebookScrollView, context: Context) {
        let c = context.coordinator
        c.topInset = topInset
        c.headerBottom = headerBottom
        c.blocksInk = blocksInk
        c.toolOptionsOpen = toolOptionsOpen
        c.hoverEnabled = hoverEnabled
        c.onDismissToolOptions = onDismissToolOptions
        c.pagesPanelOpen = pagesPanelOpen
        c.onDismissPagesPanel = onDismissPagesPanel
        c.onAddLink = onAddLink
        if model.tool != .lasso {
            c.lassoSelectionTask?.cancel()
            c.lassoSelectionTask = nil
        }
        c.applyTool()
        if c.drawingRevision != model.drawingRevision {
            c.drawingRevision = model.drawingRevision
            c.reloadInk()
        }
        if c.layoutRevision != model.layoutRevision {
            c.layoutRevision = model.layoutRevision
            c.pagesChanged()
        }
        if let req = model.scrollRequest, req.token != c.scrollToken {
            c.scrollToken = req.token
            if model.indexOfPage(req.page) != nil {
                let page = req.page
                c.programmaticScrollToken = req.token
                DispatchQueue.main.async { [weak c] in c?.scroll(to: page, token: req.token) }
            } else {
                c.programmaticScrollToken = nil
            }
        }
        c.layout()
        c.refreshHover()
    }

}
