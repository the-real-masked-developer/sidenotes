import SwiftUI

// Collection Horizons 2026 (validée le 09/12/2026) : fonds de couverture, formes d'étiquette et formes de dossier.
// Maquette de référence : docs/design/proposals/collection-2026.html (mêmes coordonnées, page A4 595 × 842 pt).
// Tout est vectoriel (formes SwiftUI) : la couverture reste nette en PDF à tous les zooms.

/// Fond d'un style Horizons, dessiné dans le repère de la page (595 × 842).
struct HorizonsCoverBackground: View {
    let style: CoverStyle
    let hex: String

    private var color: Color { Color(hex: hex) }
    private func tone(_ toward: String, _ t: Double) -> Color { Color(hex: HexColor.mix(hex, toward, t)) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            switch style {
            case .aurora: aurora
            case .bauhaus: bauhaus
            case .topo: topo
            case .arch: arch
            case .wave: wave
            default: riso
            }
        }
        .frame(width: PageMetrics.width, height: PageMetrics.minHeight)
        .clipped()
    }

    /// Halo de la couleur en haut à droite, halo voisin (teinte +40°) à gauche, sur la couleur assombrie.
    private var aurora: some View {
        let glow1 = Color(hex: HexColor.mix(hex, "#FFFFFF", 0.15))
        let glow2 = Color(hex: HexColor.mix(HexColor.hueShift(hex, degrees: 40), "#FFFFFF", 0.25))
        return ZStack {
            tone("#000000", 0.35)
            RadialGradient(colors: [glow1, glow1.opacity(0)], center: UnitPoint(x: 476 / 595, y: 135 / 842),
                           startRadius: 0, endRadius: 506)
            RadialGradient(colors: [glow2.opacity(0.9), glow2.opacity(0)], center: UnitPoint(x: 60 / 595, y: 354 / 842),
                           startRadius: 0, endRadius: 357)
        }
    }

    private var bauhaus: some View {
        ZStack(alignment: .topLeading) {
            Color(hex: Collection2026.paper)
            Circle().fill(color).frame(width: 356, height: 356).position(x: 404, y: 253)
            Rectangle().fill(tone("#000000", 0.35)).frame(width: 214, height: 84).position(x: 107, y: 143)
            UnevenRoundedRectangle(topLeadingRadius: 95, topTrailingRadius: 95, style: .circular)
                .fill(tone("#FFFFFF", 0.45)).frame(width: 190, height: 95).position(x: 150, y: 422.5)
            Circle().fill(Color(hex: Collection2026.paperInk)).frame(width: 42, height: 42).position(x: 512, y: 472)
            Rectangle().fill(color).frame(width: 80, height: 3).position(x: 96, y: 607.5)
        }
    }

    private var topo: some View {
        ZStack(alignment: .topLeading) {
            color
            CoverContours()
                .stroke(Collection2026.contourIsLight(hex) ? Color.white.opacity(0.22) : Color.black.opacity(0.16), lineWidth: 1.4)
        }
    }

    private var arch: some View {
        ZStack(alignment: .topLeading) {
            Color(hex: Collection2026.paper)
            UnevenRoundedRectangle(topLeadingRadius: 190.5, topTrailingRadius: 190.5, style: .circular)
                .fill(color).frame(width: 381, height: 421).position(x: 297.5, y: 294.5)
            Circle().fill(tone("#FFFFFF", 0.55)).frame(width: 130, height: 130).position(x: 297.5, y: 320)
            Rectangle().fill(tone("#000000", 0.25)).frame(width: 381, height: 67).position(x: 297.5, y: 471.5)
        }
    }

    private var wave: some View {
        let tones = Collection2026.waveTones(hex)
        return ZStack(alignment: .topLeading) {
            color
            CoverWave(baseline: 522, amplitude: 22, wavelength: 298, phase: 0).fill(Color(hex: tones[0]))
            CoverWave(baseline: 606, amplitude: 18, wavelength: 238, phase: 1.3).fill(Color(hex: tones[1]))
            CoverWave(baseline: 690, amplitude: 14, wavelength: 198, phase: 2.4).fill(Color(hex: tones[2]))
        }
    }

    private var riso: some View {
        ZStack(alignment: .topLeading) {
            Color(hex: Collection2026.risoPaper)
            RisoPrintBlock(color: color, ink: tone("#000000", 0.4).opacity(0.55))
                .position(x: RisoPrintBlock.bounds.midX, y: RisoPrintBlock.bounds.midY)
            Image(uiImage: PaperGrain.texture).resizable(resizingMode: .tile).opacity(0.5)
        }
    }
}

