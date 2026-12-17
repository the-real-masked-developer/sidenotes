import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

extension EditorScreen {
    // MARK: Barre flottante (propriétés de l'outil + annuler/rétablir)

    var floatingBar: AnyView {
        AnyView(
            HStack(spacing: 2) {
                Button { undoTaps += 1; withAnimation(Motion.snappy) { model.undo() } } label: {
                    Image(systemName: "arrow.uturn.backward").font(.system(size: 16, weight: .medium))
                        .frame(width: 34, height: 34).bounce(on: undoTaps)
                }
                .accessibilityLabel("Annuler").accessibilityIdentifier("editor.undo").buttonStyle(PressStyle()).disabled(!model.canUndo).opacity(model.canUndo ? 1 : 0.3)
                .tip("Annuler", "Défait la dernière action.", icon: "arrow.uturn.backward")
                Button { redoTaps += 1; withAnimation(Motion.snappy) { model.redo() } } label: {
                    Image(systemName: "arrow.uturn.forward").font(.system(size: 16, weight: .medium))
                        .frame(width: 34, height: 34).bounce(on: redoTaps)
                }
                .accessibilityLabel("Rétablir").accessibilityIdentifier("editor.redo").buttonStyle(PressStyle()).disabled(!model.canRedo).opacity(model.canRedo ? 1 : 0.3)
                .tip("Rétablir", "Refait l'action annulée.", icon: "arrow.uturn.forward")
                Divider().frame(height: 24).padding(.horizontal, 4)
                toolProperties
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                    .id(model.tool)
            }
            .animation(Motion.snappy, value: model.tool)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .frame(maxWidth: compact ? .infinity : nil, alignment: .leading)
            .modifier(FloatingBarStyle(keyboard: model.tool == .text && model.currentIsKeyboard))
            .padding(.horizontal, 10)
        )
    }

