import SwiftUI

/// Assistant ChatGPT : description, compléments, substituts, illustrations, questions libres.
struct AIPanel: View {
    @Bindable var model: ReviewModel
    @State private var question = ""
    @State private var showSettings = false
    @State private var hasKey = ReviewModel.aiAvailable

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("Assistant ChatGPT", systemImage: "sparkles").font(.headline)
                    Spacer()
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                }

                if !hasKey {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Connecte ChatGPT").font(.subheadline.bold())
                        Text("Gratuit avec GitHub Models ou Google Gemini, inclus avec ton compte ChatGPT, ou payant avec une clé API : à choisir dans les réglages.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Button("Ouvrir les réglages") { showSettings = true }.buttonStyle(.borderedProminent)
                    }
                    .padding(14)
                    .glass(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }

                switch AIProvider.current {
                case .github:
                    Label("GitHub Models : gratuit", systemImage: "gift").font(.caption).foregroundStyle(.secondary)
                case .gemini:
                    Label("Google Gemini : gratuit", systemImage: "gift").font(.caption).foregroundStyle(.secondary)
                case .shortcut:
                    Label("Compte ChatGPT : inclus dans l'abonnement", systemImage: "person.crop.circle")
                        .font(.caption).foregroundStyle(.secondary)
                case .api:
                    Label("API OpenAI (payant) : ce mois-ci \(Pricing.format(CostTracker.monthTotal))", systemImage: "eurosign.circle")
                        .font(.caption).foregroundStyle(.secondary)
                }

                LazyVGrid(columns: columns, spacing: 10) {
                    action("Décrire l'image", "eye", .describe)
                    action("Compléments", "books.vertical", .complements)
                    action("Substituts", "arrow.triangle.2.circlepath", .substitutes)
                    action("Illustrations", "photo.on.rectangle.angled", .illustrations)
                }
                .disabled(!hasKey)

                HStack(spacing: 8) {
                    TextField("Pose une question sur cette page…", text: $question, axis: .vertical)
                        .lineLimit(1...4)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .glass(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .onSubmit(ask)
                    Button(action: ask) {
                        Image(systemName: "arrow.up").font(.headline).foregroundStyle(.white).frame(width: 40, height: 40)
                    }
                    .glass(Circle(), tint: .indigo, interactive: true)
                    .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty || !hasKey)
                }

                if let err = model.aiError {
                    Text(err).font(.footnote).foregroundStyle(.red)
                }

                ForEach(model.aiResults) { result in
                    ResultCard(model: model, result: result)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                .animation(Motion.bouncy, value: model.aiResults.map(\.id))

                Group {
                    switch AIProvider.current {
                    case .shortcut:
                        Text("Via ton compte ChatGPT : l'app Raccourcis s'ouvre un instant puis tu reviens ici avec la réponse. La photo de la diapo passe par le presse-papiers.")
                    case .github:
                        Text("La photo de la diapo et son texte sont envoyés à GitHub Models (modèles OpenAI) uniquement quand tu lances une action.")
                    case .gemini:
                        Text("La photo de la diapo et son texte sont envoyés à Google uniquement quand tu lances une action. En formule gratuite, Google peut utiliser ces contenus pour améliorer ses produits.")
                    case .api:
                        Text("La photo de la diapo et son texte sont envoyés à OpenAI uniquement quand tu lances une action.")
                    }
                }
                .font(.caption2).foregroundStyle(.secondary)
            }
            .padding(16)
        }
        .sheet(isPresented: $showSettings, onDismiss: { hasKey = ReviewModel.aiAvailable }) {
            SettingsView(chooseDataFolder: nil, storageError: .constant(nil))
        }
    }

    private func action(_ title: String, _ icon: String, _ kind: AIResult.Kind) -> some View {
        Button { model.runAI(kind) } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title3)
                    .symbolEffect(.bounce, value: model.aiResults.filter { $0.kind == kind }.count)
                Text(title).font(.footnote.weight(.semibold))
                Text(AIProvider.current.textCostLabel).font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
        }
        .buttonStyle(PressStyle())
        .glass(RoundedRectangle(cornerRadius: 18, style: .continuous), interactive: true)
    }

    private func ask() {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        model.runAI(.question, question: q)
        question = ""
    }
}

private struct ResultCard: View {
    let model: ReviewModel
    let result: AIResult

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Text(result.title).font(.subheadline.bold()).lineLimit(2)
                Spacer()
                Button { withAnimation { model.removeResult(result.id) } } label: {
                    Image(systemName: "xmark").font(.caption.bold()).foregroundStyle(.secondary)
                }
            }

            if let img = result.image {
                Image(uiImage: img).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            if !result.text.isEmpty {
                // RG-170 : markdown de la réponse mis en forme (titres, puces, gras…).
                Text(TextBoxText.rich(result.text)).font(.callout).textSelection(.enabled)
            }
            if result.isLoading {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(result.kind == .image ? "Création de l'image (jusqu'à une minute)…"
                         : (AIProvider.current == .shortcut ? "En attente de ChatGPT (Raccourcis)…" : "ChatGPT réfléchit…"))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if let err = result.error {
                Text(err).font(.footnote).foregroundStyle(.red)
            }
            if let note = result.modelNote {
                Label(note, systemImage: "cpu").font(.caption2).foregroundStyle(.secondary)
            }
            if let cost = result.cost {
                Label("Coût : \(Pricing.format(cost))", systemImage: "eurosign.circle")
                    .font(.caption2).foregroundStyle(.secondary)
            }

            if !result.isLoading, result.error == nil {
                if result.kind == .illustrations, !SettingsKeys.canGenerateImages {
                    Text("Générer ces illustrations est payant (\(Pricing.short(Pricing.estimateImage)) par image, via une clé API OpenAI). Gratuit : copie une idée dans l'app ChatGPT.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if result.kind == .illustrations, SettingsKeys.canGenerateImages {
                    ForEach(AIPrompts.ideas(in: result.text), id: \.self) { idea in
                        Button { model.generateIllustration(idea: idea) } label: {
                            Label("Générer (\(SettingsKeys.imagesUseGemini ? "Gemini" : Pricing.short(Pricing.estimateImage))) : \(idea)", systemImage: "paintbrush.pointed")
                                .font(.footnote.weight(.semibold)).lineLimit(1)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                if result.kind == .substitutes || result.kind == .describe, model.hasPhoto, SettingsKeys.canRedrawImages {
                    Button { model.redrawSubstitute() } label: {
                        Label("Redessiner les schémas au propre (\(Pricing.short(Pricing.estimateRedraw)))", systemImage: "wand.and.rays")
                            .font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                }
                HStack {
                    Button { withAnimation { model.addToPage(result.id) } } label: {
                        Label(result.addedToPage ? "Ajouté à la page" : "Ajouter à la page",
                              systemImage: result.addedToPage ? "checkmark" : "plus")
                            .font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(result.addedToPage)
                    if result.image == nil {
                        Button { UIPasteboard.general.string = result.text } label: {
                            Image(systemName: "doc.on.doc")
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
        .padding(14)
        .glass(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