/// Courbes de niveau organiques (Topographie) : 9 anneaux principaux, 4 en bas à droite.
struct CoverContours: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        func ring(_ cx: Double, _ cy: Double, _ base: Double, _ k: Int) {
            for i in 0...96 {
                let t = Double(i) / 96 * 2 * .pi
                let r = Collection2026.contourRadius(base: base, ring: k, angle: t)
                let point = CGPoint(x: rect.minX + cx + r * cos(t), y: rect.minY + cy + r * sin(t))
                if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
            }
            p.closeSubpath()
        }
        for k in 0..<9 { ring(369, 286, 34 + Double(k) * 36, k) }
        for k in 0..<4 { ring(488, 700, 30 + Double(k) * 30, k + 3) }
        return p
    }
}

/// Une vague pleine jusqu'au bas de la page (Onde).
struct CoverWave: Shape {
    let baseline: Double
    let amplitude: Double
    let wavelength: Double
    let phase: Double

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        var x = 0.0
        let width = Double(rect.width)
        while x <= width {
            let y = Collection2026.waveY(x, baseline: baseline, amplitude: amplitude, wavelength: wavelength, phase: phase)
            p.addLine(to: CGPoint(x: rect.minX + x, y: rect.minY + y))
            x += 7
        }
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// Le bloc imprimé et sa trame partagent le même cadre. Le grain du papier reste indépendant.
struct RisoPrintBlock: View {
    static let bounds = CGRect(x: 48, y: 67, width: 499, height: 523)
    let color: Color
    let ink: Color

    var body: some View {
        ZStack {
            color
            CoverHalftone().fill(ink)
        }
        .frame(width: Self.bounds.width, height: Self.bounds.height)
        .clipped()
    }
}

/// Trame dans le repère local du bloc : mêmes centres, pas et rayons que la planche.
struct CoverHalftone: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let width = Double(rect.width), height = Double(rect.height)
        guard width > 0, height > 0 else { return p }
        var y = 7.0
        while y < height {
            let r = Collection2026.halftoneRadius(progress: y / height)
            var x = 7.0
            while x < width {
                p.addEllipse(in: CGRect(x: rect.minX + x - r, y: rect.minY + y - r, width: 2 * r, height: 2 * r))
                x += 14
            }
            y += 14
        }
        return p
    }
}

/// Ticket : coins arrondis et deux encoches en demi-cercle au milieu des côtés.
struct CoverTicketShape: Shape {
    var notch: CGFloat = 14
    var radius: CGFloat = 8

    func path(in r: CGRect) -> Path {
        let n = notch, rad = radius, my = r.midY, k = 0.5523 * notch
        var p = Path()
        p.move(to: CGPoint(x: r.minX + rad, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - rad, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + rad), control: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: my - n))
        p.addCurve(to: CGPoint(x: r.maxX - n, y: my), control1: CGPoint(x: r.maxX - k, y: my - n), control2: CGPoint(x: r.maxX - n, y: my - k))
        p.addCurve(to: CGPoint(x: r.maxX, y: my + n), control1: CGPoint(x: r.maxX - n, y: my + k), control2: CGPoint(x: r.maxX - k, y: my + n))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - rad))
        p.addQuadCurve(to: CGPoint(x: r.maxX - rad, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + rad, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - rad), control: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: my + n))
        p.addCurve(to: CGPoint(x: r.minX + n, y: my), control1: CGPoint(x: r.minX + k, y: my + n), control2: CGPoint(x: r.minX + n, y: my + k))
        p.addCurve(to: CGPoint(x: r.minX, y: my - n), control1: CGPoint(x: r.minX + n, y: my - k), control2: CGPoint(x: r.minX + k, y: my - n))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + rad))
        p.addQuadCurve(to: CGPoint(x: r.minX + rad, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        p.closeSubpath()
        return p
    }
}

