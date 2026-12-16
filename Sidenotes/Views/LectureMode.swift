import SwiftUI
import Combine
import GameController

// MARK: - Mode cours : réglages

/// Mode cours : le rôle de cet appareil, puis la page à cadres (diapos dans leurs cadres, notes alignées),
/// avec un aperçu de la page qui change à chaque choix.
struct LectureModeSheet: View {
    @Bindable var model: NotebookEditorModel
    let onStartCamera: () -> Void
    let onImportPDF: () -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lecture.role") private var roleRaw = ""
    @State private var template = LectureTemplate()
    private var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    /// Ce que fait cet appareil pendant le cours (propre à l'appareil, pas au carnet).
    enum Role: String, CaseIterable, Identifiable {
        case camera, both, notes
        var id: String { rawValue }
        var title: String {
            switch self {
            case .camera: return "Je photographie seulement"
            case .both: return "Je photographie et j'écris"
            case .notes: return "J'écris, les diapos arrivent"
            }
        }
        var detail: String {
            switch self {
            case .camera: return "Caméra déportée : envoie directement les diapos à l'appareil qui écrit, même sans ce carnet ni Wi-Fi commun."
            case .both: return "Un seul appareil : touche 📷 pour chaque diapo, elle va dans le cadre suivant ; tes notes à côté."
            case .notes: return "Cet appareil reçoit directement les diapos de ton iPhone jumelé et remplit les cadres du carnet ouvert."
            }
        }
    }

    private var role: Role {
        if Platform.isMac { return .notes }                          // pas de caméra utilisée sur Mac
        return Role(rawValue: roleRaw) ?? (isPhone ? .camera : .notes)
    }

    enum AIChoice: String, CaseIterable, Identifiable {
        case panel, off
        var id: String { rawValue }
        var label: String { self == .panel ? "Dans le volet" : "Désactivées" }
    }

    private var aiChoice: Binding<AIChoice> {
        Binding(get: { model.autoAINotes ? .panel : .off },
                set: { c in
                    if c == .panel { model.aiInPanel = true; model.autoAINotes = true } else { model.autoAINotes = false }
                })
    }

    private var keyboardConnected: Bool { GCKeyboard.coalesced != nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    roleSection
                    if DirectCaptureService.shared.receiverDoc == model.docID {
                        DirectCaptureReceiverStatus(model: model)
                    }
                    pageSection
                        .disabled(role == .camera)
                        .opacity(role == .camera ? 0.45 : 1)
                    if role != .camera { aiSection }
                    Button { dismiss(); onImportPDF() } label: {
                        Label("J'ai le PDF du prof : l'importer", systemImage: "doc.richtext")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.borderless)
                    startButton
                    if model.lectureTemplate != nil || model.currentPageID.flatMap({ model.slide($0)?.lecture }) != nil {
                        Button(role: .destructive) {
                            if model.stopLectureAtCurrentPage() {
                                DirectCaptureService.shared.stopReceiving(notebook: model.docID)
                                dismiss()
                            }
                        } label: {
                            Label("Arrêter Diapos et notes", systemImage: "stop.circle").frame(maxWidth: .infinity)
                        }
                        .accessibilityIdentifier("lecture.stop")
                    }
                }
                .padding(20)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.panel.ignoresSafeArea())
            .navigationTitle("Diapos et notes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
        }
        .foregroundStyle(Theme.ink)
        .onAppear {
            template = model.lectureTemplate ?? LectureTemplate()
            if model.lectureTemplate == nil, keyboardConnected { template.keyboardNotes = true }
        }
    }

    // MARK: 1 · Rôle

    private var roleSection: some View {
        LectureRolePicker(role: Binding(get: { role }, set: { roleRaw = $0.rawValue }))
    }

    private var pageSection: some View {
        LecturePageConfiguration(template: $template,
                                 appearance: Binding(get: { model.lectureNoteAppearance }, set: { model.lectureNoteAppearance = $0 }),
                                 role: role, keyboardConnected: keyboardConnected)
    }

    private var aiSection: some View {
        LectureAIOptions(aiChoice: aiChoice)
    }

    private var startButton: some View {
        Button {
            // Le rôle caméra ne modifie plus le carnet local : seule la destination
            // réceptrice choisit le modèle des cadres.
            if role != .camera {
                model.lectureTemplate = template
                if template.keyboardNotes { model.tool = .text }
            }
            dismiss()
            switch role {
            case .camera:
                DirectCaptureService.shared.stopReceiving(notebook: model.docID)
                onStartCamera()
            case .both:
                DirectCaptureService.shared.stopReceiving(notebook: model.docID)
                model.prepareLecturePage()
                model.toast = "Touche 📷 pour chaque diapo : elle va dans le cadre suivant"
            case .notes:
                model.prepareLecturePage()
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-SidenotesSampleSlides") {
                    model.toast = "Les diapos d'exemple arrivent dans les cadres"
                } else {
                    DirectCaptureService.shared.startReceiving(model)
                    model.toast = "Ouvre Caméra déportée sur ton iPhone"
                }
                #else
                DirectCaptureService.shared.startReceiving(model)
                model.toast = "Ouvre Caméra déportée sur ton iPhone"
                #endif
            }
            #if DEBUG
            if role != .camera, ProcessInfo.processInfo.arguments.contains("-SidenotesSampleSlides") { model.insertSampleSlides(3) }
            #endif
        } label: {
            Label(role == .camera ? "Lancer la caméra" : "Commencer le cours",
                  systemImage: role == .camera ? "camera.fill" : "play.fill")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .foregroundStyle(.white)
                .background(Theme.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .accessibilityIdentifier("lecture.start")
    }
}

