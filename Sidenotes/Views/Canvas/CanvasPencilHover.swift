import SwiftUI
import PencilKit

extension NotebookCanvas.Coordinator {
    // MARK: Survol Apple Pencil

    func hideHover() {
        if !hoverCursor.isHidden { hoverCursor.isHidden = true }
    }

    @objc func pencilHoverChanged(_ recognizer: UIHoverGestureRecognizer) {
        if erasing != nil { return }
        switch recognizer.state {
        case .began, .changed:
            // Seul un survol reçu hors contact donne la vraie position.
            if !pencilInContact { hoverAwaitingFreshSample = false }
            refreshHover()
        default: hideHover()
        }
    }

    func refreshHover() {
        // Le même anneau reste visible pendant le contact de la gomme.
        if erasing != nil { return }
        if #available(iOS 17.5, *), !UIPencilInteraction.prefersHoverToolPreview {
            hideHover()
            return
        }
        // RG-161 : une mise à jour de la vue juste après le relevé ne doit
        // pas réafficher le cercle au point de survol d'avant le contact.
        guard hoverEnabled, !pencilInContact, !hoverAwaitingFreshSample, drawMode, !toolOptionsOpen, model.selection == nil, model.captionEdit == nil,
              let hover = pencilHover, hover.state == .began || hover.state == .changed,
              let scroll, !scroll.isZooming, !scroll.isDragging, !scroll.isDecelerating,
              gpen.gesture.state != .began, gpen.gesture.state != .changed,
              !cells.values.contains(where: {
                  $0.ink.drawingGestureRecognizer.state == .began ||
                  $0.ink.drawingGestureRecognizer.state == .changed
              }) else { hideHover(); return }
        let viewportPoint = hover.location(in: scroll)
        guard scroll.bounds.contains(viewportPoint),
              viewportPoint.y - scroll.bounds.minY >= topInset else { hideHover(); return }
        guard let cell = cells.values.first(where: { $0.bounds.contains(hover.location(in: $0)) }) else {
            hideHover(); return
        }
        let width: CGFloat
        let tint: UIColor
        switch model.tool {
        case .pen:
            tint = UIColor(Color(hex: model.penColors[model.penColorIndex]))
            // Pour la plume et le pinceau, il s'agit de la mine nominale :
            // pression et direction de contact ne sont pas encore connues.
            let nominal = model.activePenWidths[model.penWidthIndex]
            let nib: GPenTMath.Nib = model.penStyle == .ballpoint ? .ball : (model.penStyle == .fountain ? .fountain : .brush)
            width = GPenTMath.hoverWidth(nib, nominal: nominal,
                                         azimuth: hover.azimuthAngle(in: cell), altitude: hover.altitudeAngle,
                                         pressureEnabled: NotebookEditorModel.pressureOn, tiltEnabled: NotebookEditorModel.tiltOn)
        case .highlighter:
            width = model.highlighterWidths[model.highlighterWidthIndex]
            // La couleur est celle de la mine ; seul l'aperçu a un
            // minimum d'opacité pour rester visible avant contact.
            tint = UIColor(Color(hex: model.highlighterColors[model.highlighterColorIndex]))
                .withAlphaComponent(max(0.35, CGFloat(model.highlighterOpacity)))
        case .eraser:
            // La gomme objet efface un trait entier, pas une surface.
            // Son cercle est un repère de position ; la gomme bitmap
            // indique le diamètre paramétré.
            width = model.eraserPartial ? model.eraserWidths[model.eraserWidthIndex] : 6 / max(zoom, 0.01)
            tint = eraserTint(for: cell.ink.pageID)
        default: hideHover(); return
        }
        guard let diameter = GPenTMath.hoverDiameter(width: width, zoom: zoom) else {
            hideHover(); return
        }
        if hoverCursor.superview !== cell {
            hoverCursor.removeFromSuperview()
            cell.addSubview(hoverCursor)
        }
        if hoverCursor.frame != cell.bounds { hoverCursor.frame = cell.bounds }
        let point = cell.convert(hover.location(in: cell.coordinateView), from: cell.coordinateView)
        hoverCursor.display(at: point, diameter: diameter, tint: tint, outlined: model.tool == .eraser)
    }

}
