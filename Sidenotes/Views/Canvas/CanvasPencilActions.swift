import SwiftUI
import PencilKit

extension NotebookCanvas.Coordinator {
    // MARK: Apple Pencil (double-tap)

    func pencilLifted() {
        pencilInContact = false
        lastPencilLift = ProcessInfo.processInfo.systemUptime
    }

    func pencilDetected() {
        pencilInContact = true
        // RG-175 : une diapo « tenue au doigt » pendant que le Pencil écrit est une paume.
        cancelHeldObjectForPencil()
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
