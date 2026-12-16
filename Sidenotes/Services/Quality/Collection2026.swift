import Foundation

/// Couleurs sRGB pures (hex), sans UIKit : mélange, luminance, contraste, rotation de teinte.
/// Mêmes formules que la maquette `docs/design/proposals/collection-2026.html`.
enum HexColor {
    static func rgb(_ hex: String) -> (r: Double, g: Double, b: Double)? {
        let raw = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard raw.count == 6, let v = UInt32(raw, radix: 16) else { return nil }
        return (Double((v >> 16) & 255) / 255, Double((v >> 8) & 255) / 255, Double(v & 255) / 255)
    }

    static func hex(_ r: Double, _ g: Double, _ b: Double) -> String {
        func c(_ x: Double) -> Int { Int((min(1, max(0, x)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", c(r), c(g), c(b))
    }

    /// `t` = 0 : `a` ; `t` = 1 : `b`.
    static func mix(_ a: String, _ b: String, _ t: Double) -> String {
        guard let x = rgb(a), let y = rgb(b) else { return a }
        return hex(x.r + (y.r - x.r) * t, x.g + (y.g - x.g) * t, x.b + (y.b - x.b) * t)
    }

    /// Luminance relative WCAG.
    static func luminance(_ hex: String) -> Double {
        guard let c = rgb(hex) else { return 0 }
        func lin(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b)
    }

    static func contrast(_ a: String, _ b: String) -> Double {
        let x = luminance(a), y = luminance(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    /// Rotation de teinte en TSL (saturation et luminosité conservées).
    static func hueShift(_ hex: String, degrees: Double) -> String {
        guard let c = rgb(hex) else { return hex }
        let mx = max(c.r, c.g, c.b), mn = min(c.r, c.g, c.b)
        let l = (mx + mn) / 2, d = mx - mn
        var h = 0.0, s = 0.0
        if d > 0 {
            s = d / (1 - abs(2 * l - 1))
            if mx == c.r { h = ((c.g - c.b) / d).truncatingRemainder(dividingBy: 6) }
            else if mx == c.g { h = (c.b - c.r) / d + 2 }
            else { h = (c.r - c.g) / d + 4 }
            h *= 60
        }
        h = ((h + degrees).truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        let chroma = (1 - abs(2 * l - 1)) * s
        let x = chroma * (1 - abs((h / 60).truncatingRemainder(dividingBy: 2) - 1))
        let m = l - chroma / 2
        let k: (Double, Double, Double)
        switch Int(h / 60) % 6 {
        case 0: k = (chroma, x, 0)
        case 1: k = (x, chroma, 0)
        case 2: k = (0, chroma, x)
        case 3: k = (0, x, chroma)
        case 4: k = (x, 0, chroma)
        default: k = (chroma, 0, x)
        }
        return Self.hex(k.0 + m, k.1 + m, k.2 + m)
    }
}

/// Collection Horizons 2026 : couleurs de couverture et de dossier, palettes d'encres, styles et étiquettes
/// de couverture, formes de dossier. Données pures, vérifiées par `tests/QualityChecks`.
/// Encres réglées en luminosité perçue (OKLCH) : contraste ≥ 4,5:1 sur blanc et sur ivoire (#F5F0E3) ;
/// encres de nuit ≥ 7:1 sur le papier Nuit (#20242D).
enum Collection2026 {
    struct Swatch: Equatable, Sendable {
        let name: String
        let hex: String
    }
    struct Family: Sendable {
        let name: String
        let swatches: [Swatch]
        var hexes: [String] { swatches.map(\.hex) }
        var names: [String] { swatches.map(\.name) }
    }

    private static func family(_ name: String, _ items: [(String, String)]) -> Family {
        Family(name: name, swatches: items.map { Swatch(name: $0.0, hex: $0.1) })
    }

    // MARK: Couleurs de couverture et de dossier (5 familles × 8)

    static let coverFamilies: [Family] = [
        family("Sarcelle", [("Sarcelle profonde", "#035256"), ("Lagune", "#0D7878"), ("Jade", "#4B977E"), ("Eucalyptus", "#84A894"),
                            ("Verre de mer", "#B2DBD2"), ("Pétrole nuit", "#133B49"), ("Aqua brume", "#CBE8E7"), ("Minéral", "#63817F")]),
        family("Bleu lumineux", [("Cobalt", "#2256BB"), ("Outremer", "#283F92"), ("Bleuet", "#5D8DD4"), ("Pervenche", "#9AA7E4"),
                                 ("Iris", "#7262B7"), ("Céruléen", "#3590BF"), ("Glacier", "#C2E0F2"), ("Nuit indigo", "#232955")]),
        family("Terre radiante", [("Terracotta vive", "#C06240"), ("Argile rose", "#CC8B85"), ("Safran", "#E69C3A"), ("Ocre doré", "#B58A3A"),
                                  ("Cannelle", "#A05F38"), ("Sienne", "#833F27"), ("Dune", "#E3CDB1"), ("Cacao", "#533527")]),
        family("Fruits et fleurs", [("Cerise", "#BA293B"), ("Framboise", "#BC3577"), ("Pêche", "#EFAC8D"), ("Mangue", "#F2AF48"),
                                    ("Lavande numérique", "#B2A1E7"), ("Mauve", "#A572A0"), ("Pistache", "#B7D799"), ("Citron vert", "#C5DF66")]),
        family("Neutres doux", [("Nuage", "#F0EEE9"), ("Avoine", "#E0D6C6"), ("Pierre", "#B7B0A7"), ("Grège", "#9A9085"),
                                ("Champignon", "#7E726A"), ("Brume ardoise", "#798994"), ("Graphite", "#43484E"), ("Encre de Chine", "#1D2229")]),
    ]

    // MARK: Palettes d'encres

    static let inkPalettes: [Family] = [
        family("Sarcelle 2026", [("Sarcelle", "#117878"), ("Vert d'eau", "#197864"), ("Bleu pétrole", "#246D85"), ("Jade", "#327957"),
                                 ("Bleu acier", "#3F6789"), ("Terracotta douce", "#A45442"), ("Bronze", "#8F641E"), ("Baie", "#973F6E")]),
        family("Bleu lumineux 2027", [("Cobalt", "#285CC2"), ("Outremer", "#3549AC"), ("Céruléen", "#0070A6"), ("Azur", "#0E7492"),
                                      ("Violet", "#6646A8"), ("Bleu canard", "#06707E"), ("Lilas profond", "#784D96"), ("Ambre sombre", "#975F03")]),
        family("Terre radiante 2028", [("Terracotta", "#AD512F"), ("Orange brûlé", "#A85514"), ("Ocre", "#926209"), ("Or olive", "#7E6B17"),
                                       ("Brique", "#A43C33"), ("Bois de rose", "#934951"), ("Mousse", "#52743E"), ("Cannelle", "#8A542D")]),
        family("Chromatique", [("Rouge", "#A74541"), ("Orange", "#9A5505"), ("Olive", "#776A0A"), ("Vert", "#2C7A34"),
                               ("Sarcelle", "#007974"), ("Bleu", "#036EAE"), ("Violet", "#6F57AB"), ("Magenta", "#984780")]),
        family("Éditorial", [("Encre bleue-noire", "#192230"), ("Sang-de-bœuf", "#86262E"), ("Outremer", "#254BB2"), ("Forêt", "#295935"),
                             ("Ocre foncé", "#845A0F"), ("Ardoise", "#495766"), ("Prune", "#6B3767"), ("Canard", "#156068")]),
        family("Fruits et fleurs", [("Cerise", "#BA2936"), ("Framboise", "#B12B6E"), ("Fuchsia", "#A62E93"), ("Prune", "#79438F"),
                                    ("Orange sanguine", "#B54A20"), ("Mangue", "#9C5B03"), ("Pistache", "#557432"), ("Lilas", "#6F59A6")]),
    ]

    static let nightInks = family("Néon doux (nuit)", [("Corail", "#FEC0B5"), ("Abricot", "#FEC582"), ("Citron", "#DBD57E"), ("Menthe", "#94E7B1"),
                                                       ("Aqua", "#6DE8E7"), ("Ciel", "#A5D8FD"), ("Lilas", "#D4C8FD"), ("Rose", "#FEB8DF")])

    static let highlighters = family("Surligneurs 2026", [("Soleil", "#FFEA6D"), ("Lime acide", "#C3F74C"), ("Menthe", "#81FBBE"), ("Aqua", "#6CF7F7"),
                                                          ("Ciel", "#9DDAFE"), ("Lilas", "#D3BEFD"), ("Rose bonbon", "#FEAFD4"), ("Pêche", "#FEC2A1"),
                                                          ("Abricot", "#FFC581"), ("Pistache", "#C4EE99")])

    static let whitePaper = "#FFFFFF", ivoryPaper = "#F5F0E3", nightPaper = "#20242D"

    // MARK: Couvertures

    /// Styles ajoutés après la collection Studio, dans l'ordre des sélecteurs.
    static let styles = ["aurora", "bauhaus", "topo", "arch", "wave", "riso"]
    /// Étiquettes ajoutées, avant « Aucune » dans le sélecteur.
    static let labels = ["tab", "stamp", "ticket", "sticky", "frost", "underline"]
    /// Étiquettes sans fond : le titre est posé directement sur la couverture.
    static let unfilledLabels: Set<String> = ["stamp", "underline"]
    /// Styles à fond papier : titre foncé.
    static let paperStyles: Set<String> = ["bauhaus", "arch", "riso"]
    static let paper = "#F1EEE7", risoPaper = "#F3EFE6", paperInk = "#23262B"
    static let lightTitle = "#F6F3EB", darkTitle = "#222720"

    /// Fond réel sous le titre d'un style Horizons (Aurore : couleur assombrie).
    static func titleBackground(style: String, hex: String) -> String {
        if paperStyles.contains(style) { return paper }
        return style == "aurora" ? HexColor.mix(hex, "#000000", 0.35) : hex
    }

    /// Couleur du titre sans étiquette pleine : l'encre claire ou foncée qui contraste le plus avec le fond réel
    /// (au moins 3,7:1 pour toute couleur, au-dessus du minimum WCAG de 3:1 pour les grands titres).
    static func titleInk(style: String, hex: String) -> String {
        if paperStyles.contains(style) { return paperInk }
        let bg = titleBackground(style: style, hex: hex)
        return HexColor.contrast(lightTitle, bg) >= HexColor.contrast(darkTitle, bg) ? lightTitle : darkTitle
    }

    /// Vagues du style Onde : éclaircies sur une couleur foncée ou moyenne, assombries sur une couleur claire.
    static func waveTones(_ hex: String) -> [String] {
        if HexColor.luminance(hex) < 0.55 { return [0.22, 0.40, 0.58].map { HexColor.mix(hex, "#FFFFFF", $0) } }
        return [0.08, 0.16, 0.24].map { HexColor.mix(hex, "#000000", $0) }
    }

    /// Courbes de niveau : blanches sur fond sombre, noires sur fond clair.
    static func contourIsLight(_ hex: String) -> Bool { HexColor.luminance(hex) <= 0.37 }

    /// Rayon d'une courbe de niveau du style Topographie (même formule que la maquette).
    static func contourRadius(base: Double, ring: Int, angle: Double) -> Double {
        let k = Double(ring)
        return base * (1 + 0.08 * sin(3 * angle + 0.5 * k) + 0.05 * cos(5 * angle - 0.3 * k))
    }

    /// Hauteur d'une vague du style Onde à l'abscisse `x`.
    static func waveY(_ x: Double, baseline: Double, amplitude: Double, wavelength: Double, phase: Double) -> Double {
        baseline + amplitude * sin(x / wavelength * 2 * .pi + phase)
    }

    /// Rayon d'un point de trame du style Risographie : croît du haut vers le bas du bloc.
    static func halftoneRadius(progress t: Double) -> Double { 0.4 + 5.6 * pow(min(1, max(0, t)), 1.3) }

    // MARK: Dossiers

    /// Formes de dossier ; nil ou inconnue = classique (dossier historique).
    static let folderStyles = ["classic", "pochette", "tabs", "binder", "pebble", "box",
                               "hanging", "accordion", "drawers", "briefcase", "elastic", "journal"]
    static func folderStyle(_ raw: String?) -> String {
        guard let raw, folderStyles.contains(raw) else { return "classic" }
        return raw
    }
    /// Icône foncée sur une couleur claire (les 12 couleurs historiques restent en icône blanche).
    static func folderGlyphIsDark(_ hex: String) -> Bool { HexColor.luminance(hex) > 0.6 }
}

/// Formes de dossier dans le repère 100 × 80 : rectangles arrondis et place de l'icône, partagés par le
/// dessin (`FolderPartShape`) et les tests. Toutes les formes remplissent exactement le cadre.
enum FolderGeometry {
    struct Rect: Equatable, Sendable {
        let x: Double, y: Double, w: Double, h: Double, r: Double
        var maxX: Double { x + w }
        var maxY: Double { y + h }
    }
    struct GlyphPlace: Equatable, Sendable {
        let x: Double, y: Double, size: Double
    }
    struct Point: Equatable, Sendable {
        let x: Double, y: Double
    }

    static let pochetteBody = Rect(x: 0, y: 0, w: 100, h: 80, r: 10)
    /// Pointe basse du rabat de la pochette (l'icône se place dessous).
    static let pochetteFlapBottom = 37.7
    static let pochetteSnap = Rect(x: 46, y: 24.6, w: 8, h: 8, r: 4)
    static let tabsBack = Rect(x: 8, y: 0, w: 24, h: 20, r: 5)
    static let tabsMiddle = Rect(x: 36, y: 4, w: 24, h: 16, r: 5)
    static let tabsBody = Rect(x: 0, y: 12, w: 100, h: 68, r: 8)
    static let binderBody = Rect(x: 0, y: 0, w: 100, h: 80, r: 6)
    static let binderSpineWidth = 18.0
    static let pebble = Rect(x: 0, y: 0, w: 100, h: 80, r: 28)
    static let pebbleShine = Rect(x: 6, y: 5, w: 88, h: 22, r: 11)
    /// Boîte d'archives : couvercle un peu plus large que la boîte (3 de chaque côté), comme un vrai couvercle.
    static let boxLid = Rect(x: 0, y: 0, w: 100, h: 19.5, r: 4)
    static let boxBody = Rect(x: 3, y: 17, w: 94, h: 63, r: 4)
    static let boxHandle = Rect(x: 40, y: 28, w: 20, h: 7.5, r: 3.75)

    // Décembre 2026 : six formes de plus.
    /// Dossier suspendu : tringle, fond, face avant, onglet d'étiquette.
    static let hangingRod = Rect(x: 0, y: 6, w: 100, h: 5, r: 2.5)
    static let hangingBack = Rect(x: 4, y: 9, w: 92, h: 30, r: 6)
    static let hangingFront = Rect(x: 4, y: 16, w: 92, h: 64, r: 6)
    static let hangingTab = Rect(x: 12, y: 0, w: 28, h: 13, r: 3)
    /// Trieur accordéon : corps, soufflets sur les côtés, rabat et bouton.
    static let accordionBody = Rect(x: 0, y: 14, w: 100, h: 66, r: 8)
    static let accordionPleats = [Rect(x: 3, y: 34, w: 1.6, h: 42, r: 0.8), Rect(x: 6.6, y: 34, w: 1.6, h: 42, r: 0.8),
                                  Rect(x: 91.8, y: 34, w: 1.6, h: 42, r: 0.8), Rect(x: 95.4, y: 34, w: 1.6, h: 42, r: 0.8)]
    static let accordionFlap = Rect(x: 0, y: 0, w: 100, h: 28, r: 10)
    static let accordionButton = Rect(x: 45.5, y: 23.5, w: 9, h: 9, r: 4.5)
    /// Meuble à deux tiroirs : caisson, façades, poignée du bas (l'icône se pose sur le tiroir du haut).
    static let drawersCabinet = Rect(x: 0, y: 0, w: 100, h: 80, r: 6)
    static let drawerTop = Rect(x: 5, y: 5, w: 90, h: 34, r: 3)
    static let drawerBottom = Rect(x: 5, y: 43, w: 90, h: 32, r: 3)
    static let drawerHandle = Rect(x: 38, y: 55, w: 24, h: 6, r: 3)
    /// Porte-documents : poignée (anneau), corps, rabat, fermoir.
    static let briefcaseHandle = Rect(x: 34, y: 0, w: 32, h: 16, r: 7)
    static let briefcaseHandleHole = Rect(x: 40, y: 5, w: 20, h: 11, r: 4)
    static let briefcaseBody = Rect(x: 0, y: 10, w: 100, h: 70, r: 8)
    static let briefcaseFlap = Rect(x: 0, y: 10, w: 100, h: 26, r: 8)
    static let briefcaseClasp = Rect(x: 44, y: 30, w: 12, h: 10, r: 2)
    /// Chemise à élastiques : élastiques en diagonale, coin haut droit et coin bas gauche.
    static let elasticBody = Rect(x: 0, y: 0, w: 100, h: 80, r: 6)
    static let elasticBands: [[Point]] = [
        [Point(x: 68, y: 0), Point(x: 76, y: 0), Point(x: 100, y: 24), Point(x: 100, y: 32)],
        [Point(x: 0, y: 48), Point(x: 0, y: 56), Point(x: 24, y: 80), Point(x: 32, y: 80)]
    ]
    /// Carnet à élastique : couverture et élastique vertical.
    static let journalBody = Rect(x: 0, y: 0, w: 100, h: 80, r: 8)
    static let journalBand = Rect(x: 78, y: 0, w: 6, h: 80, r: 0)

    /// Emprise de chaque forme dessinée (le dossier historique est un symbole Apple, mis au même cadre).
    static func extent(_ style: String) -> Rect? {
        let parts: [Rect]
        switch style {
        case "pochette": parts = [pochetteBody]
        case "tabs": parts = [tabsBack, tabsMiddle, tabsBody]
        case "binder": parts = [binderBody]
        case "pebble": parts = [pebble]
        case "box": parts = [boxLid, boxBody]
        case "hanging": parts = [hangingRod, hangingBack, hangingFront, hangingTab]
        case "accordion": parts = [accordionBody, accordionFlap]
        case "drawers": parts = [drawersCabinet]
        case "briefcase": parts = [briefcaseHandle, briefcaseBody]
        case "elastic": parts = [elasticBody]
        case "journal": parts = [journalBody, journalBand]
        default: return nil
        }
        let minX = parts.map(\.x).min() ?? 0, minY = parts.map(\.y).min() ?? 0
        let maxX = parts.map(\.maxX).max() ?? 0, maxY = parts.map(\.maxY).max() ?? 0
        return Rect(x: minX, y: minY, w: maxX - minX, h: maxY - minY, r: 0)
    }

    /// Cadre commun de l'icône sur toutes les formes (celui du dossier classique) : même taille partout.
    static let glyphSize = 30.0

    /// Centre de l'icône : au centre de la partie libre de chaque forme (sous un rabat, sous une poignée),
    /// au milieu de la silhouette horizontalement. Jamais de fond clair derrière l'icône.
    static func glyph(_ style: String) -> GlyphPlace {
        let y: Double
        switch style {
        case "classic": y = 45                                       // corps du dossier, sous l'onglet
        case "pochette": y = 59                                      // sous le rabat
        case "tabs": y = tabsBody.y + tabsBody.h / 2
        case "hanging": y = hangingFront.y + hangingFront.h / 2     // face avant
        case "accordion": y = 57                                     // sous le rabat et son bouton
        case "drawers": y = drawerTop.y + drawerTop.h / 2            // tiroir du haut
        case "briefcase": y = 60                                     // sous le rabat et le fermoir
        case "box": y = (boxHandle.y + boxHandle.h + 80) / 2         // sous la poignée
        default: y = 40                                              // classeur, galet, élastiques, carnet
        }
        return GlyphPlace(x: 50, y: y, size: glyphSize)
    }

}

