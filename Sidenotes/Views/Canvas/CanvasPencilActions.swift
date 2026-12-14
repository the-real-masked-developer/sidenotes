import SwiftUI
import PencilKit

extension NotebookCanvas.Coordinator {
    // MARK: Apple Pencil (double-tap)

    func pencilLifted() { pencilInContact = false }

    func pencilDetected() {
        pencilInContact = true
        hoverAwaitingFreshSample = true
        if erasing == nil { hideHover() }
        if !model.pencilSeen { model.pencilSeen = true }
        // Les outils natifs ne passent pas par prepareInkContact.
        if !liveMode, !blocksInk, [.pen, .highlighter, .eraser].contains(model.tool) {
            if toolOptionsOpen { toolOptionsOpen = false; onDismissToolOptions?() }
            if model.objectMode { model.dismissSelection(); applyTool() }
        }
    }

    func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
        switch UIPencilInteraction.preferredTapAction {
        case .switchEraser: model.toggleEraser()
        case .switchPrevious: model.switchToPrevious()
        default: break
        }
    }
}
