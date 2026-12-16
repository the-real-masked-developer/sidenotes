import Foundation

/// Taille homogène des icônes de dossier (symboles Apple, pictogrammes maison) : même encombrement
/// visuel pour toutes, centrées sur leur dessin réel et non sur leur grille. Calculs purs (QualityChecks).
enum GlyphFit {
    /// Côté qu'occupe une icône carrée, en fraction du cadre : la taille moyenne des 50 pictogrammes de
    /// sciences, prise comme référence (homogénéiser sans agrandir ; les symboles Apple, qui remplissaient
    /// tout le cadre, les rejoignent).
    static let optical = 0.74
    /// Plus grand côté autorisé : l'étendue des pictogrammes les plus allongés (pipette, ressort).
    static let keyline = 0.92

    /// Échelle d'un dessin de largeur `w` et de hauteur `h` (unités du dessin) vers un cadre de côté 1 :
    /// même surface apparente qu'un carré d'`optical`, plus grand côté limité à `keyline`.
    static func scale(width w: Double, height h: Double) -> Double {
        guard w.isFinite, h.isFinite, w > 0, h > 0 else { return 1 }
        return min(keyline / max(w, h), optical / (w * h).squareRoot())
    }

    /// Cadre (fractions du côté) d'un symbole de proportions `aspect` (largeur / hauteur).
    static func box(aspect: Double) -> (width: Double, height: Double) {
        guard aspect.isFinite, aspect > 0 else { return (optical, optical) }
        let s = scale(width: aspect, height: 1)
        return (aspect * s, s)
    }

    /// Placement d'un dessin d'emprise donnée dans un carré de côté `side` : point affiché =
    /// (x × scale + dx, y × scale + dy). Le centre de l'emprise tombe au centre du carré.
    static func placement(minX: Double, minY: Double, maxX: Double, maxY: Double,
                          side: Double) -> (scale: Double, dx: Double, dy: Double) {
        let w = maxX - minX, h = maxY - minY
        guard side.isFinite, side > 0, w.isFinite, h.isFinite, w > 0, h > 0 else { return (1, 0, 0) }
        let k = side * scale(width: w, height: h)
        return (k, side / 2 - k * (minX + w / 2), side / 2 - k * (minY + h / 2))
    }
}

extension GlyphFit {
    /// Centrage optique : l'œil se cale sur la masse du dessin (une boîte au couvercle ouvert d'un côté,
    /// un dossier à onglet), pas sur son cadre. L'icône se déplace à mi-chemin vers son centre de masse.
    static let opticalWeight = 0.5
    /// Décalage maximal (fraction du cadre) : l'icône ne quitte jamais sa place.
    static let opticalLimit = 0.06

    /// `massX`, `massY` : centre de masse de l'encre, en fraction du cadre, l'icône centrée sur son emprise.
    /// Résultat : décalage à appliquer (fraction du cadre) pour rapprocher la masse du centre.
    static func opticalOffset(massX: Double, massY: Double) -> (dx: Double, dy: Double) {
        guard massX.isFinite, massY.isFinite else { return (0, 0) }
        func shift(_ mass: Double) -> Double { min(opticalLimit, max(-opticalLimit, (0.5 - mass) * opticalWeight)) }
        return (shift(massX), shift(massY))
    }
}
