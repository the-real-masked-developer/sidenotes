import SwiftUI

/// Mise en page d'une page de notes (largeur A4) : diapo, texte, blocs IA. Fond blanc.
struct PageContentView: View {
    let content: PageContent
    var exportHiddenPhotoImages: Set<UUID> = []
    var textBoxes: [TextBox] = []
    var includeForegroundImages = true
    /// Pendant l'édition clavier, les photos sont dessinées dans un calque séparé ; les cadres restent remplis.
    var lectureFilledSlots: Set<Int>? = nil
    /// Dans l'éditeur, la cellule UIKit est la source de vérité pour tous les calques.
    /// Hors éditeur, la vue conserve sa mesure intrinsèque (export, miniature, mesure).
    var editorHeight: CGFloat? = nil

    private func objects(_ plane: Int) -> some View {
        PageObjectsLayer(content: content, boxes: textBoxes, hiddenPhotoImages: exportHiddenPhotoImages,
                         plane: plane)
    }

    var body: some View {
        if let cover = content.cover {
            // Couverture : on peut aussi y poser images, diapos et tableaux.
            // À l'écran, elle est dessinée en vectoriel sous le contenu (titre net à tous les zooms).
            Group {
                if content.coverDrawnBelow {
                    Color.clear.frame(width: PageMetrics.width, height: PageMetrics.minHeight)
                } else {
                    CoverPageView(cover: cover, tone: content.tone)
                }
            }
                .overlay(alignment: .topLeading) { objects(0) }
                .overlay(alignment: .topLeading) { objects(1) }
                .overlay(alignment: .topLeading) { if includeForegroundImages { objects(2) } }
        } else {
            page
        }
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let img = content.cropped {
                Image(uiImage: img)
                    .resizable().scaledToFit()
                    .overlay(Rectangle().stroke(Color(white: 0.85), lineWidth: 0.5))
                    .frame(maxWidth: .infinity, maxHeight: 400)
            }
            mainText
            ForEach(content.blocks) { block in
                VStack(alignment: .leading, spacing: 6) {
                    Label(block.title, systemImage: "sparkles")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Color.indigo)
                    if block.kind == .image, let img = content.blockImages[block.id] {
                        Image(uiImage: img).resizable().scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 320)
                    } else {
                        Text(block.text).font(.system(size: 11)).lineSpacing(2)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.indigo.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .foregroundStyle(.black)
        .padding(10)
        .background(hasContent ? Color(hex: content.tone.hex) : .clear)   // le contenu reste lisible…
        .padding(PageMetrics.margin - 10)
        .frame(width: content.width, alignment: .topLeading)
        .frame(minHeight: editorHeight ?? PageContentExtent.height(minimum: content.minHeight,
                                                                     bottom: content.elementsBottom,
                                                                     margin: PageMetrics.margin),
               maxHeight: editorHeight, alignment: .top)
        .overlay(alignment: .topLeading) { objects(0) }
        .overlay(alignment: .topLeading) {
            if let rich = content.richText, rich.length > 0 {
                RichTextStaticView(text: rich, width: max(1, content.width - 2 * (PageMetrics.margin + content.keyboardMargin)))
                    .padding(.horizontal, PageMetrics.margin + content.keyboardMargin)
                    .padding(.vertical, PageMetrics.margin)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topLeading) { objects(1) }
        .overlay(alignment: .topLeading) { if includeForegroundImages { objects(2) } }
        .background {                                  // …le reste de la page porte le papier choisi
            if let pdf = content.pdfPage {
                if content.pdfDrawnBelow { Color.clear }  // à l'écran : tuiles nettes sous le contenu
                else { PDFPageCanvas(page: pdf) }      // page importée d'un PDF (export, miniatures)
            } else {
                PaperBackground(style: content.paper, tone: content.tone)
                    .overlay(alignment: .topLeading) {
                        if let lecture = content.lecture {
                            LectureFramesView(template: lecture, filled: lectureFilledSlots ?? Set(content.photos.compactMap(\.slot)),
                                              hints: content.lectureHints, appearance: content.lectureNoteAppearance,
                                              overrides: content.lectureNoteOverrides)
                        }
                    }
            }
        }
        .environment(\.colorScheme, .light)
    }

    private var hasContent: Bool {
        content.cropped != nil || !content.blocks.isEmpty
            || !content.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @ViewBuilder
    private var mainText: some View {
        let text = content.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            let parts = text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
            VStack(alignment: .leading, spacing: 6) {
                Text(String(parts[0])).font(.system(size: 14, weight: .bold))
                if parts.count > 1 {
                    Text(String(parts[1]).trimmingCharacters(in: .newlines))
                        .font(.system(size: 11.5)).lineSpacing(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}


/// Calque commun aux objets, à l'écran et à l'export. Le surligneur et
/// l'encre manuscrite sont des couches distinctes, au-dessus des objets.
struct PageObjectsLayer: View {
    let content: PageContent
    var boxes: [TextBox] = []
    var hiddenPhotoImages: Set<UUID> = []
    var plane = 1

    var body: some View {
        let entries = content.tables.map { ($0.id, $0.layerOrder) }
            + content.images.map { ($0.id, $0.layerOrder) }
            + content.photos.map { ($0.id, $0.layerOrder) }
            + boxes.map { ($0.id, $0.layerOrder) }
        let order = ObjectLayerOrder.sorted(entries)
        let ranks = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($0.element, Double($0.offset + 1)) })
        ZStack(alignment: .topLeading) {
            Color.clear
            if plane == 1 && !content.editingTables {
                ForEach(content.tables) { t in
                    TablesLayer.single(t).rotationEffect(.radians(t.rotation ?? 0))
                        .position(x: t.frame.midX, y: t.frame.midY)
                        .zIndex(ranks[t.id] ?? 0)
                }
            }
            ForEach(content.images.filter { $0.plane == plane }) { img in
                if let ui = content.imageFiles[img.id] {
                    Image(uiImage: ui).resizable().frame(width: img.width, height: img.height)
                    .rotationEffect(.radians(img.rotation ?? 0)).position(img.center)
                    .zIndex(ranks[img.id] ?? 0)
                }
            }
            if plane == 1 {
                ForEach(content.photos) { photo in
                    PhotoElementView(photo: photo, image: content.photoFiles[photo.id],
                                     recognizing: content.pendingOCR.contains(photo.id),
                                     writingNotes: content.pendingNotes.contains(photo.id),
                                     captionHidden: content.hiddenCaption == photo.id,
                                     exportImageHidden: hiddenPhotoImages.contains(photo.id))
                        .rotationEffect(.radians(photo.rotation ?? 0))
                        .position(x: photo.frame.midX, y: photo.frame.midY)
                        .zIndex(ranks[photo.id] ?? 0)
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
                ForEach(boxes) { box in
                    TextBoxStaticView(box: box, pageHeight: content.minHeight)
                        .zIndex(ranks[box.id] ?? 0)
                }
            }
        }
        .animation(Motion.bouncy, value: content.photos.map(\.id))
        .animation(Motion.gentle, value: content.photos.map(\.showText))
        .allowsHitTesting(false)
    }
}

/// Photos de diapo posées sur la page (image + texte reconnu).
struct PhotosLayer: View {
    let photos: [SlidePhoto]
    let files: [UUID: UIImage]
    var pending: Set<UUID> = []
    var pendingNotes: Set<UUID> = []
    var hiddenCaption: UUID? = nil
    var exportHiddenImages: Set<UUID> = []
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(photos) { photo in
                PhotoElementView(photo: photo, image: files[photo.id], recognizing: pending.contains(photo.id),
                                 writingNotes: pendingNotes.contains(photo.id), captionHidden: hiddenCaption == photo.id,
                                 exportImageHidden: exportHiddenImages.contains(photo.id))
                    .rotationEffect(.radians(photo.rotation ?? 0))
                    .position(x: photo.frame.midX, y: photo.frame.midY)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .animation(Motion.bouncy, value: photos.map(\.id))
        .animation(Motion.gentle, value: photos.map(\.showText))
        .allowsHitTesting(false)
    }
}

struct PhotoElementView: View {
    let photo: SlidePhoto
    let image: UIImage?
    var recognizing = false
    var writingNotes = false
    var captionHidden = false
    var exportImageHidden = false

    /// Lu seulement pendant la rédaction IA (aucune observation pour les autres photos).
    private var waitingPulse: SymbolEffectOptions {
        let sober = InterfaceEnergyPolicy.sober(
            metalEngine: UserDefaults.standard.bool(forKey: "render.metal4.experimental"),
            lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled,
            thermalSerious: ProcessInfo.processInfo.thermalState == .serious || ProcessInfo.processInfo.thermalState == .critical)
        if let count = InterfaceEnergyPolicy.waitingPulseRepeats(sober: sober) { return .repeat(count) }
        return .repeating
    }

    var body: some View {
        VStack(alignment: .leading, spacing: photo.spacing) {
            ZStack {
                Color(white: 0.94)
                if let image {
                    if photo.slot != nil {
                        Image(uiImage: image).resizable().scaledToFit()
                    } else {
                        Image(uiImage: image).resizable()
                    }
                }
            }
            .frame(width: photo.width, height: photo.imageHeight)
            .overlay(Rectangle().stroke(Color(white: 0.8), lineWidth: 0.5))
            .overlay(alignment: .bottomTrailing) {
                if recognizing {
                    Label("Lecture du texte…", systemImage: "text.viewfinder")
                        .font(.system(size: 9, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .background(.black.opacity(0.55), in: Capsule()).padding(6)
                }
            }
            .opacity(exportImageHidden ? 0 : 1)
            if photo.showText, !photo.displayedText.isEmpty {
                // Le texte apparaît en fondu dès que la lecture est terminée.
                let full = photo.displayedText
                let split = full.components(separatedBy: TextRecognizer.diagramMarker)
                let t = split[0].trimmingCharacters(in: .whitespacesAndNewlines)
                let aside = split.count > 1 ? TextRecognizer.diagramMarker + split.dropFirst().joined(separator: TextRecognizer.diagramMarker) : ""
                let parts = t.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
                (Text(String(parts.first ?? "")).bold() + Text(parts.count > 1 ? "\n" + parts[1] : "")
                    + Text(aside.isEmpty ? "" : "\n\n" + aside).foregroundColor(.gray))
                    .font(.system(size: photo.fontSize))
                    .foregroundStyle(.black)
                    .frame(width: photo.width, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(captionHidden ? 0 : 1)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if photo.showNotes, let diagram = photo.diagram {
                DiagramCard(spec: diagram, width: photo.width, scale: photo.scale)
                    .padding(.top, SideNoteLayout.topGap * photo.scale - photo.spacing)
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
            }
            if photo.showNotes, !photo.notes.isEmpty, photo.notesInBox != true {
                VStack(alignment: .leading, spacing: SideNoteLayout.cardGap * photo.scale) {
                    ForEach(photo.notes) { note in
                        SideNoteCard(note: note, scale: photo.scale, fontSize: photo.notesFontSize)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .padding(.top, SideNoteLayout.topGap * photo.scale - photo.spacing)
            }
            if writingNotes {
                Label("L'IA rédige les notes en marge…", systemImage: "sparkles")
                    .font(.system(size: max(7, 10 * photo.scale), weight: .semibold))
                    .foregroundStyle(Color.indigo)
                    // RG-151 / ME-13 : pulsation finie en mode sobre (Metal, économie d'énergie, chaleur).
                    .symbolEffect(.pulse, options: waitingPulse)
                    .transition(.opacity)
            }
        }
        .animation(Motion.gentle, value: photo.text.isEmpty)
        .animation(Motion.bouncy, value: photo.notes.map(\.id))
        .animation(Motion.gentle, value: writingNotes)
        .frame(width: photo.width, alignment: .topLeading)
        .environment(\.colorScheme, .light)
    }
}

/// Schéma refait à neuf, dessiné en vectoriel (net à tous les zooms et dans le PDF).
struct DiagramCard: View {
    let spec: DiagramSpec
    let width: CGFloat
    let scale: CGFloat

    var body: some View {
        let color = Color(hex: SideNote.Kind.schema.colorHex)
        let inner = width - 2 * SideNoteLayout.padding * scale
        let layout = DiagramLayout.make(spec, width: inner, scale: scale)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6 * scale) {
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.system(size: 8.5 * scale, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 16 * scale, height: 16 * scale).background(color, in: Circle())
                Text("SCHÉMA REFAIT").font(.system(size: max(5.5, 8.5 * scale), weight: .heavy))
                    .tracking(0.6 * scale).foregroundStyle(color)
            }
            .frame(height: SideNoteLayout.header * scale, alignment: .topLeading)
            DiagramCanvas(layout: layout, title: spec.title, scale: scale, color: color)
                .frame(width: inner, height: layout.size.height)
        }
        .padding(SideNoteLayout.padding * scale)
        .frame(width: width, alignment: .leading)
        .background(color.opacity(0.04), in: RoundedRectangle(cornerRadius: 9 * scale, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9 * scale, style: .continuous).stroke(color.opacity(0.18), lineWidth: 0.6))
    }
}

struct DiagramCanvas: View {
    let layout: DiagramLayout
    let title: String?
    let scale: CGFloat
    let color: Color

    private func fill(_ kind: String?) -> Color {
        switch kind?.lowercased() {
        case "source": return Color(hex: "#E8F1FF")
        case "resultat", "résultat", "result": return Color(hex: "#FFF1E6")
        default: return Color(hex: "#F1F0FF")
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            if let title, !title.isEmpty {
                Text(title).font(.system(size: 10.5 * scale, weight: .bold)).foregroundStyle(.black.opacity(0.8))
                    .frame(width: layout.size.width, alignment: .center)
            }
            // Flèches
            Path { p in
                for a in layout.arrows {
                    p.move(to: a.from); p.addLine(to: a.to)
                    let angle = atan2(a.to.y - a.from.y, a.to.x - a.from.x)
                    let len = 6 * scale
                    p.move(to: a.to)
                    p.addLine(to: CGPoint(x: a.to.x - len * cos(angle - .pi / 7), y: a.to.y - len * sin(angle - .pi / 7)))
                    p.move(to: a.to)
                    p.addLine(to: CGPoint(x: a.to.x - len * cos(angle + .pi / 7), y: a.to.y - len * sin(angle + .pi / 7)))
                }
            }
            .stroke(color.opacity(0.75), style: StrokeStyle(lineWidth: 1.2 * scale, lineCap: .round, lineJoin: .round))
            ForEach(Array(layout.arrows.enumerated()), id: \.offset) { _, a in
                if let label = a.label {
                    Text(label).font(.system(size: max(5, 7.5 * scale), weight: .medium)).foregroundStyle(color)
                        .padding(.horizontal, 3 * scale)
                        .background(Color.white.opacity(0.9), in: Capsule())
                        .position(x: (a.from.x + a.to.x) / 2, y: (a.from.y + a.to.y) / 2)
                }
            }
            // Boîtes
            ForEach(Array(layout.boxes.enumerated()), id: \.offset) { _, b in
                Text(b.label)
                    .font(.system(size: DiagramLayout.fontSize(scale), weight: .semibold))
                    .foregroundStyle(.black.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
                    .padding(7 * scale)
                    .frame(width: b.rect.width, height: b.rect.height)
                    .background(fill(b.kind), in: RoundedRectangle(cornerRadius: 7 * scale, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7 * scale, style: .continuous).stroke(color.opacity(0.35), lineWidth: 0.8))
                    .position(x: b.rect.midX, y: b.rect.midY)
            }
        }
    }
}

/// Carte de note en marge (titre coloré + texte).
struct SideNoteCard: View {
    let note: SideNote
    let scale: CGFloat
    let fontSize: CGFloat

    var body: some View {
        let color = Color(hex: note.kind.colorHex)
        VStack(alignment: .leading, spacing: SideNoteLayout.bulletGap * scale) {
            HStack(spacing: 6 * scale) {
                Image(systemName: note.kind.icon)
                    .font(.system(size: 8.5 * scale, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 16 * scale, height: 16 * scale)
                    .background(color, in: Circle())
                Text(note.kind.title.uppercased())
                    .font(.system(size: max(5.5, 8.5 * scale), weight: .heavy))
                    .tracking(0.6 * scale)
                    .foregroundStyle(color)
            }
            .frame(height: SideNoteLayout.header * scale - SideNoteLayout.bulletGap * scale, alignment: .leading)
            if note.showsDetailOnPage {
                Text(Self.styled(note.details))
                    .font(.system(size: fontSize * 0.95))
                    .lineSpacing(1.5 * scale)
                    .foregroundStyle(.black.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array((note.showsDetailOnPage ? [] : note.bullets).enumerated()), id: \.offset) { _, b in
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Circle().fill(color.opacity(0.7))
                        .frame(width: 4 * scale, height: 4 * scale)
                        .frame(width: SideNoteLayout.indent * scale, alignment: .leading)
                    Text(Self.styled(b))
                        .font(.system(size: fontSize * 0.95))
                        .lineSpacing(1.5 * scale)
                        .foregroundStyle(.black.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(SideNoteLayout.padding * scale)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.06), in: RoundedRectangle(cornerRadius: 9 * scale, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9 * scale, style: .continuous)
                .stroke(color.opacity(0.18), lineWidth: 0.6)
        )
    }

    /// Mots-clés en **gras** (Markdown simple renvoyé par l'IA).
    static func styled(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(s)
    }
}

/// Images libres posées sur la page.
struct FreeImagesView: View {
    let images: [PageImage]
    let files: [UUID: UIImage]
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(images) { img in
                if let ui = files[img.id] {
                    Image(uiImage: ui).resizable()
                        .frame(width: img.width, height: img.height)
                        .rotationEffect(.radians(img.rotation ?? 0))
                        .position(img.center)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Fond de page : teinte (blanc, crème), grain éventuel, motif.
struct PaperBackground: View {
    let style: PaperStyle
    let tone: PaperTone
    var body: some View {
        ZStack {
            Color(hex: tone.hex)
            if tone == .grain {
                Image(uiImage: PaperGrain.texture)
                    .resizable(resizingMode: .tile)
                    .opacity(0.55)
            }
            PaperPattern(style: style, dark: tone.isDark)
        }
    }
}

/// Aperçu « zoomé » d'un papier (on voit vraiment les lignes, les carreaux ou les points).
struct PaperPreview: View {
    let style: PaperStyle
    let tone: PaperTone

    var body: some View {
        let dark = tone.isDark
        ZStack {
            Color(hex: tone.hex)
            if tone == .grain {
                Image(uiImage: PaperGrain.texture).resizable(resizingMode: .tile).opacity(0.7)
            }
            Canvas { ctx, size in
                let step: CGFloat = 10
                let line = dark ? Color.white.opacity(0.35) : Color(red: 0.55, green: 0.68, blue: 0.88)
                let gridColor = dark ? Color.white.opacity(0.28) : Color(white: 0.72)
                switch style {
                case .blank:
                    break
                case .lined:
                    var p = Path()
                    var y = step * 1.6
                    while y < size.height { p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y)); y += step }
                    ctx.stroke(p, with: .color(line), lineWidth: 1)
                    var m = Path()
                    m.move(to: CGPoint(x: size.width * 0.18, y: 0)); m.addLine(to: CGPoint(x: size.width * 0.18, y: size.height))
                    ctx.stroke(m, with: .color(Color(red: 0.9, green: 0.45, blue: 0.45).opacity(0.7)), lineWidth: 1)
                case .grid:
                    var p = Path()
                    var v: CGFloat = step / 2
                    while v < max(size.width, size.height) {
                        p.move(to: CGPoint(x: v, y: 0)); p.addLine(to: CGPoint(x: v, y: size.height))
                        p.move(to: CGPoint(x: 0, y: v)); p.addLine(to: CGPoint(x: size.width, y: v))
                        v += step
                    }
                    ctx.stroke(p, with: .color(gridColor), lineWidth: 0.8)
                case .dotted:
                    var y = step / 2
                    while y < size.height {
                        var x = step / 2
                        while x < size.width {
                            ctx.fill(Path(ellipseIn: CGRect(x: x - 1.1, y: y - 1.1, width: 2.2, height: 2.2)), with: .color(gridColor))
                            x += step
                        }
                        y += step
                    }
                case .keyboard:
                    // Quelques lignes de « texte » tapé.
                    for k in 0..<6 {
                        let w = size.width * (k == 0 ? 0.55 : (k % 3 == 2 ? 0.45 : 0.72))
                        let r = CGRect(x: size.width * 0.14, y: 10 + CGFloat(k) * 9 + (k == 0 ? 0 : 4), width: w, height: k == 0 ? 5 : 3)
                        ctx.fill(Path(roundedRect: r, cornerRadius: 1.5), with: .color((dark ? Color.white : Color.black).opacity(k == 0 ? 0.6 : 0.3)))
                    }
                }
            }
        }
    }
}

/// Texture de grain générée une fois (bruit aléatoire léger, en mosaïque).
enum PaperGrain {
    static let texture: UIImage = {
        let size = CGSize(width: 128, height: 128)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            var rng = SystemRandomNumberGenerator()
            for _ in 0..<1400 {
                let x = CGFloat.random(in: 0..<128, using: &rng), y = CGFloat.random(in: 0..<128, using: &rng)
                let dark = Bool.random(using: &rng)
                (dark ? UIColor(white: 0.35, alpha: 0.10) : UIColor(white: 1, alpha: 0.5)).setFill()
                ctx.fill(CGRect(x: x, y: y, width: 1, height: 1))
            }
        }
    }()
}

/// Page de couverture : couleur du carnet, titre, date.
/// Styles de page de garde.
enum CoverStyle: String, CaseIterable, Identifiable {
    case classic, minimal, band, framed, gradient, notebook
    case edition, silence, colophon, intervalle
    // Collection Horizons 2026 (validée, maquette docs/design/proposals/collection-2026.html)
    case aurora, bauhaus, topo, arch, wave, riso
    var id: String { rawValue }
    var label: String {
        switch self {
        case .classic: return "Classique"
        case .minimal: return "Minimal"
        case .band: return "Bandeau"
        case .framed: return "Encadré"
        case .gradient: return "Dégradé"
        case .notebook: return "Carnet à élastique"
        case .edition: return "Édition"
        case .silence: return "Silence"
        case .colophon: return "Colophon"
        case .intervalle: return "Intervalle"
        case .aurora: return "Aurore"
        case .bauhaus: return "Bauhaus"
        case .topo: return "Topographie"
        case .arch: return "Arche"
        case .wave: return "Onde"
        case .riso: return "Risographie"
        }
    }
}

/// Étiquette du titre de la couverture (choisie à part du style ; « Auto » = celle du style).
enum CoverLabel: String, CaseIterable, Identifiable {
    case card, capsule, tag, ribbon, outline
    case cartouche, finePill
    case tab, stamp, ticket, sticky, frost, underline   // collection Horizons 2026
    case noLabel = "none"                 // pas d'étiquette : le titre seul
    var id: String { rawValue }
    var label: String {
        switch self {
        case .card: return "Carte"
        case .capsule: return "Pastille"
        case .tag: return "Étiquette"
        case .ribbon: return "Ruban"
        case .outline: return "Cadre"
        case .cartouche: return "Cartouche"
        case .finePill: return "Pastille fine"
        case .tab: return "Onglet"
        case .stamp: return "Tampon"
        case .ticket: return "Ticket"
        case .sticky: return "Post-it"
        case .frost: return "Givre"
        case .underline: return "Trait"
        case .noLabel: return "Aucune"
        }
    }
}

/// Page de couverture : couleur du carnet, titre, date, dans le style choisi.
struct CoverPageView: View {
    let cover: CoverInfo
    let tone: PaperTone

    private var style: CoverStyle { cover.style.flatMap(CoverStyle.init(rawValue:)) ?? .classic }
    private func titleFont(_ size: CGFloat) -> Font {
        cover.font == nil ? .system(size: size, weight: .bold, design: .serif) : NoteFonts.font(cover.font, size: size, bold: true)
    }
    private var date: String { cover.date.formatted(.dateTime.month(.wide).year()) }
    /// Étiquette choisie (nil : « Auto », la couverture du style telle qu'elle a toujours été).
    private var chosenLabel: CoverLabel? {
        guard let raw = cover.label, CoverLayout.labels.contains(raw) else { return nil }
        return CoverLabel(rawValue: raw)
    }

    var body: some View {
        if isStudio {
            studioCover
        } else if isHorizons {
            horizonsCover
        } else if let label = chosenLabel {
            ZStack {
                styleBackground
                labeledTitle(label)
            }
            .frame(width: PageMetrics.width, height: PageMetrics.minHeight)
            .clipped()
            .environment(\.colorScheme, .light)
        } else {
            autoCover
        }
    }

    private var isStudio: Bool {
        switch style {
        case .edition, .silence, .colophon, .intervalle: return true
        default: return false
        }
    }

    private var isHorizons: Bool { Collection2026.styles.contains(style.rawValue) }

    private var studioInk: Color {
        switch style {
        case .edition: return Color(hex: "#282D28")
        case .intervalle: return Color(hex: "#252923")
        case .aurora, .bauhaus, .topo, .arch, .wave, .riso:
            return Color(hex: Collection2026.titleInk(style: style.rawValue, hex: cover.colorHex))
        default: return studioOnColor
        }
    }

    private var studioOnColor: Color {
        Color(hex: CoverLayout.studioLightText(cover.colorHex) ? "#F6F3EB" : "#222720")
    }

    private func studioFont(_ size: CGFloat) -> Font {
        NoteFonts.font(cover.font ?? "system-serif", size: size)
    }

    private var studioTitleSize: CGFloat {
        switch style {
        case .edition: return 0.104
        case .colophon: return 0.086
        default: return 0.096
        }
    }

    /// Proportions de la maquette Studio validée le 04/12.
    private var studioCover: some View {
        let w = PageMetrics.width, h = PageMetrics.minHeight
        let color = Color(hex: cover.colorHex)
        let label = chosenLabel ?? .noLabel
        let inset = w * ((style == .edition || style == .silence) ? 0.13 : 0.11)
        let centered = style == .silence
        return ZStack(alignment: .topLeading) {
            styleBackground
            Text("Carnet · " + cover.date.formatted(.dateTime.year()))
                .font(.system(size: w * 0.03, weight: style == .edition ? .semibold : .regular))
                .tracking(w * 0.0051)
                .textCase(.uppercase)
                .foregroundStyle(style == .edition ? color : studioOnColor)
                .opacity(style == .edition ? 1 : 0.8)
                .frame(width: w - inset * 2, alignment: centered ? .center : .leading)
                .position(x: w / 2, y: (style == .edition || style == .silence) ? h * 0.91 : h * 0.092)
            Group {
                if label == .noLabel || label == .cartouche || label == .finePill {
                    studioTitle(label, width: w, centered: centered)
                } else {
                    // Les cinq étiquettes historiques gardent leurs propres formes.
                    studioHistoricalLabel(label, width: w, centered: centered)
                }
            }
            .frame(width: w - 2 * inset)
            .frame(maxHeight: h * 0.32, alignment: .center)
            .position(x: w / 2, y: studioTitleCenter(label, height: h))
        }
        .frame(width: w, height: h)
        .clipped()
        .environment(\.colorScheme, .light)
    }

    private func studioTitleCenter(_ label: CoverLabel, height: CGFloat) -> CGFloat {
        // Les titres bas sont légèrement remontés si une étiquette les encadre.
        switch style {
        case .edition: return height * 0.36
        case .silence: return height * 0.45
        case .colophon: return height * (label == .noLabel ? 0.72 : 0.70)
        case .intervalle: return height * (label == .noLabel ? 0.62 : 0.64)
        default: return height * 0.45
        }
    }

    private func studioText(width w: CGFloat, size: CGFloat, centered: Bool, ink: Color, divider: Bool = false) -> some View {
        VStack(alignment: centered ? .center : .leading, spacing: w * 0.033) {
            Text(cover.title)
                .font(studioFont(w * size))
                .tracking(-w * size * 0.045)
                .multilineTextAlignment(centered ? .center : .leading)
                .lineLimit(4)
                .minimumScaleFactor(0.35)
            if divider {
                Rectangle().fill(ink.opacity(0.65)).frame(height: w / 240)
            }
            Text(date.uppercased())
                .font(.system(size: w * 0.033))
                .tracking(w * 0.0046)
                .opacity(0.76)
        }
        .foregroundStyle(ink)
        .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
    }

    @ViewBuilder
    private func studioTitle(_ label: CoverLabel, width w: CGFloat, centered: Bool) -> some View {
        switch label {
        case .cartouche:
            studioText(width: w, size: 0.084, centered: centered, ink: Color(hex: "#282D27"))
                .padding(.horizontal, w * 0.05)
                .padding(.vertical, w * 0.055)
                .background(Color(hex: "#EEEAE0"),
                            in: RoundedRectangle(cornerRadius: CoverLayout.studioCartoucheRadius(width: w)))
        case .finePill:
            studioText(width: w, size: 0.077, centered: true, ink: studioInk)
                .padding(.horizontal, w * 0.05)
                .padding(.vertical, w * 0.04)
                .overlay {
                    RoundedRectangle(cornerRadius: w * 0.08)
                        .stroke(studioInk, lineWidth: w / 190)
                }
        default:
            studioText(width: w, size: studioTitleSize, centered: centered, ink: studioInk,
                       divider: style == .colophon)
        }
    }

    @ViewBuilder
    private func studioHistoricalLabel(_ label: CoverLabel, width w: CGFloat, centered: Bool) -> some View {
        let paper = Color(hex: tone.hex)
        let ink: Color = tone == .night ? .white : .black.opacity(0.82)
        let title = studioText(width: w, size: 0.075, centered: true,
                               ink: label == .outline ? studioInk : ink)
            .padding(.horizontal, w * 0.045).padding(.vertical, w * 0.04)
        switch label {
        case .card: title.background(paper, in: RoundedRectangle(cornerRadius: 10))
        case .capsule: title.background(paper, in: Capsule())
        case .tag:
            title.padding(.leading, w * 0.05)
                .background(CoverTagShape().fill(paper))
                .overlay(alignment: .leading) {
                    Circle().fill(Color(hex: cover.colorHex)).frame(width: 14, height: 14).padding(.leading, 24)
                }
        case .ribbon: title.background(paper)
        case .outline: title.overlay(RoundedRectangle(cornerRadius: 10).stroke(studioInk, lineWidth: 2))
        case .tab, .stamp, .ticket, .sticky, .frost, .underline:
            modernLabel(label, ink: studioInk, accent: Color(hex: cover.colorHex),
                        onPaper: style == .edition || style == .intervalle, centered: centered)
        default: studioTitle(label, width: w, centered: centered)
        }
    }

    // MARK: Collection Horizons 2026

    /// Où se pose le titre : marge latérale, distance au haut OU au bas de la page (maquette HTML).
    private var horizonsAnchor: (inset: CGFloat, top: CGFloat?, bottom: CGFloat?) {
        switch style {
        case .bauhaus: return (56, 630, nil)
        case .arch: return (70, 560, nil)
        case .wave: return (56, 110, nil)
        case .riso: return (48, 625, nil)
        default: return (56, nil, 70)          // Aurore, Topographie : en bas à gauche
        }
    }

    private var horizonsCover: some View {
        let w = PageMetrics.width, h = PageMetrics.minHeight
        let raw = style.rawValue
        let ink = Color(hex: Collection2026.titleInk(style: raw, hex: cover.colorHex))
        let onPaper = Collection2026.paperStyles.contains(raw)
        let label = chosenLabel ?? .noLabel
        let centered = style == .arch
        let anchor = horizonsAnchor
        let maxTitle = anchor.top.map { h - $0 - 40 } ?? h * 0.42
        return ZStack(alignment: .topLeading) {
            HorizonsCoverBackground(style: style, hex: cover.colorHex)
            Text("Carnet · " + cover.date.formatted(.dateTime.year()))
                .font(.system(size: 13, weight: .medium))
                .tracking(3)
                .textCase(.uppercase)
                .foregroundStyle(onPaper ? Color(hex: Collection2026.paperInk) : ink)
                .opacity(0.72)
                .offset(x: 56, y: 46)
            VStack(spacing: 0) {
                if let top = anchor.top { Color.clear.frame(height: top) } else { Spacer(minLength: 0) }
                Group {
                    if label == .noLabel {
                        horizonsText(size: 52, centered: centered, ink: ink)
                    } else if Collection2026.labels.contains(label.rawValue) {
                        modernLabel(label, ink: ink, accent: Color(hex: cover.colorHex), onPaper: onPaper, centered: centered)
                    } else {
                        // Étiquettes historiques et Studio : leurs formes habituelles.
                        studioHistoricalLabel(label, width: w, centered: true)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: maxTitle, alignment: anchor.top == nil ? .bottom : .top)
                if let bottom = anchor.bottom { Color.clear.frame(height: bottom) } else { Spacer(minLength: 0) }
            }
            .padding(.horizontal, anchor.inset)
            .frame(width: w, height: h)
        }
        .frame(width: w, height: h)
        .clipped()
        .environment(\.colorScheme, .light)
    }

    private func horizonsText(size: CGFloat, centered: Bool, ink: Color) -> some View {
        VStack(alignment: centered ? .center : .leading, spacing: 12) {
            Text(cover.title)
                .font(titleFont(size))
                .tracking(-size * 0.02)
                .multilineTextAlignment(centered ? .center : .leading)
                .lineLimit(4)
                .minimumScaleFactor(0.4)
            Text(date.uppercased())
                .font(.system(size: 13, weight: .medium))
                .tracking(2)
                .opacity(0.78)
        }
        .foregroundStyle(ink)
        .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
    }

    /// Six étiquettes Horizons, utilisables sur tous les styles. `ink` : couleur du titre posé sur la couverture
    /// (Tampon, Trait) ; les étiquettes pleines ont leur propre encre foncée (claire sur papier Nuit).
    @ViewBuilder
    private func modernLabel(_ label: CoverLabel, ink: Color, accent: Color, onPaper: Bool, centered: Bool) -> some View {
        let paper = Color(hex: tone.hex)
        let paperText: Color = tone == .night ? .white : Color(hex: "#1F2328")
        let dark = Color(hex: "#1F2328")
        switch label {
        case .tab:
            horizonsText(size: 36, centered: false, ink: paperText)
                .padding(.horizontal, 34).padding(.vertical, 30)
                .background(paper, in: RoundedRectangle(cornerRadius: 10))
                .overlay(alignment: .topLeading) {
                    Text("Carnet")
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(3)
                        .textCase(.uppercase)
                        .foregroundStyle(accent)
                        .padding(.horizontal, 16).padding(.top, 9)
                        .frame(width: 150, height: 34, alignment: .topLeading)
                        .background(paper, in: UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8))
                        .offset(y: -24)
                }
                .padding(.top, 24)
        case .stamp:
            VStack(spacing: 10) {
                Text(cover.title.uppercased())
                    .font(titleFont(28))
                    .tracking(3)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.5)
                Text(date.uppercased()).font(.system(size: 12, weight: .medium)).tracking(3)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 22).padding(.vertical, 20)
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(ink, lineWidth: 1))
            .padding(6)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(ink, lineWidth: 2.5))
            .rotationEffect(.degrees(-4))
            .frame(maxWidth: .infinity)
        case .ticket:
            VStack(spacing: 0) {
                Text(cover.title)
                    .font(titleFont(34))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.5)
                CoverLineShape()
                    .stroke(accent.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                    .frame(height: 2)
                    .padding(.top, 16).padding(.bottom, 12)
                Text(date.uppercased()).font(.system(size: 13, weight: .medium)).tracking(2).opacity(0.8)
            }
            .foregroundStyle(paperText)
            .padding(.horizontal, 40).padding(.vertical, 28)
            .frame(maxWidth: .infinity)
            .background(CoverTicketShape().fill(paper))
        case .sticky:
            horizonsText(size: 34, centered: false, ink: dark)
                .padding(.horizontal, 34).padding(.top, 34).padding(.bottom, 40)
                .background(CoverStickyShape(fold: 34).fill(Color(hex: HexColor.mix(cover.colorHex, "#FFFFFF", 0.82))))
                .overlay(alignment: .bottomTrailing) {
                    CoverFoldShape().fill(Color(hex: HexColor.mix(cover.colorHex, "#FFFFFF", 0.55))).frame(width: 34, height: 34)
                }
                .shadow(color: .black.opacity(0.18), radius: 4, y: 4)
                .rotationEffect(.degrees(2.5))
        case .frost:
            horizonsText(size: 36, centered: true, ink: dark)
                .padding(.horizontal, 34).padding(.vertical, 30)
                .background(LinearGradient(colors: [.white.opacity(0.82), .white.opacity(0.62)], startPoint: .top, endPoint: .bottom),
                            in: RoundedRectangle(cornerRadius: 24))
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(.white.opacity(0.9), lineWidth: 1.5))
        default:   // .underline
            VStack(alignment: centered ? .center : .leading, spacing: 0) {
                Text(cover.title)
                    .font(titleFont(44))
                    .tracking(-0.9)
                    .multilineTextAlignment(centered ? .center : .leading)
                    .lineLimit(4)
                    .minimumScaleFactor(0.4)
                Capsule().fill(onPaper ? accent : ink).opacity(0.9)
                    .frame(width: 120, height: 6)
                    .padding(.top, 16).padding(.bottom, 14)
                Text(date.uppercased()).font(.system(size: 13, weight: .medium)).tracking(2).opacity(0.8)
            }
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
        }
    }

    // MARK: Étiquette choisie

    /// Fond du style seul (sans le titre).
    @ViewBuilder
    private var styleBackground: some View {
        let color = Color(hex: cover.colorHex)
        switch style {
        case .classic:
            LinearGradient(colors: [color, color.opacity(0.78)], startPoint: .topLeading, endPoint: .bottomTrailing)
            HStack(spacing: 0) { Rectangle().fill(.black.opacity(0.16)).frame(width: 26); Spacer() }
        case .minimal:
            color
        case .band:
            Color(hex: tone.hex)
            VStack(spacing: 0) {
                color.frame(height: PageMetrics.minHeight * 0.38)
                Spacer()
                Rectangle().fill(color).frame(height: 10)
            }
        case .framed:
            Color(hex: tone.hex)
            RoundedRectangle(cornerRadius: 6).stroke(color, lineWidth: 3).padding(36)
            RoundedRectangle(cornerRadius: 4).stroke(color.opacity(0.6), lineWidth: 1).padding(46)
        case .gradient:
            LinearGradient(colors: [color, color.opacity(0.55), Color(hex: tone.hex)],
                           startPoint: .topTrailing, endPoint: .bottomLeading)
            Circle().fill(.white.opacity(0.12)).frame(width: 420).offset(x: 220, y: -300)
            Circle().fill(.white.opacity(0.10)).frame(width: 260).offset(x: -230, y: 260)
        case .notebook:
            color
            HStack(spacing: 0) { Spacer(); Rectangle().fill(.black.opacity(0.55)).frame(width: 14); Spacer().frame(width: 70) }
        case .edition:
            Color(hex: "#F1EEE5")
            HStack(spacing: 0) { color.frame(width: PageMetrics.width * 0.04); Spacer(minLength: 0) }
        case .silence:
            color
            Rectangle().fill(studioOnColor.opacity(0.65))
                .frame(width: PageMetrics.width * 0.10, height: PageMetrics.width / 240)
                .position(x: PageMetrics.width * 0.5, y: PageMetrics.minHeight * 0.20)
        case .colophon:
            color
            Path { path in
                let w = PageMetrics.width, h = PageMetrics.minHeight
                path.move(to: CGPoint(x: w * 0.74, y: h * 0.24))
                path.addLine(to: CGPoint(x: w * 0.74, y: h * 0.07))
                path.addLine(to: CGPoint(x: w * 0.91, y: h * 0.07))
            }.stroke(studioOnColor.opacity(0.5), lineWidth: PageMetrics.width / 240)
        case .intervalle:
            Color(hex: "#E8E5DC")
            VStack(spacing: 0) {
                color.frame(height: PageMetrics.minHeight * 0.45)
                Spacer(minLength: 0)
            }
            Rectangle().fill(studioOnColor.opacity(0.65))
                .frame(width: PageMetrics.width * 0.13, height: PageMetrics.width / 240)
                .position(x: PageMetrics.width * 0.175, y: PageMetrics.minHeight * 0.414)
        case .aurora, .bauhaus, .topo, .arch, .wave, .riso:
            HorizonsCoverBackground(style: style, hex: cover.colorHex)
        }
    }

    /// Titre et date dans l'étiquette choisie, à l'endroit habituel du style.
    private func labeledTitle(_ label: CoverLabel) -> some View {
        let color = Color(hex: cover.colorHex)
        let light = CoverLayout.lightText(style: style.rawValue, label: label.rawValue, darkPaper: tone == .night)
        let ink: Color = label == .cartouche ? Color(hex: "#282D27") : (light ? .white : .black.opacity(0.82))
        let paper = Color(hex: tone.hex)
        let text = VStack(spacing: 12) {
            Text(cover.title).font(titleFont(label == .capsule ? 26 : 30)).multilineTextAlignment(.center)
            if label != .capsule { Rectangle().frame(width: 60, height: 2).opacity(0.4) }
            Text(date).font(.system(size: 13, weight: .medium)).opacity(0.75)
        }
        .foregroundStyle(ink)
        return Group {
            switch label {
            case .card:
                text.padding(.horizontal, 34).padding(.vertical, 30)
                    .background(paper, in: RoundedRectangle(cornerRadius: 10))
                    .padding(.horizontal, 70)
            case .capsule:
                text.padding(.horizontal, 46).padding(.vertical, 22)
                    .background(paper, in: Capsule())
                    .padding(.horizontal, 56)
            case .tag:
                text.padding(.leading, 64).padding(.trailing, 34).padding(.vertical, 28)
                    .background(CoverTagShape().fill(paper))
                    .overlay(alignment: .leading) {
                        Circle().fill(color).frame(width: 14, height: 14)
                            .overlay(Circle().stroke(.black.opacity(0.25), lineWidth: 1))
                            .padding(.leading, 24)
                    }
                    .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
                    .padding(.horizontal, 60)
            case .ribbon:
                text.padding(.vertical, 28).padding(.horizontal, 40)
                    .frame(maxWidth: .infinity)
                    .background(paper)
                    .overlay(alignment: .top) { Rectangle().fill(color.opacity(0.5)).frame(height: 3) }
                    .overlay(alignment: .bottom) { Rectangle().fill(color.opacity(0.5)).frame(height: 3) }
            case .outline:
                text.padding(.horizontal, 34).padding(.vertical, 30)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(ink.opacity(0.85), lineWidth: 2))
                    .padding(.horizontal, 70)
            case .cartouche:
                studioText(width: PageMetrics.width, size: 0.084, centered: true, ink: Color(hex: "#282D27"))
                    .padding(.horizontal, PageMetrics.width * 0.05)
                    .padding(.vertical, PageMetrics.width * 0.055)
                    .background(Color(hex: "#EEEAE0"), in: RoundedRectangle(cornerRadius: CoverLayout.studioCartoucheRadius(width: PageMetrics.width)))
                    .padding(.horizontal, PageMetrics.width * 0.12)
            case .finePill:
                studioText(width: PageMetrics.width, size: 0.077, centered: true, ink: ink)
                    .padding(.horizontal, PageMetrics.width * 0.05)
                    .padding(.vertical, PageMetrics.width * 0.04)
                    .overlay(RoundedRectangle(cornerRadius: PageMetrics.width * 0.08).stroke(ink, lineWidth: PageMetrics.width / 190))
                    .padding(.horizontal, PageMetrics.width * 0.10)
            case .tab, .stamp, .ticket, .sticky, .frost, .underline:
                modernLabel(label, ink: ink, accent: color,
                            onPaper: !CoverLayout.titleOnColor(style: style.rawValue, label: label.rawValue), centered: true)
                    .padding(.horizontal, 60)
            case .noLabel:
                text.padding(.horizontal, 60)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: anchor)
        .padding(.vertical, anchorPadding)
        .offset(style == .notebook ? CGSize(width: -20, height: -140) : .zero)
    }

    /// Où le titre se pose selon le style : au centre, en bas (Minimal), dans le bandeau (Bandeau).
    private var anchor: Alignment {
        switch style {
        case .minimal: return .bottom
        case .band: return .top
        default: return .center
        }
    }
    private var anchorPadding: CGFloat {
        switch style {
        case .minimal: return 70
        case .band: return PageMetrics.minHeight * 0.19 - 70     // à peu près au milieu du bandeau
        default: return 0
        }
    }

    // MARK: « Auto » : la couverture du style, inchangée

    private var autoCover: some View {
        let color = Color(hex: cover.colorHex)
        return ZStack {
            switch style {
            case .classic:
                LinearGradient(colors: [color, color.opacity(0.78)], startPoint: .topLeading, endPoint: .bottomTrailing)
                HStack(spacing: 0) { Rectangle().fill(.black.opacity(0.16)).frame(width: 26); Spacer() }
                VStack(spacing: 14) {
                    Text(cover.title).font(titleFont(30)).multilineTextAlignment(.center)
                    Rectangle().frame(width: 60, height: 2).opacity(0.4)
                    Text(date).font(.system(size: 13, weight: .medium)).opacity(0.7)
                }
                .foregroundStyle(.black.opacity(0.82))
                .padding(.horizontal, 34).padding(.vertical, 30)
                .background(Color(hex: tone.hex), in: RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal, 70)

            case .minimal:
                color
                VStack(alignment: .leading, spacing: 10) {
                    Spacer()
                    Text(cover.title).font(titleFont(44)).multilineTextAlignment(.leading)
                    Text(date.uppercased()).font(.system(size: 12, weight: .semibold)).tracking(2).opacity(0.75)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(56)

            case .band:
                Color(hex: tone.hex)
                VStack(spacing: 0) {
                    ZStack(alignment: .bottomLeading) {
                        color
                        VStack(alignment: .leading, spacing: 8) {
                            Text(cover.title).font(titleFont(34))
                            Text(date).font(.system(size: 13, weight: .medium)).opacity(0.8)
                        }
                        .foregroundStyle(.white)
                        .padding(44)
                    }
                    .frame(height: PageMetrics.minHeight * 0.38)
                    Spacer()
                    Rectangle().fill(color).frame(height: 10)
                }

            case .framed:
                Color(hex: tone.hex)
                RoundedRectangle(cornerRadius: 6).stroke(color, lineWidth: 3).padding(36)
                RoundedRectangle(cornerRadius: 4).stroke(color.opacity(0.6), lineWidth: 1).padding(46)
                VStack(spacing: 16) {
                    Image(systemName: "book.closed.fill").font(.system(size: 30)).foregroundStyle(color)
                    Text(cover.title).font(titleFont(32)).multilineTextAlignment(.center).foregroundStyle(.black.opacity(0.82))
                    Rectangle().fill(color).frame(width: 80, height: 2)
                    Text(date).font(.system(size: 13, weight: .medium)).foregroundStyle(.black.opacity(0.6))
                }
                .padding(.horizontal, 80)

            case .gradient:
                LinearGradient(colors: [color, color.opacity(0.55), Color(hex: tone.hex)],
                               startPoint: .topTrailing, endPoint: .bottomLeading)
                Circle().fill(.white.opacity(0.12)).frame(width: 420).offset(x: 220, y: -300)
                Circle().fill(.white.opacity(0.10)).frame(width: 260).offset(x: -230, y: 260)
                VStack(spacing: 12) {
                    Text(cover.title).font(titleFont(36)).multilineTextAlignment(.center)
                    Text(date).font(.system(size: 13, weight: .semibold)).opacity(0.85)
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
                .padding(.horizontal, 60)

            case .notebook:
                color
                HStack(spacing: 0) { Spacer(); Rectangle().fill(.black.opacity(0.55)).frame(width: 14); Spacer().frame(width: 70) }
                VStack(spacing: 6) {
                    Text(cover.title).font(titleFont(24)).multilineTextAlignment(.center).foregroundStyle(.black.opacity(0.85))
                    Rectangle().fill(.black.opacity(0.15)).frame(height: 1).padding(.horizontal, 10)
                    Text(date).font(.system(size: 11, weight: .medium)).foregroundStyle(.black.opacity(0.6))
                }
                .padding(.vertical, 18).padding(.horizontal, 22)
                .frame(width: 300)
                .background(Color(hex: tone.hex), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.black.opacity(0.12), lineWidth: 1))
                .offset(x: -20, y: -140)
            case .edition, .silence, .colophon, .intervalle:
                studioCover
            case .aurora, .bauhaus, .topo, .arch, .wave, .riso:
                horizonsCover
            }
        }
        .frame(width: PageMetrics.width, height: PageMetrics.minHeight)
        .clipped()
        .environment(\.colorScheme, .light)
    }
}

/// Étiquette à bagage : coins gauches coupés en biais.
struct CoverTagShape: Shape {
    func path(in r: CGRect) -> Path {
        let c = min(26, r.height / 3)
        var p = Path()
        p.move(to: CGPoint(x: r.minX + c, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - 8, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + 8), control: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - 8))
        p.addQuadCurve(to: CGPoint(x: r.maxX - 8, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + c, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - c))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + c))
        p.closeSubpath()
        return p
    }
}

/// Motif de papier vectoriel (net à toutes les échelles, léger dans le PDF).
struct PaperPattern: View {
    let style: PaperStyle
    var dark = false
    private let spacing: CGFloat = 20

    var body: some View {
        switch style {
        case .blank:
            Color.clear
        case .lined:
            PatternShape(spacing: spacing, vertical: false, horizontal: true)
                .stroke(dark ? Color.white.opacity(0.22) : Color(red: 0.75, green: 0.82, blue: 0.92), lineWidth: 0.5)
        case .grid:
            PatternShape(spacing: spacing, vertical: true, horizontal: true)
                .stroke(dark ? Color.white.opacity(0.16) : Color(white: 0.86), lineWidth: 0.5)
        case .dotted:
            DotsShape(spacing: spacing).fill(dark ? Color.white.opacity(0.3) : Color(white: 0.7))
        case .keyboard:
            Color.clear
        }
    }
}

private struct PatternShape: Shape {
    let spacing: CGFloat
    let vertical: Bool
    let horizontal: Bool
    func path(in rect: CGRect) -> Path {
        var p = Path()
        if horizontal {
            var y = spacing * 2
            while y < rect.maxY - spacing { p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: rect.maxX, y: y)); y += spacing }
        }
        if vertical {
            var x = rect.minX + 7.5
            while x < rect.maxX { p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: rect.maxY)); x += spacing }
        }
        return p
    }
}

private struct DotsShape: Shape {
    let spacing: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path()
        var y = spacing
        while y < rect.maxY {
            var x = rect.minX + 7.5
            while x < rect.maxX { p.addEllipse(in: CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6)); x += spacing }
            y += spacing
        }
        return p
    }
}

/// Page d'un PDF importé, dessinée en vectoriel (nette au zoom et dans le PDF exporté).
struct PDFPageCanvas: View {
    let page: CGPDFPage

    var body: some View {
        Canvas { ctx, size in
            ctx.withCGContext { cg in
                cg.setFillColor(UIColor.white.cgColor)
                cg.fill(CGRect(origin: .zero, size: size))
                let box = page.getBoxRect(.cropBox)
                let rotated = page.rotationAngle % 180 != 0
                let w = rotated ? box.height : box.width, h = rotated ? box.width : box.height
                guard w > 0, h > 0 else { return }
                cg.saveGState()
                // Repère PDF (origine en bas à gauche) → repère de la vue.
                cg.translateBy(x: 0, y: size.height)
                cg.scaleBy(x: size.width / w, y: -size.height / h)
                let t = page.getDrawingTransform(.cropBox, rect: CGRect(x: 0, y: 0, width: w, height: h),
                                                 rotate: 0, preserveAspectRatio: true)
                cg.concatenate(t)
                cg.drawPDFPage(page)
                cg.restoreGState()
            }
        }
    }
}

/// Tableaux de la page (affichage et export PDF).
struct TablesLayer: View {
    let tables: [PageTable]
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(tables) { t in
                Self.single(t)
                    .rotationEffect(.radians(t.rotation ?? 0))
                    .position(x: t.frame.midX, y: t.frame.midY)
            }
        }
        .allowsHitTesting(false)
    }

