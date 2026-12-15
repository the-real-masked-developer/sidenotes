import SwiftUI
import PencilKit

/// Une page dans le carnet : contenu + zones de texte.
struct EditorPageView: View {
    let model: NotebookEditorModel
    let pageID: UUID
    let source: PageMarkerSource
    var pdfTiles: PagePDFTileState? = nil

    private var isKeyboard: Bool { model.slide(pageID)?.isKeyboard ?? false }
    private var typing: Bool { isKeyboard && model.tool == .text }

    private func pageContent(_ raw: PageContent) -> PageContent {
        var c = raw
        if typing {
            c.richText = nil                    // la zone d'écriture prend le relais
            c.images = c.images.filter { $0.plane == 0 }; c.photos = [] // les objets médians sont dessinés au-dessus du UITextView
        }
        if model.tool == .text { c.editingTables = true }   // tableaux modifiables sur toutes les pages
        c.hiddenCaption = model.captionEdit(on: pageID)?.photo   // texte de diapo en cours de modification sur place
        // Un PDF/une couverture participe à la fusion dans le même host
        // uniquement si nécessaire. Hors composition les tuiles nettes restent.
        let tiled = pdfTiles?.available == true
        c.pdfDrawnBelow = !source.needsComposite && tiled
        c.coverDrawnBelow = !source.needsComposite && tiled && model.coverDocument(pageID) != nil
        return c
    }

    @ViewBuilder var body: some View {
        let raw = model.content(for: pageID)
        let prepared = pageContent(raw)
        if source.needsComposite {
            pageBody(raw: raw, prepared: prepared)
                .overlay(alignment: .topLeading) {
                    PageCompositedInk(source: source)
                }
                .overlay(alignment: .topLeading) {
                    PageObjectsLayer(content: raw, plane: 2)
                }
                .overlay {
                    PageCompositedMarkers(source: source, pageID: pageID, dark: prepared.tone.isDark,
                                          solidPaper: solidPaper(raw),
                                          staticContent: staticContent(prepared),
                                          staticBoxes: source.experimentalMetal ? (model.boxesOnPage(pageID) ?? []) : [])
                }
                .compositingGroup()
        } else {
            pageBody(raw: raw, prepared: prepared)
        }
    }

    /// Les vues interactives ne doivent jamais être recouvertes par un
    /// instantané. Le moteur unifié reçoit seulement les sources stables.
    private func staticContent(_ content: PageContent) -> PageContent? {
        guard source.experimentalMetal, model.tool != .text, !model.objectDragging,
              model.selection(on: pageID) == nil, model.captionEdit(on: pageID) == nil,
              content.pendingOCR.isEmpty, content.pendingNotes.isEmpty,
              content.cover == nil, !content.pdfDrawnBelow,
              !(model.hasLectureMode && content.photos.contains { $0.id == model.aiPanelPhotoID }),
              model.slide(pageID)?.isPDF != true || content.pdfPage != nil else { return nil }
        return content
    }

    private func solidPaper(_ content: PageContent) -> PaperTone? {
        // Seule une page réellement unie et sans autre plan peut être
        // recouverte par un drawable opaque. Le PDF, la texture, le texte
        // et les objets gardent leurs propres plans sans raster ajouté.
        guard content.paper == .blank, content.tone != .grain,
              content.pdfPage == nil, content.cover == nil, content.lecture == nil,
              content.cropped == nil, content.blocks.isEmpty,
              content.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              (content.richText?.length ?? 0) == 0,
              content.images.isEmpty, content.photos.isEmpty, content.tables.isEmpty,
              (model.boxesOnPage(pageID) ?? []).isEmpty,
              !isKeyboard, model.tool != .text, !model.hasLectureMode,
              model.selection(on: pageID) == nil, model.captionEdit(on: pageID) == nil else { return nil }
        return content.tone
    }