/// Post-it : coin bas droit coupé en biais (le rabat est dessiné par `CoverFoldShape`).
struct CoverStickyShape: Shape {
    var fold: CGFloat = 34
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - fold))
        p.addLine(to: CGPoint(x: r.maxX - fold, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// Rabat du coin replié : triangle haut-gauche du carré du coin.
struct CoverFoldShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// Ligne horizontale centrée (pointillés du ticket).
struct CoverLineShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        return p
    }
}

// MARK: - Dossiers

/// Parties des formes de dossier, dessinées dans un repère 100 × 80 mis à l'échelle du cadre.
struct FolderPartShape: Shape {
    enum Part {
        case pochetteBody, pochetteFlap, pochetteSnap
        case tabsBack, tabsMiddle, tabsBody
        case binderBody, binderSpine, binderRings
        case pebble, pebbleShine
        case boxBody, boxLid, boxHandle
        case hangingRod, hangingBack, hangingFront, hangingTab
        case accordionBody, accordionPleats, accordionFlap, accordionButton
        case drawersCabinet, drawerTop, drawerBottom, drawerHandle
        case briefcaseHandle, briefcaseBody, briefcaseFlap, briefcaseClasp
        case elasticBody, elasticBands
        case journalBody, journalBand
    }
    let part: Part

