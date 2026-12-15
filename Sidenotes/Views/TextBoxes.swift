import SwiftUI
import UIKit

/// Calque des zones de texte d'une page : touche une zone vide pour en créer une,
/// déplace (poignée ✥), élargis (poignée ↔), supprime (×).
struct TextBoxesLayer: View {
    @Binding var boxes: [TextBox]
    @Binding var selectedID: UUID?
    @Binding var focusID: UUID?
    let interactive: Bool
    let onAdd: (CGPoint) -> Void
    let onFinish: (UUID) -> Void
    let onDelete: (UUID) -> Void
    let onCommit: () -> Void
    var onDragging: (Bool) -> Void = { _ in }
    var pageWidth: CGFloat = PageMetrics.width
    /// Hauteur de la page : les zones « ajustées » réduisent leur police pour ne pas dépasser le bas.
    var pageHeight: CGFloat = PageMetrics.minHeight
    /// Poignées à taille d'écran constante (inverse du zoom de la page).
    var handleScale: CGFloat = 1
    /// RG-177 : page de cours : le texte se place presque au bord, comme les diapos.
    var lecturePage = false
    @FocusState private var focused: UUID?
    @State private var lectureFocus: UUID?

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .named("page")) { p in
                    guard interactive else { return }
                    if let id = selectedID {
                        // Terminer la zone une seule fois (le changement de focus le ferait aussi), après la mise à jour.
                        selectedID = nil
                        if lectureFocus == id { lectureFocus = nil }
                        else if focused == id { focused = nil } else { DispatchQueue.main.async { onFinish(id) } }
                    } else {
                        onAdd(p)
                    }
                }
            // Liaison par identifiant : une zone vide retirée ne fait plus planter l'affichage.
            ForEach(boxes) { box in
                EditableTextBox(box: binding(for: box.id, fallback: box),
                                pageHeight: pageHeight,
                                pageWidth: pageWidth,
                                handleScale: handleScale,
                                lecturePage: lecturePage,
                                isSelected: interactive && selectedID == box.id,
                                focused: $focused,
                                lectureFocused: lectureFocus == box.id,
                                onLectureFocus: { focused = nil; lectureFocus = box.id; selectedID = box.id },
                                onLectureBlur: { if lectureFocus == box.id { lectureFocus = nil } },
                                onSelect: { selectedID = box.id },
                                onCommit: onCommit,
                                onDragging: onDragging,
                                onDelete: { onDelete(box.id) })
                    .allowsHitTesting(interactive)
            }
        }
        .coordinateSpace(name: "page")
        .onChange(of: focused) { old, new in
            if let new { lectureFocus = nil; selectedID = new }
            if let old, old != new { DispatchQueue.main.async { onFinish(old) } }
        }
        .onChange(of: lectureFocus) { old, new in
            if let new { selectedID = new }
            if let old, old != new { DispatchQueue.main.async { onFinish(old) } }
        }
        .onChange(of: selectedID) { _, value in
            if let active = lectureFocus, value != active { lectureFocus = nil }
        }
        .onChange(of: focusID) { _, id in claimFocus(id) }
        .onAppear { claimFocus(focusID) }
    }

    private func binding(for id: UUID, fallback: TextBox) -> Binding<TextBox> {
        Binding(get: { boxes.first { $0.id == id } ?? fallback },
                set: { new in if let i = boxes.firstIndex(where: { $0.id == id }) { boxes[i] = new } })
    }

    private func claimFocus(_ id: UUID?) {
        guard let id, boxes.contains(where: { $0.id == id }) else { return }
        DispatchQueue.main.async {
            guard focusID == id else { return }
            if boxes.first(where: { $0.id == id })?.lectureNoteLayout != nil {
                focused = nil
                lectureFocus = id
                selectedID = id
            } else {
                lectureFocus = nil
                focused = id
            }
            focusID = nil
        }
    }
}

