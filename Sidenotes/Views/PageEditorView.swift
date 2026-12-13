import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins

/// Détails d'une page : diapo (rognage, netteté), texte reconnu modifiable, blocs IA, assistant ChatGPT.
/// L'écriture manuscrite et les zones de texte se font directement dans le carnet.
struct PageEditorView: View {
    @Bindable var model: ReviewModel
    let isNew: Bool
    var onCancel: () -> Void
    var onValidate: () -> Void

    @State private var showCrop = false
    @State private var showAI: Bool
    @FocusState private var textFocused: Bool

    init(model: ReviewModel, isNew: Bool, startWithAI: Bool = false,
         onCancel: @escaping () -> Void, onValidate: @escaping () -> Void) {
        self.model = model
        self.isNew = isNew
        self.onCancel = onCancel
        self.onValidate = onValidate
        _showAI = State(initialValue: startWithAI)
    }

    private var busy: Bool { model.isRecognizing || model.isProcessing }

    var body: some View {
        NavigationStack {
            textMode
            .background { backdrop }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { onCancel() } label: {
                        Image(systemName: isNew && model.hasPhoto ? "arrow.counterclockwise" : "xmark")
                    }
                    .accessibilityLabel(isNew ? "Reprendre" : "Annuler")
                }
                ToolbarItem(placement: .principal) {
                    Text(isNew ? "Nouvelle page" : "Texte & IA").font(.headline)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { showAI.toggle() } label: { Image(systemName: "sparkles") }
                        .accessibilityLabel("Assistant IA")
                    Button {
                        textFocused = false
                        onValidate()
                    } label: {
                        if busy { ProgressView() } else { Image(systemName: "checkmark").fontWeight(.bold) }
                    }
                    .disabled(busy)
                    .accessibilityLabel("Valider")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("OK") { textFocused = false }.bold()
                }
            }
            .inspector(isPresented: $showAI) {
                AIPanel(model: model)
                    .inspectorColumnWidth(min: 320, ideal: 380, max: 480)
                    .presentationDetents([.medium, .large])
            }
        }
        .fullScreenCover(isPresented: $showCrop) { CropEditorView(model: model) }
    }

    // MARK: Fond

    private var backdrop: some View {
        Color.black
            .overlay {
                if let img = model.cropped {
                    // RG-151 / ME-10 : flou calculé une fois, plus de filtre plein écran par image.
                    BlurredPhotoBackdrop(image: img).opacity(0.6)
                } else {
                    AppBackground()
                }
            }
            .overlay(Color.black.opacity(0.2))
            .clipped()
            .ignoresSafeArea()
    }

    // MARK: Mode Texte

    private var textMode: some View {
        ScrollView {
            textCard
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 120)
        }
        .scrollDismissesKeyboard(.interactively)
        .overlay(alignment: .bottom) {
            if !textFocused && model.hasPhoto { photoBar.transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
        .animation(.snappy, value: textFocused)
    }

    private var textCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let img = model.cropped {
                Image(uiImage: img)
                    .resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(.black.opacity(0.08)))
                    .overlay { if model.isProcessing { ProgressView().controlSize(.large) } }
                    .overlay(alignment: .bottomTrailing) {
                        Label("Ajuster", systemImage: "crop")
                            .font(.caption.weight(.semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(.black.opacity(0.5), in: Capsule())
                            .padding(8)
                    }
                    .onTapGesture { showCrop = true }
            }

            if let error = model.processingError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.footnote).foregroundStyle(.red)
            }

            if model.pendingText != nil {
                HStack {
                    Text("Nouvelle reconnaissance disponible").font(.footnote)
                    Spacer()
                    Button("Remplacer") { withAnimation { model.acceptPending() } }.font(.footnote.bold())
                    Button { withAnimation { model.pendingText = nil } } label: { Image(systemName: "xmark") }
                        .font(.footnote)
                }
                .padding(10)
                .background(Color.indigo.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            }

            if model.isRecognizing && model.text.isEmpty {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Reconnaissance du texte…").foregroundStyle(.secondary)
                }
                .font(.subheadline)
                .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                TextField(model.hasPhoto ? "Aucun texte reconnu — touche ici pour écrire" : "Écris tes notes…",
                          text: $model.text, axis: .vertical)
                    .font(.system(size: 15))
                    .lineSpacing(3)
                    .focused($textFocused)
                    .frame(minHeight: 120, alignment: .topLeading)
            }

            ForEach(model.blocks) { block in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(block.title, systemImage: "sparkles")
                            .font(.caption.weight(.semibold)).foregroundStyle(.indigo)
                        Spacer()
                        Button { withAnimation { model.removeBlock(block.id) } } label: {
                            Image(systemName: "trash").font(.caption)
                        }
                        .foregroundStyle(.red)
                    }
                    if block.kind == .image, let img = model.blockImages[block.id] {
                        Image(uiImage: img).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    } else {
                        Text(block.text).font(.callout).textSelection(.enabled)
                    }
                }
                .padding(12)
                .background(Color.indigo.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
            }

        }
        .padding(16)
        .foregroundStyle(.black)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .environment(\.colorScheme, .light)
        .shadow(color: .black.opacity(0.25), radius: 20, y: 8)
    }

    private var photoBar: some View {
        HStack(spacing: 4) {
            barButton("Rogner", icon: "crop") { showCrop = true }
            barButton("Netteté", icon: model.enhance ? "wand.and.stars" : "wand.and.stars.inverse",
                      highlighted: model.enhance) { model.toggleEnhance() }
            Menu {
                Button("Fusionner les lignes", systemImage: "text.alignleft") { model.mergeLines() }
                Button("Relancer la reconnaissance", systemImage: "text.viewfinder") {
                    model.ocrText = model.text
                    Task { await model.runOCR() }
                }
                Button("Copier le texte", systemImage: "doc.on.doc") { UIPasteboard.general.string = model.text }
                Button("Effacer le texte", systemImage: "trash", role: .destructive) { model.text = "" }
            } label: {
                barLabel("Texte", icon: "text.badge.checkmark")
            }
        }
        .padding(6)
        .glassCapsule()
        .padding(.bottom, 10)
        .environment(\.colorScheme, .dark)
    }

    // MARK: Boutons

    private func barLabel(_ title: String, icon: String, highlighted: Bool = false) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold))
            Text(title).font(.system(size: 10, weight: .medium))
        }
        .foregroundStyle(highlighted ? Color.yellow : Color.white)
        .frame(width: 66, height: 52)
        .contentShape(Rectangle())
    }

    private func barButton(_ title: String, icon: String, highlighted: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) { barLabel(title, icon: icon, highlighted: highlighted) }
            .buttonStyle(PressStyle())
    }
}

