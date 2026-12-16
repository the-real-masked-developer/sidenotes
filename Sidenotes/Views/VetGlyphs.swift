import SwiftUI
import UIKit

/// Icônes de dossier : symboles Apple, plus des pictogrammes maison (médecine vétérinaire) dessinés en
/// monochrome, dans le même style plein. Nom « vet.xxx » pour les pictogrammes maison.
enum FolderSymbols {
    struct Group: Identifiable {
        let id: String
        let names: [String]
    }

    static let groups: [Group] = [
        Group(id: "Études", names: ["book.closed.fill", "books.vertical.fill", "graduationcap.fill", "text.book.closed.fill",
                                     "character.book.closed.fill", "pencil.and.ruler.fill", "lightbulb.fill", "star.fill",
                                     "calendar", "clock.fill", "flag.fill", "bolt.fill"]),
        Group(id: "Médecine vétérinaire", names: ["pawprint.fill", "dog.fill", "cat.fill", "vet.horse", "vet.cow", "vet.goat",
                                                   "hare.fill", "bird.fill", "fish.fill", "tortoise.fill", "lizard.fill", "ladybug.fill",
                                                   "vet.bacteria", "vet.virus", "heart.fill", "brain.head.profile", "lungs.fill",
                                                   "stethoscope", "testtube.2", "flask.fill", "syringe.fill", "pills.fill",
                                                   "cross.vial.fill", "bandage.fill", "medical.thermometer.fill", "waveform.path.ecg",
                                                   "drop.fill", "eye.fill", "ear.fill", "allergens", "vet.labcoat",
                                                   "list.clipboard.fill", "vet.ultrasound", "vet.xray", "cross.case.fill",
                                                   "staroflife.fill", "leaf.fill", "carrot.fill", "scalemass.fill"]),
        Group(id: "Sciences et autres", names: ["function", "sum", "x.squareroot", "percent", "atom", "globe.europe.africa.fill",
                                                 "map.fill", "building.columns.fill", "briefcase.fill", "chart.bar.fill",
                                                 "chart.line.uptrend.xyaxis", "eurosign.circle.fill", "cpu.fill", "desktopcomputer",
                                                 "chevron.left.forwardslash.chevron.right", "paintpalette.fill", "music.note",
                                                 "theatermasks.fill", "camera.fill", "quote.bubble.fill", "person.2.fill",
                                                 "gearshape.fill"]),
        // Collection Horizons 2026 : matières et passions (symboles Apple présents depuis iOS 16).
        Group(id: "Matières et passions", names: ["microbe.fill", "fossil.shell.fill", "mountain.2.fill", "sun.max.fill",
                                                   "moon.stars.fill", "flame.fill", "snowflake", "paperplane.fill",
                                                   "puzzlepiece.fill", "binoculars.fill", "sparkles", "wand.and.stars",
                                                   "hammer.fill", "wrench.and.screwdriver.fill", "ruler.fill", "cube.fill",
                                                   "chart.pie.fill", "doc.text.fill", "newspaper.fill", "archivebox.fill",
                                                   "checklist", "hourglass", "target", "trophy.fill",
                                                   "film.fill", "gamecontroller.fill", "headphones", "guitars.fill",
                                                   "airplane", "cup.and.saucer.fill", "fork.knife", "dumbbell.fill",
                                                   "figure.mind.and.body", "bubble.left.and.bubble.right.fill",
                                                   "character.bubble.fill", "laptopcomputer"]),
    ] + ScienceGlyphs.groups.map { Group(id: $0.name, names: $0.ids) }   // 50 pictogrammes « sci. » (Horizons 2026)

    /// Proportions (largeur / hauteur) d'un symbole Apple, mesurées une fois.
    @MainActor private static var aspects: [String: Double] = [:]
    @MainActor static func aspect(_ name: String) -> Double {
        if let known = aspects[name] { return known }
        let size = UIImage(systemName: name)?.size ?? CGSize(width: 1, height: 1)
        let value = size.width > 0 && size.height > 0 ? Double(size.width / size.height) : 1
        aspects[name] = value
        return value
    }

