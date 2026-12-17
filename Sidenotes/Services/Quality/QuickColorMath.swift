import Foundation
import CoreGraphics

/// Calculs purs du bandeau des couleurs rapides (fenêtre « Couleurs ») : identités stables pour animer
/// les déplacements, place des voisines pendant un glissé, zone « retirer », ajout sans doublon
/// et couleur choisie qui suit la même couleur après une suppression.
enum QuickColorMath {
    /// Forme canonique d'une couleur (« #RRGGBB » en majuscules) pour comparer sans tenir compte de la casse.
    static func canonical(_ hex: String) -> String {
        var s = hex.trimmingCharacters(in: .whitespaces).uppercased()
        if !s.hasPrefix("#") { s = "#" + s }
        return s
    }

    /// Identités stables : la couleur et son rang parmi les couleurs identiques. Déplacer ou retirer une couleur
    /// ne change pas l'identité des autres, si bien que l'animation suit chaque couleur à sa nouvelle place.
    static func ids(_ colors: [String]) -> [String] {
        var seen: [String: Int] = [:]
        return colors.map { hex in
            let key = canonical(hex)
            let n = seen[key, default: 0]
            seen[key] = n + 1
            return "\(key)·\(n)"
        }
    }

    /// Décalage d'une voisine pendant qu'une couleur partie de `from` vise l'espace d'insertion `gap` :
    /// les couleurs entre les deux glissent d'une case pour libérer la place.
    static func shift(index i: Int, from: Int, gap: Int?, slot: CGFloat) -> CGFloat {
        guard let gap, i != from else { return 0 }
        if gap > from, i > from, i < gap { return -slot }
        if gap <= from, i >= gap, i < from { return slot }
        return 0
    }

    /// Le glissé vise la zone « retirer » (sous le bandeau) ; jamais pour la dernière couleur.
    static func wantsRemoval(dy: CGFloat, threshold: CGFloat, count: Int) -> Bool {
        count > 1 && dy >= threshold
    }

    /// Couleur choisie après le retrait de `removed` : la même couleur reste choisie ; si c'est elle qu'on retire,
    /// sa voisine prend sa place (la précédente quand on retire la dernière).
    static func selection(afterRemoving removed: Int, selected: Int, count: Int) -> Int {
        let remaining = count - 1
        guard remaining > 0 else { return 0 }
        let kept = removed < selected ? selected - 1 : selected
        return min(max(kept, 0), remaining - 1)
    }

    /// Ajoute des couleurs à la fin sans doublon. Renvoie la nouvelle liste et l'indice de la première couleur
    /// demandée (déjà présente ou ajoutée), pour la choisir.
    static func adding(_ hexes: [String], to colors: [String]) -> (colors: [String], first: Int?) {
        var out = colors
        var present = Set(colors.map(canonical))
        var first: Int?
        for hex in hexes {
            let key = canonical(hex)
            if present.contains(key) {
                if first == nil { first = out.firstIndex { canonical($0) == key } }
                continue
            }
            out.append(hex)
            present.insert(key)
            if first == nil { first = out.count - 1 }
        }
        return (out, first)
    }

    /// Couleur claire (luminance relative > 0,55) : une coche ou une icône posée dessus doit être sombre.
    static func isLight(_ hex: String) -> Bool {
        var s = canonical(hex)
        s.removeFirst()
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return true }
        func lin(_ c: UInt32) -> Double {
            let x = Double(c) / 255
            return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
        }
        let l = 0.2126 * lin((v >> 16) & 0xFF) + 0.7152 * lin((v >> 8) & 0xFF) + 0.0722 * lin(v & 0xFF)
        return l > 0.55
    }

    /// La couleur fait déjà partie des couleurs rapides.
    static func contains(_ hex: String, in colors: [String]) -> Bool {
        let key = canonical(hex)
        return colors.contains { canonical($0) == key }
    }
}