/// Le carnet et sa création partagent strictement ces trois composants.
struct LectureRolePicker: View {
    @Binding var role: LectureModeSheet.Role

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("1 · Comment tu travailles ?").font(.headline)
            ForEach(Platform.isMac ? [LectureModeSheet.Role.notes] : LectureModeSheet.Role.allCases) { r in
                Button { withAnimation(Motion.snappy) { role = r } } label: {
                    HStack(spacing: 14) {
                        RoleIcon(role: r).frame(width: 74, height: 40)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(r.title).font(.subheadline.weight(.bold))
                            Text(r.detail).font(.caption).foregroundStyle(Theme.ink.opacity(0.72))
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: role == r ? "checkmark.circle.fill" : "circle")
                            .font(.title3).foregroundStyle(role == r ? Theme.ink : Theme.ink.opacity(0.3))
                    }
                    .padding(12)
                    .background(role == r ? Theme.lavender.opacity(0.35) : Theme.card,
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(role == r ? Theme.ink.opacity(0.6) : Theme.ink.opacity(0.12), lineWidth: role == r ? 1.5 : 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityIdentifier("lecture.role.\(r.rawValue)")
                .accessibilityAddTraits(role == r ? .isSelected : [])
            }
        }
    }
}

struct LecturePageConfiguration: View {
    @Binding var template: LectureTemplate
    @Binding var appearance: LectureNoteAppearance
    let role: LectureModeSheet.Role
    var keyboardConnected: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("2 · Ta page").font(.headline)
            if role == .camera {
                Text("La page se règle sur l'appareil où tu écris. Aucun carnet local n'est nécessaire pour envoyer les diapos.")
                    .font(.caption).foregroundStyle(Theme.ink.opacity(0.72))
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 20) {
                    pageOptions.frame(width: 330)
                    LecturePagePreview(template: template, appearance: appearance).frame(maxWidth: 360, maxHeight: 440)
                }
                VStack(alignment: .leading, spacing: 14) {
                    LecturePagePreview(template: template, appearance: appearance).frame(maxWidth: .infinity, maxHeight: 360)
                    pageOptions
                }
            }
        }
    }

    private var pageOptions: some View {
        LectureTemplatePicker(template: $template, keyboardConnected: keyboardConnected,
                              noteAppearance: $appearance)
    }
}

struct LectureAIOptions: View {
    @Binding var aiChoice: LectureModeSheet.AIChoice

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("3 · Notes de l'IA").font(.headline)
            Picker("Notes de l'IA", selection: $aiChoice) {
                ForEach(LectureModeSheet.AIChoice.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            Text("Dans le volet : les notes de l'IA et tes questions restent dans le volet ✨, la page reste nette.")
                .font(.caption).foregroundStyle(Theme.ink.opacity(0.7))
        }
    }
}

/// Choix de la page à cadres (orientation, nombre et format des diapos, taille d'une diapo seule, notes) :
/// feuille Mode cours et création d'un carnet « Cours avec diapos ».
struct LectureTemplatePicker: View {
    @Binding var template: LectureTemplate
    var keyboardConnected = false
    @Binding var noteAppearance: LectureNoteAppearance

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            caption("Orientation")
            HStack(spacing: 10) {
                for_orientation(false, "Portrait")
                for_orientation(true, "Paysage")
            }
            caption("Diapos par page")
            HStack(spacing: 8) {
                ForEach(1...4, id: \.self) { n in
                    chip(selected: template.count == n, id: "lecture.count.\(n)") {
                        template.count = n
                    } content: {
                        MiniLecturePage(landscape: template.landscape, count: n, selected: template.count == n)
                        Text("\(n)").font(.caption.weight(.semibold))
                    }
                }
            }
            caption("Format des diapos")
            HStack(spacing: 8) {
                ForEach(LectureTemplate.ratios, id: \.self) { r in
                    chip(selected: template.ratio == r, id: "lecture.ratio.\(r)") { template.ratio = r } content: {
                        let a: CGFloat = r == "4:3" ? 4.0 / 3.0 : r == "3:4" ? 0.75 : 16.0 / 9.0
                        RoundedRectangle(cornerRadius: 2).stroke(Theme.ink, lineWidth: 1.6)
                            .frame(width: a >= 1 ? 30 : 18, height: a >= 1 ? 30 / a : 24)
                            .frame(height: 26)
                        Text(r == "3:4" ? "Portrait" : r).font(.caption.weight(.semibold))
                    }
                }
            }
            if template.count == 1 {
                caption("Une seule diapo")
                HStack(spacing: 8) {
                    chip(selected: template.large, id: "lecture.size.large") { template.large = true } content: {
                        Text("Grande").font(.caption.weight(.semibold))
                        Text("moitié de page").font(.caption2)
                    }
                    chip(selected: !template.large, id: "lecture.size.compact") { template.large = false } content: {
                        Text("Compacte").font(.caption.weight(.semibold))
                        Text("plus de place pour écrire").font(.caption2)
                    }
                }
            }
            caption("Tes notes, alignées sur chaque diapo")
            HStack(spacing: 8) {
                chip(selected: !template.keyboardNotes, id: "lecture.notes.ink") { template.keyboardNotes = false } content: {
                    Image(systemName: "pencil.and.scribble").font(.title3)
                    Text("Stylet").font(.caption.weight(.semibold))
                }
                chip(selected: template.keyboardNotes, id: "lecture.notes.keyboard") { template.keyboardNotes = true } content: {
                    Image(systemName: "keyboard").font(.title3)
                    Text("Clavier").font(.caption.weight(.semibold))
                }
            }
            Text(template.keyboardNotes
                 ? (keyboardConnected ? "Clavier branché détecté. " : "") + "Outil Texte : touche la zone de notes d'une diapo, le texte s'y cale. Le stylet marche partout."
                 : "Écris dans la zone à côté de chaque diapo. Le clavier (outil Texte) marche aussi.")
                .font(.caption).foregroundStyle(Theme.ink.opacity(0.7))
            Toggle(isOn: $noteAppearance.visible.animation(Motion.snappy)) {
                Text("Afficher bordures et fonds des notes").font(.caption.weight(.semibold))
            }
            .tint(Theme.lavenderDeep)
            .accessibilityIdentifier("lecture.noteFrames")
            Text("Maintiens un bloc de notes pour personnaliser son fond et sa bordure.")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func for_orientation(_ landscape: Bool, _ label: String) -> some View {
        chip(selected: template.landscape == landscape, id: landscape ? "lecture.landscape" : "lecture.portrait") {
            template.landscape = landscape
        } content: {
            MiniLecturePage(landscape: landscape, count: template.count, selected: template.landscape == landscape)
            Text(label).font(.caption.weight(.semibold))
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.caption.weight(.semibold)).foregroundStyle(Theme.ink.opacity(0.65))
    }