    static func single(_ t: PageTable) -> some View {
        TableGrid(table: t, cell: { r, c in
            Text(t.cells.indices.contains(r) && t.cells[r].indices.contains(c) ? t.cells[r][c] : "")
                .font(.system(size: t.fontSize, weight: (t.headerRow && r == 0) ? .semibold : .regular))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(PageTable.padding)
        })
    }
}

/// Grille d'un tableau : traits fins, ligne d'en-tête teintée ; le contenu des cases est fourni.
struct TableGrid<Cell: View>: View {
    let table: PageTable
    @ViewBuilder let cell: (Int, Int) -> Cell

    var body: some View {
        let heights = table.rowHeights
        let color = Color(hex: table.colorHex)
        let header = Color(hex: table.headerHex ?? table.colorHex)
        VStack(spacing: 0) {
            ForEach(0..<table.rows, id: \.self) { r in
                HStack(spacing: 0) {
                    ForEach(0..<table.columns, id: \.self) { c in
                        cell(r, c)
                            .frame(width: table.columnWidths[c], height: heights[r])
                            .background(table.headerRow && r == 0 ? header.opacity(table.headerHex == nil ? 0.12 : 0.35) : Color.clear)
                            .overlay(Rectangle().stroke(color.opacity(0.55), lineWidth: 0.6))
                    }
                }
            }
        }
        .frame(width: table.width, height: table.height, alignment: .topLeading)
        .overlay(Rectangle().stroke(color.opacity(0.8), lineWidth: 1))
        .environment(\.colorScheme, .light)
    }
}

