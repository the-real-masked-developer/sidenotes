import Foundation

/// Icônes de dossier maison (90 pictogrammes monochromes : 50 de sciences, 40 d'autres matières ; repère 24 × 24), avec leur petit langage de
/// dessin, partagé à l'identique par la planche `docs/design/proposals/collection-2026.html` (même rendu).
/// Éléments séparés par « ; », dessinés dans l'ordre :
///   F d (remplir) · E d (remplir pair-impair) · S w d (tracer, bouts ronds) · C cx cy r · O w cx cy r (anneau) ·
///   R x y w h r (rectangle arrondi) · B w x y w h r (contour) · L cx cy rx ry deg (ellipse) · K w cx cy rx ry deg.
///   Préfixe X : efface ce qui est déjà dessiné sous la forme (trou, découpe).
/// Chemins : commandes absolues M L H V C Q Z. Données pures, vérifiées par `tests/QualityChecks` (AUTO-22).
enum ScienceGlyphs {
    enum Command: Equatable, Sendable {
        case move(Double, Double)
        case line(Double, Double)
        case quad(Double, Double, Double, Double)
        case cubic(Double, Double, Double, Double, Double, Double)
        case close
    }
    enum Figure: Equatable, Sendable {
        case path([Command], evenOdd: Bool)
        case circle(Double, Double, Double)
        case rect(Double, Double, Double, Double, Double)
        case ellipse(Double, Double, Double, Double, Double)
    }
    struct Element: Equatable, Sendable {
        let figure: Figure
        /// Épaisseur du trait ; nil = forme pleine.
        let stroke: Double?
        /// Efface au lieu de dessiner.
        let clear: Bool
    }
    struct Glyph: Sendable {
        let id: String
        let name: String
        let group: String
        let art: String
    }