private struct EditableTextBox: View {
    @Binding var box: TextBox
    let pageHeight: CGFloat
    let pageWidth: CGFloat
    let handleScale: CGFloat
    let lecturePage: Bool
    let isSelected: Bool
    var focused: FocusState<UUID?>.Binding
    var lectureFocused: Bool
    var onLectureFocus: () -> Void
    var onLectureBlur: () -> Void
    let onSelect: () -> Void
    let onCommit: () -> Void
    let onDragging: (Bool) -> Void
    let onDelete: () -> Void
    @State private var moveStart: CGPoint?
    @State private var widthStart: CGFloat?
    @State private var heightStart: CGFloat?
    @State private var fullNote = false

    @ViewBuilder var body: some View {
        if let layout = box.lectureNoteLayout {
            lectureBody(layout)
        } else {
            ordinaryBody
        }
    }

    private func lectureBody(_ layout: LectureNoteLayout) -> some View {
        LectureNoteEditor(box: $box, layout: layout, wantsFocus: lectureFocused && !fullNote,
                          onFocus: onLectureFocus, onBlur: { if !fullNote { onLectureBlur() } })
            .frame(width: layout.bounds.width, height: layout.bounds.height)
            .contentShape(LectureNoteShape(layout: layout))
            .overlay {
                LectureNoteShape(layout: layout).strokeBorderForNote(isSelected: isSelected)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .bottomTrailing) {
                if isSelected {
                    Button { fullNote = true } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 12, weight: .semibold)).padding(8)
                            .background(.regularMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Ouvrir le texte complet du bloc")
                    .padding(3)
                }
            }
            .sheet(isPresented: $fullNote, onDismiss: onCommit) {
                NavigationStack {
                    TextEditor(text: $box.text)
                        .font(NoteFonts.font(box.fontFamily, size: max(14, box.fontSize)))
                        .padding()
                        .navigationTitle("Notes de la diapo")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) {
                            Button("OK") { fullNote = false }
                        } }
                }
            }
            .position(x: layout.bounds.midX, y: layout.bounds.midY)
    }

    @ViewBuilder private var ordinaryBody: some View {
        let lay = box.fitted(pageHeight: pageHeight)
        let ai = box.ai == true
        Group {
            if ai && !isSelected {
                // Zone de l'IA au repos : gras rendu ; touchée (outil Texte) : modifiable.
                Text(TextBoxText.rich(box.text))
                    .frame(width: box.width, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                TextField("Texte", text: $box.text, axis: .vertical)
                    .focused(focused, equals: box.id)
                    .frame(width: box.width, alignment: .leading)
            }
        }
            .font(NoteFonts.font(box.fontFamily, size: lay.fontSize))
            .foregroundStyle(Color(hex: box.colorHex))
            .frame(minHeight: max((box.boxHeight ?? 0) - 12, 0), alignment: .top)   // hauteur choisie à la main
            .padding(6)
            .background { if ai { AIBoxBackground() } }
            .background(isSelected ? Color.indigo.opacity(0.06) : .clear)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(isSelected ? Color.indigo : .clear, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            )
            .overlay(alignment: .topLeading) {
                if isSelected {
                    handle("arrow.up.and.down.and.arrow.left.and.right")
                        .offset(x: -16 * handleScale, y: -16 * handleScale)
                        .gesture(DragGesture(coordinateSpace: .named("page"))
                            .onChanged { v in
                                let s = moveStart ?? box.center
                                if moveStart == nil { moveStart = s; onDragging(true) }
                                var moved = box
                                moved.center = CGPoint(x: s.x + v.translation.width, y: s.y + v.translation.height)
                                if let bottom = TextPlacementMargins.bottomToStore(lecture: lecturePage) { moved.fitBottom = bottom }
                                // RG-173 : cadre tel qu'affiché ; une zone ajustée descend en réduisant sa police
                                // au lieu de rebondir vers le haut.
                                let frame = NotebookEditorModel.frame(of: moved, pageHeight: pageHeight).rotatedBounds(moved.rotation)
                                let d = PageContainment.translation(for: frame, in: CGSize(width: pageWidth, height: pageHeight),
                                                                    inset: TextPlacementMargins.inset(lecture: lecturePage))
                                moved.center.x += d.x; moved.center.y += d.y
                                box = moved
                            }
                            .onEnded { _ in moveStart = nil; onDragging(false); onCommit() })
                }
            }
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    handle("xmark", tint: .red).offset(x: 16 * handleScale, y: -16 * handleScale).onTapGesture { onDelete() }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if isSelected {
                    handle("arrow.left.and.right")
                        .offset(x: 16 * handleScale, y: 16 * handleScale)
                        .gesture(DragGesture(coordinateSpace: .named("page"))
                            .onChanged { v in
                                let s = widthStart ?? box.width
                                widthStart = s
                                box.width = min(max(s + v.translation.width, 60),
                                                TextPlacementMargins.maxTextWidth(pageWidth: pageWidth, lecture: lecturePage))
                            }
                            .onEnded { _ in widthStart = nil; onCommit() })
                }
            }
            .overlay(alignment: .bottom) {
                if isSelected {
                    // Hauteur de la zone : plus haute (place pour écrire) ; jamais plus petite que son texte.
                    handle("arrow.up.and.down")
                        .offset(y: 16 * handleScale)
                        .gesture(DragGesture(coordinateSpace: .named("page"))
                            .onChanged { v in
                                let s = heightStart ?? lay.frame.height
                                heightStart = s
                                if let bottom = TextPlacementMargins.bottomToStore(lecture: lecturePage), box.fitBottom != bottom {
                                    box.fitBottom = bottom
                                }
                                var text = box
                                text.boxHeight = nil
                                let natural = text.fitted(pageHeight: pageHeight).frame.height
                                let h = min(max(s + v.translation.height, 30),
                                            TextPlacementMargins.maxBoxHeight(pageHeight: pageHeight, lecture: lecturePage))
                                let before = box.fitted(pageHeight: pageHeight).frame.height
                                box.boxHeight = h > natural + 1 ? h : nil
                                if box.autoFit != true && box.ai != true {   // zone placée par son centre : le haut ne bouge pas
                                    box.center.y += (box.fitted(pageHeight: pageHeight).frame.height - before) / 2
                                }
                            }
                            .onEnded { _ in heightStart = nil; onCommit() })
                }
            }
            .rotationEffect(.radians(box.rotation ?? 0))
            // Zone ajustée : son haut reste en place quand la police se réduit.
            .position(box.autoFit == true ? CGPoint(x: lay.frame.midX, y: lay.frame.midY) : box.center)
            .onTapGesture { onSelect() }
            .onDisappear { if moveStart != nil { onDragging(false) } }
    }

    private func handle(_ icon: String, tint: Color = .indigo) -> some View {
        Image(systemName: icon)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 24, height: 24)
            .background(tint, in: Circle())
            .frame(width: 40, height: 40)
            .contentShape(Circle())
            .scaleEffect(handleScale)
    }
}

