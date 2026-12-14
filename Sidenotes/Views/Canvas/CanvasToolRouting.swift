import SwiftUI
import PencilKit

extension NotebookCanvas.Coordinator {
    // MARK: Outils

    var drawMode: Bool { !blocksInk && [.pen, .highlighter, .eraser].contains(model.tool) }
    var liveMode: Bool { drawMode && model.liveStabilization }

    func applyTool() {
        guard let scroll else { return }
        let draw = drawMode, isLive = liveMode
        for cell in cells.values { configure(cell, draw: draw, live: isLive) }
        // N.B. : ne jamais réassigner un réglage identique pendant un trait (cela peut interrompre le geste
        // en cours, et le trait disparaît) : chaque réglage n'est écrit que s'il change.
        // Sécurité : sans objet tenu, le défilement est toujours actif.
        if !model.objectDragging && !scroll.panGestureRecognizer.isEnabled { scroll.panGestureRecognizer.isEnabled = true }
        if !model.objectDragging, scroll.pinchGestureRecognizer?.isEnabled == false { scroll.pinchGestureRecognizer?.isEnabled = true }
        let gpOn = isLive && (model.selection == nil || model.objectMode) && model.captionEdit == nil
        if gpen.gesture.isEnabled != gpOn { gpen.gesture.isEnabled = gpOn }
        if gpOn, model.tool == .pen, let type = model.engineInk?.type {
            gpen.prepareCalibration(type: type)
        }
        let types = (model.fingerDrawing ? [UITouch.TouchType.direct, .pencil] : [UITouch.TouchType.pencil])
            .map { NSNumber(value: $0.rawValue) }
        if gpen.gesture.allowedTouchTypes != types { gpen.gesture.allowedTouchTypes = types }
        if eraserGesture.allowedTouchTypes != types { eraserGesture.allowedTouchTypes = types }
        let eraseOn = draw && model.tool == .eraser && model.captionEdit == nil
            && (model.selection == nil || model.objectMode)
        if eraserGesture.isEnabled != eraseOn { eraserGesture.isEnabled = eraseOn }
        // Le stylet ne fait jamais défiler quand il écrit ou sélectionne.
        // Un panneau bloque l'encre mais ne transforme pas le Pencil en doigt.
        let pencilScrolls = !([.pen, .highlighter, .eraser, .lasso].contains(model.tool))
        let panTypes = pencilScrolls ? defaultPanTypes : [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        if scroll.panGestureRecognizer.allowedTouchTypes != panTypes { scroll.panGestureRecognizer.allowedTouchTypes = panTypes }
        // Lasso, ou doigt qui écrit : on défile à deux doigts. Naviguer : un doigt.
        let lassoEnabled = model.tool == .lasso && !blocksInk && !toolOptionsOpen && model.captionEdit == nil
        if lassoGesture.isEnabled != lassoEnabled { lassoGesture.isEnabled = lassoEnabled }
        let lassoTypes = (model.keyboardFingerLasso ? [UITouch.TouchType.direct, .pencil] : [.pencil]).map { NSNumber(value: $0.rawValue) }
        if lassoGesture.allowedTouchTypes != lassoTypes { lassoGesture.allowedTouchTypes = lassoTypes }
        let twoFingers = draw && model.fingerDrawing
        let minTouches = twoFingers ? 2 : 1
        if scroll.panGestureRecognizer.minimumNumberOfTouches != minTouches {
            scroll.panGestureRecognizer.minimumNumberOfTouches = minTouches
        }
    }

    func configure(_ cell: PageCell, draw: Bool, live: Bool) {
        let ink = cell.ink, capture = cell.capture
        let chrome = model.tool == .lasso || model.selection?.pageID == ink.pageID
        let pencilPreview = draw && live && model.tool == .pen
        let handoff = model.tool != .eraser && cell.markerSource.holdsObjectErasePresentation
        // La composition suit déjà son propre callback. Une autre page
        // sélectionnée ou un autosave ne nécessite pas de reconfigurer cette toile.
        guard !cell.toolConfigured || handoff ||
              cell.chromeHost.view.isUserInteractionEnabled != chrome ||
              capture.isHidden == pencilPreview || ink.isUserInteractionEnabled ||
              ink.drawingGestureRecognizer.isEnabled || capture.isUserInteractionEnabled ||
              capture.drawingGestureRecognizer.isEnabled else { return }
        cell.toolConfigured = true
        if handoff {
            // Ne jamais révéler la toile native sur le seul changement d'outil.
            // Le callback de rendu PencilKit doit d'abord confirmer la préparation.
            cell.prepareNativeInkHandoff(model.inks[ink.pageID] ?? PKDrawing())
        }
        if cell.chromeHost.view.isUserInteractionEnabled != chrome {
            cell.chromeHost.view.isUserInteractionEnabled = chrome
        }
        cell.refreshCompositionVisibility()
        // PencilKit reste un moteur de rendu, plus une source de gestes.
        if ink.isUserInteractionEnabled { ink.isUserInteractionEnabled = false }
        if ink.drawingGestureRecognizer.isEnabled { ink.drawingGestureRecognizer.isEnabled = false }
        // Moteur maison : la toile d'aperçu (même géométrie que la page) affiche le trait en cours.
        if capture.isHidden == pencilPreview { capture.isHidden = !pencilPreview }
        if capture.isUserInteractionEnabled { capture.isUserInteractionEnabled = false }
        if capture.drawingGestureRecognizer.isEnabled { capture.drawingGestureRecognizer.isEnabled = false }
    }

}
