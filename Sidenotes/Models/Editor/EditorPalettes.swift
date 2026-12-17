import SwiftUI
import PencilKit
import UniformTypeIdentifiers
import Observation

extension NotebookEditorModel {
    // MARK: Couleurs rapides et palettes

    /// Remplace toutes les couleurs rapides par celles d'une palette.
    func applyPalette(_ p: UserPalette, highlighter: Bool) {
        guard !p.colors.isEmpty else { return }
        if highlighter {
            highlighterColors = p.colors; highlighterColorIndex = 0; highlighterPaletteID = p.id
        } else {
            penColors = p.colors; penColorIndex = 0; penPaletteID = p.id
        }
    }

    /// Modifie les couleurs rapides. Une palette intégrée n'est jamais modifiée : une palette personnelle est créée
    /// (copie) ; une palette personnelle est modifiée directement.
    func editQuickColors(highlighter: Bool, _ change: (inout [String]) -> Void) {
        var colors = highlighter ? highlighterColors : penColors
        change(&colors)
        guard !colors.isEmpty else { return }
        let palettes = PaletteStore.shared
        let currentID = highlighter ? highlighterPaletteID : penPaletteID
        if let id = currentID, palettes.custom.contains(where: { $0.id == id }) {
            palettes.setColors(colors, for: id)
        } else {
            let n = palettes.custom.count + 1
            let p = palettes.create(named: "Ma palette \(n)", colors: colors)
            if highlighter { highlighterPaletteID = p.id } else { penPaletteID = p.id }
        }
        if highlighter {
            highlighterColors = colors
            highlighterColorIndex = min(highlighterColorIndex, colors.count - 1)
        } else {
            penColors = colors
            penColorIndex = min(penColorIndex, colors.count - 1)
        }
    }

    /// Réorganise les couleurs rapides (glisser-déposer) ; la couleur choisie reste choisie.
    func moveQuickColor(from: Int, to: Int, highlighter: Bool) {
        let list = highlighter ? highlighterColors : penColors
        guard from != to, list.indices.contains(from), list.indices.contains(to) else { return }
        let selectedIndex = highlighter ? highlighterColorIndex : penColorIndex
        let selectedHex = list.indices.contains(selectedIndex) ? list[selectedIndex] : nil
        editQuickColors(highlighter: highlighter) { c in
            let x = c.remove(at: from)
            c.insert(x, at: to)
        }
        let now = highlighter ? highlighterColors : penColors
        let newIndex = selectedIndex == from ? to : (selectedHex.flatMap { now.firstIndex(of: $0) } ?? 0)
        if highlighter { highlighterColorIndex = newIndex } else { penColorIndex = newIndex }
    }

    /// Retire une couleur rapide (jamais la dernière) ; la couleur choisie reste la même.
    func removeQuickColor(at index: Int, highlighter: Bool) {
        let list = highlighter ? highlighterColors : penColors
        guard list.count > 1, list.indices.contains(index) else { return }
        let selectedIndex = highlighter ? highlighterColorIndex : penColorIndex
        let next = QuickColorMath.selection(afterRemoving: index, selected: selectedIndex, count: list.count)
        editQuickColors(highlighter: highlighter) { $0.remove(at: index) }
        if highlighter { highlighterColorIndex = next } else { penColorIndex = next }
    }

    /// Ajoute des couleurs (d'une palette) à la fin des couleurs rapides, sans doublon.
    /// `select` : la première couleur demandée devient la couleur choisie.
    func addQuickColors(_ hexes: [String], highlighter: Bool, select: Bool) {
        let list = highlighter ? highlighterColors : penColors
        let result = QuickColorMath.adding(hexes, to: list)
        if result.colors.count != list.count {
            editQuickColors(highlighter: highlighter) { $0 = result.colors }
        }
        guard select, let first = result.first else { return }
        if highlighter { highlighterColorIndex = first } else { penColorIndex = first }
    }

    /// Ajoute la couleur si elle manque, la retire si elle y est déjà (jamais la dernière).
    func toggleQuickColor(_ hex: String, highlighter: Bool) {
        let list = highlighter ? highlighterColors : penColors
        let key = QuickColorMath.canonical(hex)
        if let i = list.firstIndex(where: { QuickColorMath.canonical($0) == key }) {
            removeQuickColor(at: i, highlighter: highlighter)
        } else {
            addQuickColors([hex], highlighter: highlighter, select: true)
        }
    }

}