/// Forme locale : l'angle vide ne reçoit ni texte, ni interaction.
private struct LectureNoteShape: Shape {
    let layout: LectureNoteLayout
    func path(in rect: CGRect) -> Path {
        guard let c = layout.cutout else { return Path(roundedRect: rect, cornerRadius: 4) }
        return Path { p in
            p.move(to: CGPoint(x: c.maxX, y: 0))
            p.addLine(to: CGPoint(x: rect.maxX, y: 0))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addLine(to: CGPoint(x: 0, y: rect.maxY))
            p.addLine(to: CGPoint(x: 0, y: c.maxY))
            p.addLine(to: CGPoint(x: c.maxX, y: c.maxY))
            p.closeSubpath()
        }
    }
    func strokeBorderForNote(isSelected: Bool) -> some View {
        stroke(isSelected ? Color.indigo : .clear, style: StrokeStyle(lineWidth: 0.8, dash: [4, 3]))
    }
}

/// TextKit 1 : même exclusion géométrique en édition et dans l'export.
private enum LectureNoteTypesetting {
    static func configure(_ container: NSTextContainer, layout: LectureNoteLayout) {
        container.lineFragmentPadding = 0
        container.maximumNumberOfLines = 0
        container.lineBreakMode = .byWordWrapping
        container.size = layout.innerSize
        container.exclusionPaths = layout.textExclusion.map { [UIBezierPath(rect: $0)] } ?? []
    }

