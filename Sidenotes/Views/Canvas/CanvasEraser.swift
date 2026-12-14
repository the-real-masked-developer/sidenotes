import SwiftUI
import PencilKit

extension NotebookCanvas.Coordinator {
    // MARK: Gomme géométrique : aperçu et validation partagent la surface.

    func eraserTint(for page: UUID) -> UIColor {
        guard let doc = model.document, let slide = model.slide(page) else { return UIColor(white: 0.25, alpha: 0.9) }
        return PaperSpec.of(slide, in: doc).tone.isDark
            ? UIColor(white: 0.95, alpha: 0.95) : UIColor(white: 0.25, alpha: 0.9)
    }

    private func eraseCursor(_ cell: PageCell, point: CGPoint, width: CGFloat) {
        if hoverCursor.superview !== cell {
            hoverCursor.removeFromSuperview()
            cell.addSubview(hoverCursor)
        }
        if hoverCursor.frame != cell.bounds { hoverCursor.frame = cell.bounds }
        let p = cell.convert(point, from: cell.coordinateView)
        let edge = cell.convert(CGPoint(x: point.x + width, y: point.y), from: cell.coordinateView)
        let diameter = GPenTMath.distance(p, edge)
        hoverCursor.display(at: p, diameter: diameter, tint: eraserTint(for: cell.ink.pageID), outlined: true)
    }

    func beginErase(_ touch: UITouch) -> Bool {
        guard model.tool == .eraser, drawMode, !baking, scroll?.isZooming != true,
              abs((scroll?.zoomScale ?? 1) - 1) < 0.0001,
              prepareInkContact(touch),
              let cell = cells.values.first(where: { $0.bounds.contains(touch.preciseLocation(in: $0)) }) else { return false }
        let p = touch.preciseLocation(in: cell.coordinateView)
        guard p.x.isFinite, p.y.isFinite else { return false }
        let page = cell.ink.pageID
        let original = model.inks[page] ?? PKDrawing()
        let partial = model.eraserPartial
        let width = partial ? model.eraserWidths[model.eraserWidthIndex] : 6 / max(zoom, 0.01)
        cell.cancelNativeInkHandoff()
        cell.cancelLiveHandoff()
        // Aucun aperçu du stylo précédent ne doit survivre au changement d'outil.
        if !cell.capture.drawing.strokes.isEmpty { cell.capture.drawing = PKDrawing() }
        cell.markerSource.setPreviewInk(nil)
        hoverAwaitingFreshSample = true
        erasing = .init(page: page, original: original, working: original, partial: partial, width: width, points: [p])
        if cell.markerSource.experimentalMetal, !partial {
            erasing?.objectIndex = InkEraser.ObjectIndex(original)
        }
        updateErasePreview()
        return true
    }

    func moveErase(_ touch: UITouch, event: UIEvent) {
        guard var session = erasing, let cell = cells[session.page] else { return }
        let samples = (event.coalescedTouches(for: touch) ?? []) + [touch]
        for sample in samples {
            let p = sample.preciseLocation(in: cell.coordinateView)
            guard p.x.isFinite, p.y.isFinite,
                  session.points.last.map({ GPenTMath.distance($0, p) > 0.01 }) ?? true else { continue }
            session.points.append(p)
        }
        erasing = session
        updateErasePreview()
    }

    private func updateErasePreview() {
        guard var session = erasing, let cell = cells[session.page], let last = session.points.last else { return }
        let coverage = InkEraser.coverage(session.points, width: session.width)
        if session.partial {
            // Aperçu instantané : masque de GPU sur les seules annotations.
            // L'encre du carnet n'est modifiée qu'à la levée du Pencil.
            cell.markerSource.setErasure(coverage)
        } else {
            // En mode objet, la suppression entière est visible immédiatement.
            let updated: PKDrawing?
            if let index = session.objectIndex {
                updated = index.erase(coverage: coverage)
            } else {
                let result = InkEraser.erase(session.working, coverage: coverage, partial: false)
                updated = result.changed ? result.drawing : nil
            }
            if let updated {
                session.working = updated
                session.changed = true
                // Garder le résultat visible immédiatement et entre deux gestes.
                show(updated, on: cell.ink, holdingObjectErase: true)
                erasing = session
            }
            // Les segments déjà traités n'ont pas besoin d'être retestés.
            erasing?.points = [last]
        }
        eraseCursor(cell, point: last, width: session.width)
    }

    func endErase(_ touch: UITouch, event: UIEvent) {
        moveErase(touch, event: event)
        guard let session = erasing else { return }
        erasing = nil
        hideHover()
        guard let cell = cells[session.page] else { return }
        let result = session.partial
            ? InkEraser.erase(session.original, coverage: InkEraser.coverage(session.points, width: session.width), partial: true)
            : (drawing: session.working, changed: session.changed)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let final = result.changed ? result.drawing : session.original
        if result.changed {
            // Le rendu final remplace l'aperçu AVANT de retirer le masque.
            // La validation du modèle ne dépend pas de la prochaine écriture.
            cell.markerSource.commitErasure(final)
            model.drawingChanged(final, page: session.page)
            show(final, on: cell.ink)
        } else {
            show(final, on: cell.ink)
            cell.markerSource.setErasure(nil)
            cell.refreshCompositionVisibility()
        }
        cell.appliedInkRevision = model.inkPageRevision(session.page)
        CATransaction.commit()
    }

    func cancelErase() {
        guard let session = erasing else { return }
        erasing = nil
        hideHover()
        guard let cell = cells[session.page] else { return }
        let original = model.inks[session.page] ?? session.original
        cell.markerSource.setDrawing(original)
        cell.markerSource.setErasure(nil)
        show(original, on: cell.ink)
        cell.appliedInkRevision = model.inkPageRevision(session.page)
    }

}