/// Page à cadres du mode cours : zones de notes (teinte légère, alignées sur chaque diapo) et, à l'écran,
/// cadres vides en pointillés avec « Diapo suivante » sur le prochain. À l'export, seules les zones restent.
struct LectureFramesView: View {
    let template: LectureTemplate
    let filled: Set<Int>
    var hints = false
    var appearance: LectureNoteAppearance? = nil
    var overrides: [Int: LectureNoteOverride] = [:]
    @AppStorage(LectureTemplate.noteFramesKey) private var noteFrames = true

    var body: some View {
        let f = template.frames
        let next = LectureGrid.nextSlot(filled: filled, count: f.slots.count)
        ZStack(alignment: .topLeading) {
            Color.clear
            let style = appearance ?? LectureNoteAppearance(visible: noteFrames)
            if style.visible {
                ForEach(Array(template.noteRegions.enumerated()), id: \.offset) { index, region in
                    let resolved = style.resolved(overrides[index])
                    let outline = LectureNoteOutline.path(for: region, radius: 6)
                    outline.fill(resolved.drawsFill ? Theme.lavender.opacity(0.16) : .clear)
                        .overlay(outline.stroke(resolved.drawsBorder ? Theme.lavender.opacity(0.55) : .clear, lineWidth: 0.6))
                        .frame(width: template.pageSize.width, height: template.pageSize.height, alignment: .topLeading)
                }
            }
            if hints {
                ForEach(Array(f.slots.enumerated()), id: \.offset) { i, r in
                    if !filled.contains(i) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(i == next ? Theme.ink.opacity(0.55) : Theme.ink.opacity(0.22),
                                    style: StrokeStyle(lineWidth: i == next ? 1.4 : 0.8, dash: [6, 4]))
                            .background(Theme.lavender.opacity(i == next ? 0.10 : 0.04), in: RoundedRectangle(cornerRadius: 4))
                            .overlay {
                                if i == next {
                                    Label("Diapo suivante", systemImage: "camera")
                                        .font(.system(size: max(9, min(14, r.width / 14)), weight: .semibold))
                                        .foregroundStyle(Theme.ink.opacity(0.7))
                                }
                            }
                            .frame(width: r.width, height: r.height)
                            .offset(x: r.minX, y: r.minY)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
