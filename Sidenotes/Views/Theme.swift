import SwiftUI

/// Couleurs de l'interface du carnet, à l'effigie du logo Lavande (docs/design/approved/knowledge-flow-palettes.json).
enum Theme {
    /// Fond du logo : barre fixe, onglet actif.
    static let lavender = Color(hex: "#C8BCE6")
    /// Bande des onglets (un ton plus soutenu, comme dans un navigateur).
    static let lavenderDeep = Color(hex: "#A797D2")
    /// Encre du logo : icônes, texte, outil actif.
    static let ink = Color(hex: "#544575")
    /// Clair du logo : fenêtres « maison » (unies, sans flou).
    static let panel = Color(hex: "#FCF9FF")
    /// Fond des cartes dans une fenêtre.
    static let card = Color(hex: "#EFE9FA")
    /// Barres flottantes : gris chaud, uni et doux (pas de flou).
    static let floating = Color(hex: "#F1EFEA")
    static let floatingBorder = Color(hex: "#DCD8CF")
    /// Pages cochées (sélection multiple) : distinct de l'encre, qui marque la page affichée (RG-164).
    static let selection = Color(hex: "#2F7CF6")
}

extension View {
    /// Fenêtre maison : fond uni lavande clair (pas de flou natif).
    func lavenderPanel() -> some View {
        self
            .presentationBackground(Theme.panel)
            .tint(Theme.ink)
            .environment(\.colorScheme, .light)
    }
}