    static func build(_ box: TextBox, layout: LectureNoteLayout, size: CGFloat)
        -> (NSTextStorage, NSLayoutManager, NSTextContainer) {
        let storage = NSTextStorage(string: box.text, attributes: [
            .font: NoteFonts.uiFont(box.fontFamily, size: size),
            .foregroundColor: UIColor(Color(hex: box.colorHex))
        ])
        let manager = NSLayoutManager()
        manager.usesFontLeading = true
        let container = NSTextContainer(size: layout.innerSize)
        configure(container, layout: layout)
        manager.addTextContainer(container)
        storage.addLayoutManager(manager)
        manager.ensureLayout(for: container)
        return (storage, manager, container)
    }

    static func fits(_ typeset: (NSTextStorage, NSLayoutManager, NSTextContainer)) -> Bool {
        let (_, manager, container) = typeset
        return manager.glyphRange(for: container).length >= manager.numberOfGlyphs
            && manager.usedRect(for: container).maxY <= container.size.height + 0.5
    }

    /// Une police peut diminuer dans son propre bloc, jamais faire déborder le texte
    /// dans un autre bloc. Le texte complet reste éditable dans la fenêtre dédiée.
    static func fontSize(_ box: TextBox, layout: LectureNoteLayout) -> CGFloat {
        let preferred = max(0.5, box.fontSize)
        if fits(build(box, layout: layout, size: preferred)) { return preferred }
        var lo: CGFloat = min(preferred, 0.5), hi = preferred
        for _ in 0..<8 {
            let mid = (lo + hi) / 2
            if fits(build(box, layout: layout, size: mid)) { lo = mid } else { hi = mid }
        }
        return lo
    }
}

private final class LectureNoteTextView: UITextView {
    var cutout: CGRect?
    /// RG-178 : la taille vient toujours du bloc, jamais du texte. Sans défilement, un UITextView annonce
    /// la largeur de sa plus longue ligne non coupée : SwiftUI l'élargissait (centré) au fil de la frappe
    /// et le texte glissait vers la gauche, sur la diapo.
    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: UIView.noIntrinsicMetric)
    }
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        super.point(inside: point, with: event) && cutout?.contains(point) != true
    }
}

private struct LectureNoteEditor: UIViewRepresentable {
    @Binding var box: TextBox
    let layout: LectureNoteLayout
    let wantsFocus: Bool
    let onFocus: () -> Void
    let onBlur: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> LectureNoteTextView {
        let view = LectureNoteTextView(frame: .zero, textContainer: nil)
        // Accès explicite au layoutManager : TextKit 1, comme le rendu statique.
        _ = view.layoutManager
        view.backgroundColor = .clear
        view.isOpaque = false
        view.delegate = context.coordinator
        view.isScrollEnabled = false
        for axis in [NSLayoutConstraint.Axis.horizontal, .vertical] {      // RG-178 : jamais plus grand que le bloc
            view.setContentCompressionResistancePriority(.defaultLow, for: axis)
            view.setContentHuggingPriority(.defaultLow, for: axis)
        }
        view.textContainerInset = UIEdgeInsets(top: layout.inset, left: layout.inset, bottom: layout.inset, right: layout.inset)
        view.textContainer.widthTracksTextView = false
        view.textContainer.heightTracksTextView = false
        view.cutout = layout.cutout
        view.accessibilityLabel = "Notes de la diapo \(layout.index + 1)"
        LectureNoteTypesetting.configure(view.textContainer, layout: layout)
        view.text = box.text
        return view
    }

