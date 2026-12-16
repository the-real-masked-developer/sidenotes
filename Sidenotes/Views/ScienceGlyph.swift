import SwiftUI

/// Pictogramme « Sciences » (monochrome, couleur de premier plan), dessiné depuis `ScienceGlyphs`.
/// Les éléments « X » effacent ce qui est déjà dessiné (trous), comme sur la planche HTML.
struct ScienceGlyph: View {
    let name: String

    var body: some View {
        Canvas { context, size in
            guard let elements = ScienceGlyphs.elements[name] else { return }
            // Même encombrement que les autres icônes, centré sur le dessin réel (pas sur la grille 24 × 24).
            let side = min(size.width, size.height)
            let box = ScienceGlyphs.bounds[name] ?? (0, 0, 24, 24)
            let fit = GlyphFit.placement(minX: box.minX, minY: box.minY, maxX: box.maxX, maxY: box.maxY, side: Double(side))
            context.translateBy(x: (size.width - side) / 2 + CGFloat(fit.dx), y: (size.height - side) / 2 + CGFloat(fit.dy))
            context.scaleBy(x: CGFloat(fit.scale), y: CGFloat(fit.scale))
            for element in elements {
                let path = Self.path(element.figure)
                context.blendMode = element.clear ? .destinationOut : .normal
                let shading: GraphicsContext.Shading = element.clear ? .color(.black) : .foreground
                if let width = element.stroke {
                    context.stroke(path, with: shading, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                } else {
                    var evenOdd = false
                    if case .path(_, let eo) = element.figure { evenOdd = eo }
                    context.fill(path, with: shading, style: FillStyle(eoFill: evenOdd))
                }
            }
        }
        .accessibilityLabel(ScienceGlyphs.names[name] ?? "")
    }

    static func path(_ figure: ScienceGlyphs.Figure) -> Path {
        switch figure {
        case .path(let commands, _):
            var p = Path()
            for command in commands {
                switch command {
                case .move(let x, let y): p.move(to: CGPoint(x: x, y: y))
                case .line(let x, let y): p.addLine(to: CGPoint(x: x, y: y))
                case .quad(let cx, let cy, let x, let y):
                    p.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: cx, y: cy))
                case .cubic(let ax, let ay, let bx, let by, let x, let y):
                    p.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: ax, y: ay), control2: CGPoint(x: bx, y: by))
                case .close: p.closeSubpath()
                }
            }
            return p
        case .circle(let cx, let cy, let r):
            return Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r))
        case .rect(let x, let y, let w, let h, let r):
            return Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
        case .ellipse(let cx, let cy, let rx, let ry, let degrees):
            return Path(ellipseIn: CGRect(x: -rx, y: -ry, width: 2 * rx, height: 2 * ry))
                .applying(CGAffineTransform(translationX: cx, y: cy).rotated(by: degrees * .pi / 180))
        }
    }
}