    func path(in r: CGRect) -> Path {
        let sx = r.width / 100, sy = r.height / 80
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * sx, y: r.minY + y * sy) }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: r.minX + x * sx, y: r.minY + y * sy, width: w * sx, height: h * sy)
        }
        func rounded(_ rect: CGRect, _ radius: CGFloat, continuous: Bool = false) -> Path {
            Path(roundedRect: rect, cornerRadius: radius * min(sx, sy), style: continuous ? .continuous : .circular)
        }
        func shape(_ g: FolderGeometry.Rect, continuous: Bool = false) -> Path {
            rounded(box(CGFloat(g.x), CGFloat(g.y), CGFloat(g.w), CGFloat(g.h)), CGFloat(g.r), continuous: continuous)
        }
        // Toutes les formes remplissent exactement le cadre 100 × 80 (même encombrement).
        switch part {
        case .pochetteBody: return shape(FolderGeometry.pochetteBody)
        case .pochetteFlap:
            var p = Path()
            p.move(to: pt(0, 11.4))
            p.addQuadCurve(to: pt(10, 0), control: pt(0, 0))
            p.addLine(to: pt(90, 0))
            p.addQuadCurve(to: pt(100, 11.4), control: pt(100, 0))
            p.addLine(to: pt(56, 34.3))
            p.addQuadCurve(to: pt(44, 34.3), control: pt(50, CGFloat(FolderGeometry.pochetteFlapBottom)))
            p.closeSubpath()
            return p
        case .pochetteSnap:
            let g = FolderGeometry.pochetteSnap
            return Path(ellipseIn: box(CGFloat(g.x), CGFloat(g.y), CGFloat(g.w), CGFloat(g.h)))
        case .tabsBack: return shape(FolderGeometry.tabsBack)
        case .tabsMiddle: return shape(FolderGeometry.tabsMiddle)
        case .tabsBody: return shape(FolderGeometry.tabsBody)
        case .binderBody: return shape(FolderGeometry.binderBody)
        case .binderSpine:
            var p = Path()
            p.move(to: pt(6, 0))
            p.addLine(to: pt(18, 0))
            p.addLine(to: pt(18, 80))
            p.addLine(to: pt(6, 80))
            p.addQuadCurve(to: pt(0, 74), control: pt(0, 80))
            p.addLine(to: pt(0, 6))
            p.addQuadCurve(to: pt(6, 0), control: pt(0, 0))
            p.closeSubpath()
            return p
        case .binderRings:
            var p = Path()
            for y: CGFloat in [20, 40, 60] { p.addEllipse(in: box(5.5, y - 3.5, 7, 7)) }
            return p
        case .pebble: return shape(FolderGeometry.pebble, continuous: true)
        case .pebbleShine: return shape(FolderGeometry.pebbleShine, continuous: true)
        case .boxBody: return shape(FolderGeometry.boxBody)
        case .boxLid: return shape(FolderGeometry.boxLid)
        case .boxHandle: return shape(FolderGeometry.boxHandle)
        case .hangingRod: return shape(FolderGeometry.hangingRod)
        case .hangingBack: return shape(FolderGeometry.hangingBack)
        case .hangingFront: return shape(FolderGeometry.hangingFront)
        case .hangingTab: return shape(FolderGeometry.hangingTab)
        case .accordionBody: return shape(FolderGeometry.accordionBody)
        case .accordionPleats:
            var p = Path()
            for pleat in FolderGeometry.accordionPleats { p.addPath(shape(pleat)) }
            return p
        case .accordionFlap: return shape(FolderGeometry.accordionFlap)
        case .accordionButton: return shape(FolderGeometry.accordionButton)
        case .drawersCabinet: return shape(FolderGeometry.drawersCabinet)
        case .drawerTop: return shape(FolderGeometry.drawerTop)
        case .drawerBottom: return shape(FolderGeometry.drawerBottom)
        case .drawerHandle: return shape(FolderGeometry.drawerHandle)
        case .briefcaseHandle:
            // Anneau : à remplir en pair-impair (le trou de la poignée reste vide).
            var p = shape(FolderGeometry.briefcaseHandle)
            p.addPath(shape(FolderGeometry.briefcaseHandleHole))
            return p
        case .briefcaseBody: return shape(FolderGeometry.briefcaseBody)
        case .briefcaseFlap: return shape(FolderGeometry.briefcaseFlap)
        case .briefcaseClasp: return shape(FolderGeometry.briefcaseClasp)
        case .elasticBody: return shape(FolderGeometry.elasticBody)
        case .elasticBands:
            var p = Path()
            for band in FolderGeometry.elasticBands {
                guard let first = band.first else { continue }
                p.move(to: pt(CGFloat(first.x), CGFloat(first.y)))
                for point in band.dropFirst() { p.addLine(to: pt(CGFloat(point.x), CGFloat(point.y))) }
                p.closeSubpath()
            }
            return p
        case .journalBody: return shape(FolderGeometry.journalBody)
        case .journalBand: return shape(FolderGeometry.journalBand)
        }
    }
}

/// Dossier dessiné (formes Horizons) avec son icône : symbole Apple, pictogramme maison ou emoji.
struct FolderShapeIcon: View {
    let folder: LibraryFolder
    let style: String