    /// RG-178 : exactement la taille du bloc, quel que soit le texte (même règle que les pages clavier).
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LectureNoteTextView, context: Context) -> CGSize? {
        layout.editorSize
    }

    func updateUIView(_ view: LectureNoteTextView, context: Context) {
        let c = context.coordinator
        c.parent = self
        if view.markedTextRange == nil {
            if view.text != box.text {
                let previous = view.selectedRange
                view.text = box.text
                let length = (box.text as NSString).length
                let start = min(previous.location, length)
                view.selectedRange = NSRange(location: start, length: min(previous.length, length - start))
            }
            if c.styledBox != box {
                c.styledBox = box
                view.font = NoteFonts.uiFont(box.fontFamily, size: LectureNoteTypesetting.fontSize(box, layout: layout))
                view.textColor = UIColor(Color(hex: box.colorHex))
                view.tintColor = UIColor(Color(hex: box.colorHex))
                LectureNoteTypesetting.configure(view.textContainer, layout: layout)
            }
        }
        if wantsFocus && !view.isFirstResponder {
            DispatchQueue.main.async { [weak view, weak c] in
                guard let view, let c, c.parent.wantsFocus, view.window != nil else { return }
                view.becomeFirstResponder()
            }
        } else if !wantsFocus && view.isFirstResponder {
            view.resignFirstResponder()
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: LectureNoteEditor
        var styledBox: TextBox?
        init(_ parent: LectureNoteEditor) { self.parent = parent }
        func textViewDidChange(_ textView: UITextView) {
            parent.box.text = textView.text ?? ""
        }
        func textViewDidBeginEditing(_ textView: UITextView) { parent.onFocus() }
        func textViewDidEndEditing(_ textView: UITextView) { parent.onBlur() }
    }
}

/// Canvas partagé avec l'export PDF/PNG ; UIKit ne doit pas être rasterisé via UIViewRepresentable.
private struct LectureNoteStaticText: View {
    let box: TextBox
    let layout: LectureNoteLayout

    var body: some View {
        Canvas { ctx, _ in
            let font = LectureNoteTypesetting.fontSize(box, layout: layout)
            let typeset = LectureNoteTypesetting.build(box, layout: layout, size: font)
            let (_, manager, container) = typeset
            let glyphs = manager.glyphRange(for: container)
            ctx.withCGContext { context in
                UIGraphicsPushContext(context)
                defer { UIGraphicsPopContext() }
                let origin = CGPoint(x: layout.inset, y: layout.inset)
                manager.drawBackground(forGlyphRange: glyphs, at: origin)
                manager.drawGlyphs(forGlyphRange: glyphs, at: origin)
                if !LectureNoteTypesetting.fits(typeset) {
                    let warning = "Texte complet dans le carnet"
                    let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 7), .foregroundColor: UIColor.systemRed]
                    let size = (warning as NSString).size(withAttributes: attributes)
                    (warning as NSString).draw(at: CGPoint(x: max(layout.inset, layout.bounds.width - size.width - layout.inset),
                                                          y: max(layout.inset, layout.bounds.height - size.height - layout.inset)),
                                              withAttributes: attributes)
                }
                // Conserver le stockage pendant le dessin TextKit (le manager ne le retient pas).
                withExtendedLifetime(typeset.0) {}
            }
        }
        .frame(width: layout.bounds.width, height: layout.bounds.height)
        .accessibilityLabel(box.text)
    }
}

/// Texte écrit par l'IA (zones, volet IA, discussion) : RG-170, le markdown complet
/// (titres, puces, tableaux, code, formules simples) est mis en forme au lieu
/// d'afficher ses symboles ; le texte enregistré reste inchangé.
enum TextBoxText {
    static func rich(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: AIMarkdown.inlineMarkdown(s),
                               options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(AIMarkdown.plain(s))
    }
}

