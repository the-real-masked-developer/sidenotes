import SwiftUI
import UIKit

/// Inspecteur permanent du cours. Les cartes sont virtualisées ; aucune requête IA au changement d'onglet.
struct LectureAIPanel: View {
    let model: NotebookEditorModel
    let width: CGFloat
    let onClose: (() -> Void)?
    @State private var category: LectureAINoteCategory = .transcription
    @State private var showCompile = false
    @State private var showChat = false

    var body: some View {
        let entries = model.lectureAIEntries
        let selected = entries.first { $0.id == model.aiPanelPhotoID }
        let shown = selected.map { [$0] } ?? entries
        VStack(spacing: 0) {
            header(entries: entries, selected: selected)
            tabs
            Divider()
            if shown.isEmpty {
                ContentUnavailableView("Aucune diapo", systemImage: "doc.text.image",
                                       description: Text("Les résultats IA apparaîtront ici."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(shown) { entry in card(entry) }
                    }
                    .padding(10)
                }
                .id(category)
            }
            Divider()
            Button { showChat = true } label: {
                Label("Poser une question à l'IA", systemImage: "bubble.left.and.bubble.right")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Theme.lavender, in: RoundedRectangle(cornerRadius: 11))
            }
            .buttonStyle(PressStyle())
            .disabled(model.currentPageID == nil)
            .padding(10)
        }
        .frame(width: width)
        .frame(maxHeight: .infinity)
        .foregroundStyle(Theme.ink)
        .tint(Theme.ink)
        .background(Theme.panel)
        .overlay(alignment: .leading) { Rectangle().fill(Theme.ink.opacity(0.12)).frame(width: 0.5).allowsHitTesting(false) }
        .environment(\.colorScheme, .light)
        .sheet(isPresented: $showCompile) {
            LectureAICompileSheet(model: model).lavenderPanel()
        }
        .onChange(of: selected?.id) { _, id in
            if id == nil, model.aiPanelPhotoID != nil { model.aiPanelPhotoID = nil }
        }
        .sheet(isPresented: $showChat) {
            LectureAIChatPanel(model: model, onClose: { showChat = false }).lavenderPanel()
        }
    }

    private func header(entries: [LectureAIEntry], selected: LectureAIEntry?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text("Volet IA").font(.headline)
                    .accessibilityIdentifier("lecture.ai.title")
                Spacer(minLength: 0)
                Menu {
                    Button("Compiler les notes en fin de carnet", systemImage: "doc.on.doc") { showCompile = true }
                        .disabled(entries.isEmpty || !model.canCompileLectureAI)
                    if let selected, !selected.photo.notes.isEmpty {
                        Button("Poser les notes dans la page", systemImage: "note.text") {
                            model.placeAndSelectNotesBox(selected.id)
                        }
                    }
                    if let page = model.currentPageID {
                        Button("Copier le texte de la page", systemImage: "doc.on.doc") {
                            UIPasteboard.general.string = model.panelText(page)
                        }
                        ShareLink(item: model.panelText(page)) { Label("Exporter le texte de la page…", systemImage: "square.and.arrow.up") }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.system(size: 18, weight: .semibold))
                        .frame(minWidth: 36, minHeight: 40)
                }
                .accessibilityLabel("Options du volet IA")
                .accessibilityIdentifier("lecture.ai.options")
                if let onClose {
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.caption.bold()).frame(width: 30, height: 40)
                    }
                    .accessibilityLabel("Fermer le volet IA")
                }
            }
            HStack {
                Text(selected?.title ?? "Toutes les diapos · \(entries.count)")
                    .font(.caption).foregroundStyle(Theme.ink.opacity(0.75))
                    .accessibilityIdentifier("lecture.ai.scope")
                Spacer(minLength: 0)
                if selected != nil {
                    Button("Toutes") { model.aiPanelPhotoID = nil }
                        .font(.caption.weight(.semibold))
                        .accessibilityIdentifier("lecture.ai.all")
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    private var tabs: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 5)], spacing: 5) {
            ForEach(LectureAINoteCategory.allCases) { tab in
                Button { category = tab } label: {
                    Text(tab.shortTitle).font(.caption.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .padding(.horizontal, 4)
                        .background(category == tab ? Theme.lavender : Theme.card,
                                    in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.ink.opacity(category == tab ? 0.35 : 0.08)))
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(tab.title)
                .accessibilityIdentifier("lecture.ai.tab.\(tab.rawValue)")
                .accessibilityAddTraits(category == tab ? .isSelected : [])
            }
        }
        .padding(.horizontal, 10).padding(.bottom, 10)
    }

    private func card(_ entry: LectureAIEntry) -> some View {
        let content = category.text(for: entry.photo)
        return VStack(alignment: .leading, spacing: 9) {
            Button { model.locateLectureAIPhoto(entry.id) } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(entry.title).font(.caption.weight(.semibold))
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.right").font(.caption)
                    }
                    if let content {
                        // RG-170 : même mise en forme pour toutes les catégories (la
                        // retranscription de l'IA contient elle aussi titres et puces).
                        Text(TextBoxText.rich(content)).font(.subheadline)
                    } else {
                        Text("Contenu non généré").font(.caption).foregroundStyle(Theme.ink.opacity(0.6))
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("lecture.ai.slide.\(entry.id.uuidString)")
            .contextMenu {
                if let content {
                    Button("Copier le texte", systemImage: "doc.on.doc") { UIPasteboard.general.string = content }
                }
            }
            if model.captureState.isWritingNotes(entry.id) {
                HStack { ProgressView(); Text("L'IA rédige…").font(.caption) }
            } else if content == nil {
                Button {
                    model.generateMissingLectureAI(entry.id)
                } label: {
                    Label("Générer les contenus manquants", systemImage: "wand.and.stars")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.borderless)
                .disabled(!model.canCompileLectureAI)
                Text("Une requête IA · selon le fournisseur configuré.")
                    .font(.caption2).foregroundStyle(Theme.ink.opacity(0.65))
            }
        }
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.ink.opacity(0.1)))
    }
}

private struct LectureAICompileSheet: View {
    let model: NotebookEditorModel
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<LectureAINoteCategory> = [.transcription]
    @State private var error: String?

    var body: some View {
        let entries = model.lectureAIEntries
        let available = entries.reduce(0) { count, entry in
            count + selected.filter { $0.text(for: entry.photo) != nil }.count
        }
        NavigationStack {
            Form {
                Section("Contenus de toutes les diapos") {
                    ForEach(LectureAINoteCategory.allCases) { category in
                        Toggle(category.title, isOn: Binding(get: { selected.contains(category) }, set: { on in
                            if on { selected.insert(category) } else { selected.remove(category) }
                            error = nil
                        }))
                    }
                }
                Section("Destination") {
                    Text("Fin du carnet · pages clavier entièrement éditables")
                    Text("\(available) contenu(s) disponible(s) sur \(entries.count * selected.count). Les contenus manquants sont signalés, sans requête IA supplémentaire. Les notes originales restent intactes.")
                        .font(.caption)
                    if let error { Text(error).foregroundStyle(.red) }
                }
                Button("Créer les pages de notes") {
                    if model.compileLectureAI(selected) { dismiss() }
                    else { error = model.toast ?? "Impossible de créer les pages." }
                }
                .disabled(available == 0 || !model.canCompileLectureAI)
            }
            .navigationTitle("Compiler les notes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } } }
        }
    }
}