    private func pageBody(raw: PageContent, prepared: PageContent) -> some View {
        let size = RichText.textSize(pageWidth: model.slide(pageID)?.pageWidth ?? PageMetrics.width,
                                     pageHeight: model.slide(pageID)?.pageMinHeight ?? PageMetrics.minHeight,
                                     pageMargin: model.pageMargin(pageID))
        return PageContentView(content: prepared,
                        textBoxes: (model.tool == .text || typing) ? [] : (model.boxesOnPage(pageID) ?? []),
                        includeForegroundImages: false,
                        lectureFilledSlots: typing ? Set((model.photosOnPage(pageID) ?? model.slide(pageID)?.photos ?? []).compactMap(\.slot)) : nil,
                         editorHeight: model.displaySize(of: pageID).height)
            .overlay {
                // Repères de marges (transparents) pendant le réglage.
                if typing, model.marginPageID == pageID, let indent = model.marginGuide {
                    GeometryReader { g in
                        let m = PageMetrics.margin
                        let left = m + indent, right = g.size.width - m - indent
                        ZStack(alignment: .topLeading) {
                            Rectangle().fill(Theme.lavender.opacity(0.25)).frame(width: left)
                            Rectangle().fill(Theme.lavender.opacity(0.25)).frame(width: max(g.size.width - right, 0))
                                .offset(x: right)
                            Path { p in
                                p.move(to: CGPoint(x: left, y: 0)); p.addLine(to: CGPoint(x: left, y: g.size.height))
                                p.move(to: CGPoint(x: right, y: 0)); p.addLine(to: CGPoint(x: right, y: g.size.height))
                            }
                            .stroke(Theme.ink.opacity(0.55), style: StrokeStyle(lineWidth: 1.2, dash: [6, 4]))
                        }
                    }
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }
            }
            .animation(Motion.snappy, value: model.marginGuide != nil)
            .overlay(alignment: .topLeading) {
                if typing {
                    RichTextEditor(model: model, pageID: pageID)
                        .frame(width: size.width, height: size.height)
                        .padding(.horizontal, PageMetrics.margin + model.pageMargin(pageID))
                        .padding(.vertical, PageMetrics.margin)
                }
            }
            .overlay(alignment: .topLeading) {
                if typing {
                    var c = raw
                    let _ = { c.editingTables = true; c.hiddenCaption = model.captionEdit(on: pageID)?.photo }()
                    PageObjectsLayer(content: c, boxes: model.boxesOnPage(pageID) ?? [], plane: 1)
                }
            }
            .overlay(alignment: .topLeading) {
                // Texte reconnu modifié sur place (toucher le texte d'une diapo).
                if let edit = model.captionEdit(on: pageID),
                   let photo = model.photo(edit.photo, on: pageID) {
                    let top = photo.origin.y + photo.imageHeight + photo.spacing
                    InlineCaptionEditor(model: model, photoID: photo.id,
                                        tapPoint: CGPoint(x: edit.point.x - photo.origin.x, y: edit.point.y - top),
                                        fontSize: photo.fontSize)
                        .frame(width: photo.width)
                        .offset(x: photo.origin.x, y: top)
                        .id(edit.photo)
                }
            }
            .overlay {
                if model.tool == .text && !isKeyboard {
                TextBoxesLayer(boxes: model.boxesBinding(pageID),
                               selectedID: Binding(get: { model.selectedBoxID(on: pageID) }, set: { model.setSelectedBoxID($0, on: pageID) }),
                               focusID: Binding(get: { model.focusBoxID(on: pageID) }, set: { model.setFocusBoxID($0, on: pageID) }),
                               interactive: model.tool == .text && !isKeyboard,
                               onAdd: { model.addBox(on: pageID, at: $0) },
                               onFinish: { model.finishBox($0, on: pageID) },
                               onDelete: { model.deleteBox($0, on: pageID) },
                               onCommit: {
                                   // RG-173 : déplacée ou élargie à la main, la zone reste où on la pose.
                                   if let id = model.selectedBoxID(on: pageID) { model.fitIntoPage(pageID, only: [id], keepFontSize: false) }
                                   model.commit()
                               },
                               onDragging: { model.setObjectDrag($0) },
                               pageWidth: model.slide(pageID)?.pageWidth ?? PageMetrics.width,
                               pageHeight: model.slide(pageID)?.pageMinHeight ?? PageMetrics.minHeight,
                               handleScale: 1 / max(model.viewZoom, 0.05),
                               lecturePage: model.slide(pageID)?.lecture != nil)
                    .allowsHitTesting(model.selection(on: pageID) == nil)
                }
            }
            .overlay(alignment: .topLeading) {
                // Tableaux modifiables (au-dessus des zones de texte : toucher une case écrit dans la case).
                if model.tool == .text && model.selection(on: pageID) == nil,
                   !model.tables(pageID).isEmpty {
                    TableEditorLayer(model: model, pageID: pageID)
                }
            }
            .overlay(alignment: .topLeading) {
                if model.hasLectureMode, let id = model.aiPanelPhotoID, let photo = model.photo(id, on: pageID) {
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(Theme.ink.opacity(0.85), lineWidth: 2 / max(model.viewZoom, 0.1))
                        .frame(width: photo.width, height: photo.imageHeight)
                        .position(x: photo.origin.x + photo.width / 2, y: photo.origin.y + photo.imageHeight / 2)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .coordinateSpace(name: "tablepage")
    }
}



/// Les données transitoires du Pencil sont lues dans leurs propres sous-vues.
/// Ni la page (texte/PDF/photos) ni l'autre plan d'encre ne doivent s'abonner
/// aux points de l'aperçu. L'ordre des calques et la composition sont inchangés.
@MainActor
private struct PageCompositedInk: View {
    let source: PageMarkerSource

    @ViewBuilder var body: some View {
        #if !targetEnvironment(simulator)
        if source.experimentalMetal, #available(iOS 26.0, macCatalyst 26.0, *) {
            MetalInkOverlay(source: source)
        } else { native }
        #else
        native
        #endif
    }

    private var native: some View {
        ErasableInkLayer(erasure: source.erasure) {
            ZStack(alignment: .topLeading) {
                Color.clear
                if let tiles = source.writingTiles {
                    ForEach(tiles, id: \.key) { tile in tile.raster.view }
                } else if let ink = source.writingRaster { ink.view }
                if let preview = source.previewRaster { preview.view }
            }
        }
        .allowsHitTesting(false)
    }
}

@MainActor
private struct PageCompositedMarkers: View {
    let source: PageMarkerSource
    let pageID: UUID
    let dark: Bool
    var solidPaper: PaperTone? = nil
    var staticContent: PageContent? = nil
    var staticBoxes: [TextBox] = []
    @ViewBuilder var body: some View {
        #if !targetEnvironment(simulator)
        if source.experimentalMetal, #available(iOS 26.0, macCatalyst 26.0, *) {
            // Ne pas monter un cache/ordonnanceur de facteurs pour une page
            // qui ne contient que de l'encre opaque.
            if source.committedCount > 0 || !source.active.isEmpty || source.liveMetalMarker != nil ||
                (staticContent != nil && source.hasMaskedWriting) {
                MetalMarkerOverlay(source: source, pageID: pageID, dark: dark, solidPaper: solidPaper,
                                   staticContent: staticContent, staticBoxes: staticBoxes)
            }
        } else {
            nativeOverlay
        }
        #else
        nativeOverlay
        #endif
    }

    private var nativeOverlay: some View {
        PageMarkerOverlay(paints: source.paints, dark: dark,
                          erasure: source.erasure, activePaints: source.active)
    }
}
