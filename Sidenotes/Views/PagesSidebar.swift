import SwiftUI

/// Volet des pages, à gauche : miniatures par deux, numéro et options sous chaque page, marque-pages (avec filtre),
/// sélection multiple (exporter, pivoter, supprimer…), appui long puis glisser pour réorganiser.
struct PagesSidebar: View {
    let model: NotebookEditorModel
    let onSelect: (Int) -> Void
    let onExport: (ExportFormat, [UUID]) -> Void
    let onOpenCopy: (UUID) -> Void
    let onClose: () -> Void
    var width: CGFloat = 300
    @Environment(LibraryStore.self) private var store

    @State private var selecting = false
    @State private var selected: Set<UUID> = []
    @State private var bookmarksOnly = false
    @State private var confirmDelete = false
    @State private var clearID: UUID?
    @State private var trashID: UUID?
    @State private var moveIDs: [UUID]?
    // Réorganisation : page maintenue, position du doigt, cadres des miniatures.
    /// Page soulevée et position du doigt : état du geste, remis à zéro tout seul si le geste s'interrompt.
    @GestureState private var lift: (id: UUID, point: CGPoint)?
    private var dragID: UUID? { lift?.id }
    private var dragPoint: CGPoint { lift?.point ?? .zero }
    private func movingIDs(_ id: UUID) -> Set<UUID> {
        selecting && selected.contains(id) ? selected.intersection(Set(model.pageIDs)) : [id]
    }
    private var liftedIDs: Set<UUID> { dragID.map(movingIDs) ?? [] }
    @State private var frames: [UUID: CGRect] = [:]
    @State private var sweepFrames: [UUID: CGRect] = [:]
    @State private var sweepActive = false
    @State private var suppressSweepTapUntil = Date.distantPast

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    private var orderedSelection: [UUID] { model.pageIDs.filter { selected.contains($0) } }
    private struct Item: Identifiable { let index: Int; let id: UUID }
    private var shown: [Item] {
        model.pageIDs.enumerated()
            .filter { !bookmarksOnly || model.slide($0.element)?.bookmarked == true }
            .map { Item(index: $0.offset, id: $0.element) }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if bookmarksOnly && shown.isEmpty {
                ContentUnavailableView("Aucune page marquée", systemImage: "bookmark",
                                       description: Text("Touche le ruban d'une page pour la marquer."))
                    .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(shown) { item in cell(index: item.index, id: item.id) }
                    }
                    .padding(12)
                    .background(TwoFingerSelectionBridge(onSweep: selectSweep, onActive: { active in
                        sweepActive = active
                        suppressSweepTapUntil = Date().addingTimeInterval(active ? 2 : 0.35)
                    }))
                    .onPreferenceChange(SweepFramesKey.self) { sweepFrames = $0 }
                    .coordinateSpace(name: "pagesGrid")
                    .onPreferenceChange(ThumbFramesKey.self) { next in
                        // Figer les références pendant le geste : les offsets des voisins
                        // ne doivent pas déplacer les cibles au calcul suivant.
                        if dragID == nil && frames != next { frames = next }
                    }
                    .overlay(alignment: .topLeading) { dropIndicator }
                }
                .scrollDisabled(dragID != nil)
            }
            if selecting {
                actionBar.transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                Text("Maintiens une page, puis glisse-la : un trait montre où elle sera déposée.")
                    .font(.caption2).foregroundStyle(Theme.ink.opacity(0.6)).padding(8)
            }
        }
        .frame(width: width)
        .frame(maxHeight: .infinity)
        .foregroundStyle(Theme.ink)
        .tint(Theme.ink)
        .background(Theme.panel)
        .environment(\.colorScheme, .light)
        .alert("Supprimer \(selected.count) page\(selected.count > 1 ? "s" : "") ?", isPresented: $confirmDelete) {
            Button("Annuler", role: .cancel) {}
            Button("Supprimer", role: .destructive) { model.deletePages(orderedSelection); selected = [] }
        }
        .alert("Effacer tout le contenu de cette page ?", isPresented: Binding(get: { clearID != nil }, set: { if !$0 { clearID = nil } })) {
            Button("Annuler", role: .cancel) {}
            Button("Effacer la page", role: .destructive) { if let id = clearID { model.clearPage(id) } }
        } message: { Text("Encre, textes, images, photos et tableaux sont retirés. Le papier reste. Tu peux annuler juste après.") }
        .alert("Supprimer cette page ?", isPresented: Binding(get: { trashID != nil }, set: { if !$0 { trashID = nil } })) {
            Button("Annuler", role: .cancel) {}
            Button("Supprimer la page", role: .destructive) { if let id = trashID { model.deletePage(id) } }
        }
        .sheet(isPresented: Binding(get: { moveIDs != nil }, set: { if !$0 { moveIDs = nil } })) {
            DocumentChooser(exclude: model.docID, title: "Déplacer vers…") { doc in
                if let ids = moveIDs { model.movePages(ids, toDocument: doc) }
                moveIDs = nil
                selected = []
            }
            .environment(store)
            .lavenderPanel()
        }
    }

    private func selectSweep(from: CGPoint, to: CGPoint) {
        guard dragID == nil else { return }
        let visible = Set(shown.map(\.id))
        let hits = Set(sweepFrames.compactMap { id, rect in
            visible.contains(id) && SweepMath.crosses(rect.insetBy(dx: -4, dy: -4), from: from, to: to) ? id : nil
        }).subtracting(selected)
        guard !hits.isEmpty else { return }
        if !selecting { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        selecting = true
        selected.formUnion(hits)
    }

    // MARK: Réorganisation

    private func reorderGesture(_ id: UUID) -> some Gesture {
        LongPressGesture(minimumDuration: 0.35)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named("pagesGrid")))
            .updating($lift) { value, state, _ in
                // `.first` = appui en cours (pas encore « long ») ; `.second` = appui long réussi (puis glissé).
                guard !sweepActive, case .second(true, let drag) = value else { return }
                if state == nil { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
                let start = frames[id].map { CGPoint(x: $0.midX, y: $0.midY) } ?? .zero
                state = (id, drag?.location ?? state?.point ?? start)
            }
            .onEnded { value in
                guard !sweepActive, case .second(true, let drag?) = value,
                      hypot(drag.translation.width, drag.translation.height) >= 8,
                      let target = dropTarget(at: drag.location) else { return }
                let ids = model.pageIDs
                let moving = movingIDs(id)
                guard ReorderMath.movingIDs(ids, selected: moving, target: target.id, after: target.after) != ids else { return }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                // La projection animée des miniatures est déjà terminée.
                // Ne pas réordonner les hôtes UIKit et persister le carnet
                // dans la transaction du recognizer qui vient de se terminer.
                let editor = model
                DispatchQueue.main.async {
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        editor.movePages(moving, relativeTo: target.id, after: target.after)
                    }
                }
            }
    }

    /// Miniature la plus proche du doigt, et côté (avant / après).
    private func dropTarget() -> (id: UUID, after: Bool)? {
        guard dragID != nil else { return nil }
        return dropTarget(at: dragPoint)
    }

    private func dropTarget(at point: CGPoint) -> (id: UUID, after: Bool)? {
        guard !frames.isEmpty else { return nil }
        let visible = frames.filter { k, _ in shown.contains { $0.id == k } }
        guard let best = visible.min(by: { a, b in distance(point, a.value) < distance(point, b.value) }) else { return nil }
        return (best.key, point.x > best.value.midX)
    }

    private func distance(_ p: CGPoint, _ r: CGRect) -> CGFloat {
        let dx = max(r.minX - p.x, 0, p.x - r.maxX), dy = max(r.minY - p.y, 0, p.y - r.maxY)
        return hypot(dx, dy)
    }

    /// Position d'insertion dans la liste complète des pages.
    private func dropGap(at point: CGPoint, moving: UUID) -> Int? {
        guard let t = dropTarget(at: point), let i = model.pageIDs.firstIndex(of: t.id) else { return nil }
        return t.after ? i + 1 : i
    }

    @ViewBuilder
    private var dropIndicator: some View {
        if let id = dragID, let t = dropTarget(), let r = frames[t.id] {
            ZStack(alignment: .topLeading) {
                Capsule().fill(Theme.ink)
                    .frame(width: 4, height: r.height)
                    .position(x: t.after ? r.maxX + 6 : r.minX - 6, y: r.midY)
                    .animation(Motion.snappy, value: t.id)
                    .animation(Motion.snappy, value: t.after)
                PageThumb(model: model, pageID: id)
                    .frame(width: 70, height: 99)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
                    .position(dragPoint)
            }
            .allowsHitTesting(false)
        }
    }

    // MARK: En-tête

    private var header: some View {
        HStack(spacing: 6) {
            Text("Pages").font(.headline)
            Text("\(model.pageIDs.count)").font(.subheadline).foregroundStyle(Theme.ink.opacity(0.6))
            Spacer()
            Button { withAnimation(Motion.snappy) { bookmarksOnly.toggle() } } label: {
                Image(systemName: bookmarksOnly ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 15, weight: .semibold)).frame(width: 32, height: 32)
                    .background(bookmarksOnly ? Theme.lavender : .clear, in: Circle())
            }
            .accessibilityLabel(bookmarksOnly ? "Afficher toutes les pages" : "Afficher seulement les pages marquées")
            Button { withAnimation(Motion.snappy) { selecting.toggle(); selected = [] } } label: {
                Image(systemName: selecting ? "checkmark.circle.fill" : "checkmark.circle")
                    .font(.system(size: 17, weight: .semibold)).frame(width: 32, height: 32)
            }
            .accessibilityLabel(selecting ? "Terminer la sélection" : "Sélectionner des pages")
            Button { onClose() } label: {
                Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).frame(width: 30, height: 30)
                    .background(Theme.ink.opacity(0.1), in: Circle())
            }
            .accessibilityLabel("Fermer le volet des pages")
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            if selecting {
                Button(selected.count == model.pageIDs.count ? "Tout désélectionner" : "Tout sélectionner") {
                    withAnimation(Motion.snappy) {
                        selected = selected.count == model.pageIDs.count ? [] : Set(model.pageIDs)
                    }
                }
                .font(.caption.weight(.semibold))
                .fixedSize()
                .offset(y: 14)
            }
        }
        .padding(.bottom, selecting ? 14 : 0)
    }

    // MARK: Une page

    /// Déplace seulement l'affichage des voisins, les cadres de référence et le
    /// recognizer de la page tenue restent stables jusqu'au dépôt.
    private func neighborOffset(_ id: UUID) -> CGSize {
        guard let moving = dragID, !liftedIDs.contains(id),
              let gap = dropGap(at: dragPoint, moving: moving) else { return .zero }
        let all = model.pageIDs
        let movingSet = liftedIDs
        let sources = IndexSet(all.indices.filter { movingSet.contains(all[$0]) })
        let ids = shown.map(\.id)
        let visible = Set(ids)
        let projected = ReorderMath.moving(all, sources: sources, gap: gap).filter { visible.contains($0) }
        guard let target = projected.firstIndex(of: id), ids.indices.contains(target),
              let a = frames[id], let b = frames[ids[target]] else { return .zero }
        return CGSize(width: b.midX - a.midX, height: b.midY - a.midY)
    }

    private func cell(index: Int, id: UUID) -> some View {
        let isOn = selected.contains(id)
        // RG-164 : page affichée = encre ; page cochée = bleu de sélection,
        // prioritaire quand la page affichée est aussi cochée.
        let current = index == model.currentPage
        let frameColor: Color = isOn ? Theme.selection : (current ? Theme.ink : Color.gray.opacity(0.3))
        let frameWidth: CGFloat = isOn ? 3 : (current ? 2.5 : 0.5)
        let slide = model.slide(id)
        let landscape = slide?.isLandscape ?? false
        let marked = slide?.bookmarked == true
        return VStack(spacing: 4) {
            PageThumb(model: model, pageID: id)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Page \(index + 1)")
                .accessibilityValue(isOn ? "Sélectionnée" : (current ? "Page affichée" : ""))
                .accessibilityIdentifier("pages.thumbnail.\(id.uuidString)")
                .aspectRatio(landscape ? PageMetrics.minHeight / PageMetrics.width : PageMetrics.width / PageMetrics.minHeight,
                             contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(frameColor, lineWidth: frameWidth))
                .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
                .overlay(alignment: .topTrailing) {
                    // Ruban marque-page : un toucher pour marquer / démarquer.
                    Button { model.setBookmark(!marked, page: id) } label: {
                        Image(systemName: marked ? "bookmark.fill" : "bookmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(marked ? Color(hex: "#C2502E") : Color.gray.opacity(0.5))
                            .padding(5)
                    }
                    .accessibilityLabel(marked ? "Retirer le marque-page" : "Marquer la page")
                }
                .overlay(alignment: .topLeading) {
                    if selecting {
                        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 20)).foregroundStyle(isOn ? Theme.selection : Color.gray)
                            .background(Circle().fill(.white).padding(2)).padding(5)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    guard !sweepActive, Date() >= suppressSweepTapUntil else { return }
                    if selecting {
                        withAnimation(Motion.snappy) { if isOn { selected.remove(id) } else { selected.insert(id) } }
                    } else {
                        onSelect(index)
                    }
                }
                .opacity(liftedIDs.contains(id) ? 0.35 : 1)
                .scaleEffect(liftedIDs.contains(id) ? 0.94 : 1)
                .background(GeometryReader { g in
                    Color.clear.preference(key: ThumbFramesKey.self, value: [id: g.frame(in: .named("pagesGrid"))])
                        .preference(key: SweepFramesKey.self, value: [id: g.frame(in: .global)])
                })
                // Maintenir puis glisser : réorganiser (un trait montre où la page sera déposée).
                // RG-172 : geste simultané (comme la bibliothèque) : un glissé qui part d'un
                // aperçu fait défiler le volet ; le défilement n'est coupé qu'une fois la page
                // soulevée (`scrollDisabled(dragID != nil)`).
                .simultaneousGesture(reorderGesture(id), including: .all)
            // Numéro et options de la page.
            Menu { pageMenu(id: id, landscape: landscape) } label: {
                HStack(spacing: 3) {
                    Text("\(index + 1)").font(.caption.weight(.semibold)).monospacedDigit()
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                }
                .padding(.horizontal, 8).frame(height: 22)
                .background(Theme.card, in: Capsule())
            }
            .menuOrder(.fixed)
            .accessibilityLabel("Page \(index + 1), options")
        }
        .offset(neighborOffset(id))
        .animation(Motion.snappy, value: dropTarget()?.id)
        .animation(Motion.snappy, value: dropTarget()?.after)
    }

    @ViewBuilder
    private func pageMenu(id: UUID, landscape: Bool) -> some View {
        Section {
            Button("Ajouter une page avant", systemImage: "arrow.up.doc") { model.addPage(before: id) }
            Button("Ajouter une page après", systemImage: "arrow.down.doc") { model.addPage(after: id) }
        }
        Section {
            Button("Copier", systemImage: "doc.on.doc") { model.copyPage(id) }
            if NotebookEditorModel.pageClipboard != nil {
                Button("Coller après", systemImage: "doc.on.clipboard") { model.pastePage(after: id) }
            }
            Button("Dupliquer", systemImage: "plus.square.on.square") { model.duplicatePage(id) }
            Button(landscape ? "Pivoter en portrait" : "Pivoter en paysage", systemImage: "rotate.right") {
                model.setLandscape(!landscape, pages: [id])
            }
            Button("Déplacer vers…", systemImage: "folder") { moveIDs = [id] }
            Menu("Exporter", systemImage: "square.and.arrow.up") {
                Button("PDF", systemImage: "doc.richtext") { onExport(.pdf, [id]) }
                Button("Image PNG", systemImage: "photo") { onExport(.png, [id]) }
            }
            Button("Ouvrir une copie dans un nouvel onglet", systemImage: "plus.rectangle.on.rectangle") { onOpenCopy(id) }
        }
        Section {
            Button("Effacer la page", systemImage: "eraser", role: .destructive) { clearID = id }
            Button("Mettre à la corbeille", systemImage: "trash", role: .destructive) { trashID = id }
        }
    }

    // MARK: Sélection multiple

    private var actionBar: some View {
        HStack(spacing: 4) {
            Menu {
                Button(ExportFormat.pdf.label, systemImage: ExportFormat.pdf.icon) { onExport(.pdf, orderedSelection) }
                Button(ExportFormat.png.label, systemImage: ExportFormat.png.icon) { onExport(.png, orderedSelection) }
                Button(ExportFormat.native.label, systemImage: ExportFormat.native.icon) { onExport(.native, orderedSelection) }
            } label: { action("square.and.arrow.up", "Exporter") }
            Menu {
                Button("Portrait", systemImage: "rectangle.portrait") { model.setLandscape(false, pages: orderedSelection) }
                Button("Paysage", systemImage: "rectangle") { model.setLandscape(true, pages: orderedSelection) }
            } label: { action("rotate.right", "Pivoter") }
            Menu {
                Button("Marquer", systemImage: "bookmark") { for id in orderedSelection { model.setBookmark(true, page: id) } }
                Button("Déplacer vers…", systemImage: "folder") { moveIDs = orderedSelection }
                Button("Dupliquer", systemImage: "plus.square.on.square") { for id in orderedSelection { model.duplicatePage(id) } }
                Menu("Type de page", systemImage: "doc.text") {
                    ForEach(PaperStyle.allCases) { p in
                        Button(p.label, systemImage: p.icon) { for id in orderedSelection { model.setPaper(p, for: id) } }
                    }
                }
                // RG-165 : action destructive isolée, tout en bas du menu.
                Section {
                    Button("Supprimer", systemImage: "trash", role: .destructive) { confirmDelete = true }
                }
            } label: { action("ellipsis.circle", "Plus") }
            // Ouvert depuis le bas de l'écran, iOS inverse sinon l'ordre :
            // « Supprimer » apparaîtrait en premier.
            .menuOrder(.fixed)
        }
        .disabled(selected.isEmpty)
        .padding(.horizontal, 8).padding(.vertical, 8)
        .background(Theme.lavender)
    }

    private func action(_ icon: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 17, weight: .medium))
            Text(label).font(.caption2.weight(.medium)).lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
    }
}

/// Choisir un autre carnet (déplacer des pages).
struct DocumentChooser: View {
    let exclude: UUID
    let title: String
    let onPick: (UUID) -> Void
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(store.sortedDocuments.filter { $0.id != exclude }) { doc in
                Button { onPick(doc.id) } label: {
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 4).fill(Color(hex: doc.coverHex ?? Swatches.covers[0])).frame(width: 24, height: 32)
                        Text(doc.title).foregroundStyle(.primary)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.panel)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } } }
        }
    }
}

private struct ThumbFramesKey: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}
