import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

extension EditorScreen {
    // RG-66 : frontières de type stables, hors des pages et des gestes.
    // some View seul conserve les types génériques imbriqués dans les métadonnées Swift.
    // Le runtime de l'iPad v189 épuisait la pile en instanciant editorSurface.
    private var editorSurface: AnyView {
        AnyView(
            ZStack(alignment: .top) {
                Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
                GeometryReader { g in
                    NotebookCanvas(model: model, topInset: chromeHeight + 10, headerBottom: headerHeight,
                               blocksInk: showMorePanel || showAddPanel || showQuickColors || showTablePicker,
                               toolOptionsOpen: showToolOptions,
                               pagesPanelOpen: showPages,
                               hoverEnabled: scenePhase == .active && !showPhotoCamera && !showCapture
                                   && !showLecture && !showLectureCamera && !showDirectCamera && !showFlashcards
                                   && editing == nil && photoEdit == nil && photoAI == nil && photoText == nil,
                               onDismissToolOptions: { showToolOptions = false },
                               onDismissPagesPanel: { withAnimation(Motion.snappy) { showPages = false } },
                               onAddLink: { page, point in
                                   linkURL = ""; linkTitle = ""; linkLocation = (page, point)
                               })
                    .padding(.trailing, aiPanelVisible ? aiPanelWidth(g.size.width) : 0)
                    .padding(.leading, showPages && aiPanelVisible && g.size.width >= 950 ? pagesPanelWidth(g.size.width) : 0)
                }
                .ignoresSafeArea()
                // Bouclier sous les barres du haut : aucun toucher (doigt ou Pencil) ne traverse jusqu'à la page.
                Color.white.opacity(0.001)
                    .frame(height: headerHeight)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture {}
                    .ignoresSafeArea(edges: .top)
                    .accessibilityHidden(true)
                VStack(spacing: 8) {
                    header
                        .zIndex(1)                       // la barre flottante glisse depuis dessous la barre des outils
                    if showBar {
                        floatingBar
                            .transition(.move(edge: .top).combined(with: .opacity))
                            .zIndex(0)
                    }
                }
                .background(GeometryReader { g in
                    Color.clear.preference(key: ChromeHeightKey.self, value: g.frame(in: .global).maxY)
                })
            }
            // Barre flottante masquée : la place reste réservée (les pages ne sautent pas).
            .onPreferenceChange(ChromeHeightKey.self) { h in if showBar || h > chromeHeight { chromeHeight = h } }
            .onPreferenceChange(HeaderHeightKey.self) { headerHeight = $0 }
            .onChange(of: model.tool) { _, _ in showToolOptions = false }
            .overlay(alignment: .top) {
                if showToolOptions {
                    ScrollView {
                        ToolOptionsView(model: model)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(maxHeight: 540)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.ink.opacity(0.13), lineWidth: 1))
                    .shadow(color: .black.opacity(0.18), radius: 16, y: 5)
                    .environment(\.colorScheme, .light)
                    .padding(.top, chromeHeight + 8)
                    .transition(.scale(scale: 0.96, anchor: .top).combined(with: .opacity))
                }
            }
            .animation(Motion.snappy, value: showToolOptions)
            .alert("Ajouter un lien", isPresented: Binding(get: { linkLocation != nil }, set: { if !$0 { linkLocation = nil } })) {
                TextField("Adresse HTTPS", text: $linkURL).textInputAutocapitalization(.never).keyboardType(.URL)
                TextField("Texte du lien (facultatif)", text: $linkTitle)
                Button("Annuler", role: .cancel) { linkLocation = nil }
                Button("Ajouter") {
                    if let (page, point) = linkLocation {
                        model.insertLink(linkURL, title: linkTitle, on: page, at: point)
                    }
                    linkLocation = nil
                }
            } message: { Text("Le lien sera placé à l'endroit touché.") }
            .overlay(alignment: .top) {
                if let t = model.toast {
                    Text(t).font(.footnote.weight(.semibold))
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .glassCapsule()
                        .padding(.top, chromeHeight + 6)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .task(id: t) {
                            // Laisser le temps de lire la confirmation d'un transfert inter-apps.
                            let duration: Double = t == "Texte collé" || t == "Image collée" ? 6 : 2.5
                            do { try await Task.sleep(for: .seconds(duration)) }
                            catch { return }
                            guard !Task.isCancelled, model.toast == t else { return }
                            withAnimation { model.toast = nil }
                        }
                }
            }
            .animation(.snappy, value: model.toast)
        )
    }

    private var editorWithPhotoSheets: AnyView {
        AnyView(
            editorSurface
            .fullScreenCover(isPresented: $showPhotoCamera) {
                CaptureView(docID: model.docID, onCapture: { data, chosen in
                    if let r = answering {
                        model.answerCaptureRequest(r, data: data, chosen: chosen)     // photo demandée par le Mac
                        answering = nil
                    } else {
                        model.insertCapturedPhoto(data, chosen: chosen)
                    }
                }, onCaptureBatch: answering == nil && model.lectureTemplate != nil ? { url in
                    await model.insertQueuedLecturePhoto(url)
                } : nil).environment(store)
            }
            .onChange(of: model.photoRequest?.id) { _, _ in handlePhotoRequest() }
            .fullScreenCover(item: $photoEdit, onDismiss: finishCrop) { edit in CropEditorView(model: edit.review) }
            .sheet(item: $photoAI, onDismiss: finishAI) { edit in
                NavigationStack {
                    AIPanel(model: edit.review)
                        .navigationTitle("Assistant IA")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { photoAI = nil } } }
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: Binding(get: { photoText != nil }, set: { if !$0 { photoText = nil; model.commit(); model.relayout() } })) {
                if let id = photoText { PhotoTextSheet(model: model, photoID: id) }
            }
            .overlay(alignment: .bottom) {
                bottomOverlay
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .animation(Motion.snappy, value: model.selectedBoxID)
            }
            .fullScreenCover(isPresented: $showCapture, onDismiss: { model.externalChange() }) {
                CaptureView(docID: model.docID, insertAfter: model.currentPageID).environment(store)
            }
            .fullScreenCover(item: $editing, onDismiss: { model.externalChange() }) { session in
                PageEditorView(model: session.model, isNew: session.isNew, startWithAI: session.showAI,
                               onCancel: { editing = nil },
                               onValidate: {
                                   let saved: Bool
                                   if session.isNew {
                                       saved = store.addSlide(to: model.docID, model: session.model, after: model.currentPageID) != nil
                                   } else {
                                       saved = store.updateSlide(in: model.docID, model: session.model)
                                   }
                                   if saved {
                                       editing = nil
                                   } else {
                                       session.model.processingError = store.persistenceError ?? "Enregistrement impossible. Réessaie."
                                   }
                               })
            }
        )
    }

    private var editorWithSidebars: AnyView {
        AnyView(
            editorWithPhotoSheets
            .overlayPreferenceValue(FixedHeaderBoundsKey.self) { bounds in
                // Résoudre l'ancre dans le repère du volet, sans conversion globale ni état différé.
                if (showPages || aiPanelVisible), let bounds {
                    GeometryReader { g in
                        ZStack {
                        if showPages {
                        PagesSidebar(model: model,
                                 onSelect: { index in
                                     model.scrollTo(index)
                                     if compact { withAnimation(Motion.snappy) { showPages = false } }
                                 },
                                 onExport: { format, pages in export(format, pages: pages) },
                                 onOpenCopy: { id in
                                     // Une copie de la page, dans un nouveau carnet ouvert dans un nouvel onglet.
                                     model.saveNow()
                                     let n = (model.pageIDs.firstIndex(of: id) ?? 0) + 1
                                     if let doc = store.newDocument(copying: id, from: model.docID, title: "\(title) — copie de la page \(n)") {
                                         tabs.select(doc)
                                     }
                                 },
                                 onClose: { withAnimation(Motion.snappy) { showPages = false } },
                                 width: pagesPanelWidth(g.size.width))
                        .environment(store)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .transition(.move(edge: .leading))
                        }
                        if aiPanelVisible {
                            LectureAIPanel(model: model, width: aiPanelWidth(g.size.width),
                                           onClose: { setAIPanelVisible(false) })
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                                .transition(.move(edge: .trailing))
                        }
                        }
                        // Même ancre et mêmes limites verticales pour les deux volets.
                        .padding(.top, max(0, g[bounds].maxY))
                    }
                    .ignoresSafeArea(.container, edges: .bottom)
                }
            }
            .overlay(alignment: .bottom) {
                // Mode cours : une diapo prise par l'autre appareil vient d'arriver.
                if let i = model.newSlideBanner {
                    Button {
                        model.scrollTo(i)
                        withAnimation(Motion.snappy) { model.newSlideBanner = nil }
                    } label: {
                        Label("Nouvelle diapo reçue · Voir", systemImage: "rectangle.stack.badge.plus")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 18).padding(.vertical, 12)
                            .background(Theme.ink, in: Capsule())
                            .shadow(color: .black.opacity(0.2), radius: 8, y: 3)
                    }
                    .buttonStyle(PressStyle())
                    .padding(.bottom, 60)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: i) {
                        try? await Task.sleep(for: .seconds(12))
                        withAnimation(Motion.snappy) { if model.newSlideBanner == i { model.newSlideBanner = nil } }
                    }
                }
            }
            .animation(Motion.snappy, value: model.newSlideBanner)
            .overlay(alignment: .bottom) {
                // iPhone / iPad : le Mac attend une photo pour ce carnet.
                if let r = model.pendingCaptureRequest, !showPhotoCamera {
                    CaptureRequestBanner(request: r,
                                         onTake: { answering = r; model.saveNow(); showPhotoCamera = true },
                                         onLater: { withAnimation(Motion.snappy) { model.declineCaptureRequest() } })
                        .padding(.bottom, model.newSlideBanner != nil ? 118 : 60)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(Motion.snappy, value: model.pendingCaptureRequest?.id)
            .sheet(isPresented: $showRemoteCapture) {
                RemoteCaptureSheet(model: model)
            }
            .overlay {
                // Compagnon : petit trombone flottant (déplaçable), options de la dernière diapo et bulles de temps en temps.
                if !aiPanelVisible && !showPages {
                    CompanionOverlay(model: model, topInset: chromeHeight + 6, bottomInset: 90,
                                     onCamera: { if Platform.isMac { showRemoteCapture = true } else { showCapture = true } })
                        .ignoresSafeArea(.container, edges: .vertical)
                        .transition(.opacity)
                }
            }
            .sheet(isPresented: $showLecture) {
                LectureModeSheet(model: model,
                                 onStartCamera: { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showDirectCamera = true } },
                                 onImportPDF: { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showPDFImporter = true } })
                    .lavenderPanel()
            }
            .fullScreenCover(isPresented: $showLectureCamera) {
                LectureCameraView(model: model, onFinish: { showLectureCamera = false })
            }
            .fullScreenCover(isPresented: $showDirectCamera) {
                DirectPhotoView(onFinish: { showDirectCamera = false })
            }
            .overlay(alignment: model.layoutHorizontal ? .trailing : .bottom) {
                if model.pullProgress > 0 { PullToAddIndicator(progress: model.pullProgress).padding(24) }
            }
            .animation(Motion.snappy, value: model.pullProgress > 0)
        )
    }

    var editorWithPresentations: AnyView {
        AnyView(
            editorWithSidebars
            .sheet(isPresented: $showSearch) {
                NotebookSearchView(model: model) { index in
                    showSearch = false
                    model.scrollTo(index)
                }
            }
            .sheet(isPresented: $showFlashcards) {
                FlashcardsView(docID: model.docID, currentPageID: model.currentPageID, pageIDs: model.pageIDs)
                    .environment(store)
            }
            .sheet(item: $shareItems) { item in
                if item.previewPDF, let url = item.urls.first {
                    PDFExportPreview(url: url)
                } else {
                    ShareSheet(items: item.urls)
                }
            }
            .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
            .sheet(item: $gallery) { g in
                GalleryPickerView(asSlides: g.asSlides,
                                  onPick: { datas, slides in insertPicked(datas, asSlides: slides) },
                                  onSystemPicker: { photoAsImage = !g.asSlides; showPhotoPicker = true })
            }
            .nativeFileImporter(isPresented: $showPDFImporter, allowedContentTypes: [.pdf]) { result in
                switch result {
                case .success(let url): model.insertPDF(from: url)
                case .failure(let error): model.toast = "Import impossible : " + error.localizedDescription
                }
            }
            .onChange(of: photoItem) { _, item in importPhoto(item) }
            .alert("Fermer « \(store.document(closingTab ?? UUID())?.title ?? "ce carnet") » ?",
                   isPresented: Binding(get: { closingTab != nil }, set: { if !$0 { closingTab = nil } })) {
                Button("Annuler", role: .cancel) {}
                Button("Enregistrer et fermer") {
                    guard let id = closingTab else { return }
                    model.saveNow()
                    if tabs.ids.count > 1 { tabs.close(id) } else { dismiss() }
                }
            } message: {
                Text("Tout est enregistré au fur et à mesure ; le carnet est enregistré une dernière fois avant d'être fermé.")
            }
            .alert("Exporter vers Goodnotes ?", isPresented: $confirmGoodnotesExport) {
                Button("Exporter") { export(.goodnotes) }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text("Crée un nouveau carnet modifiable. Format expérimental : certaines largeurs, styles, rotations et objets complexes peuvent différer ou rester dans le fond PDF. Ton carnet Sidenotes reste intact.")
            }
            .alert("Export impossible", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(exportError ?? "") }
            .alert("Supprimer cette page ?", isPresented: $confirmDeletePage) {
                Button("Annuler", role: .cancel) {}
                Button("Supprimer la page", role: .destructive) {
                    if let id = model.currentPageID { model.deletePage(id) }
                }
            }
        )
    }
}
