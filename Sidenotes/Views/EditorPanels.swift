import SwiftUI
import UniformTypeIdentifiers
import UIKit

// MARK: - Forme d'onglet (façon navigateur)

/// Onglet aux coins hauts arrondis, avec de petits arrondis évasés en bas qui le relient à la barre d'outils.
struct ChromeTabShape: Shape {
    var radius: CGFloat = 9
    var flare: CGFloat = 7

    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX - flare, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - flare), control: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + radius))
        p.addQuadCurve(to: CGPoint(x: r.minX + radius, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - radius, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + radius), control: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - flare))
        p.addQuadCurve(to: CGPoint(x: r.maxX + flare, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Éléments communs des fenêtres maison

private struct PanelSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(.caption.weight(.bold)).tracking(0.6).foregroundStyle(Theme.ink.opacity(0.6))
            content
        }
    }
}

private struct PanelRow: View {
    let icon: String
    let title: String
    var destructive = false
    var trailing: String? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 16, weight: .semibold)).frame(width: 24)
                Text(title).font(.body)
                Spacer(minLength: 0)
                if let trailing { Text(trailing).font(.subheadline).foregroundStyle(Theme.ink.opacity(0.55)) }
            }
            .foregroundStyle(destructive ? Color(hex: "#B23A48") : Theme.ink)
            .padding(.horizontal, 12).frame(height: 44)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }
}

// MARK: - Ajouter une page

/// Ajout de page visuel : type de papier et couleur du papier, avec un mini aperçu dans chaque choix.
struct AddPagePanel: View {
    let model: NotebookEditorModel
    let onImage: () -> Void
    let onPDF: () -> Void
    let onDone: () -> Void
    @State private var tone: PaperTone = .defaultTone

    private let columns = [GridItem(.adaptive(minimum: 74), spacing: 10)]

    /// Modèle de page de cours à proposer : celui du carnet, sinon celui de la dernière page à cadres.
    private var lectureTemplate: LectureTemplate? {
        model.lectureTemplate ?? model.pageIDs.reversed().compactMap { model.slide($0)?.lecture }.first
    }

    /// « Ligné · Blanc · paysage · page de cours (2 diapos) » : ce que reprend « Comme cette page ».
    private var currentDescription: String {
        var parts = [current.style.label, current.tone.label]
        if let id = model.currentPageID, let s = model.slide(id), !s.isCover, !s.isPDF {
            if s.isLandscape { parts.append("paysage") }
            if let l = s.lecture { parts.append("page de cours (\(l.count) diapo\(l.count > 1 ? "s" : ""))") }
        }
        return parts.joined(separator: " · ")
    }

