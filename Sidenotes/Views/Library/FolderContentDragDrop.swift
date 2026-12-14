import SwiftUI
import PDFKit
import UniformTypeIdentifiers

extension FolderContentView {
    // MARK: Glisser-déposer

    /// Éléments déplacés par un glissé : toute la sélection si l'élément tenu
    /// en fait partie, sinon l'élément seul.
    func movingSet(for item: MoveItem) -> (docs: Set<UUID>, folders: Set<UUID>) {
        let inSelection = selecting && (item.kind == .document ? selectedDocs.contains(item.id)
                                                                : selectedFolders.contains(item.id))
        var docs: Set<UUID> = inSelection ? selectedDocs : []
        var folders: Set<UUID> = inSelection ? selectedFolders : []
        if item.kind == .document { docs.insert(item.id) } else { folders.insert(item.id) }
        return (docs, folders)
    }

    /// Carnet maintenu : sélection (ACC-07). Dossier maintenu : il se soulève
    /// pour être glissé, sans lancer la sélection (RG-166). Puis glisser :
    /// l'élément suit le doigt ; relâcher sur un dossier l'y range (avec
    /// toute la sélection s'il en fait partie).
    func liftGesture(_ item: MoveItem) -> some Gesture {
        LongPressGesture(minimumDuration: 0.4)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named("home")))
            .updating($liftActive) { value, active, _ in
                if case .second(true, _) = value { active = true }
            }
            .onChanged { value in
                // `.first(true)` = le doigt vient de se poser (simple toucher possible) : on ne fait RIEN.
                // `.second` = l'appui long a réussi : sélection, puis glisser.
                guard !sweepActive, case .second(true, let d) = value else { return }
                if liftedID != item.id {
                    liftedID = item.id
                    // Le toucher qui termine l'appui long n'ouvre pas le carnet (sécurité : 2 s au plus).
                    suppressTapUntil = Date().addingTimeInterval(2)
                    if item.kind == .folder {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    } else { beginSelection(doc: item.id) }
                }
                if let d {
                    if dragItem == nil, hypot(d.translation.width, d.translation.height) > 8 {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(Motion.snappy) { dragItem = item }
                    }
                    dragPoint = d.location
                }
            }
            .onEnded { value in
                liftedID = nil
                guard !sweepActive, case .second(true, let final?) = value else {
                    dragItem = nil
                    return
                }
                dragPoint = final.location
                suppressTapUntil = Date().addingTimeInterval(0.4)
                guard let item = dragItem else { return }
                let target = currentDropTarget
                withAnimation(Motion.snappy) { dragItem = nil }
                guard let target else { return }
                var (docsToMove, foldersToMove) = movingSet(for: item)
                if target == Self.trashDrop {
                    let saved = withAnimation(reduceMotion ? nil : Motion.snappy) {
                        store.trashItems(documents: docsToMove, folders: foldersToMove)
                    }
                    guard saved else {
                        UINotificationFeedbackGenerator().notificationOccurred(.error)
                        return
                    }
                } else {
                    let dest: UUID? = target == Self.parentDrop ? folder?.parentID : target
                    foldersToMove.remove(target)
                    withAnimation(Motion.snappy) {
                        for id in docsToMove { store.moveDocument(id, to: dest) }
                        for id in foldersToMove { store.moveFolder(id, to: dest) }
                    }
                }
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                endSelection()
            }
    }

    /// Dossier (ou zone « dossier parent ») sous le doigt.
    private var currentDropTarget: UUID? {
        guard let item = dragItem else { return nil }
        // Priorité à la corbeille fixe par-dessus la grille défilante.
        if dropFrames[Self.trashDrop]?.insetBy(dx: -12, dy: -12).contains(dragPoint) == true { return Self.trashDrop }
        return dropFrames.first { id, r in
            id != Self.trashDrop && r.contains(dragPoint) && id != item.id && !(selectedFolders.contains(id) && id != Self.parentDrop)
        }?.key
    }

    func isDropTarget(_ id: UUID) -> Bool { dragItem != nil && currentDropTarget == id }

    var parentDropZone: some View {
        let on = isDropTarget(Self.parentDrop)
        return Label("Dépose ici pour sortir de « \(folder?.name ?? "ce dossier") »", systemImage: "arrow.up.doc")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Theme.lavender.opacity(on ? 0.7 : 0.3), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Theme.ink, style: StrokeStyle(lineWidth: on ? 3 : 1.5, dash: on ? [] : [6, 4])))
            .scaleEffect(on ? 1.02 : 1)
            .padding(.horizontal, 20).padding(.top, 8)
            .background(GeometryReader { g in
                Color.clear.preference(key: DropFramesKey.self, value: [Self.parentDrop: g.frame(in: .named("home"))])
            })
            .transition(.move(edge: .top).combined(with: .opacity))
    }

    @ViewBuilder
    var dragPreview: some View {
        if let item = dragItem {
            let moving = movingSet(for: item)
            let count = moving.docs.count + moving.folders.count
            Group {
                if item.kind == .folder, let f = store.folder(id: item.id) {
                    FolderIcon(folder: f).frame(width: 84, height: 70)
                } else if let doc = store.document(item.id) {
                    RoundedRectangle(cornerRadius: 8).fill(Color(hex: doc.coverHex ?? Swatches.covers[0]))
                        .frame(width: 66, height: 88)
                        .overlay(Text(doc.title).font(.caption2.weight(.semibold)).foregroundStyle(.white)
                            .lineLimit(3).multilineTextAlignment(.center).padding(6))
                }
            }
            .shadow(color: .black.opacity(0.3), radius: 10, y: 5)
            .overlay(alignment: .topTrailing) {
                if count > 1 {
                    Text("\(count)").font(.caption.bold()).foregroundStyle(.white)
                        .padding(6).background(Theme.ink, in: Circle()).offset(x: 8, y: -8)
                }
            }
            .position(dragPoint)
            .allowsHitTesting(false)
        }
    }

}