    private func chip<C: View>(selected: Bool, id: String, action: @escaping () -> Void,
                               @ViewBuilder content: () -> C) -> some View {
        Button { withAnimation(Motion.snappy) { action() } } label: {
            VStack(spacing: 5) { content() }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .frame(minWidth: 62)
                .background(selected ? Theme.lavender.opacity(0.4) : Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(selected ? Theme.ink.opacity(0.7) : Theme.ink.opacity(0.14), lineWidth: selected ? 1.5 : 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Pictogramme du rôle : appareil photo → appareil où l'on écrit.
private struct RoleIcon: View {
    let role: LectureModeSheet.Role
    var body: some View {
        HStack(spacing: 4) {
            switch role {
            case .camera:
                Image(systemName: "iphone.rear.camera")
                Image(systemName: "arrow.right").font(.caption.weight(.bold))
                Image(systemName: "ipad.landscape")
            case .both:
                Image(systemName: "camera.viewfinder")
                Image(systemName: "plus").font(.caption.weight(.bold))
                Image(systemName: "pencil.and.scribble")
            case .notes:
                Image(systemName: "ipad.landscape")
                Image(systemName: "arrow.left").font(.caption.weight(.bold))
                Image(systemName: "iphone.rear.camera")
            }
        }
        .font(.title3)
        .foregroundStyle(Theme.ink)
    }
}

/// Miniature d'une page à cadres (choix de l'orientation et du nombre de diapos).
struct MiniLecturePage: View {
    let landscape: Bool
    let count: Int
    var selected = false
    var body: some View {
        let t = { var t = LectureTemplate(); t.landscape = landscape; t.count = count; t.large = true; return t }()
        LecturePagePreview(template: t, mini: true)
            .frame(width: landscape ? 38 : 27, height: landscape ? 27 : 38)
            .opacity(selected ? 1 : 0.7)
    }
}

/// Contour commun des notes, en coordonnées de page. Les rectangles historiques
/// conservent leurs coins arrondis ; le L forme un seul contour sans trait de jonction.
enum LectureNoteOutline {
    static func path(for region: LectureGrid.NoteRegion, radius: CGFloat) -> Path {
        if region.rectangles.count == 1, let rect = region.rectangles.first {
            return Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
        }
        let points = region.outline
        guard points.count >= 3 else { return Path() }
        func near(_ corner: CGPoint, toward neighbor: CGPoint) -> CGPoint {
            let dx = neighbor.x - corner.x, dy = neighbor.y - corner.y
            let length = hypot(dx, dy)
            guard length > 0 else { return corner }
            let t = min(radius / length, 0.5)
            return CGPoint(x: corner.x + dx * t, y: corner.y + dy * t)
        }
        return Path { path in
            for i in points.indices {
                let corner = points[i]
                let before = near(corner, toward: points[(i + points.count - 1) % points.count])
                let after = near(corner, toward: points[(i + 1) % points.count])
                if i == 0 { path.move(to: before) } else { path.addLine(to: before) }
                path.addQuadCurve(to: after, control: corner)
            }
            path.closeSubpath()
        }
    }
}

/// Aperçu fidèle d'une page à cadres : diapos (les premières remplies), cadre suivant, zones de notes.
struct LecturePagePreview: View {
    let template: LectureTemplate
    var mini = false
    var appearance: LectureNoteAppearance? = nil
    @AppStorage(LectureTemplate.noteFramesKey) private var noteFrames = true

    var body: some View {
        Canvas { ctx, size in
            let page = template.pageSize
            let k = min(size.width / page.width, size.height / page.height)
            let ox = (size.width - page.width * k) / 2, oy = (size.height - page.height * k) / 2
            func r(_ rect: CGRect) -> CGRect {
                CGRect(x: ox + rect.minX * k, y: oy + rect.minY * k, width: rect.width * k, height: rect.height * k)
            }
            let pageRect = r(CGRect(origin: .zero, size: page))
            ctx.fill(Path(roundedRect: pageRect, cornerRadius: mini ? 2 : 6), with: .color(.white))
            ctx.stroke(Path(roundedRect: pageRect, cornerRadius: mini ? 2 : 6), with: .color(Theme.ink.opacity(mini ? 0.6 : 0.25)),
                       lineWidth: 1)
            let f = template.frames
            if !mini {
                let regions = template.noteRegions
                let style = appearance ?? LectureNoteAppearance(visible: noteFrames)
                if style.visible {
                    let transform = CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: ox, ty: oy)
                    for region in regions {
                        let outline = LectureNoteOutline.path(for: region, radius: 4 / max(k, 0.001)).applying(transform)
                        if style.drawsFill { ctx.fill(outline, with: .color(Theme.lavender.opacity(0.22))) }
                        if style.drawsBorder { ctx.stroke(outline, with: .color(Theme.lavender.opacity(0.55)), lineWidth: 0.6) }
                    }
                }
                for (i, z) in regions.flatMap(\.rectangles).enumerated() {
                    let zr = r(z)
                    if template.keyboardNotes {
                        for j in 0..<(i < 2 ? 3 : 0) {
                            let w = zr.width * [0.8, 0.62, 0.7][j]
                            ctx.fill(Path(roundedRect: CGRect(x: zr.minX + 6, y: zr.minY + 8 + CGFloat(j) * 9, width: w - 12, height: 3.5),
                                          cornerRadius: 1.5), with: .color(Theme.ink.opacity(0.35)))
                        }
                    } else {
                        var y = zr.minY + 10
                        while y < zr.maxY - 3 {
                            var line = Path(); line.move(to: CGPoint(x: zr.minX + 4, y: y)); line.addLine(to: CGPoint(x: zr.maxX - 4, y: y))
                            ctx.stroke(line, with: .color(Theme.lavenderDeep.opacity(0.35)), lineWidth: 0.6)
                            y += 9
                        }
                    }
                }
            }
            let filled = mini ? f.slots.count : min(f.slots.count - 1, 2)
            for (i, s) in f.slots.enumerated() {
                let sr = r(s)
                if i < filled || (mini && i < f.slots.count) {
                    ctx.fill(Path(roundedRect: sr, cornerRadius: 2), with: .color(mini ? Theme.ink : Color(hex: "#3D3360")))
                    if !mini {
                        ctx.fill(Path(roundedRect: CGRect(x: sr.minX + sr.width * 0.08, y: sr.minY + sr.height * 0.14,
                                                          width: sr.width * 0.55, height: max(2, sr.height * 0.09)), cornerRadius: 1),
                                 with: .color(.white))
                        for j in 0..<3 {
                            ctx.fill(Path(CGRect(x: sr.minX + sr.width * 0.1, y: sr.minY + sr.height * (0.38 + CGFloat(j) * 0.15),
                                                 width: sr.width * (0.5 - CGFloat(j) * 0.08), height: max(1, sr.height * 0.045))),
                                     with: .color(Theme.lavender))
                        }
                    }
                } else {
                    ctx.stroke(Path(roundedRect: sr, cornerRadius: 2), with: .color(Theme.ink.opacity(i == filled ? 0.7 : 0.3)),
                               style: StrokeStyle(lineWidth: i == filled ? 1.4 : 0.8, dash: [4, 3]))
                }
            }
        }
        .aspectRatio(template.pageSize, contentMode: .fit)
        .accessibilityLabel("Aperçu de la page")
    }
}

// MARK: - Mode cours : caméra

/// Caméra du mode cours : prend chaque NOUVELLE diapo toute seule et l'envoie dans le cadre suivant du carnet
/// (ancien carnet sans cadres : en fiche à la fin du carnet).
/// Économe : analyses espacées, écran assombri, et rien n'est envoyé deux fois pour la même diapo.
struct LectureCameraView: View {
    let model: NotebookEditorModel?
    let onFinish: () -> Void
    var direct: DirectCaptureService? = nil
    @State private var confirmAbandon = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var suspendedCamera = false
    @StateObject private var camera = CameraService()
    @State private var captured = 0
    @State private var deliveringDrafts: Set<UUID> = []
    @State private var queuedDraftIDs: [UUID] = []
    @State private var draftError: String?
    @State private var gallery: [CaptureGalleryItem] = []
    @State private var showingGallery = false
    /// RG-180 : réglage de la sensibilité, avec jauge en direct (la détection continue).
    @State private var showingSensitivity = false
    @State private var finishing = false
    @State private var paused = false
    @State private var dimmed = false
    @State private var flash = false
    @State private var lastTouch = Date()
    @State private var savedBrightness: CGFloat = UIScreen.main.brightness
    /// « Quand je veux » : c'est toi qui prends la photo (envoyée aussitôt) ; sinon chaque nouvelle diapo est prise seule.
    @AppStorage("lecture.manual") private var manual = false
    /// Rognage automatique : seule la diapo est gardée ; sinon la photo entière.
    @AppStorage("lecture.autoCrop") private var autoCrop = true
    @AppStorage("lecture.antiFlickerHz") private var antiFlickerHz = 0

    /// RG-153 : la veille est programmée une seule fois après le dernier toucher
    /// (aucune minuterie qui réveille l'app toutes les 5 s pendant tout le cours).
    private struct DimSchedule: Equatable {
        var lastTouch: Date
        var manual: Bool
        var blocked: Bool
        var dimmed: Bool
    }
    /// Une erreur de stockage doit rester lisible, jamais masquée par la veille.
    private var dimBlocked: Bool { direct?.hasUnsavedCapture == true || draftError != nil || showingSensitivity }
    private var dimSchedule: DimSchedule {
        DimSchedule(lastTouch: lastTouch, manual: manual, blocked: dimBlocked, dimmed: dimmed)
    }

    var body: some View {
        cameraLifecycle
    }

    // Les frontières some View limitent le travail du solveur de types SwiftUI.
    // Même arbre de vues et même ordre des modificateurs qu'avant RG-149.
    private var cameraContent: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            GeometryReader { geometry in
            let sideShutter = UIDevice.current.userInterfaceIdiom == .pad && geometry.size.width > geometry.size.height
            VStack(spacing: 14) {
                HStack {
                    Label("Diapos et notes", systemImage: "doc.text.image").font(.headline).foregroundStyle(.white)
                    Spacer()
                    Text(direct.map { "\($0.deliveredCount) reçues" } ?? "\(captured) diapo\(captured > 1 ? "s" : "") envoyée\(captured > 1 ? "s" : "")")
                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                        .padding(.horizontal, 14).padding(.vertical, 8).glassCapsule()
                    Button { requestFinish() } label: {
                        if finishing { ProgressView().tint(.white).frame(width: 44, height: 44) }
                        else { Image(systemName: "checkmark").font(.title3.weight(.semibold)).frame(width: 44, height: 44) }
                    }
                    .buttonStyle(PressStyle()).glassCapsule(interactive: true)
                    .disabled(finishing)
                    .accessibilityLabel("Terminer")
                }
                .foregroundStyle(.white)
                if let direct {
                    DirectCaptureCameraStatus(service: direct, canSwitch: !camera.isCapturing && !finishing && !camera.hasPendingCoursePhoto) { id in
                        // RG-158 : les photos en attente restent dans la file de leur carnet.
                        guard !camera.isCapturing, !finishing, !camera.hasPendingCoursePhoto, !direct.hasUnsavedCapture else { return }
                        if direct.destination?.device != id {
                            camera.autoCapture = false
                            camera.detectionPaused = true
                        }
                        direct.selectDevice(id)
                    }
                }
                HStack(spacing: 10) {
                    HStack(spacing: 3) {
                        modeButton("Auto", isManual: false)
                        modeButton("Quand je veux", isManual: true)
                    }
                    .padding(4)
                    .background(Color.white.opacity(0.15), in: Capsule())
                    Button { autoCrop.toggle(); lastTouch = Date() } label: {
                        Label("Rognage auto", systemImage: autoCrop ? "crop" : "rectangle")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(autoCrop ? Color.white : Color.white.opacity(0.7))
                            .padding(.horizontal, 12).padding(.vertical, 8)
                    }
                    .buttonStyle(PressStyle())
                    .glassCapsule(tint: autoCrop ? .indigo : nil, interactive: true)
                    .accessibilityLabel(autoCrop ? "Rognage automatique activé" : "Rognage automatique désactivé : photo entière")
                    sensitivityButton
                }
                Menu {
                    Button("Automatique (estimation)") { antiFlickerHz = 0 }
                    Button("50 Hz") { antiFlickerHz = 50 }
                    Button("60 Hz") { antiFlickerHz = 60 }
                } label: {
                    Label(antiFlickerHz == 0 ? "Anti-bandes : Auto" : "Anti-bandes : \(antiFlickerHz) Hz", systemImage: "waveform")
                        .font(.footnote.weight(.semibold)).foregroundStyle(.white)
                }.disabled(camera.isCapturing)
                CameraPreviewLayout(sideShutter: sideShutter, preview: coursePreview, shutter: shutter)
                Text(manual ? (direct == nil ? "Touche le déclencheur : la photo rejoint le carnet." : "Touche le déclencheur : la photo rejoint l'iPad dès que possible.")
                     : paused ? "Reprends quand le cours recommence."
                     : (camera.livePoints == nil ? "Vise l'écran du prof" : "Diapo suivie : chaque nouvelle diapo est prise toute seule"))
                    .font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                if let notice = draftError ?? camera.courseNotice {
                    Label(notice, systemImage: "exclamationmark.triangle").font(.caption)
                        .foregroundStyle(.yellow).multilineTextAlignment(.center)
                }
                ZStack {
                    HStack {
                        if direct == nil {
                            CaptureGalleryButton(items: gallery) {
                                camera.detectionPaused = true; showingGallery = true
                            }.disabled(finishing || camera.isCapturing)
                        } else if let direct {
                            Label("\(direct.pendingCount)", systemImage: "tray.and.arrow.up")
                                .font(.subheadline.monospacedDigit())
                        }
                        Spacer()
                        if !manual {
                            Button { togglePause() } label: {
                                Image(systemName: paused ? "play.fill" : "pause.fill")
                                    .font(.headline).frame(width: 48, height: 48)
                            }
                            .buttonStyle(PressStyle()).glassCapsule(interactive: true)
                            .accessibilityLabel(paused ? "Reprendre" : "Pause")
                        }
                    }
                    if !sideShutter { shutter }
                }
                .frame(minHeight: 64)
                .foregroundStyle(.white)
            }
            .padding(14)
            }
            if flash { Color.white.opacity(0.6).ignoresSafeArea().transition(.opacity).allowsHitTesting(false) }
            // Écran assombri : un toucher le rallume (la capture continue dans tous les cas).
            if dimmed {
                Color.black.ignoresSafeArea()
                    .overlay {
                        VStack(spacing: 8) {
                            Image(systemName: "moon.fill").font(.title)
                            Text("Écran assombri pour la batterie\n\(captured) diapo\(captured > 1 ? "s" : "") · touche pour rallumer")
                                .multilineTextAlignment(.center).font(.footnote)
                            if let notice = camera.courseNotice {
                                Text(notice).font(.caption2).multilineTextAlignment(.center).padding(.horizontal, 18)
                            }
                        }
                        .foregroundStyle(.white.opacity(0.6))
                    }
                    .onTapGesture { wake() }
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { lastTouch = Date() })
    }

    private var cameraStartup: some View {
        cameraContent
        .task(id: dimSchedule) { await scheduleDim() }
        .onChange(of: dimBlocked) { _, blocked in if blocked && dimmed { wake() } }
        .onAppear { startCamera() }
    }

    /// Mode continu, 20 s sans toucher : écran très sombre (la caméra continue).
    private func scheduleDim() async {
        guard !manual, !dimmed, !dimBlocked else { return }
        let remaining = 20 - Date().timeIntervalSince(lastTouch)
        if remaining > 0 {
            do { try await Task.sleep(for: .seconds(remaining)) } catch { return }
        }
        guard !manual, !dimmed, !dimBlocked else { return }
        dim()
    }

    private var cameraPresentation: some View {
        cameraStartup
        .sheet(isPresented: $showingGallery, onDismiss: {
            camera.detectionPaused = paused || finishing
        }) {
            CaptureGallerySheet(items: gallery, remove: { id in
                guard let item = gallery.first(where: { $0.id == id }), !item.pending else { return }
                if let photo = item.placedID { model?.removeCapturedLecturePhoto(photo); captured = max(0, captured - 1) }
                withAnimation(.snappy) { gallery.removeAll { $0.id == id } }
            }, live: true)
        }
    }

    /// RG-180 : ouvre le réglage de sensibilité (seulement en capture automatique).
    @ViewBuilder private var sensitivityButton: some View {
        if !manual {
            Button { showingSensitivity = true; lastTouch = Date() } label: {
                Image(systemName: "dial.medium")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(camera.captureLevel == CaptureSensitivity.standardLevel ? Color.white : Color.orange)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(PressStyle())
            .glassCapsule(interactive: true)
            .accessibilityLabel("Sensibilité de la capture")
            .accessibilityIdentifier("lecture.sensitivity")
        }
    }

    private var cameraSensitivitySheet: some View {
        cameraPresentation
        .sheet(isPresented: $showingSensitivity, onDismiss: { lastTouch = Date() }) {
            CaptureSensitivityPanel(camera: camera, manual: manual)
                .presentationDetents([.medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
    }

    private var cameraSettingsObservation: some View {
        cameraSensitivitySheet
        .onChange(of: antiFlickerHz) { _, value in camera.courseFrequency = value }
        .onChange(of: autoCrop) { _, value in camera.courseAutoCrop = value }
        .onChange(of: direct?.destination) { _, _ in configureDraftJournal() }
        .onChange(of: direct?.supportsCourseRevisions) { _, value in camera.courseSupportsRevisions = CourseCaptureCompatibility.canGenerateMediaRevisions && (direct == nil || value == true) }
        .onChange(of: direct?.supportsCourseFusion) { _, value in camera.courseSupportsFusion = CourseCaptureCompatibility.canGenerateComposites && (direct == nil || value == true) }
    }

    private var cameraCaptureObservation: some View {
        cameraSettingsObservation
        .onChange(of: camera.isCapturing) { _, capturing in
            if finishing && !capturing {
                if !camera.flushCourseDraft() { finishing = false; return }
            }
            if !finishing && !capturing && !camera.hasCourseDraft && draftError == nil { configureDraftJournal() }
            if finishing && !capturing && !gallery.contains(where: { $0.pending }) && deliveringDrafts.isEmpty && queuedDraftIDs.isEmpty {
                if direct?.hasUnsavedCapture == true { finishing = false; confirmAbandon = true }
                else { closeCamera() }
            }
        }
        .alert("Photo non enregistrée", isPresented: $confirmAbandon) {
            Button("Garder et réessayer", role: .cancel) { finishing = false }
            Button("Abandonner cette photo", role: .destructive) {
                direct?.abandonUnsavedCapture(); requestFinish()
            }
        } message: { Text("Les autres photos sont conservées. Cette dernière photo n'a pas pu être enregistrée sur l'iPhone.") }
        .onChange(of: gallery.filter { $0.pending }.count) { _, count in
            if finishing && count == 0 && !camera.isCapturing && deliveringDrafts.isEmpty && queuedDraftIDs.isEmpty { closeCamera() }
        }
        .onChange(of: deliveringDrafts.count) { _, count in
            guard count == 0, draftError == nil else { return }
            if drainReadyCourseDrafts() { return }
            if finishing && !camera.isCapturing && !gallery.contains(where: { $0.pending }) { closeCamera() }
            else if !camera.hasCourseDraft && !camera.isCapturing { configureDraftJournal() }
        }
    }

    private var cameraConnectionObservation: some View {
        cameraCaptureObservation
        .onChange(of: direct?.offeredDestination) { _, offered in
            if offered != nil {
                camera.autoCapture = false
                camera.detectionPaused = true
            } else if !finishing, !suspendedCamera, direct?.hasUnsavedCapture != true {
                camera.detectionPaused = paused || showingGallery
                camera.autoCapture = !manual && !camera.detectionPaused
            }
        }
        .onChange(of: direct?.hasUnsavedCapture) { _, unsaved in
            if unsaved == false && direct != nil && !finishing {
                paused = false
                _ = camera.flushCourseDraft()
                configureDraftJournal()
                applyMode()
            }
        }
    }

    private var cameraLifecycle: some View {
        cameraConnectionObservation
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                suspendedCamera = true
                camera.stop()
                if dimmed { wake() }
            } else if phase == .active && suspendedCamera && !finishing {
                suspendedCamera = false
                // Retour de l'arrière-plan : le verrouillage auto reste coupé pendant le cours.
                UIApplication.shared.isIdleTimerDisabled = true
                lastTouch = Date()
                configureDraftJournal()
                camera.start()
                camera.detectionPaused = paused || showingGallery || direct?.hasUnsavedCapture == true || direct?.offeredDestination != nil
                camera.autoCapture = !manual && !camera.detectionPaused
            }
        }
        .onDisappear {
            camera.autoCapture = false
            camera.detectionPaused = true
            camera.setScreenDimmed(false)
            camera.stop()
            camera.onCourseDraft = nil
            camera.onPhoto = nil
            UIApplication.shared.isIdleTimerDisabled = false
            UIScreen.main.brightness = savedBrightness
        }
    }

    private func startCamera() {
        savedBrightness = UIScreen.main.brightness
        UIApplication.shared.isIdleTimerDisabled = true      // l'appareil ne se verrouille pas pendant le cours
        camera.continuous = true                   // analyses espacées (batterie), anti-doublon en mode continu
        camera.courseFrequency = antiFlickerHz
        camera.courseAutoCrop = autoCrop
        camera.courseSupportsRevisions = CourseCaptureCompatibility.canGenerateMediaRevisions && (direct == nil || direct?.supportsCourseRevisions == true)
        camera.courseSupportsFusion = CourseCaptureCompatibility.canGenerateComposites && (direct == nil || direct?.supportsCourseFusion == true)
        camera.onCourseDraft = { draft, journal in deliverDraft(draft, journal: journal) }
        configureDraftJournal()
        applyMode()
        camera.onPhoto = { data in
            if let direct {
                if direct.enqueue(data, autoCrop: autoCrop) {
                    captured += 1
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } else {
                    paused = true; camera.autoCapture = false; camera.detectionPaused = true
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                }
            } else if let model, var item = try? CaptureGalleryItem.make(data, temporary: false) {
                item.pending = true
                let id = item.id
                withAnimation(.snappy) { gallery.append(item) }
                model.addLectureSlide(data, autoCrop: autoCrop) { photoID in
                    guard let i = gallery.firstIndex(where: { $0.id == id }) else { return }
                    if let photoID {
                        gallery[i].placedID = photoID; gallery[i].pending = false
                        captured += 1
                    } else { gallery.remove(at: i) }
                }
            } else if let model {
                model.addLectureSlide(data, autoCrop: autoCrop) { id in if id != nil { captured += 1 } }
            }
            if direct == nil { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            withAnimation(.easeOut(duration: 0.08)) { flash = true }
            withAnimation(.easeIn(duration: 0.3).delay(0.1)) { flash = false }
        }
        camera.start()
    }

    private var currentDraftJournal: CourseDraftStore? {
        if let direct { return direct.destination.map { CourseDraftStore.remote($0) } }
        return model.map { CourseDraftStore.local($0.docID) }
    }

    private func configureDraftJournal() {
        let journal = currentDraftJournal
        if camera.courseDraftStore != journal {
            camera.configureCourseStore(journal)
        }
        if drainReadyCourseDrafts() { return }
        guard let journal, !camera.hasCourseDraft, !camera.isCapturing else { return }
        if direct == nil && !deliveringDrafts.isEmpty { return }
        do {
            for id in try journal.pendingIDs() where !deliveringDrafts.contains(id) {
                if !deliverDraft(try journal.read(id), journal: journal) { break }
                if direct == nil { break } // reprise locale séquentielle
            }
        } catch { draftError = "Photo de secours à récupérer : " + error.localizedDescription }
    }

    private func drainReadyCourseDrafts() -> Bool {
        guard direct == nil, deliveringDrafts.isEmpty, let journal = currentDraftJournal,
              let id = queuedDraftIDs.first else { return false }
        do {
            let draft = try journal.read(id)
            queuedDraftIDs.removeFirst()
            if deliverDraft(draft, journal: journal) { return true }
            queuedDraftIDs.insert(id, at: 0)
        } catch { draftError = "Photo de secours à récupérer : " + error.localizedDescription }
        finishing = false
        return false
    }

    @discardableResult
    private func deliverDraft(_ draft: CourseCaptureDraft, journal: CourseDraftStore) -> Bool {
        guard journal == currentDraftJournal else { return false }
        if deliveringDrafts.contains(draft.id) { return true }
        if let direct {
            guard !direct.hasUnsavedCapture else { return false }
            guard direct.enqueue(draft.data, autoCrop: draft.autoCrop, id: draft.id,
                                 chosen: draft.chosen, warning: draft.warning, revision: draft.revision) else {
                paused = true; camera.autoCapture = false; camera.detectionPaused = true
                return false
            }
            do { try journal.remove(draft.id); draftError = nil }
            catch { draftError = "Original de secours encore conservé : " + error.localizedDescription }
            if draft.revision == nil { captured += 1 }
            return true
        }
        guard let model else { return false }
        // Le fichier est durable ; le récepteur local traite les insertions et
        // révisions dans l'ordre, jamais deux mutations du carnet simultanées.
        // Un échec du journal ne peut pas être acquitté par une simple tâche en mémoire.
        if (try? journal.read(draft.id)) == nil {
            do { try journal.save(draft) } catch {
                draftError = "Photo non sauvegardée · réessaie sans quitter"
                return false
            }
        }
        if !deliveringDrafts.isEmpty {
            if !queuedDraftIDs.contains(draft.id) { queuedDraftIDs.append(draft.id) }
            return true
        }
        queuedDraftIDs.removeAll { $0 == draft.id }
        deliveringDrafts.insert(draft.id)
        model.acceptLocalCourseDraft(draft) { id in
            Task { @MainActor in
                defer { deliveringDrafts.remove(draft.id) }
                guard let id, (id == draft.id || id == draft.revision?.logicalID), await model.saveNowOffMain() else {
                    draftError = "Photo de secours conservée · enregistrement à réessayer"
                    finishing = false; paused = true; camera.autoCapture = false; camera.detectionPaused = true
                    return
                }
                do {
                    try journal.remove(draft.id); draftError = nil
                    if draft.revision == nil || id == draft.id { captured += 1 }
                }
                catch { draftError = "Original de secours encore conservé : " + error.localizedDescription }
                if var item = try? CaptureGalleryItem.make(draft.data, temporary: false) {
                    item.placedID = id
                    if let existing = gallery.firstIndex(where: { $0.placedID == id }) { gallery[existing] = item }
                    else { gallery.append(item) }
                }
            }
        }
        return true
    }

    private func modeButton(_ title: String, isManual: Bool) -> some View {
        Button { manual = isManual; applyMode() } label: {
            Text(title).font(.subheadline.weight(.semibold))
                .lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(manual == isManual ? Color.black : Color.white)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(manual == isManual ? Color.white : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(manual == isManual ? .isSelected : [])
    }

    private var coursePreview: some View {
        ZStack {
            CameraPreview(camera: camera)
            if autoCrop {
                QuadShape(points: camera.livePoints ?? []).fill(Color.indigo.opacity(0.18))
                QuadShape(points: camera.livePoints ?? []).stroke(Color.indigo, style: StrokeStyle(lineWidth: 3, lineJoin: .round))
            }
            if paused {
                Label("En pause", systemImage: "pause.circle.fill").font(.title3.bold()).foregroundStyle(.white)
                    .padding(16).glass(RoundedRectangle(cornerRadius: 16))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .modifier(CameraZoomControls(camera: camera, onInteract: { lastTouch = Date() }))
    }

    private var shutter: some View {
        Button { camera.capture(); lastTouch = Date() } label: {
            Image(systemName: "camera.fill").font(.largeTitle).frame(width: 78, height: 62)
                .overlay {
                    if camera.autoCapture && !paused {
                        CameraAutoProgressRing(progress: camera.automaticProgress)
                            .frame(width: 54, height: 54)
                    }
                }
        }
        .buttonStyle(PressStyle()).glassCapsule(tint: .indigo, interactive: true)
        .disabled(camera.isCapturing || camera.isZooming || finishing || direct?.hasUnsavedCapture == true)
        .accessibilityLabel("Prendre cette diapo maintenant")
    }

    private func requestFinish() {
        guard !finishing else { return }
        if direct?.hasUnsavedCapture == true { confirmAbandon = true; return }
        finishing = true
        camera.autoCapture = false
        camera.detectionPaused = true
        if !camera.isCapturing {
            if !camera.flushCourseDraft() { finishing = false; return }
            if !gallery.contains(where: { $0.pending }) && deliveringDrafts.isEmpty && queuedDraftIDs.isEmpty { closeCamera() }
        }
    }

    private func closeCamera() {
        camera.autoCapture = false
        camera.detectionPaused = true
        camera.stop()
        onFinish()
    }

    private func applyMode() {
        guard !finishing, direct?.hasUnsavedCapture != true else { return }
        paused = false
        camera.detectionPaused = false
        camera.autoCapture = !manual
        lastTouch = Date()
    }

    private func togglePause() {
        guard !finishing, direct?.hasUnsavedCapture != true else { return }
        paused.toggle()
        if !paused {
            guard camera.flushCourseDraft() else { paused = true; return }
            configureDraftJournal()
        }
        camera.autoCapture = !paused
        camera.detectionPaused = paused
        lastTouch = Date()
    }

    private func dim() {
        withAnimation { dimmed = true }
        UIScreen.main.brightness = 0.02
        // Aperçu sans rendu et capteur ralenti ; l'analyse des diapos continue.
        camera.setScreenDimmed(true)
    }

    private func wake() {
        withAnimation { dimmed = false }
        UIScreen.main.brightness = savedBrightness
        camera.setScreenDimmed(false)
        UIApplication.shared.isIdleTimerDisabled = true
        lastTouch = Date()
    }
}

// MARK: - Volet IA de la page

/// Volet IA à droite : notes de l'IA de la diapo affichée et questions-réponses, comme une conversation.
/// S'ouvre et se ferme ; tout se copie, s'exporte ou se pose dans la page.
struct LectureAIChatPanel: View {
    @Bindable var model: NotebookEditorModel
    let onClose: () -> Void
    @State private var question = ""
    @FocusState private var focused: Bool

    var body: some View {
        let page = model.currentPageID
        VStack(spacing: 0) {
            header(page)
            Divider()
            if let page {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(model.chat(page)) { m in bubble(m, page: page).id(m.id) }
                            if model.chatBusy.contains(page) {
                                HStack(spacing: 8) { ProgressView(); Text("L'IA réfléchit…").font(.caption) }
                                    .id("busy")
                            }
                        }
                        .padding(14)
                    }
                    .onChange(of: model.chat(page).count) { _, _ in
                        withAnimation { proxy.scrollTo(model.chat(page).last?.id, anchor: .bottom) }
                    }
                }
                input(page)
            } else {
                ContentUnavailableView("Aucune page", systemImage: "doc")
                    .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Theme.ink)
        .tint(Theme.ink)
        .background(Theme.panel)
        .environment(\.colorScheme, .light)
    }

    private func header(_ page: UUID?) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
            Text(page.flatMap { model.pageIDs.firstIndex(of: $0) }.map { "IA · page \($0 + 1)" } ?? "IA")
                .font(.headline)
            Spacer()
            if let page {
                Menu {
                    Button("Copier tout le volet", systemImage: "doc.on.doc") {
                        UIPasteboard.general.string = model.panelText(page)
                        model.toast = "Volet copié"
                    }
                    ShareLink(item: model.panelText(page)) { Label("Exporter le texte…", systemImage: "square.and.arrow.up") }
                    if let photo = model.pagePhotos[page]?.first(where: { !$0.notes.isEmpty }) {
                        Button("Poser les notes dans la page", systemImage: "note.text") {
                            model.placeAndSelectNotesBox(photo.id)
                        }
                    }
                    if !model.chat(page).isEmpty {
                        Button("Effacer la conversation", systemImage: "trash", role: .destructive) { model.clearChat(page) }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.system(size: 17, weight: .semibold)).frame(width: 32, height: 32)
                }
            }
            Button { onClose() } label: {
                Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).frame(width: 30, height: 30)
                    .background(Theme.ink.opacity(0.1), in: Circle())
            }
            .accessibilityLabel("Fermer le volet IA")
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    private func bubble(_ m: AIChatMessage, page: UUID) -> some View {
        let mine = m.role == .user
        return HStack {
            if mine { Spacer(minLength: 30) }
            Text(TextBoxText.rich(m.text))
                .font(.subheadline)
                .textSelection(.enabled)
                .padding(10)
                .background(mine ? Theme.lavender : Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contextMenu {
                    Button("Copier", systemImage: "doc.on.doc") { UIPasteboard.general.string = Self.plain(m.text) }
                    if !mine {
                        Button("Poser dans la page", systemImage: "text.badge.plus") { model.insertAIText(m.text, page: page) }
                    }
                }
            if !mine { Spacer(minLength: 30) }
        }
    }

    private func input(_ page: UUID) -> some View {
        HStack(spacing: 8) {
            TextField("Pose une question sur cette diapo…", text: $question, axis: .vertical)
                .lineLimit(1...4)
                .focused($focused)
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.ink.opacity(0.15)))
                .onSubmit { send(page) }
            Button { send(page) } label: {
                Image(systemName: "arrow.up.circle.fill").font(.system(size: 30))
            }
            .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty || model.chatBusy.contains(page))
            .accessibilityLabel("Envoyer la question")
        }
        .padding(10)
        .background(Theme.card)
    }

    private func send(_ page: UUID) {
        let q = question
        question = ""
        model.askAI(q, page: page)
    }

    static func plain(_ s: String) -> String { AIMarkdown.plain(s) }
}
