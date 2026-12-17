import SwiftUI

/// Bandeau horizontal des couleurs rapides de la fenêtre « Couleurs » (RG-183).
/// Toucher : choisir. Maintenir puis glisser : déplacer — un trait montre où la couleur sera posée et les voisines
/// s'écartent. Glisser vers le bas jusqu'à la zone « retirer » : retirer. Le cercle ＋ crée une couleur (pipette).
/// Ce bandeau n'est pas dans une ligne de liste : l'appui long ne peut plus soulever toute la palette.
struct QuickColorStrip: View {
    @Bindable var model: NotebookEditorModel
    let highlighter: Bool
    let editing: Bool
    @Binding var addingIndex: Int?
    @State private var newColor = Color(hex: "#5B6472")
    @GestureState private var drag: StripDrag?

    struct StripDrag: Equatable {
        var from: Int
        var dx: CGFloat
        var dy: CGFloat
    }

    private struct Item: Identifiable {
        let id: String
        let index: Int
        let hex: String
    }

    static let slot: CGFloat = 44
    static let diameter: CGFloat = 34
    /// Glissé vertical (vers le bas) à partir duquel la couleur part dans la zone « retirer ».
    static let removeThreshold: CGFloat = 40

    private var colors: [String] { highlighter ? model.highlighterColors : model.penColors }
    private var selected: Int { highlighter ? model.highlighterColorIndex : model.penColorIndex }
    private func select(_ i: Int) {
        if highlighter { model.highlighterColorIndex = i } else { model.penColorIndex = i }
    }

