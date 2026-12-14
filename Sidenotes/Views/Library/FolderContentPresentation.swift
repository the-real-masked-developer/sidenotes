import SwiftUI
import PDFKit
import UniformTypeIdentifiers

extension FolderContentView {
    // Frontières de types stables : préserver les ancres et les gestes de la grille.
    private var librarySurface: AnyView {
        AnyView(
            ZStack(alignment: .bottom) {
                AppBackground()
                if subfolders.isEmpty && docs.isEmpty && folderID == nil && store.trashedDocuments.isEmpty && store.trashedFolders.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                        if folderID == nil { favoritesRow }
                        if folderID != nil && dragItem != nil { parentDropZone }
                        LazyVGrid(columns: columns, spacing: 24) {
                            ForEach(Array(subfolders.enumerated()), id: \.element.id) { n, f in
                                Button {
                                    if Date() < suppressTapUntil { return }
                                    if selecting { toggle(folder: f.id) } else { path.append(.folder(f.id)) }
                                } label: {
                                    FolderTile(folder: f, count: store.subfolders(of: f.id).count + store.documents(in: f.id).count)
                                        .overlay(alignment: .topLeading) { if selecting { checkmark(selectedFolders.contains(f.id)) } }
                                }
                                .buttonStyle(PressStyle())
                                // Appui long : le dossier se soulève ; glisser sur un dossier pour l'y ranger (RG-166).
                                // Posé avant le bouton ⋯ : maintenir ⋯ ouvre son menu sans soulever le dossier.
                                .simultaneousGesture(liftGesture(MoveItem(id: f.id, kind: .folder)))
                                .overlay(alignment: .topTrailing) {
                                    if !selecting { Menu { folderMenu(f) } label: { itemMenuLabel }.menuOrder(.fixed) }
                                }
                                .overlay {
                                    if isDropTarget(f.id) {
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .stroke(Theme.ink, lineWidth: 3).padding(-4)
                                            .background(Theme.lavender.opacity(0.25), in: RoundedRectangle(cornerRadius: 16, style: .continuous).inset(by: -4))
                                            .allowsHitTesting(false)
                                    }
                                }
                                .scaleEffect(isDropTarget(f.id) ? 1.06 : (liftedID == f.id && dragItem == nil ? 1.04 : 1))
                                .animation(reduceMotion ? nil : Motion.snappy, value: liftedID == f.id)
                                .opacity(dragItem?.id == f.id ? 0.35 : 1)
                                .background(GeometryReader { g in
                                    Color.clear.preference(key: DropFramesKey.self, value: [f.id: g.frame(in: .named("home"))])
                                        .preference(key: SweepFramesKey.self, value: [f.id: g.frame(in: .global)])
                                })
                                .staggeredAppear(n)
                                .transition(.scale(scale: 0.9).combined(with: .opacity))
                            }
                            ForEach(Array(docs.enumerated()), id: \.element.id) { n, doc in
                                Button {
                                    if Date() < suppressTapUntil { return }
                                    if selecting { toggle(doc: doc.id) } else { path.append(.notebook(doc.id)) }
                                } label: {
                                    NotebookCover(doc: doc).zoomSource(doc.id, in: zoom)
                                        .overlay(alignment: .topLeading) { if selecting { checkmark(selectedDocs.contains(doc.id)) } }
                                }
                                .buttonStyle(PressStyle())
                                .accessibilityIdentifier("library.notebook.\(doc.id.uuidString)")
                                .accessibilityValue(notebookDescription(doc))
                                .simultaneousGesture(liftGesture(MoveItem(id: doc.id, kind: .document)))
                                .overlay(alignment: .topTrailing) {
                                    if !selecting { Menu { menu(for: doc) } label: { itemMenuLabel }.menuOrder(.fixed) }
                                }
                                .opacity(dragItem?.id == doc.id ? 0.35 : 1)
                                .background(GeometryReader { g in
                                    Color.clear.preference(key: SweepFramesKey.self, value: [doc.id: g.frame(in: .global)])
                                })
                                .staggeredAppear(subfolders.count + n)
                                .transition(.scale(scale: 0.9).combined(with: .opacity))
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .padding(.bottom, 110)
                        .animation(Motion.snappy, value: docs.map(\.id))
                        .animation(Motion.snappy, value: subfolders.map(\.id))
                        }
                        .background(TwoFingerSelectionBridge(onSweep: selectSweep, onActive: { active in
                            sweepActive = active
                            if active { suppressTapUntil = Date().addingTimeInterval(2) }
                            else { suppressTapUntil = Date().addingTimeInterval(0.35) }
                        }))
                        .onPreferenceChange(SweepFramesKey.self) { sweepFrames = $0 }
                    }
                    .scrollDisabled(dragItem != nil)
                    .refreshable { store.load() }
                }
    
                VStack(spacing: 8) {
                    if selecting {
                        // RG-167 : barre centrée au-dessus de la corbeille ; libellés,
                        // puis icônes seules si la largeur manque (iPhone).
                        ViewThatFits(in: .horizontal) {
                            selectionBar(compact: false)
                            selectionBar(compact: true)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    HStack(spacing: 10) {
                        Button { endSelection(); path.append(.trash) } label: {
                            HStack(spacing: 5) {
                                TrashDropIcon(open: isDropTarget(Self.trashDrop))
                                    .frame(width: 23, height: 25)
                                let count = store.trashedDocuments.count + store.trashedFolders.count
                                if count > 0 { Text("\(count)").monospacedDigit() }
                            }
                            .font(.subheadline.weight(.semibold))
                            .frame(minWidth: 42, minHeight: 44)
                            .padding(.horizontal, 8)
                        }
                        .buttonStyle(PressStyle())
                        .glassCapsule(interactive: true)
                        .accessibilityLabel("Corbeille, \(store.trashedDocuments.count + store.trashedFolders.count) éléments")
                        .tip("Corbeille", "Glisse les carnets et dossiers ici, ou touche pour les retrouver.", icon: "trash")
                        .background(GeometryReader { g in
                            Color.clear.preference(key: DropFramesKey.self, value: [Self.trashDrop: g.frame(in: .named("home"))])
                        })
                        .scaleEffect(isDropTarget(Self.trashDrop) ? 1.22 : 1)
                        .animation(reduceMotion ? nil : Motion.snappy, value: isDropTarget(Self.trashDrop))
                        Spacer(minLength: 0)
                        if !selecting {
                        ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) {
                        if !Platform.isMac {
                            Button { PhotoMode.shared.showPicker = true } label: {
                                Label("Caméra déportée", systemImage: "iphone.radiowaves.left.and.right")
                                    .font(.headline).foregroundStyle(.white)
                                    .padding(.horizontal, 22).padding(.vertical, 16)
                            }
                            .buttonStyle(PressStyle())
                            .glassCapsule(tint: Theme.ink, interactive: true)
                            .accessibilityIdentifier("library.photoMode")
                        }
                        Button { newNotebookRequest = NewNotebookRequest() } label: {
                            Label("Nouveau carnet", systemImage: "plus")
                                .font(.headline).foregroundStyle(.white)
                                .padding(.horizontal, 28).padding(.vertical, 16)
                        }
                        .buttonStyle(PressStyle())
                        .glassCapsule(tint: .indigo, interactive: true)
                    }
                        HStack(spacing: 10) {
                            if !Platform.isMac {
                                Button { PhotoMode.shared.showPicker = true } label: { Image(systemName: "iphone.radiowaves.left.and.right").frame(width: 44, height: 44) }
                                    .glassCapsule(tint: Theme.ink, interactive: true)
                                    .accessibilityLabel("Caméra déportée")
                                    .accessibilityIdentifier("library.photoMode")
                            }
                            Button { newNotebookRequest = NewNotebookRequest() } label: { Image(systemName: "plus").frame(width: 44, height: 44) }
                                .glassCapsule(tint: .indigo, interactive: true)
                                .accessibilityLabel("Nouveau carnet")
                        }
                        .foregroundStyle(.white)
                        }
                        }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
            .coordinateSpace(name: "home")
            .onPreferenceChange(DropFramesKey.self) { dropFrames = $0 }
            .overlay(alignment: .topLeading) { dragPreview }
            .onChange(of: liftActive) { _, active in
                guard !active else { return }
                // Un geste annulé ne doit pas laisser une grille bloquée.
                DispatchQueue.main.async {
                    guard !liftActive else { return }
                    liftedID = nil
                    dragItem = nil
                }
            }
        )
    }

    // Le chrome de navigation conserve les mêmes commandes.
    private var libraryNavigation: AnyView {
        AnyView(
            librarySurface
            .navigationTitle(folder?.name ?? "Mes carnets")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    // Accès directs, sans passer par un menu.
                    Button { if selecting { endSelection() } else { beginSelection() } } label: {
                        Image(systemName: selecting ? "checkmark.circle.fill" : "checkmark.circle")
                    }
                    .accessibilityLabel(selecting ? "Quitter la sélection" : "Sélection multiple")
                    .tip("Sélection multiple", "Sélectionner plusieurs carnets ou dossiers.", icon: "checkmark.circle")
                    Button { editingFolder = LibraryFolder(name: "", parentID: folderID) } label: {
                        Image(systemName: "folder.badge.plus")
                    }
                    .accessibilityLabel(folderID == nil ? "Nouveau dossier" : "Nouveau sous-dossier")
                    .tip("Nouveau dossier", "Créer un dossier dans cet emplacement.", icon: "folder.badge.plus")
                    Button { importIsPDF = true; showPDFImporter = true } label: { Image(systemName: "arrow.down.doc") }
                        .accessibilityLabel("Importer un PDF")
                        .tip("Importer un PDF", "Choisir un fichier PDF dans Fichiers.", icon: "arrow.down.doc")
                    Button { showFlashcardsHub = true } label: { Image(systemName: "rectangle.on.rectangle.angled") }
                        .accessibilityLabel("Flashcards")
                        .tip("Flashcards", "Réviser les cartes de tes carnets.", icon: "rectangle.on.rectangle.angled")
                    Menu {
                        Button("Nouveau carnet", systemImage: "book.closed") { newNotebookRequest = NewNotebookRequest() }
                        Button("Nouveau cours avec diapos", systemImage: "rectangle.split.2x1") { newNotebookRequest = NewNotebookRequest(asCourse: true) }
                        Button("Importer un carnet (.sidenotes)", systemImage: "square.and.arrow.down") { importIsPDF = false; showImporter = true }
                    } label: { Image(systemName: "plus.circle") }
                    .accessibilityLabel("Ajouter")
                    .tip("Ajouter", "Créer un carnet, un cours ou importer une sauvegarde.", icon: "plus.circle")
                    // RG-168 : les Réglages restent accessibles dans un dossier.
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                            .overlay(alignment: .topTrailing) {
                                if AppUpdater.shared.availableVersion != nil {
                                    Circle().fill(.indigo).frame(width: 8, height: 8)
                                        .offset(x: 4, y: -3)
                                }
                            }
                    }
                    .accessibilityLabel(AppUpdater.shared.availableVersion == nil ? "Réglages" : "Réglages, mise à jour disponible")
                    .tip("Réglages", "Personnaliser l'application et gérer les sauvegardes.", icon: "gearshape")
                }
            }
        )
    }

    // Présentations de carnets, dossiers et sélection.
    private var libraryNotebookSheets: AnyView {
        AnyView(
            libraryNavigation
            .sheet(item: $newNotebookRequest, onDismiss: {
                guard let route = createdNotebookRoute else { return }
                createdNotebookRoute = nil
                path.append(contentsOf: route)
            }) { req in
                NewNotebookSheet(folderID: req.folder?.id ?? folderID, startAsLecture: req.asCourse) { id in
                    createdNotebookRoute = (req.folder.map { [.folder($0.id)] } ?? []) + [.notebook(id)]
                    newNotebookRequest = nil
                }
                .environment(store)
            }
            .sheet(item: $editingFolder) { f in FolderEditor(folder: f).environment(store) }
            .sheet(item: $pdfToImport) { item in
                PDFImportSheet(item: item, folderID: folderID) { id in
                    pdfToImport = nil
                    path.append(.notebook(id))
                }
                .environment(store)
            }
            .sheet(item: $moving) { item in MoveSheet(item: item).environment(store) }
            .sheet(item: $coverEditing) { t in CoverCustomizer(docID: t.id).environment(store) }
            .sheet(isPresented: $movingSelection, onDismiss: { endSelection() }) {
                MoveSheet(items: selectedFolders.map { MoveItem(id: $0, kind: .folder) } + selectedDocs.map { MoveItem(id: $0, kind: .document) })
                    .environment(store)
            }
            .alert("Supprimer \(selectedDocs.count + selectedFolders.count) élément\(selectedDocs.count + selectedFolders.count > 1 ? "s" : "") ?",
                   isPresented: $confirmDeleteSelection) {
                Button("Annuler", role: .cancel) {}
                Button("Supprimer", role: .destructive) {
                    for id in selectedDocs { store.deleteDocument(id) }
                    for id in selectedFolders { store.deleteFolder(id) }
                    endSelection()
                }
            } message: {
                Text("Les carnets vont à la corbeille (\(LibraryStore.trashDays) jours pour les restaurer). Le contenu des dossiers supprimés remonte d'un niveau.")
            }
            .animation(Motion.snappy, value: selecting)
        )
    }

    // Présentations de réglages, distinctes des importations.
    private var librarySettingsSheets: AnyView {
        AnyView(
            libraryNotebookSheets
            .sheet(isPresented: $showFlashcardsHub) { FlashcardsHub().environment(store) }
            .sheet(isPresented: $showSettings) {
                SettingsView(chooseDataFolder: { purpose in
                    dataFolderError = nil
                    DataFolderAction.choose(purpose, store: store) { message, _ in dataFolderError = message }
                }, storageError: $dataFolderError).environment(store)
            }
        )
    }

    // Importeur unique : mêmes Binding et traitement qu'avant.
    var libraryImporter: AnyView {
        AnyView(
            librarySettingsSheets
            // Un seul sélecteur de fichiers pour cet écran (deux sélecteurs sur la même vue se gênent) :
            // PDF ou carnet .sidenotes selon le bouton touché.
            .nativeFileImporter(isPresented: Binding(get: { showImporter || showPDFImporter },
                                               set: { if !$0 { showImporter = false; showPDFImporter = false } }),
                          allowedContentTypes: importIsPDF ? [.pdf] : [.sidenotes]) { result in
                let pdf = importIsPDF
                showImporter = false; showPDFImporter = false
                do {
                    let url = try result.get()
                    if pdf {
                        // Copie locale (rapatrie aussi un PDF d'iCloud Drive pas encore téléchargé).
                        let tmp = try PDFImporter.temporaryCopy(of: url)
                        pdfToImport = PDFImportItem(url: tmp, name: url.deletingPathExtension().lastPathComponent)
                    } else {
                        let id = try store.importNotebook(from: url)
                        store.moveDocument(id, to: folderID)
                        path.append(.notebook(id))
                    }
                } catch {
                    store.reportError((pdf ? "Import du PDF impossible : " : "Import du carnet impossible : ") + error.localizedDescription)
                }
            }
        )
    }

    // Dialogues de confirmation, dans leur ordre d'origine.
}