    static let all: [Glyph] = [
        Glyph(id: "sci.microscope", name: "Microscope", group: "Biologie",
              art: "R 4 19.2 16 2.8 1.2;S 2.2 M15.5 19.2 C19.5 17 19.2 10.5 14.6 8.6;F M8.2 4.2 L11.6 3.1 L14.6 12.6 L11.2 13.7 Z;F M7.2 2.6 L11 1.4 L11.6 3.3 L7.8 4.5 Z;R 5.5 15 9.5 1.9 0.6;R 10.6 13.6 2.6 1.8 0.5"),
        Glyph(id: "sci.adn", name: "ADN", group: "Biologie",
              art: "S 2 M7 2 C7 7 17 7 17 12 C17 17 7 17 7 22;S 2 M17 2 C17 7 7 7 7 12 C7 17 17 17 17 22;S 1.6 M8.6 4.3 H15.4 M8.6 9.7 H15.4 M8.6 14.3 H15.4 M8.6 19.7 H15.4"),
        Glyph(id: "sci.cellule", name: "Cellule", group: "Biologie",
              art: "O 2 12 12 9.3;C 10.4 11 3.3;XC 11.3 10.2 1;C 16.4 15.3 1.4;C 15.8 7.4 1.1;L 8 16.6 2.2 1.1 -20"),
        Glyph(id: "sci.neurone", name: "Neurone", group: "Biologie",
              art: "C 8.5 9 3.3;S 1.8 M8.5 5.7 L7.6 2.4 M5.6 7.7 L2.6 6 M5.8 11 L3 13.6 M11.3 7.2 L13.6 4;S 2 M10.8 11.6 C13.2 13.8 15.8 15.3 18.2 17.6;S 1.6 M18.2 17.6 L21.2 16.8 M18.2 17.6 L20.4 20.8 M18.2 17.6 L17.3 21;L 13.6 14 1.4 0.8 37;L 16 15.9 1.4 0.8 40"),
        Glyph(id: "sci.mitochondrie", name: "Mitochondrie", group: "Biologie",
              art: "L 12 12 10 6.2 -18;XK 1.1 12 12 8.2 4.4 -18;XS 1.3 M5.34 14.16 L6 11.01 L9.19 15.65 L9.04 10.02 L12.23 14.66 L12.09 9.03 L15.28 13.67 L15.13 8.04 L18.32 12.68 L18.66 9.84"),
        Glyph(id: "sci.chromosome", name: "Chromosome", group: "Biologie",
              art: "S 4.2 M6.6 3.4 C11 9 11 15 6.6 20.6;S 4.2 M17.4 3.4 C13 9 13 15 17.4 20.6;R 9.2 10.8 5.6 2.4 1.2;XS 0.9 M5.4 6.4 L8.2 5.2 M15.8 5.2 L18.6 6.4 M5.4 17.6 L8.2 18.8 M15.8 18.8 L18.6 17.6"),
        Glyph(id: "sci.globules", name: "Globules rouges", group: "Biologie",
              art: "L 15.6 8.8 6 3.9 20;XL 15.6 8.8 2.4 1.3 20;XK 2.6 9 13.6 6.5 4.3 -15;L 9 13.6 6.5 4.3 -15;XL 9 13.6 2.8 1.5 -15"),
        Glyph(id: "sci.petri", name: "Boîte de Petri", group: "Biologie",
              art: "K 2 12 11 9.5 4.6 0;S 2 M2.5 11 V14.2 C2.5 17 6.8 19.6 12 19.6 C17.2 19.6 21.5 17 21.5 14.2 V11;C 8.6 10.6 1.5;C 13.4 12.6 1.2;C 15.4 9.6 1;C 10.8 13.4 0.8"),
        Glyph(id: "sci.pipette", name: "Pipette", group: "Biologie",
              art: "R 10.4 1 3.2 2.8 0.8;R 8.8 3.2 6.4 1.6 0.8;F M9.8 5.2 H14.2 V13.4 L12.9 19.6 L12 22.6 L11.1 19.6 L9.8 13.4 Z;XS 1 M10.9 7.6 H12.8 M10.9 9.9 H12.8 M10.9 12.2 H12.8"),
        Glyph(id: "sci.champignon", name: "Champignon", group: "Biologie",
              art: "F M3 12 C3 6.6 7 3 12 3 C17 3 21 6.6 21 12 Z;F M9.5 12 H14.5 L15 19.6 C15 20.9 14 21.6 12 21.6 C10 21.6 9 20.9 9 19.6 Z;XS 1.2 M3 12.1 H21;XC 8 8 1.3;XC 13.5 6.3 1.1;XC 16.6 9.4 1.2"),
        Glyph(id: "sci.germination", name: "Germination", group: "Biologie",
              art: "F M3 19.8 C6 17.4 18 17.4 21 19.8 V21.6 H3 Z;S 2 M12 18.6 V10.4;F M12 12.2 C8 12.2 5.4 9.6 5.4 6.1 C9 6.1 12 8.6 12 12.2 Z;F M12 10.2 C12 6.2 14.6 3.4 19 3.4 C19 7.4 16 10.2 12 10.2 Z"),
        Glyph(id: "sci.phylogenie", name: "Arbre phylogénétique", group: "Biologie",
              art: "S 1.9 M12 21 V15.6 M6.2 15.6 H17.8 M6.2 15.6 V10.4 M17.8 15.6 V8.6 M3.8 10.4 H8.6 M15.2 8.6 H20.2 M3.8 10.4 V6.4 M8.6 10.4 V7.4 M15.2 8.6 V5 M20.2 8.6 V6.2;C 3.8 4.8 1.7;C 8.6 5.8 1.7;C 15.2 3.4 1.7;C 20.2 4.6 1.7"),
        Glyph(id: "sci.os", name: "Os", group: "Anatomie",
              art: "S 3.4 M7.76 16.24 L16.24 7.76;C 5.71 15.32 2.5;C 8.68 18.29 2.5;C 15.32 5.71 2.5;C 18.29 8.68 2.5"),
        Glyph(id: "sci.crane", name: "Crâne", group: "Anatomie",
              art: "F M12 2.5 C7 2.5 3.5 6 3.5 10.5 C3.5 13.3 5 15.3 7 16.4 V19.6 C7 20.4 7.7 21.1 8.5 21.1 H15.5 C16.3 21.1 17 20.4 17 19.6 V16.4 C19 15.3 20.5 13.3 20.5 10.5 C20.5 6 17 2.5 12 2.5 Z;XC 8.6 11 2.2;XC 15.4 11 2.2;XF M12 13.6 L13.2 15.8 H10.8 Z;XS 1 M10 18.2 V21.4 M12 18.2 V21.4 M14 18.2 V21.4"),
        Glyph(id: "sci.dent", name: "Dent", group: "Anatomie",
              art: "F M7 3 C9 3 10 4 12 4 C14 4 15 3 17 3 C19.8 3 21 5.2 20.5 8.5 C20 11.5 18.6 13 18.2 16 C17.8 19 17.2 21.5 15.8 21.5 C14.3 21.5 14.2 18.5 13.6 16.5 C13.2 15 12.7 14.5 12 14.5 C11.3 14.5 10.8 15 10.4 16.5 C9.8 18.5 9.7 21.5 8.2 21.5 C6.8 21.5 6.2 19 5.8 16 C5.4 13 4 11.5 3.5 8.5 C3 5.2 4.2 3 7 3 Z;XS 1.2 M6.4 7 C6.9 6 7.9 5.6 9 5.9"),
        Glyph(id: "sci.rein", name: "Rein", group: "Anatomie",
              art: "F M11.5 3 C16 3 18.6 7 18.6 12 C18.6 17 16 21 11.5 21 C8.5 21 7.4 18.8 8.1 16.5 C8.7 14.5 9.4 13.5 9.4 12 C9.4 10.5 8.7 9.5 8.1 7.5 C7.4 5.2 8.5 3 11.5 3 Z;S 1.8 M8.8 12.6 C5.6 13.2 4.6 16 4.4 21.4;S 1.6 M8.8 10.8 C6.4 10.2 4.8 8.6 3.4 6.6;XC 13.6 9 1.1;XC 14 13.6 1.1"),
        Glyph(id: "sci.foie", name: "Foie", group: "Anatomie",
              art: "F M2.8 8 C2.8 5.5 4.8 4.4 8 4.4 C12 4.4 17 3.9 20 4.9 C21.6 5.4 21.7 7.5 20.6 9 C18.6 12 15 15.5 11.5 18 C10 19 8.5 18.8 7.5 17.5 C5 14.5 2.8 11 2.8 8 Z;XS 1.2 M12.6 4.6 C11.6 8 11.1 11 11.7 14.6;XC 9.2 14.6 1.2"),
        Glyph(id: "sci.estomac", name: "Estomac", group: "Anatomie",
              art: "F M8 2.4 H11 V5.5 C11 7.5 12.5 8.3 14.5 7.8 C18 6.8 21 9 21 13 C21 18 17.5 21.5 12.5 21.5 C8.5 21.5 5.5 19.5 4.8 17 L3 17.8 L2.6 16.2 L4.5 15.3 C4.5 12 6 10 7.5 8.5 C8.2 7.8 8 6.5 8 5.5 Z;XS 1.1 M8.6 13.2 C10.8 15.6 15 16.1 18.2 13.4"),
        Glyph(id: "sci.intestin", name: "Intestin", group: "Anatomie",
              art: "S 2.6 M4.6 3.8 H18.6 C20.2 3.8 21 4.8 21 6.3 C21 7.8 20 8.6 18.6 8.6 H5.6 C4.1 8.6 3.2 9.5 3.2 11 C3.2 12.5 4.1 13.4 5.6 13.4 H18.2 C19.7 13.4 20.6 14.3 20.6 15.8 C20.6 17.3 19.7 18.2 18.2 18.2 H8.8 C7.4 18.2 6.8 19.1 6.8 20.6"),
        Glyph(id: "sci.vertebres", name: "Colonne vertébrale", group: "Anatomie",
              art: "R 7.2 2.4 9.6 3.5 1.4;R 7.2 7.1 9.6 3.5 1.4;R 7.2 11.8 9.6 3.5 1.4;R 7.2 16.5 9.6 3.5 1.4;S 1.6 M4.6 4.15 H7.2 M16.8 4.15 H19.4 M4.6 8.85 H7.2 M16.8 8.85 H19.4 M4.6 13.55 H7.2 M16.8 13.55 H19.4 M4.6 18.25 H7.2 M16.8 18.25 H19.4;XC 12 4.15 0.9;XC 12 8.85 0.9;XC 12 13.55 0.9;XC 12 18.25 0.9"),
        Glyph(id: "sci.erlenmeyer", name: "Erlenmeyer", group: "Chimie",
              art: "S 1.8 M9.4 2.6 H14.6 M10 2.6 V9 L4 19 C3.2 20.4 4.1 21.5 5.6 21.5 H18.4 C19.9 21.5 20.8 20.4 20 19 L14 9 V2.6;F M7 14 C9 13.2 10.5 14.8 12.5 14 C14.2 13.4 15.5 14 17 14 L20 19 C20.8 20.4 19.9 21.5 18.4 21.5 H5.6 C4.1 21.5 3.2 20.4 4 19 Z;XC 10.4 18.2 0.9;XC 13.6 17 0.7"),
        Glyph(id: "sci.becher", name: "Bécher", group: "Chimie",
              art: "S 1.8 M3.4 3 C4.6 3 5.4 3.8 5.4 5 V19 C5.4 20.4 6.4 21.3 7.8 21.3 H16.2 C17.6 21.3 18.6 20.4 18.6 19 V3;F M5.4 12 C8 11 10 13 12 12 C14 11 16 12.6 18.6 12 V19 C18.6 20.4 17.6 21.3 16.2 21.3 H7.8 C6.4 21.3 5.4 20.4 5.4 19 Z;S 1.2 M14.8 6 H18.6 M16.2 8.6 H18.6"),
        Glyph(id: "sci.ballon", name: "Ballon", group: "Chimie",
              art: "S 1.8 M9.2 2.4 H14.8 M10 2.4 V8.6 C6.5 9.7 4 12.6 4 15.8 C4 19.3 7.6 21.8 12 21.8 C16.4 21.8 20 19.3 20 15.8 C20 12.6 17.5 9.7 14 8.6 V2.4;F M4.3 14.8 C7 13.8 9.5 15.8 12 14.8 C14.5 13.8 17 15.3 19.7 14.8 C19.9 15.2 20 15.5 20 15.8 C20 19.3 16.4 21.8 12 21.8 C7.6 21.8 4 19.3 4 15.8 C4 15.4 4.1 15.1 4.3 14.8 Z"),
        Glyph(id: "sci.molecule", name: "Molécule", group: "Chimie",
              art: "S 2 M6.4 16.8 L12 7.8 L18.2 15.8 M12 7.8 L19 5.8;C 12 7.6 3.4;C 6 17.2 2.8;C 18.4 16.2 2.6;C 19.6 5.6 1.6"),
        Glyph(id: "sci.benzene", name: "Benzène", group: "Chimie",
              art: "S 2 M12 3.6 L19.27 7.8 L19.27 16.2 L12 20.4 L4.73 16.2 L4.73 7.8 Z;O 1.6 12 12 4"),
        Glyph(id: "sci.bunsen", name: "Bec Bunsen", group: "Chimie",
              art: "R 5.6 19.2 12.8 2.6 1;R 10.5 9.4 3 10 0.6;R 9.6 13.2 4.8 2 0.6;F M12 1.4 C14.9 4.2 15.7 6 15.1 7.6 C14.6 8.7 13.4 9.2 12 9.2 C10.6 9.2 9.4 8.7 8.9 7.6 C8.3 6 9.1 4.2 12 1.4 Z;XF M12 4.8 C13.3 6.1 13.5 7.1 13.1 7.7 C12.8 8.2 12.4 8.3 12 8.3 C11.6 8.3 11.2 8.2 10.9 7.7 C10.5 7.1 10.7 6.1 12 4.8 Z"),
        Glyph(id: "sci.entonnoir", name: "Entonnoir", group: "Chimie",
              art: "F M2.8 3.6 H21.2 L14 12.4 V19.6 L10 21.6 V12.4 Z;XS 1.1 M4.6 5.8 H19.4"),
        Glyph(id: "sci.periodique", name: "Tableau périodique", group: "Chimie",
              art: "B 2 3 3 18 18 2.6;S 2.4 M8.6 8.6 V17 M15.4 8.6 V17 M8.6 12.8 H15.4;S 1.4 M6.4 5.6 L7.4 4.9 V8"),
        Glyph(id: "sci.cristal", name: "Cristal", group: "Chimie",
              art: "F M12 2 L19.2 7 L17.2 18 L12 22 L6.8 18 L4.8 7 Z;XS 1.1 M5.4 7 H18.6 M12 2.6 L9.4 7 L12 21.2 M12 2.6 L14.6 7 L12 21.2"),
        Glyph(id: "sci.comptegouttes", name: "Compte-gouttes", group: "Chimie",
              art: "F M9.6 1.4 H14.4 C15.5 1.4 15.9 2.2 15.9 3.2 V6.6 H8.1 V3.2 C8.1 2.2 8.5 1.4 9.6 1.4 Z;R 7 6.6 10 2 0.8;F M10.3 8.6 H13.7 V14.6 L12.6 17.8 H11.4 L10.3 14.6 Z;F M12 18.6 C13 20 13.6 20.9 13.6 21.6 C13.6 22.5 12.9 23.1 12 23.1 C11.1 23.1 10.4 22.5 10.4 21.6 C10.4 20.9 11 20 12 18.6 Z"),
        Glyph(id: "sci.aimant", name: "Aimant", group: "Physique",
              art: "S 4.2 M7 2.6 V12 C7 15.6 9.2 18.2 12 18.2 C14.8 18.2 17 15.6 17 12 V2.6;XS 1.2 M4.4 6.8 H9.6 M14.4 6.8 H19.6;S 1.3 M4.2 21.4 C8 22.6 16 22.6 19.8 21.4"),
        Glyph(id: "sci.onde", name: "Onde", group: "Physique",
              art: "S 1.1 M2 12 H22;S 2.5 M2 12 C3.7 5.5 5.7 5.5 7.3 12 C9 18.5 11 18.5 12.7 12 C14.3 5.5 16.3 5.5 18 12 C19.4 17.4 20.9 18.4 22 15.6"),
        Glyph(id: "sci.prisme", name: "Prisme", group: "Physique",
              art: "F M11.6 3.2 L20 18.4 H3.2 Z;S 1.8 M1.4 13.2 L7.4 11.6;S 1.6 M16.2 11.6 L22.4 8.6 M16.8 12.8 L22.6 12.4 M17.3 14 L22.4 16.2"),
        Glyph(id: "sci.pendule", name: "Pendule", group: "Physique",
              art: "S 2 M3.6 3 H20.4;S 1.4 M12 3 L16.4 14.6;C 17.1 16.4 2.8;C 6.9 14.6 0.75;C 9.3 16.6 0.75;C 12 17.6 0.75"),
        Glyph(id: "sci.pile", name: "Pile", group: "Physique",
              art: "B 2 2.4 7 17 10 2.2;R 19.4 10 2.2 4 0.6;R 4.4 9 7.6 6 1;S 1.4 M14 12 H17.2 M15.6 10.4 V13.6"),
        Glyph(id: "sci.radioactivite", name: "Radioactivité", group: "Physique",
              art: "C 12 12 2.1;F M7.4 4.03 L8.26 3.6 L9.16 3.25 L10.09 3 L11.04 2.85 L12 2.8 L12.96 2.85 L13.91 3 L14.84 3.25 L15.74 3.6 L16.6 4.03 L13.7 9.06 L13.16 8.81 L12.59 8.65 L12 8.6 L11.41 8.65 L10.84 8.81 L10.3 9.06 Z;F M21.2 12 L21.15 12.96 L21 13.91 L20.75 14.84 L20.4 15.74 L19.97 16.6 L19.44 17.41 L18.84 18.16 L18.16 18.84 L17.41 19.44 L16.6 19.97 L13.7 14.94 L14.19 14.6 L14.6 14.19 L14.94 13.7 L15.19 13.16 L15.35 12.59 L15.4 12 Z;F M7.4 19.97 L6.59 19.44 L5.84 18.84 L5.16 18.16 L4.56 17.41 L4.03 16.6 L3.6 15.74 L3.25 14.84 L3 13.91 L2.85 12.96 L2.8 12 L8.6 12 L8.65 12.59 L8.81 13.16 L9.06 13.7 L9.4 14.19 L9.81 14.6 L10.3 14.94 Z"),
        Glyph(id: "sci.ressort", name: "Ressort", group: "Physique",
              art: "S 1.8 M12 1.6 V3.6 L5.8 5.8 L18.2 8.3 L5.8 10.8 L18.2 13.3 L5.8 15.8 L18.2 18.3 L12 20.4 V22.4"),
        Glyph(id: "sci.lentille", name: "Lentille", group: "Physique",
              art: "L 12 12 2.5 9.2 0;S 1.4 M2 6 H9.6 M2 12 H9.6 M2 18 H9.6 M14.4 6 L20.6 11.4 M14.4 12 H20.6 M14.4 18 L20.6 12.6;C 21.2 12 1.1"),
        Glyph(id: "sci.planete", name: "Planète", group: "Terre et univers",
              art: "C 12 12 6.2;XK 3.6 12 12 10.6 3.4 -22;K 1.6 12 12 10.6 3.4 -22"),
        Glyph(id: "sci.fusee", name: "Fusée", group: "Terre et univers",
              art: "F M12 1.8 C15.5 4.4 16.5 8.4 16.5 13 V16.4 H7.5 V13 C7.5 8.4 8.5 4.4 12 1.8 Z;XC 12 9 2;F M7.5 12.4 L4 16.4 V19.4 L7.5 17 Z;F M16.5 12.4 L20 16.4 V19.4 L16.5 17 Z;F M9.6 17.6 H14.4 C14.4 19.5 13.5 21 12 22.4 C10.5 21 9.6 19.5 9.6 17.6 Z"),
        Glyph(id: "sci.telescope", name: "Télescope", group: "Terre et univers",
              art: "F M4.6 12.9 L16.8 4.9 L19 8.3 L6.8 16.3 Z;F M16 3.3 L19.4 1.1 L22.2 5.4 L18.8 7.6 Z;F M2.6 12.6 L4.2 11.6 L5.6 13.7 L4 14.7 Z;S 1.8 M11.4 12.2 L7.6 21.6 M11.4 12.2 L15.2 21.6 M11.4 12.2 V21.6"),
        Glyph(id: "sci.volcan", name: "Volcan", group: "Terre et univers",
              art: "F M2.4 21.6 L8.6 10.2 H15.4 L21.6 21.6 Z;XS 1.3 M12 11 C12 13.4 10.4 15 10.8 18.4;C 10.4 5.8 2;C 13.8 4.4 2.4;C 12.1 7.9 1.5"),
        Glyph(id: "sci.strates", name: "Géologie", group: "Terre et univers",
              art: "F M3 5 C7 3.6 10 6 14 5 C17 4.2 19 4 21 4.8 V9 C18 8 15 10 11 9 C7.5 8.2 5 9.8 3 9.5 Z;F M3 11.2 C6 11.6 8 10.1 11.5 10.9 C15 11.7 18 9.7 21 10.6 V15 C17.5 14 14.5 16.2 10.5 15.2 C7 14.4 5 15.6 3 15.4 Z;F M3 17 C6 17.2 8 16.2 11 16.8 C15 17.6 18 16 21 16.6 V21 H3 Z;XC 15.6 18.9 1;XC 7.4 7 0.8"),
        Glyph(id: "sci.comete", name: "Comète", group: "Terre et univers",
              art: "C 16.4 7.6 3.4;S 1.8 M13.6 9.8 L4 19.6 M14.2 7 L6.6 13.2 M16.8 10.9 L11.2 18.4;C 5 5 1;C 19.6 18.6 0.9"),
        Glyph(id: "sci.sismographe", name: "Sismographe", group: "Terre et univers",
              art: "S 1.8 M2 13 H6 L7.5 9 L9 17 L10.5 4 L12.5 20 L14 8 L15.5 15.4 L16.8 11 L18 13 H22"),
        Glyph(id: "sci.compas", name: "Compas", group: "Mathématiques",
              art: "C 12 4 1.9;S 2.2 M11.2 5.6 L6.2 20.6 M12.8 5.6 L17.8 20.6;S 2 M12 2.2 V1.2;S 1.4 M5 15.4 C9 18.2 15 18.2 19 15.4"),
        Glyph(id: "sci.rapporteur", name: "Rapporteur", group: "Mathématiques",
              art: "F M2.4 17 C2.4 11.2 6.8 7 12 7 C17.2 7 21.6 11.2 21.6 17 Z;XF M7.6 17 C7.6 14.4 9.5 12.4 12 12.4 C14.5 12.4 16.4 14.4 16.4 17 Z;XS 0.9 M6.74 15.08 L4.29 14.2 M7.71 13.4 L5.72 11.73 M9.2 12.15 L7.9 9.9 M11.03 11.49 L10.58 8.92 M12.97 11.49 L13.42 8.92 M14.8 12.15 L16.1 9.9 M16.29 13.4 L18.28 11.73 M17.26 15.08 L19.71 14.2;S 1.6 M2.4 19 H21.6"),
        Glyph(id: "sci.integrale", name: "Intégrale", group: "Mathématiques",
              art: "S 2.4 M16 4.4 C15.5 2.8 13.6 2.4 12.7 3.7 C11.9 4.9 12 7 12 12 C12 17 12.1 19.1 11.3 20.3 C10.4 21.6 8.5 21.2 8 19.6"),
        Glyph(id: "sci.pi", name: "Pi", group: "Mathématiques",
              art: "S 2.4 M4.6 8 C5.6 6.9 7.2 6.2 9 6.2 H19.6 M9.6 6.2 C9.6 11.2 8.9 15.6 6.4 19.2 M15 6.2 V16.6 C15 18.3 16 19.1 17.3 19.1 C18.3 19.1 19 18.6 19.5 17.6"),
        Glyph(id: "sci.courbe", name: "Graphique", group: "Mathématiques",
              art: "S 1.8 M3.8 3 V20.2 H21;S 2 M5.6 17.2 C9 16.6 10.4 9.2 13.4 9.2 C16 9.2 17 14.2 20.2 5;C 13.4 9.2 1.5;C 8.6 15 1.2"),
        // Décembre 2026 : 40 icônes de plus pour les dossiers (animaux, lettres, histoire, vie étudiante, arts et sport).
        Glyph(id: "sci.mouton", name: "Mouton", group: "Animaux",
              art: "C 8.6 10.6 3.6;C 12.6 9 3.8;C 16.4 10.8 3.4;C 12 13.4 4.2;C 7.6 14 3.2;C 16.2 14.2 3;S 1.8 M8.4 16.6 V21 M11.4 17.4 V21 M14.4 17.4 V21 M17 16.4 V20.6;XL 19.8 11.4 3 3.7 15;L 19.8 11.4 2.2 2.9 15;L 21.2 8.8 1.5 0.7 -30;XC 20.4 10.8 0.55"),
        Glyph(id: "sci.cochon", name: "Cochon", group: "Animaux",
              art: "C 12 13.2 8;F M5.2 7.8 L4.4 2.8 L9.4 5.4 Z;F M18.8 7.8 L19.6 2.8 L14.6 5.4 Z;XL 12 15.8 4 2.9 0;L 12 15.8 3 2.1 0;XC 10.9 15.8 0.7;XC 13.1 15.8 0.7;XC 8.7 10.8 0.95;XC 15.3 10.8 0.95"),
        Glyph(id: "sci.poule", name: "Poule", group: "Animaux",
              art: "L 10.6 14.2 7 5.2 -12;C 16.6 8.6 3;F M15 6.2 C15 4.4 16.4 3.6 17.2 4.8 C17.8 3.4 19.6 3.8 19.4 5.4 C20.4 5.6 20.4 7 19.4 7.4 Z;F M19.4 8.2 L22.4 9.2 L19.4 10.4 Z;F M4.2 13.4 L1.6 8.6 L6.4 10.2 Z;S 1.4 M9 19 V22 M12.4 19 V22 M7.4 22 H10.4 M10.8 22 H14;XC 17.3 8.1 0.6;XS 1 M6.6 13.4 C8 16.4 11.6 16.8 14 14.8"),
        Glyph(id: "sci.lapin", name: "Lapin", group: "Animaux",
              art: "F M8.4 10.4 C7.2 7.2 7 3.4 8 2.2 C9 1.2 10.6 2.2 11 4.8 C11.3 6.6 11.3 8.6 11 10.4 Z;F M13 10.4 C12.7 8.6 12.7 6.6 13 4.8 C13.4 2.2 15 1.2 16 2.2 C17 3.4 16.8 7.2 15.6 10.4 Z;L 12 15.2 6.6 5.8 0;XL 9.5 5.6 0.6 2.2 -8;XL 14.5 5.6 0.6 2.2 8;XC 9.5 14.2 0.95;XC 14.5 14.2 0.95;XF M11 16.8 H13 L12 18 Z;XS 0.8 M12 18 V19.2"),
        Glyph(id: "sci.souris", name: "Souris", group: "Animaux",
              art: "L 11.4 14.4 7.6 4.6 0;F M17.6 11.6 L22.2 15 L17.6 17 Z;C 15.2 9.6 2.8;XC 15.2 9.6 1.3;XC 18.6 13.4 0.6;S 1.4 M4 15.8 C1.4 16.4 1.4 19.6 3.8 20.4 C6.4 21.2 8.6 19.8 10.8 20.8;R 7.6 18.2 2.4 1.4 0.7;R 13.4 18.2 2.4 1.4 0.7"),
        Glyph(id: "sci.abeille", name: "Abeille", group: "Animaux",
              art: "L 10.2 7.8 2.8 4.4 -28;L 15.4 7.6 2.8 4.4 28;XL 12.8 14.6 7.9 5.8 0;L 12.8 14.6 6.6 4.6 0;XS 1.4 M11 10.4 V18.8 M14.4 10.4 V18.8;XC 5.4 14 3.4;C 5.4 14 2.5;F M19 13.8 L22.6 14.6 L19 15.4 Z;S 1.1 M4.4 11.8 C3.8 9.8 2.8 8.8 1.4 9 M6.2 11.6 C6.4 9.6 6 8.2 5 7.2"),
        Glyph(id: "sci.canard", name: "Canard", group: "Animaux",
              art: "L 10.6 15.2 8.6 5 0;C 15.6 8.6 3.6;F M18.8 8 L22.6 9.2 L18.8 10.6 Z;F M2.6 13.4 L0.8 10.4 L5 12.2 Z;XC 16.3 7.8 0.7;XS 1.1 M5.8 14.6 C7.8 18 12.8 18 15 15"),
        Glyph(id: "sci.fercheval", name: "Fer à cheval", group: "Animaux",
              art: "S 4.2 M6.4 21 L5.8 12.2 C5.6 7.2 8.4 4 12 4 C15.6 4 18.4 7.2 18.2 12.2 L17.6 21;XC 6.1 17 0.8;XC 6 12.4 0.8;XC 7.6 7.8 0.8;XC 17.9 17 0.8;XC 18 12.4 0.8;XC 16.4 7.8 0.8"),
        Glyph(id: "sci.plume", name: "Plume", group: "Lettres et langues",
              art: "F M20.8 2.4 C13.6 2.6 7.4 7.8 6.2 16.2 C11.8 15.6 17.6 11.2 20.8 2.4 Z;XS 0.9 M17 6.6 L13.8 7.4 M15.4 9.6 L11.6 10.8 M13.4 12.4 L9.6 13.6;S 1.5 M3 21.2 L14.4 9.4"),
        Glyph(id: "sci.livre", name: "Livre ouvert", group: "Lettres et langues",
              art: "F M2 6 C5.6 4.8 9.2 5 11.2 7 V20 C9.2 18.4 5.6 18.2 2 19.2 Z;F M22 6 C18.4 4.8 14.8 5 12.8 7 V20 C14.8 18.4 18.4 18.2 22 19.2 Z;XS 0.9 M4.4 9.2 C6 8.8 7.6 8.8 9 9.4 M4.4 12.2 C6 11.8 7.6 11.8 9 12.4 M4.4 15.2 C6 14.8 7.6 14.8 9 15.4 M15 9.4 C16.4 8.8 18 8.8 19.6 9.2 M15 12.4 C16.4 11.8 18 11.8 19.6 12.2 M15 15.4 C16.4 14.8 18 14.8 19.6 15.2"),
        Glyph(id: "sci.parchemin", name: "Parchemin", group: "Lettres et langues",
              art: "R 6 5 12 14 0.6;R 3.8 2.8 16.4 3.8 1.9;R 3.8 17.4 16.4 3.8 1.9;XS 0.9 M8.6 9.8 H15.4 M8.6 12.2 H15.4 M8.6 14.6 H13"),
        Glyph(id: "sci.lettres", name: "Lettres", group: "Lettres et langues",
              art: "S 2.2 M2.8 19.4 L7.6 4.8 L12.4 19.4 M4.6 14.4 H10.6;O 2 16.8 15.6 3.2;S 2 M20 12 V19.4"),
        Glyph(id: "sci.lunettes", name: "Lunettes", group: "Lettres et langues",
              art: "O 2 6.8 14 4.2;O 2 17.2 14 4.2;S 1.8 M10.8 13.2 C11.4 12.2 12.6 12.2 13.2 13.2 M2.8 12.8 L1.8 8.6 M21.2 12.8 L22.2 8.6"),
        Glyph(id: "sci.marquepage", name: "Marque-page", group: "Lettres et langues",
              art: "R 4.6 3.4 14.8 18 1.8;XS 1 M7.6 3.4 V21.4;XF M12.2 2.4 H17.8 V13.8 L15 11.8 L12.2 13.8 Z;F M13 1.2 H17 V12.4 L15 10.6 L13 12.4 Z"),
        Glyph(id: "sci.traduction", name: "Traduction", group: "Lettres et langues",
              art: "R 1.6 2.6 13 10 2;F M4.4 11.6 V16 L8.6 12.4 Z;XS 1.6 M5.4 10.4 L8.1 4.8 L10.8 10.4 M6.4 8.6 H9.8;XR 9.6 9.4 13.2 10.4 2.6;B 1.6 10.6 10.4 11.4 8.6 2;S 1.6 M18.4 19 L20.2 21.8 L16.6 19;S 1.4 M13.4 13.4 H19 M13.4 16 H17.4"),
        Glyph(id: "sci.crayon", name: "Crayon", group: "Lettres et langues",
              art: "F M7.6 16.4 L17 7 C17.8 6.2 19 6.2 19.8 7 C20.6 7.8 20.6 9 19.8 9.8 L10.4 19.2 Z;F M7.6 16.4 L10.4 19.2 L5 21.4 C4.4 21.6 3.8 21 4 20.4 Z;XS 1 M15.4 8.6 L18.2 11.4;XF M6.4 19.4 L5.4 20.4 L6.8 20 Z"),
        Glyph(id: "sci.amphore", name: "Amphore", group: "Histoire et société",
              art: "R 9 1.6 6 1.8 0.9;R 10.2 3 3.6 4.4 0.6;F M12 6.4 C16.4 6.4 18.4 10 18 13.8 C17.6 17.6 14.8 20.6 12 22.2 C9.2 20.6 6.4 17.6 6 13.8 C5.6 10 7.6 6.4 12 6.4 Z;S 1.6 M10.2 4.2 C6.4 3.6 4.8 6.6 6.4 10 M13.8 4.2 C17.6 3.6 19.2 6.6 17.6 10;XS 1 M6.4 12.8 H17.6 M6.6 15.4 H17.4"),
        Glyph(id: "sci.couronne", name: "Couronne", group: "Histoire et société",
              art: "F M3 8.2 L7.2 12.4 L12 4.8 L16.8 12.4 L21 8.2 L19.4 17.4 H4.6 Z;R 4.4 18.6 15.2 2.6 0.8;C 3 7.6 1.4;C 12 4 1.4;C 21 7.6 1.4;XC 12 13.6 1.3"),
        Glyph(id: "sci.chateau", name: "Château", group: "Histoire et société",
              art: "F M2.6 21.4 V6.4 H4.4 V4.4 H6 V6.4 H7.6 V4.4 H9.4 V21.4 Z;F M14.6 21.4 V4.4 H16.4 V6.4 H18 V4.4 H19.6 V6.4 H21.4 V21.4 Z;F M9.4 21.4 V10.4 H10.6 V8.8 H11.4 V10.4 H12.6 V8.8 H13.4 V10.4 H14.6 V21.4 Z;XF M10.4 21.4 V17.2 C10.4 15.9 11.1 15 12 15 C12.9 15 13.6 15.9 13.6 17.2 V21.4 Z;XR 5.2 10 1.6 2.8 0.8;XR 17.2 10 1.6 2.8 0.8"),
        Glyph(id: "sci.balance", name: "Balance de la justice", group: "Histoire et société",
              art: "S 1.6 M12 3.4 V20 M4.6 6.2 H19.4 M7.8 20.8 H16.2;S 0.9 M4.6 6.2 L2.2 13 M4.6 6.2 L7 13 M19.4 6.2 L17 13 M19.4 6.2 L21.8 13;F M1.6 13 H7.6 C7.6 15 6.3 16 4.6 16 C2.9 16 1.6 15 1.6 13 Z;F M16.4 13 H22.4 C22.4 15 21.1 16 19.4 16 C17.7 16 16.4 15 16.4 13 Z;C 12 3.4 1.3"),
        Glyph(id: "sci.marteau", name: "Marteau de juge", group: "Histoire et société",
              art: "F M4.6 9.2 L10.6 3.2 L14.8 7.4 L8.8 13.4 Z;XS 0.9 M6.6 7.2 L10.8 11.4 M8.6 5.2 L12.8 9.4;S 2.2 M12.2 10.6 L19.4 17.8;R 3 19.2 11 2.6 0.8"),
        Glyph(id: "sci.pyramide", name: "Pyramide", group: "Histoire et société",
              art: "F M12 3.4 L22.4 20.6 H1.6 Z;XS 1 M12 3.4 L14.2 20.6;XS 0.8 M8.6 10.6 H15.2 M6.2 14.6 H17.6 M3.8 18.4 H20.2;C 19.6 5.4 1.8"),
        Glyph(id: "sci.pieces", name: "Pièces de monnaie", group: "Histoire et société",
              art: "C 8.6 9.2 6.4;XO 1 8.6 9.2 4.6;XC 15.4 14.8 7.6;C 15.4 14.8 6.4;XO 1 15.4 14.8 4.7;XS 1.3 M17.6 12.8 C17 12.2 16.3 12 15.7 12 C14.1 12 13.1 13.3 13.1 14.8 C13.1 16.3 14.1 17.6 15.7 17.6 C16.3 17.6 17 17.4 17.6 16.8 M12.1 14.2 H15.6 M12.1 15.6 H15.2"),
        Glyph(id: "sci.urne", name: "Urne de vote", group: "Histoire et société",
              art: "R 3.6 11 16.8 10.6 1.6;R 2.6 8.6 18.8 3.2 1;XR 8.4 9.4 7.2 1.6 0.8;F M9.4 1.8 H14.6 V10.2 H9.4 Z;XS 1.2 M10.6 5.8 L11.8 7 L13.6 4.4"),
        Glyph(id: "sci.cahier", name: "Cahier", group: "Vie étudiante",
              art: "R 6.4 2.6 13.6 18.8 1.6;XC 8.2 5.6 0.8;XC 8.2 9.2 0.8;XC 8.2 12.8 0.8;XC 8.2 16.4 0.8;S 1.3 M4.2 5.6 H8.2 M4.2 9.2 H8.2 M4.2 12.8 H8.2 M4.2 16.4 H8.2;XS 0.9 M10.8 8 H17.4 M10.8 11 H17.4 M10.8 14 H17.4"),
        Glyph(id: "sci.trombone", name: "Trombone", group: "Vie étudiante",
              art: "S 1.8 M15.4 8.4 V16.6 C15.4 18.9 13.8 20.6 11.7 20.6 C9.6 20.6 8 18.9 8 16.6 V6.4 C8 4.4 9.6 3 11.4 3 C13.2 3 14.6 4.4 14.6 6.4 V15.8 C14.6 17 13.8 17.8 12.6 17.8 C11.4 17.8 11.2 17 11.2 15.8 V8.4"),
        Glyph(id: "sci.punaise", name: "Punaise", group: "Vie étudiante",
              art: "F M13.4 2.4 L21.6 10.6 L19.8 12.4 L18.4 11 L14.6 14.8 L15.4 17.6 L13.8 19.2 L4.8 10.2 L6.4 8.6 L9.2 9.4 L13 5.6 L11.6 4.2 Z;S 1.6 M9.2 14.8 L3 21"),
        Glyph(id: "sci.sacados", name: "Sac à dos", group: "Vie étudiante",
              art: "R 5 6.2 14 15.4 3.6;S 1.6 M9.4 6.2 V4.8 C9.4 3.6 10.4 2.8 12 2.8 C13.6 2.8 14.6 3.6 14.6 4.8 V6.2;XS 1 M5.6 11 C9 12.4 15 12.4 18.4 11;XR 7.4 13.6 9.2 6 1.6;R 8.4 14.6 7.2 4 1;XS 0.9 M8.4 16.2 H15.6"),
        Glyph(id: "sci.reveil", name: "Réveil", group: "Vie étudiante",
              art: "L 5.4 5 2.6 2 -40;L 18.6 5 2.6 2 40;XC 12 13 8.8;O 2 12 13 7;S 1.6 M12 13 V9 M12 13 L14.8 14.6 M7.2 19.4 L5.6 21.6 M16.8 19.4 L18.4 21.6;C 12 13 1"),
        Glyph(id: "sci.postit", name: "Post-it", group: "Vie étudiante",
              art: "F M4 3.6 H20.4 V15 L15 20.4 H4 Z;XS 1 M15 20.4 V15 H20.4;XS 0.9 M7 8 H17.4 M7 11 H17.4 M7 14 H12"),
        Glyph(id: "sci.calculatrice", name: "Calculatrice", group: "Vie étudiante",
              art: "R 5 2 14 20 2.4;XR 7 4 10 4.4 1;XR 7 10.4 2.6 2.2 0.6;XR 10.7 10.4 2.6 2.2 0.6;XR 14.4 10.4 2.6 2.2 0.6;XR 7 13.8 2.6 2.2 0.6;XR 10.7 13.8 2.6 2.2 0.6;XR 14.4 13.8 2.6 2.2 0.6;XR 7 17.2 2.6 2.2 0.6;XR 10.7 17.2 2.6 2.2 0.6;XR 14.4 17.2 2.6 2.2 0.6"),
        Glyph(id: "sci.surligneur", name: "Surligneur", group: "Vie étudiante",
              art: "F M8.8 13.4 L17.4 4.8 C18.2 4 19.4 4 20.2 4.8 L20.8 5.4 C21.6 6.2 21.6 7.4 20.8 8.2 L12.2 16.8 Z;XS 1 M15.8 6.4 L19.2 9.8;F M8 14.2 L11.4 17.6 L8.6 19 L6.6 17 Z;S 3 M2.6 21.4 H11.4"),
        Glyph(id: "sci.pinceau", name: "Pinceau", group: "Arts et sport",
              art: "S 2.2 M20.6 3.4 L13.4 10.6;F M12.2 9.6 L14.4 11.8 L11.6 14.6 L9.4 12.4 Z;F M9 12.8 L11.2 15 C10.2 17.6 7.8 20.4 3.2 21 C3.8 16.6 6.4 13.8 9 12.8 Z"),
        Glyph(id: "sci.violon", name: "Violon", group: "Arts et sport",
              art: "F M12 7 C8.6 7 7.4 9 8 11.2 C8.4 12.6 6.4 13.2 6.4 16 C6.4 19.6 9 22 12 22 C15 22 17.6 19.6 17.6 16 C17.6 13.2 15.6 12.6 16 11.2 C16.6 9 15.4 7 12 7 Z;R 11 1.6 2 9 0.8;C 12 1.9 1.5;XS 0.9 M9.2 13.8 C8.6 15.2 9.8 16.6 9 18 M14.8 13.8 C15.4 15.2 14.2 16.6 15 18"),
        Glyph(id: "sci.piano", name: "Piano", group: "Arts et sport",
              art: "B 1.6 2.4 5 19.2 14 1.4;S 1 M7.2 5 V19 M12 5 V19 M16.8 5 V19;R 5.8 5 2.8 8 0.5;R 10.6 5 2.8 8 0.5;R 15.4 5 2.8 8 0.5"),
        Glyph(id: "sci.football", name: "Ballon de foot", group: "Arts et sport",
              art: "O 1.8 12 12 9.2;F M12 8.2 L15.6 10.8 L14.2 15 H9.8 L8.4 10.8 Z;S 1.3 M12 8.2 V3.2 M15.6 10.8 L20.6 9.2 M14.2 15 L17.4 19.6 M9.8 15 L6.6 19.6 M8.4 10.8 L3.4 9.2"),
        Glyph(id: "sci.raquette", name: "Raquette", group: "Arts et sport",
              art: "K 1.8 9.4 9.4 5.8 7 -45;S 0.7 M5.8 9.6 L9.6 13.4 M6.6 7.4 L11.6 12.4 M8.2 5.8 L13.2 10.8 M10.4 5.4 L13.4 8.4 M6.4 11.4 L11.4 6.4 M7.8 12.6 L12.6 7.8;S 2.4 M13.6 13.6 L20.4 20.4;C 19.4 4.8 2.2"),
        Glyph(id: "sci.velo", name: "Vélo", group: "Arts et sport",
              art: "O 1.6 5.6 15.6 3.8;O 1.6 18.4 15.6 3.8;S 1.5 M5.6 15.6 H11.6 L9.6 8.6 L5.6 15.6 M9.6 8.6 L16 8.4 L11.6 15.6 M16 8.4 L18.4 15.6;S 1.8 M8.2 7.2 H11;S 1.5 M16 8.4 L15.4 6 H18"),
        Glyph(id: "sci.medaille", name: "Médaille", group: "Arts et sport",
              art: "F M5.6 2 H9.8 L13.6 9.8 L10.6 11.2 Z;F M18.4 2 H14.2 L10.4 9.8 L13.4 11.2 Z;XC 12 15.4 7.2;C 12 15.4 6;XF M12 11.4 L13.2 13.9 L15.9 14.1 L13.9 15.9 L14.5 18.6 L12 17.2 L9.5 18.6 L10.1 15.9 L8.1 14.1 L10.8 13.9 Z"),
        Glyph(id: "sci.chaussure", name: "Chaussure de course", group: "Arts et sport",
              art: "F M3 17.6 V12.4 C3 10.6 4 9.4 5.6 9.4 H7.4 C8.4 11.4 10.2 12.4 12.4 12.6 C16 12.9 19.4 13.6 20.8 15.4 C21.4 16.2 21.4 17 21.2 17.6 Z;R 2.2 18.2 20.2 2.8 1.4;XS 1 M9.4 12 L10.8 10.6 M11.6 12.8 L13 11.4 M13.8 13 L15 11.8;XS 1.1 M5.6 15.6 C9.6 16.6 14.6 15.8 18.6 14.6")
    ]