/// Fond discret des zones écrites par l'IA : lavande très claire et liseré à gauche.
struct AIBoxBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Theme.lavender.opacity(0.2))
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 1.5).fill(Theme.lavenderDeep).frame(width: 3).padding(.vertical, 4)
            }
    }
}

/// Zone de texte figée (export, aperçu de la sélection) : même rendu que sur la page.
struct TextBoxStaticView: View {
    let box: TextBox
    var pageHeight: CGFloat = PageMetrics.minHeight
    var offset: CGPoint = .zero

    @ViewBuilder var body: some View {
        if let layout = box.lectureNoteLayout {
            LectureNoteStaticText(box: box, layout: layout)
                .position(x: layout.bounds.midX - offset.x, y: layout.bounds.midY - offset.y)
        } else {
            ordinaryBody
        }
    }

    @ViewBuilder private var ordinaryBody: some View {
        let lay = box.fitted(pageHeight: pageHeight)
        let c = box.autoFit == true ? CGPoint(x: lay.frame.midX, y: lay.frame.midY) : box.center
        Text(box.ai == true ? TextBoxText.rich(box.text) : AttributedString(box.text))
            .underline(box.linkURL != nil)
            .font(NoteFonts.font(box.fontFamily, size: lay.fontSize))
            .foregroundStyle(Color(hex: box.colorHex))
            .frame(width: box.width, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: max((box.boxHeight ?? 0) - 12, 0), alignment: .top)
            .padding(6)
            .background { if box.ai == true { AIBoxBackground() } }
            .rotationEffect(.radians(box.rotation ?? 0))
            .position(x: c.x - offset.x, y: c.y - offset.y)
    }
}

/// Style de la zone sélectionnée : couleur, taille, suppression.
struct TextBoxStyleBar: View {
    @Binding var box: TextBox
    let onCommit: () -> Void
    let onDelete: () -> Void
    /// Taille affichée (une zone ajustée près du bas de la page peut être plus petite que sa taille voulue).
    var shownSize: CGFloat?
    /// RG-173 : A− / A+ gérés par le modèle (la zone remonte si la taille choisie ne tient pas).
    var onStep: ((Bool) -> Void)?
    @State private var showFonts = false

    var body: some View {
        HStack(spacing: 10) {
            Button { showFonts = true } label: {
                Image(systemName: "textformat")
            }
            .accessibilityLabel("Police de la zone de texte")
            .popover(isPresented: $showFonts) {
                FontPanel(selected: box.fontFamily ?? NoteFonts.defaultID) { id in
                    box.fontFamily = id
                    onCommit()
                    showFonts = false
                }
                .presentationCompactAdaptation(.popover)
                .lavenderPanel()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ColorPalette.quick, id: \.self) { hex in
                        Circle().fill(Color(hex: hex))
                            .frame(width: 26, height: 26)
                            .overlay(Circle().stroke(.white, lineWidth: box.colorHex == hex ? 3 : 0))
                            .onTapGesture { box.colorHex = hex; onCommit() }
                    }
                    ColorPicker("", selection: Binding(get: { Color(hex: box.colorHex) },
                                                       set: { box.colorHex = $0.hexString }))
                        .labelsHidden()
                }
                .padding(.horizontal, 4)
            }
            Divider().frame(height: 26)
            Button {
                if let onStep { onStep(false) } else { box.fontSize = max(8, box.fontSize - 2); onCommit() }
            } label: { Image(systemName: "textformat.size.smaller") }
            .accessibilityLabel("Texte plus petit")
            Text(TextBoxStyleBar.sizeLabel(shownSize ?? box.fontSize)).font(.footnote.monospacedDigit()).frame(minWidth: 24)
            Button {
                if let onStep { onStep(true) } else { box.fontSize = min(48, box.fontSize + 2); onCommit() }
            } label: { Image(systemName: "textformat.size.larger") }
            .accessibilityLabel("Texte plus grand")
            Button(role: .destructive) { onDelete() } label: { Image(systemName: "trash") }
        }
        .font(.system(size: 17, weight: .semibold))
        .padding(.horizontal, 14).padding(.vertical, 10)
        .glassCapsule()
        .padding(.horizontal, 12)
    }

    static func sizeLabel(_ size: CGFloat) -> String {
        size.rounded() == size ? "\(Int(size))" : String(format: "%.1f", size)
    }
}