    var body: some View {
        let list = colors
        let ids = QuickColorMath.ids(list)
        let items = list.indices.map { Item(id: ids[$0], index: $0, hex: list[$0]) }
        let count = list.count
        let gap = drag.map { ReorderMath.gap(from: $0.from, dx: $0.dx, slot: Self.slot, count: count) }
        let removing = drag.map { QuickColorMath.wantsRemoval(dy: $0.dy, threshold: Self.removeThreshold, count: count) } ?? false
        // En zone « retirer », les suivantes se resserrent déjà : on voit la place que la couleur libère.
        let shiftGap = removing ? count : gap
        let target: Int? = removing ? nil : gap.flatMap { g in drag.flatMap { ReorderMath.destination(from: $0.from, gap: g) } }

        VStack(spacing: 8) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        ForEach(items) { item in
                            swatch(item, count: count, shiftGap: shiftGap, removing: removing)
                                .id(item.id)
                                .transition(.scale(scale: 0.4).combined(with: .opacity))
                                .zIndex(drag?.from == item.index ? 2 : 0)   // la couleur soulevée passe devant
                        }
                        addButton
                    }
                    .overlay(alignment: .leading) {
                        if let g = gap, target != nil {
                            insertionBar
                                .offset(x: CGFloat(g) * Self.slot - 3.5)
                                .transition(.opacity.combined(with: .scale(scale: 0.6)))
                                .animation(Motion.snappy, value: g)
                                .allowsHitTesting(false)
                        }
                    }
                    .padding(.vertical, 5)
                }
                .scrollDisabled(drag != nil)
                .scrollClipDisabled()
                // Coupé à gauche et à droite (défilement), libre en hauteur (la couleur soulevée en sort).
                .mask(Rectangle().padding(.vertical, -90))
                .onAppear {
                    if ids.indices.contains(selected) { proxy.scrollTo(ids[selected], anchor: .center) }
                }
            }
            .zIndex(1)
            removalZone(active: drag != nil, armed: removing, last: count <= 1)
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: drag != nil) { _, lifted in lifted }
        .sensoryFeedback(.selection, trigger: target) { old, new in old != nil && new != nil }
        .sensoryFeedback(.impact(weight: .heavy), trigger: removing) { _, armed in armed }
    }

    // MARK: Pastille

    private func swatch(_ item: Item, count: Int, shiftGap: Int?, removing: Bool) -> some View {
        let i = item.index
        let lifted = drag?.from == i
        let isSelected = selected == i
        let shift: CGFloat = drag.map { QuickColorMath.shift(index: i, from: $0.from, gap: shiftGap, slot: Self.slot) } ?? 0
        let liftX: CGFloat = lifted ? (drag?.dx ?? 0) : shift
        let liftY: CGFloat = lifted ? min(max(drag?.dy ?? 0, -14), 74) : 0
        return swatchFace(item, count: count, lifted: lifted, removing: removing, isSelected: isSelected)
            .offset(x: liftX, y: liftY)
            .animation(Motion.snappy, value: shiftGap)
            .animation(Motion.snappy, value: removing)
            .frame(width: Self.slot, height: Self.slot)
            .contentShape(Rectangle())
            .onTapGesture {
                guard !editing else { return }
                withAnimation(Motion.bouncy) { select(i) }
                addingIndex = nil
            }
            .gesture(reorderGesture(from: i, count: count))
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier("quickColor.\(i)")
            .accessibilityLabel("Couleur \(i + 1)")
            .accessibilityValue(isSelected ? "\(item.hex), choisie" : item.hex)
            .accessibilityAddTraits(.isButton)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityHint("Maintiens puis glisse pour la déplacer, ou vers le bas pour la retirer.")
            .accessibilityAction { select(i) }
            .accessibilityAction(named: "Déplacer vers la gauche") { move(i, to: i - 1) }
            .accessibilityAction(named: "Déplacer vers la droite") { move(i, to: i + 1) }
            .accessibilityAction(named: "Retirer") { remove(i) }
    }

    /// Le disque de couleur : anneau si choisie, corbeille en zone « retirer », ⊖ en mode Modifier.
    private func swatchFace(_ item: Item, count: Int, lifted: Bool, removing: Bool, isSelected: Bool) -> some View {
        let i = item.index
        let ring: CGFloat = isSelected && !editing && !lifted ? 2.5 : 0
        let tilt: Double = editing && drag == nil ? (i.isMultiple(of: 2) ? -3 : 3) : 0
        let scale: CGFloat = lifted ? (removing ? 0.82 : 1.25) : 1
        return Circle()
            .fill(Color(hex: item.hex))
            .frame(width: Self.diameter, height: Self.diameter)
            .overlay(Circle().stroke(Color.gray.opacity(0.35), lineWidth: 0.5))
            .overlay(Circle().stroke(Theme.ink, lineWidth: ring).padding(-4))
            .overlay {
                if lifted && removing {
                    Image(systemName: "trash.fill").font(.system(size: 13, weight: .bold))
                        .foregroundStyle(QuickColorMath.isLight(item.hex) ? Color.black.opacity(0.7) : Color.white)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .overlay(alignment: .topTrailing) {
                if editing && count > 1 && drag == nil {
                    Button { remove(i) } label: {
                        Image(systemName: "minus.circle.fill").font(.system(size: 17))
                            .foregroundStyle(.white, Color(hex: "#B23A48"))
                    }
                    .buttonStyle(.plain)
                    .offset(x: 6, y: -6)
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .rotationEffect(.degrees(tilt))
            .scaleEffect(scale)
            .opacity(lifted && removing ? 0.85 : 1)
            .shadow(color: .black.opacity(lifted ? 0.28 : 0), radius: 5, y: 3)
    }

    /// Appui long (0,3 s) puis glissé : la couleur suit le doigt ; au lâcher, elle est posée ou retirée.
    private func reorderGesture(from i: Int, count: Int) -> some Gesture {
        LongPressGesture(minimumDuration: 0.3)
            .sequenced(before: DragGesture(minimumDistance: 0))
            .updating($drag) { value, state, _ in
                // `.first` = appui en cours ; `.second(true, …)` = appui long réussi, puis glissé.
                guard case .second(true, let d) = value else { return }
                state = StripDrag(from: i, dx: d?.translation.width ?? 0, dy: d?.translation.height ?? 0)
            }
            .onEnded { value in
                guard case .second(true, let d?) = value else { return }
                finish(from: i, translation: d.translation, count: count)
            }
    }

    private func finish(from i: Int, translation: CGSize, count: Int) {
        if QuickColorMath.wantsRemoval(dy: translation.height, threshold: Self.removeThreshold, count: count) {
            remove(i)
            return
        }
        let g = ReorderMath.gap(from: i, dx: translation.width, slot: Self.slot, count: count)
        guard let to = ReorderMath.destination(from: i, gap: g) else { return }
        move(i, to: to)
    }

    private func move(_ from: Int, to: Int) {
        guard from != to, colors.indices.contains(from), colors.indices.contains(to) else { return }
        withAnimation(Motion.snappy) { model.moveQuickColor(from: from, to: to, highlighter: highlighter) }
        addingIndex = nil
    }

    private func remove(_ i: Int) {
        guard colors.count > 1, colors.indices.contains(i) else { return }
        withAnimation(Motion.snappy) { model.removeQuickColor(at: i, highlighter: highlighter) }
        addingIndex = nil
    }

    // MARK: Repères

    /// Trait d'insertion : là où la couleur sera posée.
    private var insertionBar: some View {
        VStack(spacing: 0) {
            Circle().fill(Theme.ink).frame(width: 7, height: 7)
            Capsule().fill(Theme.ink).frame(width: 3, height: Self.diameter)
            Circle().fill(Theme.ink).frame(width: 7, height: 7)
        }
        .frame(width: 7)
        .accessibilityHidden(true)
    }

    /// Zone sous le bandeau : consigne au repos, zone « retirer » pendant un glissé.
    private func removalZone(active: Bool, armed: Bool, last: Bool) -> some View {
        let red = Color(hex: "#B23A48")
        return ZStack {
            if active {
                HStack(spacing: 6) {
                    Image(systemName: armed ? "trash.fill" : "trash")
                        .scaleEffect(armed ? 1.15 : 1)
                    Text(last ? "Il faut garder au moins une couleur"
                              : (armed ? "Relâche pour retirer la couleur" : "Glisse ici pour retirer"))
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(armed ? Color.white : (last ? Theme.ink.opacity(0.45) : red))
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(armed ? red : red.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(red.opacity(armed || last ? 0 : 0.55), style: StrokeStyle(lineWidth: 1.2, dash: [4, 3])))
                .transition(.opacity)
            } else {
                Text(editing ? "Touche ⊖ pour retirer une couleur, ou maintiens-la pour la déplacer."
                             : "Touche pour choisir · maintiens puis glisse pour déplacer.")
                    .font(.footnote)
                    .foregroundStyle(Theme.ink.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .transition(.opacity)
            }
        }
        .animation(Motion.snappy, value: active)
        .animation(Motion.snappy, value: armed)
    }

    // MARK: Nouvelle couleur

    /// Cercle en pointillés « + » : il ouvre le sélecteur de couleur (avec pipette) et ajoute la couleur.
    private var addButton: some View {
        ZStack {
            ColorPicker("", selection: Binding(get: { newColor }, set: { c in
                newColor = c
                let hex = c.hexString
                if let i = addingIndex, i < colors.count {
                    model.editQuickColors(highlighter: highlighter) { $0[i] = hex }
                } else {
                    withAnimation(Motion.snappy) {
                        model.editQuickColors(highlighter: highlighter) { $0.append(hex) }
                    }
                    addingIndex = colors.count - 1
                    select(colors.count - 1)
                }
            }), supportsOpacity: false)
            .labelsHidden()
            .opacity(0.02)
            .scaleEffect(1.4)
            Image(systemName: "plus").font(.system(size: 14, weight: .bold))
                .frame(width: Self.diameter, height: Self.diameter)
                .background(Circle().strokeBorder(Theme.ink.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3])))
                .allowsHitTesting(false)
        }
        .frame(width: Self.slot, height: Self.slot)
        .opacity(drag == nil ? 1 : 0.35)
        .accessibilityLabel("Ajouter une couleur")
    }
}

/// Piocher des couleurs dans les palettes : toucher une couleur l'ajoute à l'accès rapide ;
/// une coche montre celles qui y sont déjà (toucher à nouveau la retire).
struct AddPaletteColorsView: View {
    @Bindable var model: NotebookEditorModel
    let highlighter: Bool
    private var palettes: PaletteStore { PaletteStore.shared }
    /// Couleurs par rangée dans une carte de palette (7 × 38 pt tiennent dans la fenêtre de 360 pt).
    private static let perRow = 7

    private var colors: [String] { highlighter ? model.highlighterColors : model.penColors }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                preview
                if !palettes.custom.isEmpty {
                    groupTitle("Mes palettes")
                    ForEach(palettes.custom) { paletteCard($0) }
                }
                groupTitle("Palettes standards")
                ForEach(PaletteStore.builtIns) { paletteCard($0) }
            }
            .padding(16)
        }
        .background(Theme.panel)
        .navigationTitle("Ajouter des couleurs")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: colors)
    }

    /// Aperçu de l'accès rapide, mis à jour à chaque ajout.
    private var preview: some View {
        let list = colors
        let ids = QuickColorMath.ids(list)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Accès rapide · \(list.count) couleur\(list.count > 1 ? "s" : "")")
                .font(.footnote.weight(.semibold)).foregroundStyle(Theme.ink.opacity(0.7))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(Array(ids.enumerated()), id: \.element) { i, _ in
                        Circle().fill(Color(hex: list[i])).frame(width: 22, height: 22)
                            .overlay(Circle().stroke(Color.gray.opacity(0.35), lineWidth: 0.5))
                            .transition(.scale(scale: 0.4).combined(with: .opacity))
                    }
                }
                .animation(Motion.snappy, value: ids)
            }
            Text("Touche une couleur pour l'ajouter ; touche-la encore pour la retirer.")
                .font(.caption).foregroundStyle(Theme.ink.opacity(0.6))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func groupTitle(_ text: String) -> some View {
        Text(text.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(Theme.ink.opacity(0.6))
            .padding(.top, 4)
    }

    private func paletteCard(_ p: UserPalette) -> some View {
        let missing = p.colors.filter { !QuickColorMath.contains($0, in: colors) }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(p.name).font(.subheadline.weight(.semibold))
                Spacer()
                Button(missing.isEmpty ? "Toutes ajoutées" : "Tout ajouter") {
                    withAnimation(Motion.snappy) { model.addQuickColors(p.colors, highlighter: highlighter, select: false) }
                }
                .font(.footnote.weight(.semibold))
                .disabled(missing.isEmpty)
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(stride(from: 0, to: p.colors.count, by: Self.perRow)), id: \.self) { start in
                    HStack(spacing: 5) {
                        ForEach(start..<min(start + Self.perRow, p.colors.count), id: \.self) { i in
                            colorButton(p.colors[i])
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func colorButton(_ hex: String) -> some View {
        let present = QuickColorMath.contains(hex, in: colors)
        let locked = present && colors.count <= 1
        return Button {
            withAnimation(Motion.snappy) { model.toggleQuickColor(hex, highlighter: highlighter) }
        } label: {
            Circle().fill(Color(hex: hex))
                .frame(width: 32, height: 32)
                .overlay(Circle().stroke(Color.gray.opacity(0.35), lineWidth: 0.5))
                .overlay {
                    if present {
                        Image(systemName: "checkmark").font(.system(size: 13, weight: .bold))
                            .foregroundStyle(QuickColorMath.isLight(hex) ? Color.black.opacity(0.75) : .white)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .overlay(Circle().stroke(Theme.ink, lineWidth: present ? 2 : 0).padding(-3))
                .frame(width: 38, height: 38)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(locked)
        .accessibilityIdentifier("paletteColor.\(QuickColorMath.canonical(hex))")
        .accessibilityLabel(hex)
        .accessibilityValue(present ? "dans l'accès rapide" : "")
        .accessibilityHint(present ? "Touche pour la retirer de l'accès rapide." : "Touche pour l'ajouter à l'accès rapide.")
    }
}