    @ViewBuilder
    private var toolProperties: some View {
        switch model.tool {
        case .hand:
            hint("Un doigt pour défiler, deux pour zoomer")
        case .pen:
            toolOptionsButton(kind: .of(model.penStyle), hex: model.penColors[model.penColorIndex],
                              label: model.penStyle.label)
            highlighterSwitch
            eraserSwitch
            colorPresets($model.penColors, selected: $model.penColorIndex, tag: 0)
            addColorButton(highlighter: false)
            widthPresets($model.activePenWidths, selected: $model.penWidthIndex, color: Color(hex: model.penColors[model.penColorIndex]),
                         range: model.penWidthRange, dot: 1.2, tag: 0)
        case .highlighter:
            penReturnButton
            highlighterSwitch
            eraserSwitch
            colorPresets($model.highlighterColors, selected: $model.highlighterColorIndex, tag: 10)
            addColorButton(highlighter: true)
            widthPresets($model.highlighterWidths, selected: $model.highlighterWidthIndex,
                         color: Color(hex: model.highlighterColors[model.highlighterColorIndex]),
                         range: NotebookEditorModel.highlighterWidthRange, dot: 0.6, tag: 10)
            Button { showToolOptions.toggle() } label: {
                Label("\(Int((model.highlighterOpacity * 100).rounded())) %", systemImage: "drop.halffull")
                    .font(.caption.weight(.semibold)).monospacedDigit()
                    .padding(.horizontal, 8).frame(height: 34)
                    .background(Theme.card, in: Capsule())
            }
            .accessibilityLabel("Opacité du surligneur")
            .accessibilityValue("\(Int((model.highlighterOpacity * 100).rounded())) pour cent")
        case .eraser:
            penReturnButton
            highlighterSwitch
            eraserSwitch
            Picker("Gomme", selection: $model.eraserPartial) {
                Text("Partielle").tag(true)
                Text("Trait entier").tag(false)
            }
            .pickerStyle(.segmented)
            .frame(width: 180)
            if model.eraserPartial {
                widthPresets($model.eraserWidths, selected: $model.eraserWidthIndex, color: .gray,
                             range: NotebookEditorModel.eraserWidthRange, dot: 0.3, tag: 20)
            }
        case .lasso:
            // Deux icônes : contour libre en pointillés ou rectangle en pointillés (choix mémorisé).
            HStack(spacing: 4) {
                ForEach(LassoShape.allCases) { shape in
                    let on = model.lassoShape == shape
                    Button { withAnimation(Motion.snappy) { model.lassoShape = shape } } label: {
                        Image(systemName: shape.icon).font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(on ? Theme.panel : Color.primary)
                            .frame(width: 40, height: 34)
                            .background(on ? Theme.ink : Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 9))
                    }
                    .accessibilityLabel(shape == .freehand ? "Lasso libre" : "Lasso rectangle")
                    .tip(shape == .freehand ? "Lasso libre" : "Lasso rectangle",
                         shape == .freehand ? "Entoure ce que tu veux sélectionner." : "Tire un cadre autour de ce que tu veux sélectionner.",
                         icon: shape.icon)
                }
            }
            if !compact { hint("Coins : agrandir · côtés : étirer · l'épaisseur ne change pas") }
        case .text:
            if model.currentIsKeyboard {
                RichTextToolbar(model: model)          // barre d'outils clavier
            } else {
                hint("Touche la page pour écrire")
            }
        }
    }

    /// Icône de l'outil, à gauche des couleurs : ouvre ses options (type d'écriture, stabilisation…).
    private func toolOptionsButton(kind: ToolIconKind, hex: String, label: String) -> some View {
        Button { showToolOptions.toggle() } label: {
            toolIconTile(kind, hex: hex, on: true)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "chevron.down").font(.system(size: 7, weight: .heavy)).foregroundStyle(Theme.ink)
                        .padding(2)
                }
        }
        .accessibilityLabel("Options : \(label)")
        .tip(label, "Touche pour changer le type d'écriture et la stabilisation du trait.", icon: model.penStyle.icon)

    }

    /// Icône d'outil dessinée (stylo bille, plume, pinceau, surligneur) : toutes à la même taille.
    private func toolIconTile(_ kind: ToolIconKind, hex: String, on: Bool) -> some View {
        ToolIcon(kind: kind, hex: hex)
            .frame(width: 26, height: 26)
            .frame(width: 34, height: 34)
            .background(on ? Theme.lavender.opacity(0.6) : Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(on ? Theme.ink : .clear, lineWidth: 1.5))
    }

    /// Stylo (quand on surligne ou gomme) : un toucher pour revenir au stylo.
    private var penReturnButton: some View {
        Button { withAnimation(Motion.snappy) { model.tool = .pen } } label: {
            toolIconTile(.of(model.penStyle), hex: model.penColors[model.penColorIndex], on: false)
        }
        .accessibilityLabel("Revenir au stylo")
    }

    /// Surligneur, entre le stylo et la gomme : son icône a la couleur du surligneur choisi.
    /// Un toucher pour surligner ; touché à nouveau : ses options (stabilisation, lignes droites…).
    @ViewBuilder
    private var highlighterSwitch: some View {
        let on = model.tool == .highlighter
        let icon = toolIconTile(.highlighter, hex: model.highlighterColors[model.highlighterColorIndex], on: on)
        if on {
            Button { showToolOptions.toggle() } label: {
                icon.overlay(alignment: .bottomTrailing) {
                    Image(systemName: "chevron.down").font(.system(size: 7, weight: .heavy)).foregroundStyle(Theme.ink)
                        .padding(3)
                }
            }
            .accessibilityLabel("Options : Surligneur")
            .accessibilityIdentifier("editor.highlighter")
            .tip("Surligneur", "Touche encore pour ses options : stabilisation, lignes droites.", icon: "highlighter")

        } else {
            Button { withAnimation(Motion.snappy) { model.tool = .highlighter } } label: { icon }
                .accessibilityLabel("Surligneur")
                .accessibilityIdentifier("editor.highlighter")
                .tip("Surligneur", "Surligner en transparence ; l'icône a la couleur choisie.", icon: "highlighter")
        }
    }

    /// Gomme, juste à côté du stylo : un toucher pour effacer, un autre pour revenir au stylo.
    private var eraserSwitch: some View {
        let on = model.tool == .eraser
        return Button { withAnimation(Motion.snappy) { if on { model.switchToPrevious() } else { model.tool = .eraser } } } label: {
            Image(systemName: on ? "eraser.fill" : "eraser").font(.system(size: 16, weight: .semibold))
                .foregroundStyle(on ? Theme.panel : Color.primary)
                .frame(width: 34, height: 34)
                .background(on ? Theme.ink : Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 9))
        }
        .accessibilityLabel(on ? "Revenir à l'outil précédent" : "Gomme")
        .tip("Gomme", "Touche pour effacer, touche encore pour revenir au stylo.", icon: "eraser")
    }

    /// « + » à côté des couleurs : palettes, nouvelle couleur (sélecteur complet avec pipette), supprimer.
    private func addColorButton(highlighter: Bool) -> some View {
        Button { showQuickColors = true } label: {
            Image(systemName: "plus").font(.system(size: 13, weight: .bold))
                .frame(width: 26, height: 26)
                .background(Circle().strokeBorder(Theme.ink.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [3, 2.5])))
                .frame(width: 32, height: 34)
        }
        .accessibilityLabel("Couleurs et palettes")
        .tip("Couleurs et palettes", "Changer une couleur, en ajouter (pipette comprise), en supprimer, ou choisir une palette.", icon: "paintpalette")
        .popover(isPresented: $showQuickColors) {
            QuickColorsPanel(model: model, highlighter: highlighter)
                .presentationCompactAdaptation(.popover)
                .lavenderPanel()
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).lineLimit(1).padding(.horizontal, 6)
    }

    /// 8 couleurs favorites, défilables : toucher = choisir ; toucher à nouveau = modifier la couleur.
    /// Maintenir puis glisser : réorganiser ; un trait vertical montre où la couleur sera déposée.
    private func colorPresets(_ colors: Binding<[String]>, selected: Binding<Int>, tag: Int) -> some View {
        let slot: CGFloat = compact ? 27 : 31
        let count = colors.wrappedValue.count
        let drag = colorDrag?.tag == tag ? colorDrag : nil
        // Espace d'insertion visé (0…count) pendant le glissé.
        let gap: Int? = drag.map { d in Self.colorGap(from: d.from, dx: d.dx, slot: slot, count: count) }
        // Identités stables (couleur + rang parmi les identiques) : au dépôt, l'animation suit chaque couleur
        // jusqu'à sa nouvelle place au lieu de faire glisser la mauvaise (RG-183).
        let ids = QuickColorMath.ids(colors.wrappedValue)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(Array(ids.enumerated()), id: \.element) { i, _ in
                    let lifted = drag?.from == i
                    Circle()
                        .fill(Color(hex: colors.wrappedValue[i]))
                        .frame(width: slot - 9, height: slot - 9)
                        .overlay(Circle().stroke(Color.gray.opacity(0.35), lineWidth: 0.5))
                        .overlay(Circle().stroke(Color.primary, lineWidth: selected.wrappedValue == i ? 2 : 0).padding(-3))
                        .scaleEffect(lifted ? 1.25 : (selected.wrappedValue == i ? 1.06 : 1))
                        .shadow(color: .black.opacity(lifted ? 0.3 : 0), radius: 4, y: 2)
                        .offset(x: lifted ? (drag?.dx ?? 0)
                                : QuickColorMath.shift(index: i, from: drag?.from ?? -1, gap: gap, slot: slot))
                        .animation(Motion.snappy, value: gap)
                        .zIndex(lifted ? 1 : 0)
                        .animation(Motion.bouncy, value: selected.wrappedValue)
                        .frame(width: slot, height: 34)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            // 2e toucher : la fenêtre des couleurs (modifier cette couleur, palettes…).
                            if selected.wrappedValue == i { showQuickColors = true } else { selected.wrappedValue = i }
                        }
                        .gesture(
                            LongPressGesture(minimumDuration: 0.35)
                                .sequenced(before: DragGesture(minimumDistance: 0))
                                .updating($colorDrag) { value, state, _ in
                                    // `.first` = appui en cours ; `.second` = appui long réussi (puis glissé).
                                    guard case .second(true, let d) = value else { return }
                                    if state == nil { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
                                    state = (tag, i, d?.translation.width ?? 0)
                                }
                                .onEnded { value in
                                    guard case .second(true, let d?) = value else { return }
                                    let g = Self.colorGap(from: i, dx: d.translation.width, slot: slot, count: count)
                                    if let to = ReorderMath.destination(from: i, gap: g) {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        withAnimation(Motion.snappy) { model.moveQuickColor(from: i, to: to, highlighter: tag >= 10) }
                                    }
                                }
                        )
                        .accessibilityLabel("Couleur \(i + 1)")
                        .accessibilityHint("Touche à nouveau pour la modifier. Maintiens puis glisse pour la déplacer.")
                }
            }
            .overlay(alignment: .leading) {
                if let g = gap, let d = drag, g != d.from, g != d.from + 1 {
                    Capsule().fill(Theme.ink)
                        .frame(width: 3, height: 26)
                        .offset(x: CGFloat(g) * slot - 1.5)
                        .transition(.opacity)
                        .animation(Motion.snappy, value: g)
                        .allowsHitTesting(false)
                }
            }
        }
        .scrollDisabled(drag != nil)
        .frame(maxWidth: slot * CGFloat(min(count, 8)))
        .layoutPriority(-1)
    }

    /// Espace d'insertion visé (0…count) quand une couleur partie de `from` a glissé de `dx`.
    static func colorGap(from: Int, dx: CGFloat, slot: CGFloat, count: Int) -> Int {
        ReorderMath.gap(from: from, dx: dx, slot: slot, count: count)
    }

    /// Diamètre de la pastille = épaisseur réelle du trait à l'écran (au zoom actuel).
    private func realDot(_ w: CGFloat, exact: Bool = false) -> CGFloat {
        min(max(w * model.viewZoom, exact ? 0 : 1.5), 28)
    }

    /// 3 épaisseurs favorites : toucher = choisir ; toucher à nouveau = curseur pour l'ajuster (mémorisé).
    /// Sur iPhone, une seule pastille (l'épaisseur active) ouvre les trois choix + le curseur.
    @ViewBuilder
    private func widthPresets(_ widths: Binding<[CGFloat]>, selected: Binding<Int>, color: Color,
                              range: ClosedRange<CGFloat>, dot: CGFloat, tag: Int) -> some View {
        let exact = tag == 0 && model.usesGPenT
        if compact {
            let w = widths.wrappedValue[selected.wrappedValue]
            Circle().fill(color)
                .frame(width: realDot(w, exact: exact), height: realDot(w, exact: exact))
                .frame(width: 32, height: 32)
                .background(Color.primary.opacity(0.08), in: Circle())
                .contentShape(Circle())
                .onTapGesture { editingWidth = tag + 9 }
                .popover(isPresented: Binding(get: { editingWidth == tag + 9 }, set: { if !$0 { editingWidth = nil } })) {
                    WidthPresetsPicker(widths: widths, selected: selected, color: color, range: range, dot: dot,
                                       precisePreview: exact, previewScale: exact ? model.viewZoom : 1)
                        .presentationCompactAdaptation(.popover)
                        .lavenderPanel()
                }
                .accessibilityLabel("Épaisseur")
        } else {
            HStack(spacing: 2) {
                ForEach(widths.wrappedValue.indices, id: \.self) { i in
                    let w = widths.wrappedValue[i]
                    Circle()
                        .fill(color)
                        .frame(width: realDot(w, exact: exact), height: realDot(w, exact: exact))
                        .frame(width: 30, height: 32)
                        .background(selected.wrappedValue == i ? Color.primary.opacity(0.12) : .clear, in: Circle())
                        .contentShape(Circle())
                        .animation(Motion.snappy, value: w)
                        .onTapGesture {
                            if selected.wrappedValue == i { editingWidth = tag + i } else { selected.wrappedValue = i }
                        }
                        .popover(isPresented: Binding(get: { editingWidth == tag + i }, set: { if !$0 { editingWidth = nil } })) {
                            WidthSlider(value: widths[i], range: range, color: color,
                                        previewScale: exact ? model.viewZoom : 1, precisePreview: exact)
                                .presentationCompactAdaptation(.popover)
                                .lavenderPanel()
                        }
                        .accessibilityLabel("Épaisseur \(i + 1)")
                        .accessibilityHint("Touche à nouveau pour l'ajuster")
                }
                // Curseur d'épaisseur directement dans la barre (règle l'épaisseur choisie).
                Slider(value: Binding(get: { Double(WidthScale.position(of: widths.wrappedValue[selected.wrappedValue], in: range)) },
                                      set: { widths.wrappedValue[selected.wrappedValue] = WidthScale.value(at: CGFloat($0), in: range) }),
                       in: 0...1)
                    .frame(width: 110)
                    .tint(Theme.ink)
                Text(String(format: widths.wrappedValue[selected.wrappedValue] < 10 ? "%.1f" : "%.0f",
                            widths.wrappedValue[selected.wrappedValue]))
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .frame(width: 30)
            }
        }
    }

}
