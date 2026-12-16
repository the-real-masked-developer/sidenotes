import SwiftUI
import PDFKit
import UniformTypeIdentifiers

// MARK: - Dossiers

struct FolderEditor: View {
    @State var folder: LibraryFolder
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var emoji = ""

    static var colors: [String] { Swatches.covers }
    static let symbols = ["book.closed.fill", "books.vertical.fill", "graduationcap.fill", "text.book.closed.fill",
                          "function", "sum", "x.squareroot", "percent", "atom", "flask.fill", "testtube.2",
                          "leaf.fill", "globe.europe.africa.fill", "map.fill", "building.columns.fill", "scalemass.fill",
                          "briefcase.fill", "chart.bar.fill", "chart.line.uptrend.xyaxis", "eurosign.circle.fill",
                          "cpu.fill", "desktopcomputer", "chevron.left.forwardslash.chevron.right", "brain.head.profile",
                          "heart.fill", "cross.case.fill", "pills.fill", "paintpalette.fill", "music.note",
                          "theatermasks.fill", "camera.fill", "pencil.and.ruler.fill", "character.book.closed.fill",
                          "quote.bubble.fill", "person.2.fill", "star.fill", "lightbulb.fill", "calendar",
                          "clock.fill", "flag.fill", "bolt.fill", "gearshape.fill"]
    private let grid = Array(repeating: GridItem(.flexible(), spacing: 8), count: 6)
    static let shapes: [(id: String, name: String)] = [("classic", "Classique"), ("pochette", "Pochette"), ("tabs", "Onglets"),
                                                       ("binder", "Classeur"), ("pebble", "Galet"), ("box", "Boîte"),
                                                       ("hanging", "Suspendu"), ("accordion", "Accordéon"), ("drawers", "Tiroirs"),
                                                       ("briefcase", "Porte-documents"), ("elastic", "Élastiques"), ("journal", "Carnet")]

    /// Le dossier en cours d'édition, dans une autre forme (aperçu du sélecteur).
    private func preview(_ style: String) -> LibraryFolder {
        var copy = folder
        copy.style = style == "classic" ? nil : style
        return copy
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        FolderIcon(folder: folder)
                            .frame(width: 120, height: 100)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Aperçu du dossier")
                            .accessibilityIdentifier("folder.preview")
                        Spacer()
                    }
                    // Réserver de l'air autour du dessin et de son ombre, y compris Boîte.
                    .padding(.vertical, 12)
                    TextField("Nom du dossier", text: $folder.name)
                        .accessibilityIdentifier("folder.name")
                }
                Section("Forme") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(Self.shapes, id: \.id) { shape in
                                let selected = Collection2026.folderStyle(folder.style) == shape.id
                                Button {
                                    folder.style = shape.id == "classic" ? nil : shape.id
                                } label: {
                                    VStack(spacing: 6) {
                                        FolderIcon(folder: preview(shape.id)).frame(width: 64, height: 52)
                                        Text(shape.name).font(.caption).foregroundStyle(.primary).lineLimit(1)
                                    }
                                    .padding(6)
                                    .background(selected ? Color.indigo.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("folderStyle.\(shape.id)")
                                .accessibilityAddTraits(selected ? .isSelected : [])
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }
                Section("Couleur") {
                    ForEach(Array(Swatches.coverFamilies.enumerated()), id: \.offset) { _, family in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(family.name).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            LazyVGrid(columns: grid, spacing: 10) {
                                ForEach(family.hexes, id: \.self) { hex in
                                    Circle().fill(Color(hex: hex)).frame(width: 32, height: 32)
                                        .overlay(Circle().stroke(Color.black.opacity(0.12), lineWidth: 1))
                                        .overlay(Circle().stroke(Color.primary, lineWidth: folder.colorHex == hex ? 2.5 : 0).padding(-4))
                                        .onTapGesture { folder.colorHex = hex }
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                ForEach(FolderSymbols.groups) { group in
                    Section(group.id) {
                        LazyVGrid(columns: grid, spacing: 12) {
                            ForEach(group.names, id: \.self) { name in
                                FolderGlyph(name: name)
                                    .foregroundStyle(Color.primary)
                                    .frame(width: 24, height: 24)
                                    .frame(width: 40, height: 40)
                                    .background(folder.icon == name ? Color.indigo.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 8))
                                    .contentShape(Rectangle())
                                    .onTapGesture { folder.icon = name; emoji = "" }
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }
                Section("…ou un emoji") {
                    TextField("…ou un emoji (📚, ⚖️, 🧬…)", text: $emoji)
                        .onChange(of: emoji) { _, v in
                            if let c = v.last { folder.icon = String(c); if v.count > 1 { emoji = String(c) } }
                        }
                }
            }
            .navigationTitle(store.folder(id: folder.id) == nil ? "Nouveau dossier" : "Modifier le dossier")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") {
                        if folder.name.trimmingCharacters(in: .whitespaces).isEmpty { folder.name = "Nouveau dossier" }
                        store.saveFolder(folder)
                        dismiss()
                    }
                    .bold()
                }
            }
            .onAppear { if folder.iconIsEmoji { emoji = folder.icon } }
        }
    }
}

struct MoveSheet: View {
    let items: [FolderContentView.MoveItem]
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    init(item: FolderContentView.MoveItem) { items = [item] }
    init(items: [FolderContentView.MoveItem]) { self.items = items }

    /// Dossiers possibles (sans les dossiers déplacés ni leurs sous-dossiers).
    private var targets: [LibraryFolder] {
        let moved = Set(items.filter { $0.kind == .folder }.map(\.id))
        return store.folders.filter { f in
            guard !moved.isEmpty else { return true }
            var cur: UUID? = f.id
            while let c = cur { if moved.contains(c) { return false }; cur = store.folder(id: c)?.parentID }
            return true
        }
        .sorted { store.folderPath($0).localizedStandardCompare(store.folderPath($1)) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            List {
                row("Mes carnets (racine)", icon: "books.vertical", target: nil)
                ForEach(targets) { f in
                    Button { move(to: f.id) } label: {
                        HStack {
                            FolderIcon(folder: f).frame(width: 34, height: 28)
                            Text(store.folderPath(f))
                        }
                    }
                    .foregroundStyle(.primary)
                }
            }
            .navigationTitle("Déplacer vers…")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } } }
        }
    }

    private func row(_ title: String, icon: String, target: UUID?) -> some View {
        Button { move(to: target) } label: { Label(title, systemImage: icon) }.foregroundStyle(.primary)
    }

    private func move(to target: UUID?) {
        for item in items {
            switch item.kind {
            case .document: store.moveDocument(item.id, to: target)
            case .folder: store.moveFolder(item.id, to: target)
            }
        }
        dismiss()
    }
}

