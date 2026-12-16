import SwiftUI
import PencilKit

extension NotebookCanvas.Coordinator {
    // MARK: Encre

    func reloadInk() {
        // Un changement sur une autre page ne doit pas annuler le geste actif.
        if let session = erasing, let cell = cells[session.page],
           cell.appliedInkRevision != model.inkPageRevision(session.page) { cancelErase() }
        for cell in cells.values { setInk(cell.ink) }
    }

    func setInk(_ ink: PageInkView) {
        // Un layout intermédiaire ne doit pas restaurer l'encre pré-effacement.
        if let session = erasing, session.page == ink.pageID { return }
        guard let cell = cells[ink.pageID] else { return }
        let revision = model.inkPageRevision(ink.pageID)
        guard cell.appliedInkRevision != revision else { return }
        show(model.drawing(on: ink.pageID) ?? PKDrawing(), on: ink)
        cell.appliedInkRevision = revision
    }

    /// Rendu enregistré : la source conserve le dessin complet, tandis que
    /// PencilKit affiche l'encre seule sur les pages sans composition.
    /// Sur une page composée la toile native reçoit uniquement un nouveau
    /// trait Natif ; l'encre posée est déjà dans le host de composition.
    func show(_ d: PKDrawing, on ink: PageInkView, holdingObjectErase: Bool = false, forceNative: Bool = false) {
        guard let cell = cells[ink.pageID] else { return }
        cell.invalidateNativeHandoff(ifDifferentFrom: d)
        cell.invalidateLiveHandoff(ifDifferentFrom: d)
        cell.markerSource.setDrawing(d, holdingObjectErase: holdingObjectErase)
        let composite = cell.markerSource.needsComposite
        if !forceNative, cell.markerSource.metalAppendPending || cell.markerSource.metalInkExact {
            // Le modèle conserve les PKStroke, mais ne déclenche pas
            // la rasterisation de la toile cachée à chaque ajout Metal.
            cell.refreshCompositionVisibility()
            return
        }
        if forceNative { cell.markerSource.invalidateMetalInk() }
        // Une toile native en préparation reste hors affichage, mais ne doit
        // pas être vidée par une mise à jour SwiftUI du même dessin.
        let shown = composite && !cell.isPreparingNativeInk ? PKDrawing() : d
        if (forceNative && !composite) || !EditorInkEquality.same(ink.drawing, shown) {
            ink.drawing = shown
        }
        ink.strokeCount = ink.drawing.strokes.count
        cell.refreshCompositionVisibility()
    }

    /// Même outil (type, couleur, épaisseur) : inutile de le réassigner.
    static func sameTool(_ a: PKTool, _ b: PKTool) -> Bool {
        switch (a, b) {
        case let (x as PKInkingTool, y as PKInkingTool):
            return x.inkType == y.inkType && x.width == y.width && x.color == y.color
        case (is PKLassoTool, is PKLassoTool):
            return true
        default:
            return false
        }
    }

    /// Même encre (mêmes traits, mêmes emplacements) : comparaison rapide.
    static func sameInk(_ a: PKDrawing, _ b: PKDrawing) -> Bool {
        guard a.strokes.count == b.strokes.count else { return false }
        for (x, y) in zip(a.strokes, b.strokes) {
            guard x.renderBounds == y.renderBounds, x.path.count == y.path.count, x.ink.inkType == y.ink.inkType,
                  x.ink.color == y.ink.color, x.transform == y.transform else { return false }
            if x.mask != nil || y.mask != nil {
                guard PKDrawing(strokes: [x]).dataRepresentation() == PKDrawing(strokes: [y]).dataRepresentation() else { return false }
            }
        }
        return true
    }

    func inkView(under touch: UITouch) -> PKCanvasView? {
        for cell in cells.values where cell.bounds.contains(touch.location(in: cell)) { return cell.ink }
        return nil
    }

    /// Partie visible de la toile d'une page (l'aperçu du trait se limite à l'écran).
    func visibleRect(in canvas: PKCanvasView) -> CGRect {
        guard let scroll else { return canvas.bounds }
        return scroll.convert(scroll.bounds, to: canvas).intersection(canvas.bounds)
    }

    /// Ne pas désactiver le recognizer pendant la transition objet → encre.
    /// Le même geste Pencil peut ainsi commencer sur la toile qu'il vient de libérer.
    func prepareInkContact(_ touch: UITouch) -> Bool {
        guard !blocksInk, cells.values.contains(where: { $0.bounds.contains(touch.location(in: $0)) }) else { return false }
        if toolOptionsOpen {
            toolOptionsOpen = false
            onDismissToolOptions?()
            if touch.type != .pencil { return false }
        }
        if model.objectMode {
            guard touch.type == .pencil else { return false }
            model.dismissSelection()
        }
        return model.selection == nil && model.captionEdit == nil
    }

    func gpenConfig() -> GPenTEngine.Configuration? {
        guard let ink = model.engineInk else { return nil }
        let nib: GPenTMath.Nib
        switch (model.tool, model.penStyle) {
        case (.highlighter, _): nib = .marker
        case (_, .ballpoint): nib = .ball
        case (_, .fountain): nib = .fountain
        case (_, .brush): nib = .brush
        }
        return .init(inkType: ink.type, nib: nib, color: ink.color, width: ink.width,
                     smoothing: CGFloat(model.engineSmoothing), straight: model.engineStraight,
                     shapes: model.shapeSnap, pressure: NotebookEditorModel.pressureOn,
                     tilt: NotebookEditorModel.tiltOn, pressureCurve: model.pressureCurve)
    }