/// RG-151 / ME-10 : même rendu qu'un flou de 50 pt sur la photo remplissant l'écran,
/// calculé une seule fois sur une vignette (≤ 256 px) pour chaque photo et taille.
private struct BlurredPhotoBackdrop: View {
    let image: UIImage
    @State private var blurred: UIImage?

    private struct Key: Hashable {
        let image: ObjectIdentifier
        let width: Int
        let height: Int
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if let blurred { Image(uiImage: blurred).resizable().scaledToFill() }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .task(id: Key(image: ObjectIdentifier(image), width: Int(geometry.size.width.rounded()),
                          height: Int(geometry.size.height.rounded()))) {
                blurred = Self.make(image, displaySize: geometry.size)
            }
        }
        .allowsHitTesting(false)
    }

    static func make(_ image: UIImage, displaySize: CGSize, radiusPoints: CGFloat = 50) -> UIImage? {
        guard image.size.width > 0, image.size.height > 0, displaySize.width > 0, displaySize.height > 0 else { return nil }
        let factor = min(1, 256 / max(image.size.width, image.size.height))
        let small = CGSize(width: max(1, (image.size.width * factor).rounded()),
                           height: max(1, (image.size.height * factor).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let thumbnail = UIGraphicsImageRenderer(size: small, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: small))
        }
        guard let cg = thumbnail.cgImage else { return nil }
        // Rayon exprimé en pixels de vignette : la photo remplit l'écran (scaledToFill).
        let pointsPerPixel = max(displaySize.width / small.width, displaySize.height / small.height)
        let input = CIImage(cgImage: cg)
        let filter = CIFilter.gaussianBlur()
        filter.inputImage = input
        filter.radius = Float(radiusPoints / max(pointsPerPixel, 0.0001))
        // Bords non étendus : comme le flou SwiftUI, ils s'estompent vers le fond noir.
        guard let output = filter.outputImage,
              let result = ImageProcessor.context.createCGImage(output, from: input.extent) else { return nil }
        return UIImage(cgImage: result)
    }
}