    /// Groupes dans l'ordre d'affichage, chacun avec ses identifiants.
    static let groups: [(name: String, ids: [String])] = {
        var order: [String] = []
        var members: [String: [String]] = [:]
        for glyph in all {
            if members[glyph.group] == nil { order.append(glyph.group) }
            members[glyph.group, default: []].append(glyph.id)
        }
        return order.map { (name: $0, ids: members[$0] ?? []) }
    }()

    static let names: [String: String] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0.name) })

    /// Dessins analysés une fois pour toutes ; une icône mal écrite n'apparaît pas (et AUTO-22 échoue).
    static let elements: [String: [Element]] = Dictionary(uniqueKeysWithValues: all.compactMap { glyph in
        parse(glyph.art).map { (glyph.id, $0) }
    })

    // MARK: Analyse

    private static func tokens(_ text: String) -> [String] {
        var result: [String] = [], current = ""
        func flush() { if !current.isEmpty { result.append(current); current = "" } }
        for ch in text {
            if ch.isLetter { flush(); result.append(String(ch)) }
            else if ch == " " || ch == "," || ch == "\n" || ch == "\t" { flush() }
            else if ch == "-" { flush(); current = "-" }
            else { current.append(ch) }
        }
        flush()
        return result
    }

    /// Chemin : M L H V C Q Z absolus ; nil si une commande ou un nombre est invalide.
    static func commands(_ d: String) -> [Command]? {
        let t = tokens(d)
        var i = 0, out: [Command] = []
        var x = 0.0, y = 0.0, sx = 0.0, sy = 0.0
        var command: String? = nil
        func number() -> Double? {
            guard i < t.count, let v = Double(t[i]) else { return nil }
            i += 1
            return v
        }
        while i < t.count {
            if let first = t[i].first, first.isLetter { command = t[i]; i += 1 }
            guard let c = command else { return nil }
            switch c {
            case "M":
                guard let a = number(), let b = number() else { return nil }
                out.append(.move(a, b)); x = a; y = b; sx = a; sy = b
                command = "L"                     // couples suivants : lignes
            case "L":
                guard let a = number(), let b = number() else { return nil }
                out.append(.line(a, b)); x = a; y = b
            case "H":
                guard let a = number() else { return nil }
                out.append(.line(a, y)); x = a
            case "V":
                guard let b = number() else { return nil }
                out.append(.line(x, b)); y = b
            case "C":
                guard let a = number(), let b = number(), let c1 = number(), let d1 = number(),
                      let e = number(), let f = number() else { return nil }
                out.append(.cubic(a, b, c1, d1, e, f)); x = e; y = f
            case "Q":
                guard let a = number(), let b = number(), let e = number(), let f = number() else { return nil }
                out.append(.quad(a, b, e, f)); x = e; y = f
            case "Z":
                out.append(.close); x = sx; y = sy
                command = nil
            default:
                return nil
            }
        }
        return out.isEmpty ? nil : out
    }

    static func parse(_ art: String) -> [Element]? {
        var result: [Element] = []
        for raw in art.split(separator: ";") {
            var text = raw.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { continue }
            let clear = text.hasPrefix("X")
            if clear { text = String(text.dropFirst()).trimmingCharacters(in: .whitespaces) }
            guard let kind = text.first else { return nil }
            let rest = String(text.dropFirst()).trimmingCharacters(in: .whitespaces)
            let numbers = rest.split(whereSeparator: { $0 == " " || $0 == "," }).map { Double($0) }
            func values(_ counts: [Int]) -> [Double]? {
                guard counts.contains(numbers.count), numbers.allSatisfy({ $0 != nil }) else { return nil }
                return numbers.compactMap { $0 }
            }
            switch kind {
            case "F", "E":
                guard let cmds = commands(rest) else { return nil }
                result.append(.init(figure: .path(cmds, evenOdd: kind == "E"), stroke: nil, clear: clear))
            case "S":
                guard let space = rest.firstIndex(where: { $0.isLetter }),
                      let width = Double(rest[..<space].trimmingCharacters(in: .whitespaces)), width > 0,
                      let cmds = commands(String(rest[space...])) else { return nil }
                result.append(.init(figure: .path(cmds, evenOdd: false), stroke: width, clear: clear))
            case "C":
                guard let v = values([3]) else { return nil }
                result.append(.init(figure: .circle(v[0], v[1], v[2]), stroke: nil, clear: clear))
            case "O":
                guard let v = values([4]) else { return nil }
                result.append(.init(figure: .circle(v[1], v[2], v[3]), stroke: v[0], clear: clear))
            case "R":
                guard let v = values([4, 5]) else { return nil }
                result.append(.init(figure: .rect(v[0], v[1], v[2], v[3], v.count > 4 ? v[4] : 0), stroke: nil, clear: clear))
            case "B":
                guard let v = values([5, 6]) else { return nil }
                result.append(.init(figure: .rect(v[1], v[2], v[3], v[4], v.count > 5 ? v[5] : 0), stroke: v[0], clear: clear))
            case "L":
                guard let v = values([4, 5]) else { return nil }
                result.append(.init(figure: .ellipse(v[0], v[1], v[2], v[3], v.count > 4 ? v[4] : 0), stroke: nil, clear: clear))
            case "K":
                guard let v = values([5, 6]) else { return nil }
                result.append(.init(figure: .ellipse(v[1], v[2], v[3], v[4], v.count > 5 ? v[5] : 0), stroke: v[0], clear: clear))
            default:
                return nil
            }
        }
        return result.isEmpty ? nil : result
    }

    /// Emprise réelle de ce qui est dessiné (les éléments « X » n'effacent qu'à l'intérieur) : courbes
    /// échantillonnées, ellipses tournées exactes, demi-épaisseur des traits. Sert à centrer et à mettre
    /// toutes les icônes à la même taille (`GlyphFit`).
    static func visualBounds(_ elements: [Element]) -> (minX: Double, minY: Double, maxX: Double, maxY: Double)? {
        var minX = Double.infinity, minY = Double.infinity, maxX = -Double.infinity, maxY = -Double.infinity
        func add(_ x: Double, _ y: Double, _ padX: Double, _ padY: Double) {
            minX = min(minX, x - padX); minY = min(minY, y - padY); maxX = max(maxX, x + padX); maxY = max(maxY, y + padY)
        }
        for element in elements where !element.clear {
            let half = (element.stroke ?? 0) / 2
            switch element.figure {
            case .path(let commands, _):
                var current = (x: 0.0, y: 0.0), start = (x: 0.0, y: 0.0)
                for command in commands {
                    switch command {
                    case .move(let x, let y):
                        current = (x, y); start = current; add(x, y, half, half)
                    case .line(let x, let y):
                        current = (x, y); add(x, y, half, half)
                    case .quad(let cx, let cy, let x, let y):
                        for k in 1...16 {
                            let t = Double(k) / 16, u = 1 - t
                            add(u * u * current.x + 2 * u * t * cx + t * t * x,
                                u * u * current.y + 2 * u * t * cy + t * t * y, half, half)
                        }
                        current = (x, y)
                    case .cubic(let ax, let ay, let bx, let by, let x, let y):
                        for k in 1...24 {
                            let t = Double(k) / 24, u = 1 - t
                            add(u * u * u * current.x + 3 * u * u * t * ax + 3 * u * t * t * bx + t * t * t * x,
                                u * u * u * current.y + 3 * u * u * t * ay + 3 * u * t * t * by + t * t * t * y, half, half)
                        }
                        current = (x, y)
                    case .close:
                        current = start
                    }
                }
            case .circle(let cx, let cy, let r):
                add(cx, cy, r + half, r + half)
            case .rect(let x, let y, let w, let h, _):
                add(x, y, half, half); add(x + w, y + h, half, half)
            case .ellipse(let cx, let cy, let rx, let ry, let degrees):
                let a = degrees * Double.pi / 180
                let ex = ((rx * cos(a)) * (rx * cos(a)) + (ry * sin(a)) * (ry * sin(a))).squareRoot()
                let ey = ((rx * sin(a)) * (rx * sin(a)) + (ry * cos(a)) * (ry * cos(a))).squareRoot()
                add(cx, cy, ex + half, ey + half)
            }
        }
        guard minX.isFinite, maxX > minX, maxY > minY else { return nil }
        return (minX, minY, maxX, maxY)
    }

    /// Emprises réelles, calculées une fois.
    static let bounds: [String: (minX: Double, minY: Double, maxX: Double, maxY: Double)] = elements.compactMapValues(visualBounds)

    /// Emprise prudente (points de contrôle, demi-épaisseur du trait, plus grand rayon d'une ellipse).
    static func extent(_ elements: [Element]) -> (minX: Double, minY: Double, maxX: Double, maxY: Double) {
        var minX = Double.infinity, minY = Double.infinity, maxX = -Double.infinity, maxY = -Double.infinity
        func add(_ x: Double, _ y: Double, _ pad: Double) {
            minX = min(minX, x - pad); minY = min(minY, y - pad); maxX = max(maxX, x + pad); maxY = max(maxY, y + pad)
        }
        for element in elements {
            let half = (element.stroke ?? 0) / 2
            switch element.figure {
            case .path(let cmds, _):
                for c in cmds {
                    switch c {
                    case .move(let x, let y), .line(let x, let y): add(x, y, half)
                    case .quad(let a, let b, let x, let y): add(a, b, half); add(x, y, half)
                    case .cubic(let a, let b, let c1, let d1, let x, let y): add(a, b, half); add(c1, d1, half); add(x, y, half)
                    case .close: break
                    }
                }
            case .circle(let cx, let cy, let r): add(cx, cy, r + half)
            case .rect(let x, let y, let w, let h, _): add(x, y, half); add(x + w, y + h, half)
            case .ellipse(let cx, let cy, let rx, let ry, _): add(cx, cy, max(rx, ry) + half)
            }
        }
        return (minX, minY, maxX, maxY)
    }
}