    /// Papier de la page affichée.
    private var current: PaperSpec {
        guard let id = model.currentPageID, let s = model.slide(id) else {
            return PaperSpec(style: model.defaultPaper, tone: .defaultTone)
        }
        return PaperSpec.of(s, in: model.document)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Nouvelle page après celle-ci").font(.headline).foregroundStyle(Theme.ink)
                // En premier : une page identique à celle affichée (papier, couleur, orientation, cadres du mode cours).
                Button {
                    model.addPageLikeCurrent()
                    onDone()
                } label: {
                    HStack(spacing: 12) {
                        PaperPreview(style: current.style, tone: current.tone)
                            .frame(width: 40, height: 56)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.ink.opacity(0.3), lineWidth: 1))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Comme cette page").font(.subheadline.weight(.semibold))
                            Text(currentDescription).font(.caption).foregroundStyle(Theme.ink.opacity(0.7))
                        }
                        Spacer()
                        Image(systemName: "plus.circle.fill").font(.system(size: 22))
                    }
                    .padding(10)
                    .background(Theme.lavender.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .foregroundStyle(Theme.ink)
                }
                .buttonStyle(PressStyle())
                .accessibilityIdentifier("addPage.likeCurrent")

                // Mode cours actif sur ce carnet : une page à cadres, même si la page affichée n'en est pas une.
                if model.hasLectureMode, let t = lectureTemplate {
                    Button {
                        model.addLecturePageHere()
                        onDone()
                    } label: {
                        HStack(spacing: 12) {
                            MiniLecturePage(landscape: t.landscape, count: t.count, selected: true)
                                .frame(width: 40, height: 56)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Page de cours").font(.subheadline.weight(.semibold))
                                Text("\(t.count) diapo\(t.count > 1 ? "s" : "") · \(t.landscape ? "paysage" : "portrait") · \(t.ratio == "3:4" ? "format portrait" : t.ratio)")
                                    .font(.caption).foregroundStyle(Theme.ink.opacity(0.7))
                            }
                            Spacer()
                            Image(systemName: "plus.circle.fill").font(.system(size: 22))
                        }
                        .padding(10)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.ink.opacity(0.15)))
                        .foregroundStyle(Theme.ink)
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityIdentifier("addPage.lecture")
                }

                PanelSection(title: "Couleur du papier") {
                    HStack(spacing: 10) {
                        ForEach(PaperTone.allCases) { t in
                            Button { withAnimation(Motion.snappy) { tone = t } } label: {
                                VStack(spacing: 5) {
                                    PaperPreview(style: .blank, tone: t)
                                        .frame(width: 44, height: 30)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                        .overlay(RoundedRectangle(cornerRadius: 6)
                                            .stroke(tone == t ? Theme.ink : Theme.ink.opacity(0.2), lineWidth: tone == t ? 2.5 : 1))
                                    Text(t.label).font(.caption2.weight(tone == t ? .bold : .regular))
                                }
                            }
                            .buttonStyle(PressStyle())
                        }
                    }
                }

                PanelSection(title: "Type de papier") {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(PaperStyle.allCases) { p in
                            tile(p.label, selected: p == current.style) {
                                PaperPreview(style: p, tone: tone)
                            } action: {
                                model.addBlankPage(p, tone: tone)
                                onDone()
                            }
                        }
                    }
                }

                PanelSection(title: "Importer") {
                    HStack(spacing: 12) {
                        tile("Image") {
                            Image(systemName: "photo").font(.system(size: 26, weight: .medium)).foregroundStyle(Theme.ink)
                                .frame(width: 60, height: 84).background(Theme.card)
                        } action: { onImage() }
                        tile("PDF") {
                            Image(systemName: "doc.richtext").font(.system(size: 26, weight: .medium)).foregroundStyle(Theme.ink)
                                .frame(width: 60, height: 84).background(Theme.card)
                        } action: { onPDF() }
                    }
                }
            }
            .padding(18)
        }
        .frame(width: 360)
        .frame(maxHeight: 560)
        .onAppear { tone = current.tone }          // couleur de la page affichée, présélectionnée
    }

    private func tile<P: View>(_ label: String, selected: Bool = false, @ViewBuilder preview: () -> P,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                preview()
                    .frame(width: 60, height: 84)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6)
                        .stroke(selected ? Theme.ink : Theme.ink.opacity(0.25), lineWidth: selected ? 2.5 : 1))
                    .shadow(color: Theme.ink.opacity(0.12), radius: 3, y: 1)
                Text(label).font(.caption.weight(.medium)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .buttonStyle(PressStyle())
    }
}

// MARK: - Plus d'options

enum MoreAction { case ai, pageText, flashcards, exportPDF, exportPNG, exportNative, exportGoodnotes, search, rename, deletePage, newTab, lecture }