    private var hex: String { folder.colorHex }
    private func tone(_ toward: String, _ t: Double) -> Color { Color(hex: HexColor.mix(hex, toward, t)) }
    private var fill: LinearGradient {
        LinearGradient(colors: [tone("#FFFFFF", 0.18), Color(hex: hex)], startPoint: .top, endPoint: .bottom)
    }
    private var glyphColor: Color {
        return Collection2026.folderGlyphIsDark(hex) ? tone("#000000", 0.62) : Color.white.opacity(0.95)
    }
    /// Centre et cadre de l'icône, dans le repère 100 × 80 (`FolderGeometry.glyph`).
    private var glyphPlacement: (x: CGFloat, y: CGFloat, size: CGFloat) {
        let place = FolderGeometry.glyph(style)
        return (CGFloat(place.x), CGFloat(place.y), CGFloat(place.size))
    }

    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width / 100, g.size.height / 80)
            let w = 100 * s, h = 80 * s
            let place = glyphPlacement
            ZStack(alignment: .topLeading) {
                ZStack(alignment: .topLeading) { parts }
                    .frame(width: w, height: h)
                    .shadow(color: .black.opacity(0.15), radius: 5, y: 3)
                glyph(size: place.size * s)
                    .position(x: place.x * s, y: place.y * s)
            }
            .frame(width: w, height: h)
            .position(x: g.size.width / 2, y: g.size.height / 2)
        }
    }

    @ViewBuilder private var parts: some View {
        switch style {
        case "classic":
            // Dossier historique (symbole Apple), dans le même cadre que les autres formes.
            let color = Color(hex: hex)
            Image(systemName: "folder.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(LinearGradient(colors: [color.opacity(0.95), color.opacity(0.75)],
                                                startPoint: .top, endPoint: .bottom))
        case "pochette":
            FolderPartShape(part: .pochetteBody).fill(fill)
            FolderPartShape(part: .pochetteFlap).fill(tone("#000000", 0.18))
            FolderPartShape(part: .pochetteSnap).fill(Color(hex: "#FBF9F4"))
        case "tabs":
            FolderPartShape(part: .tabsBack).fill(tone("#FFFFFF", 0.5))
            FolderPartShape(part: .tabsMiddle).fill(tone("#FFFFFF", 0.28))
            FolderPartShape(part: .tabsBody).fill(fill)
        case "binder":
            FolderPartShape(part: .binderBody).fill(fill)
            FolderPartShape(part: .binderSpine).fill(tone("#000000", 0.25))
            FolderPartShape(part: .binderRings).fill(Color(hex: "#FBF9F4"))
        case "pebble":
            FolderPartShape(part: .pebble).fill(fill)
            FolderPartShape(part: .pebbleShine).fill(Color.white.opacity(0.14))
        case "hanging":
            FolderPartShape(part: .hangingBack).fill(tone("#FFFFFF", 0.28))
            FolderPartShape(part: .hangingRod).fill(tone("#000000", 0.35))
            FolderPartShape(part: .hangingFront).fill(fill)
            FolderPartShape(part: .hangingTab).fill(Color(hex: "#FBF9F4").opacity(0.92))
        case "accordion":
            FolderPartShape(part: .accordionBody).fill(fill)
            FolderPartShape(part: .accordionPleats).fill(tone("#000000", 0.18))
            FolderPartShape(part: .accordionFlap).fill(tone("#000000", 0.18))
            FolderPartShape(part: .accordionButton).fill(Color(hex: "#FBF9F4"))
        case "drawers":
            FolderPartShape(part: .drawersCabinet).fill(tone("#000000", 0.25))
            FolderPartShape(part: .drawerTop).fill(fill)
            FolderPartShape(part: .drawerBottom).fill(fill)
            FolderPartShape(part: .drawerHandle).fill(tone("#000000", 0.35))
        case "briefcase":
            FolderPartShape(part: .briefcaseHandle).fill(tone("#000000", 0.35), style: FillStyle(eoFill: true))
            FolderPartShape(part: .briefcaseBody).fill(fill)
            FolderPartShape(part: .briefcaseFlap).fill(tone("#000000", 0.12))
            FolderPartShape(part: .briefcaseClasp).fill(Color(hex: "#FBF9F4"))
        case "elastic":
            FolderPartShape(part: .elasticBody).fill(fill)
            FolderPartShape(part: .elasticBands).fill(tone("#000000", 0.3))
        case "journal":
            FolderPartShape(part: .journalBody).fill(fill)
            FolderPartShape(part: .journalBand).fill(tone("#000000", 0.35))
        default:
            FolderPartShape(part: .boxBody).fill(fill)
            FolderPartShape(part: .boxLid).fill(tone("#000000", 0.18))
            FolderPartShape(part: .boxHandle).fill(tone("#000000", 0.35))
        }
    }

    @ViewBuilder private func glyph(size: CGFloat) -> some View {
        if folder.iconIsEmoji {
            Text(folder.icon).font(.system(size: size * 0.9))
        } else {
            FolderGlyph(name: folder.icon)
                .fontWeight(.semibold)
                .foregroundStyle(glyphColor)
                .frame(width: size, height: size)
        }
    }
}