/// Palette de couleurs (préréglages modifiables).
enum ColorPalette {
    static var quick: [String] { Swatches.essentials }
    static var full: [String] { Swatches.essentials + Swatches.earth + Swatches.pastels }
}

/// Choix d'une couleur : palettes intégrées et palettes personnelles (créer, compléter, renommer, supprimer).
struct ColorPaletteView: View {
    @Binding var hex: String
    @State private var renaming = false
    @State private var renameExisting = false      // false : nouvelle palette ; true : renommer la palette affichée
    @State private var newName = ""
    private var store: PaletteStore { PaletteStore.shared }
    private let columns = Array(repeating: GridItem(.fixed(34), spacing: 10), count: 6)

    var body: some View {
        let palette = store.selected
        VStack(alignment: .leading, spacing: 14) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(store.all) { p in
                        Button { withAnimation(Motion.snappy) { store.selectedID = p.id } } label: {
                            Text(p.name).font(.caption.weight(.semibold))
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .foregroundStyle(p.id == palette.id ? Color.white : Color.primary)
                                .background(p.id == palette.id ? Color.indigo : Color.secondary.opacity(0.12), in: Capsule())
                        }
                    }
                    Button { newName = ""; renameExisting = false; renaming = true } label: {
                        Label("Nouvelle", systemImage: "plus").font(.caption.weight(.semibold))
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(Color.secondary.opacity(0.12), in: Capsule())
                    }
                }
            }
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(palette.colors, id: \.self) { h in
                    Circle().fill(Color(hex: h))
                        .frame(width: 34, height: 34)
                        .overlay(Circle().stroke(Color.gray.opacity(0.3), lineWidth: 0.5))
                        .overlay(Circle().stroke(Color.accentColor, lineWidth: hex == h ? 3 : 0).padding(-4))
                        .scaleEffect(hex == h ? 1.06 : 1)
                        .animation(Motion.bouncy, value: hex)
                        .onTapGesture { hex = h }
                        .contextMenu {
                            if !palette.builtIn {
                                Button("Retirer de la palette", systemImage: "minus.circle", role: .destructive) {
                                    store.remove(h, from: palette.id)
                                }
                            }
                        }
                }
                if !palette.builtIn {
                    Button { store.add(hex, to: palette.id) } label: {
                        Image(systemName: "plus").font(.system(size: 14, weight: .bold))
                            .frame(width: 34, height: 34)
                            .background(Circle().strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [3, 3])).foregroundStyle(.secondary))
                    }
                    .accessibilityLabel("Ajouter la couleur actuelle à la palette")
                }
            }
            HStack {
                ColorPicker("Couleur personnalisée", selection: Binding(get: { Color(hex: hex) }, set: { hex = $0.hexString }))
                    .font(.subheadline)
                if !palette.builtIn {
                    Menu {
                        Button("Renommer", systemImage: "pencil") { newName = palette.name; renameExisting = true; renaming = true }
                        Button("Supprimer la palette", systemImage: "trash", role: .destructive) { store.delete(palette.id) }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            if !palette.builtIn {
                Text("Choisis une couleur personnalisée puis touche ＋ pour l'ajouter. Appui long sur une couleur pour la retirer.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .frame(width: 320)
        .alert(renameExisting ? "Renommer la palette" : "Nouvelle palette", isPresented: $renaming) {
            TextField("Nom", text: $newName)
            Button("Annuler", role: .cancel) {}
            Button("OK") {
                if renameExisting { store.rename(palette.id, to: newName) }
                else { store.create(named: newName, colors: [hex]) }   // démarre avec la couleur actuelle
            }
        }
    }
}