struct MorePanel: View {
    @Bindable var model: NotebookEditorModel
    @AppStorage(CompanionSettings.enabledKey) private var companion = true
    let compact: Bool
    let action: (MoreAction) -> Void
    @Environment(LibraryStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PanelSection(title: "Cette page") {
                    PanelRow(icon: "sparkles", title: "Assistant IA") { action(.ai) }
                    if model.currentPageID.flatMap(model.slide)?.hasPhoto == true {
                        PanelRow(icon: "text.viewfinder", title: "Texte & rognage de la diapo") { action(.pageText) }
                    }
                    paperChooser
                    if let id = model.currentPageID, model.slide(id)?.isCover == false {
                        let land = model.slide(id)?.isLandscape ?? false
                        PanelRow(icon: land ? "rectangle.portrait" : "rectangle",
                                 title: land ? "Passer en portrait" : "Passer en paysage") { model.setLandscape(!land, pages: [id]) }
                    }
                    PanelRow(icon: "plus.square.on.square", title: "Dupliquer la page") {
                        if let id = model.currentPageID { model.duplicatePage(id) }
                    }
                    PanelRow(icon: "trash", title: "Supprimer la page", destructive: true) { action(.deletePage) }
                }

                PanelSection(title: "Carnet") {
                    PanelRow(icon: "doc.text.image", title: "Diapos et notes…") { action(.lecture) }
                    PanelRow(icon: "rectangle.on.rectangle.angled", title: "Flashcards") { action(.flashcards) }
                    if compact { PanelRow(icon: "magnifyingglass", title: "Rechercher") { action(.search) } }
                    PanelRow(icon: "plus.rectangle.on.rectangle", title: "Ouvrir un autre carnet") { action(.newTab) }
                    PanelRow(icon: "pencil", title: "Renommer") { action(.rename) }
                    toggleRow("Page de couverture", icon: "book.closed", isOn: Binding(
                        get: { store.hasCoverPage(model.docID) },
                        set: { on in model.saveNow(); store.setCoverPage(on, for: model.docID); model.reload() }))
                    if store.hasCoverPage(model.docID) {
                        coverStyles
                        coverLabels
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Défilement des pages", systemImage: "scroll").font(.subheadline.weight(.medium))
                        Picker("Défilement", selection: Binding(get: { model.horizontalScroll }, set: { model.horizontalScroll = $0 })) {
                            Text("Vertical").tag(false)
                            Text("Horizontal").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding(12)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    toggleRow("Dessiner avec le doigt", icon: "hand.draw", isOn: $model.fingerDrawing)
                    toggleRow("Lasso au doigt sur les pages clavier", icon: "lasso", isOn: $model.keyboardFingerLasso)
                    Text("Sinon, seul le stylet trace le lasso ; le doigt fait défiler.")
                        .font(.caption).foregroundStyle(.secondary)
                    toggleRow("Notes de l'IA après chaque photo", icon: "sparkles", isOn: Binding(
                        get: { model.autoAINotes }, set: { model.autoAINotes = $0 }))
                    toggleRow("Texte de la diapo sous la photo", icon: "text.below.photo", isOn: Binding(
                        get: { model.showSlideText }, set: { model.showSlideText = $0 }))
                    toggleRow("Garder le texte des schémas", icon: "point.3.connected.trianglepath.dotted", isOn: Binding(
                        get: { model.keepSchemaText }, set: { model.keepSchemaText = $0 }))
                    toggleRow("Annuler : 2 doigts, 2 tapes · Rétablir : 3 doigts", icon: "hand.tap", isOn: $model.tapUndo)
                    toggleRow("Compagnon (trombone)", icon: "paperclip", isOn: $companion)
                }

                PanelSection(title: "Exporter") {
                    PanelRow(icon: ExportFormat.goodnotes.icon, title: ExportFormat.goodnotes.label) { action(.exportGoodnotes) }
                    PanelRow(icon: ExportFormat.pdf.icon, title: ExportFormat.pdf.label) { action(.exportPDF) }
                    PanelRow(icon: ExportFormat.png.icon, title: ExportFormat.png.label) { action(.exportPNG) }
                    PanelRow(icon: ExportFormat.native.icon, title: ExportFormat.native.label) { action(.exportNative) }
                }
            }
            .padding(18)
        }
        .foregroundStyle(Theme.ink)
        .frame(width: 340)
        .frame(maxHeight: 620)
    }

