import SwiftUI
import PencilKit

extension NotebookCanvas.Coordinator {
    // MARK: Toucher une diapo au doigt

    /// Actif quand le doigt n'écrit pas (stylo au Pencil) et en mode Naviguer.
    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        if g === objectScrollPan { return model.objectDragging }
        if g === pagePress {
            // Ne pas voler les appuis longs de sélection de texte ou les objets.
            guard !blocksInk, !toolOptionsOpen, model.selection == nil, model.captionEdit == nil,
                  !model.fingerDrawing || !drawMode || liveMode else { return false }
            // RG-175 : main posée pendant l'écriture au Pencil → ni déplacement ni menu.
            guard PencilPalmGuard.allowsFingerHold(pencilInContact: pencilInContact, lastLift: lastPencilLift,
                                                   now: ProcessInfo.processInfo.systemUptime) else { return false }
            for (id, cell) in cells {
                let p = g.location(in: cell)
                if cell.bounds.contains(p) {
                    let q = CGPoint(x: p.x / zoom, y: p.y / zoom)
                    if model.tool == .lasso {
                        guard let object = model.directMedia(at: q, on: id) else { return false }
                        return model.tables(id).contains { $0.id == object }
                    }
                    return model.directMedia(at: q, on: id) != nil || !model.hasObject(at: q, on: id, includeLectureNotes: false)
                }
            }
            return false
        }
        guard g === fingerTap else { return true }
        return toolOptionsOpen || pagesPanelOpen || (model.selection != nil && model.objectMode)
            || ((drawMode && !model.fingerDrawing) || model.tool == .hand)
            || (model.tool == .text && model.currentIsKeyboard)
            // Navigation depuis une carte IA : un toucher simple peut enlever le
            // filtre même dans les notes clavier. Ne pas intercepter le dessin au doigt.
            || (!blocksInk && model.aiPanelVisible && !fingerTapOwnedBySelectionLayer
                && (!drawMode || !model.fingerDrawing)
                && !(model.tool == .lasso && model.keyboardFingerLasso))
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        g === fingerTap || g === pagePress && other === gpen.gesture
            || g === objectScrollPan || other === objectScrollPan
            || g === pencilHover || other === pencilHover
            || g === eraserGesture || other === eraserGesture
            || g is PencilSeenGesture
            || ((g as? UITapGestureRecognizer)?.numberOfTouchesRequired ?? 1) > 1
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        // Seul un doigt posé PENDANT le maintien fait défiler ; jamais celui
        // qui tient l'objet (posé avant le début du glissé).
        if g === objectScrollPan { return model.objectDragging }
        if g === fingerTap {
            fingerTapOwnedBySelectionLayer = cells.values.contains { cell in
                guard cell.chromeHost.view.isUserInteractionEnabled, let view = touch.view else { return false }
                return view === cell.chromeHost.view || view.isDescendant(of: cell.chromeHost.view)
            }
        }
        if g === pagePress {
            // Un second doigt pendant le maintien ne doit pas annuler l'appui long.
            if directMediaPress != nil { return false }
            var view = touch.view
            while let v = view {
                if v is UITextView || v is UITextField || v is UIControl { return false }
                view = v.superview
            }
        }
        return true
    }

    @objc func pageLongPress(_ g: UILongPressGestureRecognizer) {
        guard let scroll else { return }
        if let drag = directMediaPress {
            switch g.state {
            case .changed, .ended:
                if let cell = cells[drag.page] {
                    let p = g.location(in: cell)
                    model.updateDirectMediaDrag(dx: (p.x - drag.start.x) / zoom, dy: (p.y - drag.start.y) / zoom)
                    if g.state == .ended { endDirectMediaPress(cancelled: false) }
                } else {
                    endDirectMediaPress(cancelled: true)
                }
            case .cancelled, .failed:
                endDirectMediaPress(cancelled: true)
            default: break
            }
            return
        }
        guard g.state == .began else { return }
        for (id, cell) in cells {
            let p = g.location(in: cell)
            guard cell.bounds.contains(p) else { continue }
            gpen.gesture.cancelFingerGesture()
            let point = CGPoint(x: p.x / zoom, y: p.y / zoom)
            if model.beginDirectMediaDrag(at: point, on: id) {
                directMediaPress = (id, p)
                // L'objet tenu reste visible au-dessus des autres pages
                // si un second doigt fait défiler le carnet (RG-163).
                cell.layer.zPosition = 1
                return
            }
            let session = UUID()
            menuPage = (id, point)
            menuSession = session
            usesNativePagePaste = scroll.preparePagePaste { [weak self] in
                guard let self, self.menuSession == session else { return }
                self.model.paste(on: id, at: point)
            }
            pageMenu?.presentEditMenu(with: UIEditMenuConfiguration(identifier: session, sourcePoint: g.location(in: scroll)))
            return
        }
    }

    private func endDirectMediaPress(cancelled: Bool) {
        if let drag = directMediaPress { cells[drag.page]?.layer.zPosition = 0 }
        directMediaPress = nil
        model.finishDirectMediaDrag(cancelled: cancelled)
    }

    /// RG-175 : le Pencil touche l'écran pendant qu'un objet est tenu au doigt :
    /// ce « doigt » est la paume. L'objet retrouve sa place exacte (sans
    /// historique) et l'appui long en cours est abandonné.
    func cancelHeldObjectForPencil() {
        guard directMediaPress != nil else { return }
        endDirectMediaPress(cancelled: true)
        if let press = pagePress, press.isEnabled {
            press.isEnabled = false
            press.isEnabled = true
        }
    }

    /// RG-163 : objet tenu d'un doigt (diapo, image) ; un second doigt fait
    /// défiler le carnet. L'objet suit le premier doigt, y compris vers une
    /// autre page ; le lâcher choisit la page et le cadre comme d'habitude.
    @objc func objectScrollPan(_ g: UIPanGestureRecognizer) {
        guard let scroll, model.objectDragging, g.state == .changed else { return }
        let t = g.translation(in: nil)
        g.setTranslation(.zero, in: nil)
        let inset = scroll.adjustedContentInset
        let maxX = max(-inset.left, scroll.contentSize.width - scroll.bounds.width + inset.right)
        let maxY = max(-inset.top, scroll.contentSize.height - scroll.bounds.height + inset.bottom)
        let next = CGPoint(x: min(max(scroll.contentOffset.x - t.x, -inset.left), maxX),
                           y: min(max(scroll.contentOffset.y - t.y, -inset.top), maxY))
        guard next.x.isFinite, next.y.isFinite, next != scroll.contentOffset else { return }
        scroll.contentOffset = next
        // Le doigt qui tient l'objet n'a pas bougé : l'objet suit l'écran.
        if let drag = directMediaPress, let press = pagePress, let cell = cells[drag.page] {
            let p = press.location(in: cell)
            model.updateDirectMediaDrag(dx: (p.x - drag.start.x) / zoom, dy: (p.y - drag.start.y) / zoom)
        }
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration,
                             suggestedActions: [UIMenuElement]) -> UIMenu? {
        guard let (page, point) = menuPage, let session = menuSession,
              configuration.identifier == AnyHashable(session) else { return nil }
        // Conserver seulement la commande native Coller, pas les autres
        // commandes système (la page n'est pas une zone de texte sélectionnée).
        func nativePaste(in elements: [UIMenuElement]) -> UICommand? {
            for element in elements {
                if let command = element as? UICommand,
                   command.action == #selector(NotebookScrollView.paste(_:)) { return command }
                if let submenu = element as? UIMenu, let command = nativePaste(in: submenu.children) { return command }
            }
            return nil
        }
        let paste: UIMenuElement
        if usesNativePagePaste {
            paste = nativePaste(in: suggestedActions) ?? UICommand(
                title: "Coller", image: UIImage(systemName: "doc.on.clipboard"),
                action: #selector(NotebookScrollView.paste(_:)))
        } else {
            // Si UIKit refuse de donner le focus (fenêtre non clé), garder
            // le chemin historique, uniquement après le choix explicite.
            paste = UIAction(title: "Coller", image: UIImage(systemName: "doc.on.clipboard")) { [weak self] _ in
                guard let self, self.menuSession == session else { return }
                self.model.paste(on: page, at: point)
            }
        }
        var actions: [UIMenuElement] = [
            paste,
            UIAction(title: "Ajouter un lien", image: UIImage(systemName: "link")) { [weak self] _ in
                self?.onAddLink?(page, point)
            }
        ]
        if let region = model.noteRegion(at: point, on: page) {
            let local = model.noteOverride(on: page, region: region)
            let style = model.lectureNoteAppearance.resolved(local)
            actions.append(UIMenu(title: "Aspect du bloc de notes", options: .displayInline, children: [
                UIAction(title: "Fond", image: UIImage(systemName: "square.fill"), state: style.fill ? .on : .off) { [weak self] _ in
                    guard let self else { return }
                    var value = self.model.noteOverride(on: page, region: region) ?? LectureNoteOverride()
                    value.fill = !self.model.lectureNoteAppearance.resolved(value).fill
                    self.model.setNoteOverride(value, on: page, region: region)
                },
                UIAction(title: "Bordures", image: UIImage(systemName: "square"), state: style.border ? .on : .off) { [weak self] _ in
                    guard let self else { return }
                    var value = self.model.noteOverride(on: page, region: region) ?? LectureNoteOverride()
                    value.border = !self.model.lectureNoteAppearance.resolved(value).border
                    self.model.setNoteOverride(value, on: page, region: region)
                },
                UIAction(title: "Suivre les réglages du carnet", image: UIImage(systemName: "arrow.uturn.backward")) { [weak self] _ in
                    self?.model.setNoteOverride(nil, on: page, region: region)
                }
            ]))
        }
        return UIMenu(children: actions)
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction,
                             willDismissMenuFor configuration: UIEditMenuConfiguration,
                             animator: any UIEditMenuInteractionAnimating) {
        guard let session = menuSession, configuration.identifier == AnyHashable(session) else { return }
        animator.addCompletion { [weak self] in
            guard let self, self.menuSession == session else { return }
            self.scroll?.clearPagePaste()
            self.menuPage = nil
            self.menuSession = nil
            self.usesNativePagePaste = false
        }
    }

    @objc func undoTap(_ g: UITapGestureRecognizer) {
        guard g.state == .ended, model.tapUndo else { return }
        if model.canUndo { model.undo(); model.toast = "↶ Annulé" } else { model.toast = "Rien à annuler" }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    @objc func redoTap(_ g: UITapGestureRecognizer) {
        guard g.state == .ended, model.tapUndo else { return }
        if model.canRedo { model.redo(); model.toast = "↷ Rétabli" } else { model.toast = "Rien à rétablir" }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func focusKeyboardEditor(in view: UIView, from gesture: UITapGestureRecognizer) {
        guard !view.isHidden, view.alpha > 0.01, view.isUserInteractionEnabled else { return }
        let point = gesture.location(in: view)
        guard view.bounds.contains(point) else { return }
        if let text = view as? UITextView,
           text.accessibilityIdentifier == "keyboard.editor" {
            guard text.window != nil, text.isEditable, text.isSelectable,
                  !text.isFirstResponder, text.markedTextRange == nil else { return }
            if text.becomeFirstResponder(), let position = text.closestPosition(to: point) {
                text.selectedTextRange = text.textRange(from: position, to: position)
            }
            return
        }
        for child in view.subviews.reversed() {
            focusKeyboardEditor(in: child, from: gesture)
        }
    }

    @objc func fingerTap(_ g: UITapGestureRecognizer) {
        guard g.state == .ended else { return }
        if toolOptionsOpen {
            toolOptionsOpen = false
            onDismissToolOptions?()
            return
        }
        // RG-156 : un toucher simple hors du volet des pages le ferme, sans autre
        // effet (un défilement ou un pincement ne déclenche pas ce tap).
        if pagesPanelOpen {
            pagesPanelOpen = false
            onDismissPagesPanel?()
            return
        }
        // Un seul propriétaire du tap : le calque de sélection traite ses
        // propres fonds/poignées ; le parent traite le reste du carnet.
        let handlesAI = !fingerTapOwnedBySelectionLayer && !blocksInk
            && (!drawMode || !model.fingerDrawing)
            && !(model.tool == .lasso && model.keyboardFingerLasso)
        for (id, cell) in cells {
            let p = g.location(in: cell)
            guard cell.bounds.contains(p) else { continue }
            let pagePoint = CGPoint(x: p.x / zoom, y: p.y / zoom)
            if handlesAI, !model.isLectureAISlide(at: pagePoint, on: id) {
                model.handleAIOutsideTap()
            }
            if let selection = model.selection, model.objectMode {
                if selection.pageID != id {
                    model.dismissSelection()
                    let point = CGPoint(x: p.x / zoom, y: p.y / zoom)
                    if model.hasLectureMode, (model.photosOnPage(id) ?? []).contains(where: { $0.frame.contains(point) }) {
                        model.touchPhoto(at: point, on: id)
                    }
                }
                return
            }
            // Le recognizer parent ne répète pas le geste déjà livré au calque.
            if fingerTapOwnedBySelectionLayer { return }
            if model.tool == .text && model.slide(id)?.isKeyboard == true {
                if model.hasPhotoOrImage(at: pagePoint, on: id)
                    || (model.textBoxes[id] ?? []).contains(where: {
                        NotebookEditorModel.frame(of: $0, pageHeight: model.slide(id)?.pageMinHeight ?? PageMetrics.minHeight).contains(pagePoint)
                    }) {
                    model.activeTextView?.resignFirstResponder()
                    model.touchPhoto(at: pagePoint, on: id)
                } else if !blocksInk,
                          !model.hasObject(at: pagePoint, on: id, includeLectureNotes: false) {
                    // UIKit garde la sélection et les gestes natifs quand le champ
                    // a déjà le focus. Sur un premier toucher, SwiftUI peut avoir
                    // livré le tap au conteneur plutôt qu'au UITextView (SDK récent).
                    // Secours limité au champ de la page réellement touchée.
                    focusKeyboardEditor(in: cell.host.view, from: g)
                }
            } else if model.tool != .text || model.hasPhotoOrImage(at: pagePoint, on: id) {
                model.touchPhoto(at: pagePoint, on: id)
            }
            return
        }
        // Un toucher dans la marge ou l'espace entre deux pages désélectionne
        // également la diapo ; un défilement/pincement ne déclenche pas ce tap.
        if handlesAI {
            model.handleAIOutsideTap()
            if model.selection != nil { model.dismissSelection() }
        }
    }

}