    /// Décalage optique (fraction du cadre), mesuré une fois sur un petit rendu en niveaux de gris.
    @MainActor private static var shifts: [String: (dx: Double, dy: Double)] = [:]
    @MainActor static func opticalShift(_ name: String) -> (dx: Double, dy: Double) {
        if let known = shifts[name] { return known }
        let value = GlyphMass.center(name).map { GlyphFit.opticalOffset(massX: $0.x, massY: $0.y) } ?? (0, 0)
        shifts[name] = value
        return value
    }

    static var all: [String] { groups.flatMap(\.names) }
}

/// Affiche une icône de dossier (symbole Apple ou pictogramme maison).
/// Toutes les icônes ont le même encombrement (`GlyphFit`) et un centrage optique (sur leur masse).
struct FolderGlyph: View {
    let name: String
    var body: some View {
        GeometryReader { g in
            let side = min(g.size.width, g.size.height)
            let shift = FolderSymbols.opticalShift(name)
            core(side: side)
                .frame(width: side, height: side)
                .offset(x: side * CGFloat(shift.dx), y: side * CGFloat(shift.dy))
                .position(x: g.size.width / 2, y: g.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    @ViewBuilder private func core(side: CGFloat) -> some View {
        if name.hasPrefix("vet.") {
            VetGlyph(name: name)
        } else if name.hasPrefix("sci.") {
            ScienceGlyph(name: name)
        } else {
            // Symbole Apple : même encombrement que les pictogrammes maison, selon ses proportions
            // (un symbole carré ne remplit plus tout le cadre, un symbole allongé n'y paraît plus petit).
            let box = GlyphFit.box(aspect: FolderSymbols.aspect(name))
            Image(systemName: name)
                .resizable()
                .scaledToFit()
                .frame(width: side * CGFloat(box.width), height: side * CGFloat(box.height))
        }
    }
}

/// Pictogrammes maison, pleins, dessinés à partir de formes simples (nets à toutes les tailles).
/// Chaque partie est peinte à part (aucun trou là où deux parties se chevauchent : couleur uniforme) ;
/// seuls les trous voulus sont évidés. Taille et centrage communs à toutes les icônes (`GlyphFit`).
struct VetGlyph: View {
    let name: String

    var body: some View {
        Canvas { ctx, size in
            let pieces = VetGlyphArt.pieces(name)
            guard let bounds = VetGlyphArt.bounds(pieces) else { return }
            let side = min(size.width, size.height)
            let fit = GlyphFit.placement(minX: Double(bounds.minX), minY: Double(bounds.minY),
                                         maxX: Double(bounds.maxX), maxY: Double(bounds.maxY), side: Double(side))
            let transform = CGAffineTransform(a: CGFloat(fit.scale), b: 0, c: 0, d: CGFloat(fit.scale),
                                              tx: (size.width - side) / 2 + CGFloat(fit.dx),
                                              ty: (size.height - side) / 2 + CGFloat(fit.dy))
            for piece in pieces {
                switch piece {
                case .fill(let path, let evenOdd):
                    ctx.blendMode = .normal
                    ctx.fill(path.applying(transform), with: .foreground, style: FillStyle(eoFill: evenOdd))
                case .erase(let path):
                    ctx.blendMode = .destinationOut
                    ctx.fill(path.applying(transform), with: .color(.black))
                }
            }
        }
    }
}

/// Dessins des pictogrammes maison dans un carré unité (0…1), partie par partie.
enum VetGlyphArt {
    enum Piece {
        /// Partie pleine ; pair-impair seulement pour une forme évidée par construction (cadre).
        case fill(Path, evenOdd: Bool)
        /// Trou voulu (taches, yeux, col), appliqué après les parties pleines.
        case erase(Path)
    }

    /// Emprise réelle des parties pleines.
    static func bounds(_ pieces: [Piece]) -> CGRect? {
        var box = CGRect.null
        for case .fill(let path, _) in pieces { box = box.union(path.boundingRect) }
        return box.isNull || box.width <= 0 || box.height <= 0 ? nil : box
    }

    static func pieces(_ name: String) -> [Piece] {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
        func stroke(_ p: Path, _ w: CGFloat) -> Path {
            p.strokedPath(StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
        }
        func ellipse(_ r: CGRect) -> Path { Path(ellipseIn: r) }
        var pieces: [Piece] = []
        func fill(_ p: Path, evenOdd: Bool = false) { pieces.append(.fill(p, evenOdd: evenOdd)) }
        func erase(_ p: Path) { pieces.append(.erase(p)) }

        switch name {
        case "vet.virus":
            fill(ellipse(rect(0.27, 0.27, 0.46, 0.46)))
            for k in 0..<8 {
                let a = Double(k) * .pi / 4
                let c = CGFloat(cos(a)), d = CGFloat(sin(a))
                var spike = Path()
                spike.move(to: pt(0.5 + c * 0.2, 0.5 + d * 0.2))
                spike.addLine(to: pt(0.5 + c * 0.37, 0.5 + d * 0.37))
                fill(stroke(spike, 0.05))
                fill(ellipse(rect(0.5 + c * 0.41 - 0.055, 0.5 + d * 0.41 - 0.055, 0.11, 0.11)))
            }
            var holes = Path()                          // petites taches (évidées)
            for (x, y) in [(0.42, 0.42), (0.58, 0.46), (0.47, 0.6)] as [(CGFloat, CGFloat)] {
                holes.addEllipse(in: rect(x - 0.04, y - 0.04, 0.08, 0.08))
            }
            erase(holes)
        case "vet.bacteria":
            let rod = Path(roundedRect: rect(0.18, 0.38, 0.5, 0.24), cornerRadius: 0.12)
                .applying(CGAffineTransform(translationX: -0.43, y: -0.5)
                    .concatenating(CGAffineTransform(rotationAngle: -0.45))
                    .concatenating(CGAffineTransform(translationX: 0.43, y: 0.5)))
            fill(rod)
            for k in 0..<3 {
                var f = Path()
                let y0 = 0.36 + CGFloat(k) * 0.08
                f.move(to: pt(0.62, y0))
                f.addCurve(to: pt(0.92, y0 + 0.06), control1: pt(0.72, y0 - 0.08), control2: pt(0.8, y0 + 0.16))
                fill(stroke(f, 0.035))
            }
        case "vet.cow":
            fill(ellipse(rect(0.3, 0.24, 0.4, 0.5)))                     // tête
            fill(ellipse(rect(0.27, 0.58, 0.46, 0.32)))                   // museau
            fill(ellipse(rect(0.06, 0.3, 0.27, 0.13)))                    // oreilles
            fill(ellipse(rect(0.67, 0.3, 0.27, 0.13)))
            var horns = Path()
            horns.move(to: pt(0.37, 0.3)); horns.addQuadCurve(to: pt(0.2, 0.1), control: pt(0.22, 0.28))
            horns.move(to: pt(0.63, 0.3)); horns.addQuadCurve(to: pt(0.8, 0.1), control: pt(0.78, 0.28))
            fill(stroke(horns, 0.07))
            var holes = Path()
            holes.addEllipse(in: rect(0.38, 0.42, 0.06, 0.06)); holes.addEllipse(in: rect(0.56, 0.42, 0.06, 0.06))
            holes.addEllipse(in: rect(0.38, 0.72, 0.07, 0.06)); holes.addEllipse(in: rect(0.55, 0.72, 0.07, 0.06))
            erase(holes)
        case "vet.goat":
            var face = Path()
            face.move(to: pt(0.34, 0.3))
            face.addQuadCurve(to: pt(0.66, 0.3), control: pt(0.5, 0.2))
            face.addLine(to: pt(0.6, 0.72))
            face.addQuadCurve(to: pt(0.4, 0.72), control: pt(0.5, 0.84))
            face.closeSubpath()
            fill(face)
            var beard = Path()
            beard.move(to: pt(0.44, 0.76)); beard.addLine(to: pt(0.56, 0.76)); beard.addLine(to: pt(0.5, 0.96))
            beard.closeSubpath()
            fill(beard)
            fill(ellipse(rect(0.08, 0.34, 0.28, 0.11)))                   // oreilles
            fill(ellipse(rect(0.64, 0.34, 0.28, 0.11)))
            var horns = Path()
            horns.move(to: pt(0.42, 0.27)); horns.addQuadCurve(to: pt(0.26, 0.04), control: pt(0.3, 0.22))
            horns.move(to: pt(0.58, 0.27)); horns.addQuadCurve(to: pt(0.74, 0.04), control: pt(0.7, 0.22))
            fill(stroke(horns, 0.07))
            var holes = Path()
            holes.addEllipse(in: rect(0.4, 0.42, 0.06, 0.05)); holes.addEllipse(in: rect(0.54, 0.42, 0.06, 0.05))
            erase(holes)
        case "vet.horse":
            var p = Path()
            p.move(to: pt(0.3, 0.96))
            p.addLine(to: pt(0.3, 0.6))
            p.addQuadCurve(to: pt(0.4, 0.2), control: pt(0.28, 0.32))
            p.addLine(to: pt(0.42, 0.05))                                // oreille
            p.addLine(to: pt(0.5, 0.17))
            p.addQuadCurve(to: pt(0.82, 0.5), control: pt(0.68, 0.22))
            p.addQuadCurve(to: pt(0.8, 0.7), control: pt(0.92, 0.64))     // museau
            p.addQuadCurve(to: pt(0.6, 0.62), control: pt(0.7, 0.72))
            p.addQuadCurve(to: pt(0.62, 0.96), control: pt(0.54, 0.78))
            p.closeSubpath()
            fill(p)
            var mane = Path()
            mane.move(to: pt(0.36, 0.24)); mane.addQuadCurve(to: pt(0.22, 0.74), control: pt(0.2, 0.42))
            fill(stroke(mane, 0.07))
            erase(ellipse(rect(0.53, 0.32, 0.06, 0.06)))                // œil
        case "vet.labcoat":
            var p = Path()
            p.move(to: pt(0.36, 0.12))
            p.addLine(to: pt(0.64, 0.12))
            p.addLine(to: pt(0.86, 0.28))
            p.addLine(to: pt(0.9, 0.74))
            p.addLine(to: pt(0.78, 0.76))
            p.addLine(to: pt(0.74, 0.44))
            p.addLine(to: pt(0.72, 0.92))
            p.addLine(to: pt(0.28, 0.92))
            p.addLine(to: pt(0.26, 0.44))
            p.addLine(to: pt(0.22, 0.76))
            p.addLine(to: pt(0.1, 0.74))
            p.addLine(to: pt(0.14, 0.28))
            p.closeSubpath()
            fill(p)
            var holes = Path()
            holes.move(to: pt(0.42, 0.12)); holes.addLine(to: pt(0.58, 0.12)); holes.addLine(to: pt(0.5, 0.42))
            holes.closeSubpath()                                          // col en V
            holes.addRect(rect(0.49, 0.42, 0.02, 0.5))                    // fermeture
            holes.addRect(rect(0.33, 0.62, 0.11, 0.025))                  // poches
            holes.addRect(rect(0.56, 0.62, 0.11, 0.025))
            erase(holes)
        case "vet.xray":
            var frame = Path(roundedRect: rect(0.12, 0.08, 0.76, 0.84), cornerRadius: 0.08)
            frame.addRoundedRect(in: rect(0.18, 0.14, 0.64, 0.72), cornerSize: CGSize(width: 0.04, height: 0.04))
            fill(frame, evenOdd: true)                                    // cadre évidé
            var spine = Path()
            spine.move(to: pt(0.5, 0.2)); spine.addLine(to: pt(0.5, 0.8))
            fill(stroke(spine, 0.05))
            for k in 0..<4 {
                let y = 0.3 + CGFloat(k) * 0.12
                var rib = Path()
                rib.move(to: pt(0.5, y)); rib.addQuadCurve(to: pt(0.27, y + 0.1), control: pt(0.3, y - 0.03))
                rib.move(to: pt(0.5, y)); rib.addQuadCurve(to: pt(0.73, y + 0.1), control: pt(0.7, y - 0.03))
                fill(stroke(rib, 0.035))
            }
        case "vet.ultrasound":
            fill(Path(roundedRect: rect(0.41, 0.28, 0.18, 0.38), cornerRadius: 0.06))   // poignée
            var head = Path()
            head.move(to: pt(0.36, 0.62)); head.addLine(to: pt(0.64, 0.62)); head.addLine(to: pt(0.68, 0.74))
            head.addQuadCurve(to: pt(0.32, 0.74), control: pt(0.5, 0.8))
            head.closeSubpath()
            fill(head)
            var cable = Path()
            cable.move(to: pt(0.5, 0.3)); cable.addQuadCurve(to: pt(0.74, 0.06), control: pt(0.52, 0.06))
            fill(stroke(cable, 0.04))
            for (k, r) in ([0.1, 0.16] as [CGFloat]).enumerated() {
                var wave = Path()
                wave.addArc(center: pt(0.5, 0.74), radius: r + 0.02 * CGFloat(k),
                            startAngle: .degrees(55), endAngle: .degrees(125), clockwise: false)
                fill(stroke(wave, 0.035))
            }
        default:
            break
        }
        return pieces
    }
}

/// Centre de masse de l'encre d'une icône, telle qu'affichée (même encombrement et même centrage sur
/// l'emprise), dans un carré de 48 px : fond blanc, encre noire, trous en blanc.
@MainActor
enum GlyphMass {
    static let side = 48

    static func center(_ name: String) -> (x: Double, y: Double)? {
        let n = side
        guard let context = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return nil }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: n, height: n))
        // Repère UIKit (origine en haut à gauche) : la ligne 0 de la mémoire est le haut de l'icône.
        context.translateBy(x: 0, y: CGFloat(n))
        context.scaleBy(x: 1, y: -1)
        let s = CGFloat(n)
        if name.hasPrefix("sci.") {
            guard let elements = ScienceGlyphs.elements[name], let b = ScienceGlyphs.bounds[name] else { return nil }
            let fit = GlyphFit.placement(minX: b.minX, minY: b.minY, maxX: b.maxX, maxY: b.maxY, side: Double(n))
            context.translateBy(x: CGFloat(fit.dx), y: CGFloat(fit.dy))
            context.scaleBy(x: CGFloat(fit.scale), y: CGFloat(fit.scale))
            for element in elements {
                let gray: CGFloat = element.clear ? 1 : 0
                context.addPath(ScienceGlyph.path(element.figure).cgPath)
                if let width = element.stroke {
                    context.setStrokeColor(gray: gray, alpha: 1)
                    context.setLineWidth(CGFloat(width))
                    context.setLineCap(.round)
                    context.setLineJoin(.round)
                    context.strokePath()
                } else {
                    var evenOdd = false
                    if case .path(_, let eo) = element.figure { evenOdd = eo }
                    context.setFillColor(gray: gray, alpha: 1)
                    context.fillPath(using: evenOdd ? .evenOdd : .winding)
                }
            }
        } else if name.hasPrefix("vet.") {
            let pieces = VetGlyphArt.pieces(name)
            guard let b = VetGlyphArt.bounds(pieces) else { return nil }
            let fit = GlyphFit.placement(minX: Double(b.minX), minY: Double(b.minY), maxX: Double(b.maxX),
                                         maxY: Double(b.maxY), side: Double(n))
            context.translateBy(x: CGFloat(fit.dx), y: CGFloat(fit.dy))
            context.scaleBy(x: CGFloat(fit.scale), y: CGFloat(fit.scale))
            for piece in pieces {
                switch piece {
                case .fill(let path, let evenOdd):
                    context.setFillColor(gray: 0, alpha: 1)
                    context.addPath(path.cgPath)
                    context.fillPath(using: evenOdd ? .evenOdd : .winding)
                case .erase(let path):
                    context.setFillColor(gray: 1, alpha: 1)
                    context.addPath(path.cgPath)
                    context.fillPath()
                }
            }
        } else {
            guard let image = UIImage(systemName: name)?.withTintColor(.black, renderingMode: .alwaysOriginal)
            else { return nil }
            let box = GlyphFit.box(aspect: FolderSymbols.aspect(name))
            let w = s * CGFloat(box.width), h = s * CGFloat(box.height)
            UIGraphicsPushContext(context)
            image.draw(in: CGRect(x: (s - w) / 2, y: (s - h) / 2, width: w, height: h))
            UIGraphicsPopContext()
        }
        guard let data = context.data else { return nil }
        let pixels = data.bindMemory(to: UInt8.self, capacity: n * n)
        var total = 0.0, sumX = 0.0, sumY = 0.0
        for y in 0..<n {
            for x in 0..<n {
                let ink = Double(255 - Int(pixels[y * n + x])) / 255
                guard ink > 0 else { continue }
                total += ink
                sumX += ink * (Double(x) + 0.5)
                sumY += ink * (Double(y) + 0.5)
            }
        }
        guard total > 1 else { return nil }
        return (sumX / total / Double(n), sumY / total / Double(n))
    }
}