    /// Étiquette du titre de la couverture, en mini aperçus (« Auto » : celle du style).
    private var coverLabels: some View {
        let doc = model.document
        let current = doc?.coverLabel
        let options: [(raw: String?, name: String)] = [(nil, "Auto")] + CoverLabel.allCases.map { ($0.rawValue, $0.label) }
        return VStack(alignment: .leading, spacing: 8) {
            Label("Étiquette du titre", systemImage: "tag").font(.subheadline.weight(.medium))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(options, id: \.name) { option in
                        let on = current == option.raw
                        Button {
                            model.saveNow()
                            store.setCoverLabel(option.raw, for: model.docID)
                            model.reload()
                        } label: {
                            VStack(spacing: 4) {
                                CoverThumb(cover: CoverInfo(title: doc?.title ?? "Cours", colorHex: doc?.coverHex ?? "#9C8FC9",
                                                            date: doc?.createdAt ?? .now, font: doc?.coverFont,
                                                            style: doc?.coverStyle, label: option.raw),
                                           width: 54)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                                    .overlay(RoundedRectangle(cornerRadius: 4)
                                        .stroke(on ? Theme.ink : Theme.ink.opacity(0.2), lineWidth: on ? 2.5 : 1))
                                Text(option.name).font(.caption2).lineLimit(1)
                            }
                            .frame(width: 64)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel("Étiquette : \(option.name)")
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(2)
            }
        }
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// Styles de la page de garde, en mini aperçus.
    private var coverStyles: some View {
        let doc = model.document
        let current = doc?.coverStyle ?? CoverStyle.classic.rawValue
        return VStack(alignment: .leading, spacing: 8) {
            Label("Style de couverture", systemImage: "paintbrush.pointed").font(.subheadline.weight(.medium))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(CoverStyle.allCases) { st in
                        Button {
                            model.saveNow()
                            store.setCoverStyle(st.rawValue, for: model.docID)
                            model.reload()
                        } label: {
                            VStack(spacing: 4) {
                                CoverThumb(cover: CoverInfo(title: doc?.title ?? "Cours", colorHex: doc?.coverHex ?? "#9C8FC9",
                                                            date: doc?.createdAt ?? .now, font: doc?.coverFont, style: st.rawValue,
                                                            label: doc?.coverLabel),
                                           width: 54)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                                    .overlay(RoundedRectangle(cornerRadius: 4)
                                        .stroke(current == st.rawValue ? Theme.ink : Theme.ink.opacity(0.2), lineWidth: current == st.rawValue ? 2.5 : 1))
                                Text(st.label).font(.caption2).lineLimit(1)
                            }
                            .frame(width: 64)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle())
                    }
                }
                .padding(2)
            }
        }
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func toggleRow(_ title: String, icon: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) { Label(title, systemImage: icon).font(.body) }
            .padding(.horizontal, 12).frame(height: 44)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// Papier de la page affichée : motif et couleur, en mini aperçus.
    @ViewBuilder
    private var paperChooser: some View {
        if let id = model.currentPageID, let slide = model.slide(id), !slide.isCover {
            let spec = PaperSpec.of(slide, in: model.document)
            VStack(alignment: .leading, spacing: 8) {
                Label("Papier de la page", systemImage: "doc.text").font(.subheadline.weight(.medium))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(PaperStyle.allCases) { p in
                            Button { model.setPaper(p, for: id) } label: {
                                PaperPreview(style: p, tone: spec.tone)
                                    .frame(width: 36, height: 50)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                                    .overlay(RoundedRectangle(cornerRadius: 4)
                                        .stroke(spec.style == p ? Theme.ink : Theme.ink.opacity(0.2), lineWidth: spec.style == p ? 2 : 1))
                            }
                            .accessibilityLabel(p.label)
                        }
                        Divider().frame(height: 36)
                        ForEach(PaperTone.allCases) { t in
                            Button { model.setPaper(nil, tone: t, for: id) } label: {
                                PaperPreview(style: .blank, tone: t)
                                    .frame(width: 30, height: 30)
                                    .clipShape(Circle())
                                    .overlay(Circle().stroke(spec.tone == t ? Theme.ink : Theme.ink.opacity(0.2), lineWidth: spec.tone == t ? 2 : 1))
                            }
                            .accessibilityLabel(t.label)
                        }
                    }
                    .padding(2)
                }
            }
            .padding(12)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

// MARK: - Couleurs rapides et palettes

/// Toutes les couleurs rapides (choisir, modifier avec pipette, ajouter, retirer, réorganiser) et les palettes.
/// Modifier une palette intégrée en crée une copie personnelle ; une palette personnelle est modifiée directement.
/// Le bandeau des couleurs est hors de la liste (RG-183) : un appui long ne soulève plus toute la palette.
struct QuickColorsPanel: View {
    @Bindable var model: NotebookEditorModel
    let highlighter: Bool
    @State private var editing = false
    @State private var addingIndex: Int?            // couleur en cours d'ajout (le sélecteur envoie plusieurs valeurs)
    private var palettes: PaletteStore { PaletteStore.shared }

    private var colors: [String] { highlighter ? model.highlighterColors : model.penColors }
    private var selected: Int { highlighter ? model.highlighterColorIndex : model.penColorIndex }
    private var currentPaletteID: UUID? { highlighter ? model.highlighterPaletteID : model.penPaletteID }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                quickColorsCard
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 2)
                    .zIndex(1)
                List {
                    paletteSection("Mes palettes", list: palettes.custom, emptyText: "Aucune palette personnelle pour l'instant.")
                    paletteSection("Palettes standards", list: PaletteStore.builtIns, emptyText: nil)

                    Section {
                        Button {
                            let n = palettes.custom.count + 1
                            let p = palettes.create(named: "Ma palette \(n)", colors: colors)
                            if highlighter { model.highlighterPaletteID = p.id } else { model.penPaletteID = p.id }
                        } label: {
                            Label("Enregistrer ces couleurs comme palette", systemImage: "square.and.arrow.down")
                        }
                    } footer: {
                        Text("Toucher une palette remplace les couleurs rapides ; la maintenir propose d'ajouter ses couleurs.")
                    }
                    .listRowBackground(Theme.card)
                }
                .scrollContentBackground(.hidden)
            }
            .background(Theme.panel)
            .navigationTitle("Couleurs")
            .navigationBarTitleDisplayMode(.inline)
        }
        .foregroundStyle(Theme.ink)
        .frame(width: 360, height: 600)
        .onDisappear { addingIndex = nil }
    }

    // MARK: Couleurs rapides

    private var quickColorsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("COULEURS RAPIDES").font(.caption.weight(.semibold)).foregroundStyle(Theme.ink.opacity(0.6))
                Spacer()
                Button(editing ? "OK" : "Modifier") { withAnimation(Motion.snappy) { editing.toggle(); addingIndex = nil } }
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("quickColors.edit")
            }
            QuickColorStrip(model: model, highlighter: highlighter, editing: editing, addingIndex: $addingIndex)
            Divider()
            ColorPicker(selection: Binding(
                get: { Color(hex: colors.isEmpty ? "#1C1B22" : colors[min(max(selected, 0), colors.count - 1)]) },
                set: { c in
                    let i = selected
                    model.editQuickColors(highlighter: highlighter) { list in
                        if list.indices.contains(i) { list[i] = c.hexString }
                    }
                }),
                        supportsOpacity: false) {
                Label("Modifier la couleur choisie", systemImage: "eyedropper")
            }
            .font(.subheadline)
            Divider()
            NavigationLink {
                AddPaletteColorsView(model: model, highlighter: highlighter)
            } label: {
                HStack {
                    Label("Ajouter des couleurs d'une palette", systemImage: "plus.circle")
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.ink.opacity(0.35))
                }
                .font(.subheadline)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("quickColors.addFromPalette")
        }
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Palettes

    @ViewBuilder
    private func paletteSection(_ title: String, list: [UserPalette], emptyText: String?) -> some View {
        Section(title) {
            if list.isEmpty, let emptyText {
                Text(emptyText).font(.footnote).foregroundStyle(Theme.ink.opacity(0.6))
            }
            ForEach(list.prefix(2)) { p in paletteRow(p) }
            if list.count > 2 {
                NavigationLink {
                    PaletteListView(title: title, palettes: list, row: { p in AnyView(paletteRow(p)) })
                } label: {
                    Label("Voir toutes (\(list.count))", systemImage: "square.grid.2x2")
                }
            }
        }
        .listRowBackground(Theme.card)
    }

    private func paletteRow(_ p: UserPalette) -> some View {
        Button { withAnimation(Motion.snappy) { model.applyPalette(p, highlighter: highlighter) } } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(p.name).font(.subheadline.weight(.semibold))
                    HStack(spacing: 3) {
                        ForEach(Array(p.colors.prefix(12).enumerated()), id: \.offset) { _, h in
                            Circle().fill(Color(hex: h)).frame(width: 14, height: 14)
                                .overlay(Circle().stroke(Color.gray.opacity(0.3), lineWidth: 0.5))
                        }
                    }
                }
                Spacer(minLength: 0)
                if currentPaletteID == p.id { Image(systemName: "checkmark.circle.fill").font(.system(size: 18)) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                withAnimation(Motion.snappy) { model.addQuickColors(p.colors, highlighter: highlighter, select: false) }
            } label: { Label("Ajouter", systemImage: "plus.circle") }
            .tint(Color(hex: "#1F7A6D"))
        }
        .contextMenu {
            Button { withAnimation(Motion.snappy) { model.applyPalette(p, highlighter: highlighter) } } label: {
                Label("Utiliser cette palette", systemImage: "paintpalette")
            }
            Button { withAnimation(Motion.snappy) { model.addQuickColors(p.colors, highlighter: highlighter, select: false) } } label: {
                Label("Ajouter ses couleurs à l'accès rapide", systemImage: "plus.circle")
            }
            Button { palettes.create(named: p.name + " (copie)", colors: p.colors) } label: {
                Label("Dupliquer", systemImage: "plus.square.on.square")
            }
            if !p.builtIn {
                Button(role: .destructive) { palettes.delete(p.id) } label: { Label("Supprimer", systemImage: "trash") }
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !p.builtIn {
                Button(role: .destructive) { palettes.delete(p.id) } label: { Label("Supprimer", systemImage: "trash") }
            }
            Button { palettes.create(named: p.name + " (copie)", colors: p.colors) } label: {
                Label("Dupliquer", systemImage: "plus.square.on.square")
            }
            .tint(Theme.ink)
        }
    }
}

/// Volet « toutes les palettes » d'un groupe.
private struct PaletteListView: View {
    let title: String
    let palettes: [UserPalette]
    let row: (UserPalette) -> AnyView

    var body: some View {
        List {
            ForEach(palettes) { p in row(p) }
                .listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.panel)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