    func gpenTarget(under touch: UITouch) -> GPenTEngine.Destination? {
        guard !baking, scroll?.isZooming != true, abs((scroll?.zoomScale ?? 1) - 1) < 0.0001 else { return nil }
        for cell in cells.values where cell.bounds.contains(touch.preciseLocation(in: cell)) {
            if !cell.markerSource.metalAppendPending || model.tool != .pen || model.dashed {
                cell.cancelLiveHandoff()
            }
            return .init(ink: cell.ink, coordinateView: cell.coordinateView, preview: cell.capture,
                         zoom: max(zoom, 0.01), markerSource: cell.markerSource,
                         viewport: scroll.map { $0.convert($0.bounds, to: cell.coordinateView).intersection(cell.coordinateView.bounds) })
        }
        return nil
    }

    /// Mesure d'énergie automatique : la page visible la plus haute, préparée comme sous un toucher du
    /// stylet, et la partie de cette page visible à l'écran (repère du moteur d'écriture).
    func gpenReplayTarget() -> (destination: GPenTEngine.Destination, area: CGRect)? {
        guard !baking, let scroll, !scroll.isZooming, abs(scroll.zoomScale - 1) < 0.0001 else { return nil }
        let onScreen = cells.values.filter { $0.convert($0.bounds, to: scroll).intersects(scroll.bounds) }
        guard let cell = onScreen.min(by: { $0.convert($0.bounds, to: scroll).minY < $1.convert($1.bounds, to: scroll).minY })
        else { return nil }
        if !cell.markerSource.metalAppendPending || model.tool != .pen || model.dashed {
            cell.cancelLiveHandoff()
        }
        let visible = scroll.convert(scroll.bounds, to: cell.coordinateView).intersection(cell.coordinateView.bounds)
        guard !visible.isNull, visible.width >= 200, visible.height >= 200 else { return nil }
        let destination = GPenTEngine.Destination(
            ink: cell.ink, coordinateView: cell.coordinateView, preview: cell.capture,
            zoom: max(zoom, 0.01), markerSource: cell.markerSource, viewport: visible)
        return (destination, visible)
    }

    /// Mesure d'énergie automatique : page de test pleine, tout est effacé (comme une page neuve).
    func clearReplayPage(_ destination: GPenTEngine.Destination) {
        guard let ink = destination.ink as? PageInkView else { return }
        apply(PKDrawing(), to: ink)
    }

    /// Trait du moteur maison terminé : gribouillage = effacer, pointillés, puis ajout à la page (un seul « annuler »).
    @discardableResult
    func finishLive(_ stroke: PKStroke, on canvas: PKCanvasView, isShape: Bool = false,
                    metalHandoff: (any LiveInkPreviewSession)? = nil) -> Bool {
        guard let ink = canvas as? PageInkView else { return false }
        let current = model.inks[ink.pageID] ?? ink.drawing
        if !isShape, model.tool == .pen, let erased = Scribble.erase(with: stroke, in: current) {
            apply(erased, to: ink)                       // gribouiller sur un trait l'efface
            model.toast = "Effacé par gribouillage · « Annuler » pour revenir"
            return false
        }
        var strokes = [stroke]
        if model.dashed, model.tool == .pen { strokes = DashMaker.dashes(from: strokes[0]) }
        // Forme « enregistrée » du trait (PencilKit compresse les points) : identique en mémoire et sur le disque,
        // la fusion avec l'autre appareil le reconnaît toujours.
        if let data = try? PKDrawing(data: PKDrawing(strokes: strokes).dataRepresentation()) { strokes = data.strokes }
        var d = current                                       // le modèle fait foi
        d.strokes.append(contentsOf: strokes)
        // Le trait pointillé ou une transformation ne correspond pas à
        // l'aperçu continu : ne jamais maintenir le calque dans ces cas.
        let retained: Bool
        if let metalHandoff, let cell = cells[ink.pageID], strokes.count == 1, InkOrder.isHighlight(strokes[0]) {
            #if !targetEnvironment(simulator)
            if #available(iOS 26.0, macCatalyst 26.0, *),
               let live = metalHandoff as? MetalLiveStrokePreview,
               let entry = live.beginTransfer(stroke:strokes[0]) {
                cell.markerSource.metalMarkerTransfers.insert(entry)
            }
            #endif
            // Le suffixe canonique reste visible jusqu'au facteur exact.
            // La tâche conserve le lease même après retrait du drawable.
            retained = false
        } else if !isShape, !model.dashed, let metalHandoff, let cell = cells[ink.pageID] {
            var directTransfer = false
            #if !targetEnvironment(simulator)
            if strokes.count == 1, #available(iOS 26.0, macCatalyst 26.0, *),
               let live = metalHandoff as? MetalLiveStrokePreview,
               let entry = live.beginTransfer(stroke: strokes[0]) {
                cell.markerSource.metalStrokeTransfers.insert(entry)
                directTransfer = true
            }
            #endif
            retained = cell.holdLiveHandoff(metalHandoff, expected: d, directTransfer: directTransfer)
        } else { retained = false }
        apply(d, to: ink)
        return retained
    }

    /// Nouvelle encre complète de la page : affichée (écriture / surligneurs) et enregistrée.
    func apply(_ d: PKDrawing, to ink: PageInkView) {
        show(d, on: ink)
        model.drawingChanged(d, page: ink.pageID)
        cells[ink.pageID]?.appliedInkRevision = model.inkPageRevision(ink.pageID)
    }

}
