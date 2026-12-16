import Foundation
import CoreGraphics

/// Conversion du rectangle Pencil vers la photo originale, indépendante de l'échelle de la vue.
enum CameraCropGeometry {
    static func normalizedRect(from a: CGPoint, to b: CGPoint, imageSize: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        func n(_ p: CGPoint) -> CGPoint {
            CGPoint(x: min(1, max(0, p.x / imageSize.width)), y: min(1, max(0, p.y / imageSize.height)))
        }
        let x = n(a), y = n(b)
        return CGRect(x: min(x.x, y.x), y: min(x.y, y.y), width: abs(x.x - y.x), height: abs(x.y - y.y))
    }
    static func isValid(_ r: CGRect) -> Bool {
        r.width > 0.001 && r.height > 0.001 && r.minX >= 0 && r.minY >= 0 && r.maxX <= 1.000001 && r.maxY <= 1.000001
    }
}


/// Géométrie pure du verrou de cible, en coordonnées capteur (origine en haut).
enum CourseTargetGeometry {
    static func bounds(_ points: [CGPoint]) -> CGRect? {
        guard points.count == 4, points.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { return nil }
        let xs = points.map { $0.x }, ys = points.map { $0.y }
        guard let x0 = xs.min(), let x1 = xs.max(), let y0 = ys.min(), let y1 = ys.max(),
              x1 > x0, y1 > y0 else { return nil }
        return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    /// Tolérance proportionnelle à la taille de l'écran (pas à celle du décor).
    static func matches(_ candidate: [CGPoint], anchor: [CGPoint]) -> Bool {
        guard let a = bounds(anchor), let b = bounds(candidate) else { return false }
        let overlap = a.intersection(b)
        let area = a.width * a.height
        let ratio = b.width * b.height / area
        let delta = zip(candidate, anchor).map { hypot($0.x - $1.x, $0.y - $1.y) }.max() ?? .infinity
        return !overlap.isNull && overlap.width * overlap.height >= area * 0.75
            && ratio >= 0.75 && ratio <= 1.33 && delta <= max(0.004, min(a.width, a.height) * 0.15)
    }

    /// Uniquement pour classer un rectangle réellement détecté sur la photo.
    /// Les quatre rotations traitent EXIF ; ne jamais utiliser cette estimation
    /// comme quad de rognage, le cadrage capteur/still pouvant différer.
    static func stillAffinity(_ candidate: [CGPoint], anchor: [CGPoint]) -> Double {
        guard let b = bounds(candidate), bounds(anchor) != nil else { return 0 }
        var best = 0.0, points = anchor
        for _ in 0..<4 {
            if let a = bounds(points) {
                let overlap = a.intersection(b), aa = a.width*a.height, bb = b.width*b.height
                let ratio = bb/aa, distance = hypot(a.midX-b.midX,a.midY-b.midY)
                if !overlap.isNull, ratio >= 0.7, ratio <= 1.43,
                   distance <= max(0.018,min(a.width,a.height)*0.12) {
                    let common = overlap.width*overlap.height
                    best = max(best, Double(common / max(0.000001,aa+bb-common)))
                }
            }
            points = points.map { CGPoint(x: 1-$0.y, y: $0.x) }
        }
        return best
    }

    static func visionROI(_ points: [CGPoint]) -> CGRect? {
        guard let b = bounds(points) else { return nil }
        let r = b.insetBy(dx: -b.width * 0.25, dy: -b.height * 0.25)
            .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard !r.isNull, !r.isEmpty else { return nil }
        return CGRect(x: r.minX, y: 1 - r.maxY, width: r.width, height: r.height)
    }

    /// Homographie du carré unité vers le quadrilatère, calculée une seule fois.
    struct Projection {
        private let a: CGFloat, b: CGFloat, c: CGFloat, d: CGFloat, e: CGFloat, f: CGFloat, g: CGFloat, h: CGFloat

        init?(_ points: [CGPoint]) {
            guard CourseTargetGeometry.bounds(points) != nil else { return nil }
            let p = points[0], q = points[1], r = points[2], s = points[3]
            let dx1 = q.x - r.x, dx2 = s.x - r.x, dx3 = p.x - q.x + r.x - s.x
            let dy1 = q.y - r.y, dy2 = s.y - r.y, dy3 = p.y - q.y + r.y - s.y
            let det = dx1 * dy2 - dx2 * dy1
            guard abs(det) > 0.0000001 else { return nil }
            g = (dx3 * dy2 - dx2 * dy3) / det
            h = (dx1 * dy3 - dx3 * dy1) / det
            guard 1 + g > 0, 1 + h > 0, 1 + g + h > 0 else { return nil }
            a = q.x - p.x + g * q.x; b = s.x - p.x + h * s.x; c = p.x
            d = q.y - p.y + g * q.y; e = s.y - p.y + h * s.y; f = p.y
        }

        func point(u: CGFloat, v: CGFloat) -> CGPoint {
            let z = 1 + g * u + h * v
            return CGPoint(x: (a * u + b * v + c) / z, y: (d * u + e * v + f) / z)
        }
    }
}

/// Choix d'exposition anti-bandes : conserve l'exposition nominale par compensation ISO.
/// Auto = préférence heuristique, pas une mesure de la fréquence du moniteur.
enum CourseExposure {
    struct Plan: Equatable {
        let duration: Double
        let iso: Double
    }

    static func plan(seconds: Double, iso: Double, minDuration: Double, maxDuration: Double,
                     minISO: Double, maxISO: Double, frequency: Int) -> Plan? {
        guard [seconds, iso, minDuration, maxDuration, minISO, maxISO].allSatisfy({ $0.isFinite && $0 > 0 }),
              minDuration <= maxDuration, minISO <= maxISO else { return nil }
        let divisors: [Double]
        if [50, 60, 75, 90, 100, 120, 144, 165, 240].contains(frequency) {
            divisors = [Double(frequency), Double(frequency) / 2, Double(frequency) / 3].filter { $0 >= 25 }
        } else { divisors = [60, 50, 30, 25] }
        let candidates = divisors.compactMap { hz -> Plan? in
            let duration = 1 / hz
            let adjustedISO = iso * seconds / duration
            guard duration >= minDuration, duration <= maxDuration,
                  adjustedISO >= minISO, adjustedISO <= maxISO else { return nil }
            return Plan(duration: duration, iso: adjustedISO)
        }
        // Éviter la pose lente si une pose d'un cycle suffit ; à coût égal garder la plus courte.
        return candidates.min {
            abs(log($0.duration / seconds)) + ($0.duration > 0.021 ? 0.35 : 0)
                < abs(log($1.duration / seconds)) + ($1.duration > 0.021 ? 0.35 : 0)
        }
    }
}

/// Apprentissage empirique du réglage qui produit le moins de bandes sur
/// les vrais clichés. Les fréquences sont des candidats d'exposition, pas une
/// mesure du PWM. Aucun balayage continu du capteur.
struct CourseExposureProfile: Sendable {
    private var scores: [Int: Double] = [:]
    private var counts: [Int: Int] = [:]
    private var last: Int?
    private var lastWasBad = false
    private static let candidates = [60, 50, 120, 100, 144, 90, 75, 165, 240]

    mutating func reset() { scores.removeAll(); counts.removeAll(); last = nil; lastWasBad = false }

    mutating func select(retry: Bool) -> Int {
        let best = Self.candidates.filter { scores[$0] != nil }.min {
            let a = scores[$0] ?? 100, b = scores[$1] ?? 100
            return a == b ? (counts[$0] ?? 0) > (counts[$1] ?? 0) : a < b
        }
        let choice: Int
        if let best, (scores[best] ?? 100) < 3, !(retry && lastWasBad) { choice = best }
        else if retry, let next = Self.candidates.first(where: { counts[$0] == nil && $0 != last }) { choice = next }
        else { choice = best ?? 60 }
        last = choice
        return choice
    }

    mutating func record(frequency: Int, stripes: Int, reliable: Bool) {
        guard reliable, Self.candidates.contains(frequency) else { return }
        let value = Double(min(20, max(0, stripes)))
        lastWasBad = value >= 3
        scores[frequency] = scores[frequency].map { $0 * 0.6 + value * 0.4 } ?? value
        counts[frequency, default: 0] += 1
    }
}

/// Comparaison couleur indépendante de la luminance, avec tolérance aux petits
/// décalages de balance des blancs. Les grands changements de teinte uniforme
/// restent volontairement détectables. Deux plans chromatiques sont facultatifs.
enum CourseColorEvidence {
    static func differs(_ a: [UInt8], _ b: [UInt8], maskA: [UInt8]? = nil, maskB: [UInt8]? = nil) -> Bool {
        score(a, b, maskA: maskA, maskB: maskB, floor: 1) >= 1
    }

    /// RG-180 : mesure continue (1 = règle d'origine), minimum sur les translations d'une cellule.
    /// `floor` : arrêt dès que le minimum passe dessous (même coût que la décision d'origine).
    /// RG-182 : aucune translation assez visible (diapo cachée à plus de la moitié) : la couleur
    /// ne compte pas (0) ; luminance et détails décident. Avant, elle valait « différent » et
    /// bloquait toute décision (ni nouvelle diapo confirmée, ni recherche d'une vue dégagée).
    static func score(_ a: [UInt8], _ b: [UInt8], maskA: [UInt8]? = nil, maskB: [UInt8]? = nil,
                      floor: Double = 0, unmeasurable: Double = 0) -> Double {
        let n = SlideChange.count
        guard SlideChange.hasColor(a), SlideChange.hasColor(b),
              maskA.map({ $0.count == n }) ?? true, maskB.map({ $0.count == n }) ?? true else { return 0 }
        var best = Double.infinity
        var measured = false
        let w = SlideChange.width, h = SlideChange.height
        // Échantillonnage sous-pixel et translation d'une cellule : même stratégie
        // que pour la luminance. Estimer seulement une faible dérive globale.
        for dy in [0, -1, 1] {
            for dx in [0, -1, 1] {
                var deltasU = [Int](), deltasV = [Int]()
                for y in 1..<(h - 1) {
                    for x in 1..<(w - 1) {
                        let i = y * w + x, j = (y + dy) * w + x + dx
                        if maskA?[i] == 1 || maskB?[j] == 1 { continue }
                        deltasU.append(Int(a[n + i]) - Int(b[n + j]))
                        deltasV.append(Int(a[n * 2 + i]) - Int(b[n * 2 + j]))
                    }
                }
                guard deltasU.count >= n / 2 else { continue }
                measured = true
                let u = max(-8, min(8, deltasU.sorted()[deltasU.count / 2]))
                let v = max(-8, min(8, deltasV.sorted()[deltasV.count / 2]))
                var tiles = [Int](repeating: 0, count: ((w + 7) / 8) * ((h + 7) / 8))
                for y in 1..<(h - 1) {
                    for x in 1..<(w - 1) {
                        let i = y * w + x, j = (y + dy) * w + x + dx
                        if maskA?[i] == 1 || maskB?[j] == 1 { continue }
                        let du = Int(a[n+i]) - Int(b[n+j]) - u
                        let dv = Int(a[2*n+i]) - Int(b[2*n+j]) - v
                        if du * du + dv * dv >= 18 * 18 {
                            tiles[(y / 8) * ((w + 7) / 8) + x / 8] += 1
                        }
                    }
                }
                best = min(best, ChangeRegions.score(tiles, minRegion: 5, total: 20, dense: 24))
                if best < floor { return best }
            }
        }
        return measured ? best : unmeasurable
    }
}

/// Le recadrage reste convexe et borné. Les côtés se déplacent le long de leur normale
/// dans le repère affiché (donc sans déformer le côté ni déplacer les deux autres coins).
enum CropHandleGeometry {
    static func valid(_ points: [CGPoint]) -> Bool {
        guard points.count == 4, points.allSatisfy({ $0.x.isFinite && $0.y.isFinite &&
            $0.x >= 0 && $0.x <= 1 && $0.y >= 0 && $0.y <= 1 }) else { return false }
        for i in 0..<4 {
            let a = points[i], b = points[(i + 1) % 4], c = points[(i + 2) % 4]
            let cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
            if cross < 0.00001 || hypot(b.x - a.x, b.y - a.y) < 0.01 { return false }
        }
        return true
    }

    static func drag(_ points: [CGPoint], handle: Int, translation: CGSize, display: CGSize) -> [CGPoint] {
        guard valid(points), (0..<8).contains(handle), display.width > 0, display.height > 0,
              translation.width.isFinite, translation.height.isFinite else { return points }
        let i = handle % 4
        var dx = translation.width / display.width, dy = translation.height / display.height
        let indices: [Int]
        if handle >= 4 {
            let j = (i + 1) % 4
            let ex = (points[j].x - points[i].x) * display.width
            let ey = (points[j].y - points[i].y) * display.height
            let length = hypot(ex, ey)
            guard length > 0 else { return points }
            let nx = -ey / length, ny = ex / length
            let distance = translation.width * nx + translation.height * ny
            dx = distance * nx / display.width; dy = distance * ny / display.height
            indices = [i, j]
        } else { indices = [i] }
        // Une seule amplitude pour les deux coins d'un côté, même aux limites.
        func proposal(_ fraction: CGFloat) -> [CGPoint] {
            var result = points
            for index in indices {
                result[index] = CGPoint(x: points[index].x + dx * fraction,
                                        y: points[index].y + dy * fraction)
            }
            return result
        }
        let full = proposal(1)
        if valid(full) { return full }
        var lo: CGFloat = 0, hi: CGFloat = 1
        for _ in 0..<22 {
            let mid = (lo + hi) / 2
            if valid(proposal(mid)) { lo = mid } else { hi = mid }
        }
        return proposal(lo)
    }
}

/// Indice de bord réel : contraste intérieur/extérieur répété le long de chaque côté.
/// L'échantillonnage est indépendant de Vision et ne modifie aucun pixel source.
enum PhotoCropEvidence {
    static func boundary(_ points: [CGPoint], sample: (CGPoint) -> Double?) -> Double {
        guard CropHandleGeometry.valid(points) else { return 0 }
        var scores = [Double]()
        for i in 0..<4 {
            let a = points[i], b = points[(i + 1) % 4]
            let dx = b.x - a.x, dy = b.y - a.y
            let length = hypot(dx, dy)
            let inset = min(0.012, length * 0.06)
            let nx = -dy / length * inset, ny = dx / length * inset
            var values = [Double]()
            for k in 1...15 {
                let fraction = CGFloat(k) / 16
                let x = a.x + dx * fraction, y = a.y + dy * fraction
                if let inside = sample(CGPoint(x: x + nx, y: y + ny)),
                   let outside = sample(CGPoint(x: x - nx, y: y - ny)) {
                    values.append(min(1, abs(inside - outside) / 55))
                }
            }
            // Un bord contre la limite de la photo ne constitue pas une preuve.
            scores.append(values.count >= 8 ? values.sorted()[values.count / 2] : 0)
        }
        return scores.reduce(0, +) / 4
    }

    static func overlap(_ a: [CGPoint], _ b: [CGPoint]) -> Double {
        guard let x = CourseTargetGeometry.bounds(a), let y = CourseTargetGeometry.bounds(b) else { return 0 }
        let intersection = x.intersection(y)
        guard !intersection.isNull else { return 0 }
        let area = intersection.width * intersection.height
        return Double(area / max(x.width * x.height + y.width * y.height - area, 0.000001))
    }
}

/// Mesures conservatrices d'une vraie photo redressée. Les seuils restent des
/// heuristiques à calibrer sur écrans réels ; jamais une garantie de lisibilité.
struct CoursePhotoMetrics: Sendable {
    let obscured: Double
    let sharpness: Double
    let stripes: Int
    let contrast: Double
    let sourceWidth: Int
    let hasCrop: Bool
    let hasMask: Bool

    var usable: Bool {
        hasCrop && hasMask && obscured <= 0.002 && stripes < 3 &&
            sourceWidth >= 700 && sharpness >= 12 && contrast >= 25
    }

    var warning: String? {
        if usable { return nil }
        if !hasCrop { return "Contour incertain : vérifie le rognage." }
        if !hasMask { return "Visibilité non vérifiée : vérifie la photo." }
        if obscured > 0.002 { return "Diapo partiellement masquée : meilleur cliché disponible." }
        if stripes >= 3 { return "Bandes possibles : vérifie la lisibilité." }
        return "Netteté ou résolution incertaine : vérifie la diapo."
    }

    /// Ne pas sacrifier la couverture pour une image seulement plus nette.
    func improves(_ old: Self) -> Bool {
        guard hasCrop || !old.hasCrop else { return false }
        guard hasMask || !old.hasMask else { return false }
        if obscured > old.obscured + 0.005 { return false }
        // Un cliché dégagé qui satisfait déjà les critères absolus prime sur
        // une prise partiellement masquée, même si sa netteté relative baisse.
        if usable && !old.usable { return true }
        if obscured + 0.005 < old.obscured {
            return sharpness >= old.sharpness * 0.65 && contrast >= old.contrast * 0.65 &&
                Double(sourceWidth) >= Double(old.sourceWidth) * 0.8 && stripes <= max(2, old.stripes + 2)
        }
        if old.usable && !usable { return false }
        if stripes + 1 < old.stripes && sharpness >= old.sharpness * 0.8 { return true }
        if stripes > old.stripes { return false }
        return sharpness > old.sharpness * 1.15 && contrast >= old.contrast * 0.8
    }

    static func measure(_ pixels: [UInt8], width: Int, height: Int, mask: [UInt8]?,
                        sourceWidth: Int, hasCrop: Bool) -> Self {
        guard width >= 3, height >= 3, pixels.count == width * height else {
            return .init(obscured: 1, sharpness: 0, stripes: 0, contrast: 0,
                         sourceWidth: sourceWidth, hasCrop: false, hasMask: false)
        }
        let validMask = mask?.count == SlideChange.count
        let obscured = validMask ? Double(mask!.filter { $0 != 0 }.count) / Double(SlideChange.count) : 1
        var histogram = [Int](repeating: 0, count: 256)
        var edgeSum = 0, edgeCount = 0, visibleCount = 0
        func visible(_ x: Int, _ y: Int) -> Bool {
            guard validMask, let mask else { return true }
            return mask[(y*SlideChange.height/height)*SlideChange.width+x*SlideChange.width/width] == 0
        }
        for y in 1..<(height - 1) {
            for x in 1..<(width - 1) {
                let i = y * width + x
                guard visible(x,y), visible(x-1,y), visible(x+1,y), visible(x,y-1), visible(x,y+1) else { continue }
                visibleCount += 1
                histogram[Int(pixels[i])] += 1
                let gx = abs(Int(pixels[i + 1]) - Int(pixels[i - 1]))
                let gy = abs(Int(pixels[i + width]) - Int(pixels[i - width]))
                let edge = max(gx, gy)
                if edge >= 8 { edgeSum += edge; edgeCount += 1 }
            }
        }
        let n = max(1, visibleCount)
        func percentile(_ fraction: Double) -> Int {
            var sum = 0
            for i in histogram.indices {
                sum += histogram[i]
                if sum > Int(Double(n) * fraction) { return i }
            }
            return 255
        }
        return .init(obscured: obscured, sharpness: edgeCount == 0 ? 0 : Double(edgeSum) / Double(edgeCount),
                     stripes: CourseBandEvidence.severity(pixels, width: width, height: height, mask: validMask ? mask : nil),
                     contrast: Double(percentile(0.98) - percentile(0.02)),
                     sourceWidth: sourceWidth, hasCrop: hasCrop, hasMask: validMask)
    }
}

/// Détails sous-cellulaires : le même échantillonnage vidéo produit une
/// grille 192 × 128 sans nouveaux accès capteur. Comparer les contrastes locaux
/// plutôt que la luminance absolue pour ne pas déclencher sur une bande uniforme.
enum CourseDetailEvidence {
    static func differs(_ a: [UInt8], _ b: [UInt8], maskA: [UInt8]? = nil, maskB: [UInt8]? = nil) -> Bool {
        score(a, b, maskA: maskA, maskB: maskB, floor: 1) >= 1
    }

    /// RG-180 : mesure continue (1 = règle d'origine), minimum sur les 25 alignements.
    static func score(_ a: [UInt8], _ b: [UInt8], maskA: [UInt8]? = nil, maskB: [UInt8]? = nil,
                      floor: Double = 0) -> Double {
        guard SlideChange.hasDetail(a), SlideChange.hasDetail(b),
              maskA.map({ $0.count == SlideChange.count }) ?? true,
              maskB.map({ $0.count == SlideChange.count }) ?? true else { return 0 }
        var best = Double.infinity
        let w = SlideChange.width * 2, h = SlideChange.height * 2
        let n = SlideChange.count
        func highPass(_ value: [UInt8]) -> [Int] {
            let start = value.count - n * 4
            var result = [Int](repeating: 0, count: w*h)
            for y in 0..<h { for x in 0..<w {
                let i = y*w+x
                result[i] = Int(value[start+i]) - Int(value[(y/2)*SlideChange.width+x/2])
            } }
            return result
        }
        let lhs = highPass(a), rhs = highPass(b)
        let offsets = [0, -2, 2, -1, 1]
        let tile = 12, cols = (w+tile-1)/tile
        // RG-152 : une bande de rafraîchissement crée, dans chaque cellule, un dégradé
        // vertical : toute une ligne de détails est décalée de la même valeur. On retire
        // ce décalage (médiane de la ligne, dominée par le fond) avant de compter.
        var histogram = [Int](repeating: 0, count: 81)
        for dy in offsets { for dx in offsets {
            var regions = [Int](repeating: 0, count: cols*((h+tile-1)/tile))
            for y in 2..<(h-2) {
                for i in histogram.indices { histogram[i] = 0 }
                var visible = 0
                for x in 2..<(w-2) {
                    let ai = (y/2)*SlideChange.width+x/2
                    let bi = ((y+dy)/2)*SlideChange.width+(x+dx)/2
                    if maskA?[ai] == 1 || maskB?[bi] == 1 { continue }
                    histogram[max(-40, min(40, lhs[y*w+x] - rhs[(y+dy)*w+x+dx])) + 40] += 1
                    visible += 1
                }
                guard visible > 0 else { continue }
                var offset = 0
                if visible >= 24 {
                    var sum = 0
                    for i in histogram.indices {
                        sum += histogram[i]
                        if sum * 2 > visible { offset = i - 40; break }
                    }
                }
                for x in 2..<(w-2) {
                    let ai = (y/2)*SlideChange.width+x/2
                    let bi = ((y+dy)/2)*SlideChange.width+(x+dx)/2
                    if maskA?[ai] == 1 || maskB?[bi] == 1 { continue }
                    let v = lhs[y*w+x], u = rhs[(y+dy)*w+x+dx]
                    if max(abs(v),abs(u)) >= 15 && abs(v-u-offset) >= 20 {
                        regions[(y/tile)*cols+x/tile] += 1
                    }
                }
            }
            best = min(best, ChangeRegions.score(regions, minRegion: 4, total: 28, dense: 32))
            if best < floor { return best }
        } }
        return best
    }
}

/// Lignes OCR comparables dans les régions non masquées. Conserver les chiffres,
/// signes et unités (un seul caractère peut changer le sens d'une diapo).
enum CourseTextEvidence {
    struct Line: Sendable {
        let text: String
        let box: CGRect
    }
    static func visible(_ box: CGRect, mask: [UInt8]) -> Bool {
        guard mask.count == SlideChange.count, !box.isEmpty, box.minX >= 0, box.minY >= 0, box.maxX <= 1, box.maxY <= 1 else { return false }
        let w = SlideChange.width, h = SlideChange.height
        let x0 = max(0, Int(box.minX * CGFloat(w))), x1 = min(w-1, Int(box.maxX * CGFloat(w)))
        let y0 = max(0, Int(box.minY * CGFloat(h))), y1 = min(h-1, Int(box.maxY * CGFloat(h)))
        guard x0 <= x1, y0 <= y1 else { return false }
        for y in y0...y1 { for x in x0...x1 where mask[y*w+x] != 0 { return false } }
        return true
    }
    static func normalized(_ value: String) -> String {
        value.precomposedStringWithCanonicalMapping.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
    static func conflicts(_ a: [Line], _ b: [Line]) -> Bool {
        for x in a {
            guard let y = b.max(by: { overlap(x.box, $0.box) < overlap(x.box, $1.box) }), overlap(x.box, y.box) >= 0.65 else { continue }
            let lhs = normalized(x.text), rhs = normalized(y.text)
            if !lhs.isEmpty && !rhs.isEmpty && lhs != rhs { return true }
        }
        return false
    }
    static func corroborates(_ a: [Line], _ b: [Line]) -> Bool {
        a.contains { x in
            normalized(x.text).count >= 4 && b.contains { y in
                overlap(x.box, y.box) >= 0.5 && normalized(x.text) == normalized(y.text)
            }
        }
    }
    static func preserves(_ source: [Line], _ observed: [Line]) -> Bool {
        guard !source.isEmpty, !observed.isEmpty else { return false }
        return source.allSatisfy { line in
            observed.contains { other in overlap(line.box, other.box) >= 0.55 && normalized(line.text) == normalized(other.text) }
        }
    }
    private static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let r = a.intersection(b)
        guard !r.isNull else { return 0 }
        let area = r.width*r.height
        return area / max(0.000001, a.width*a.height+b.width*b.height-area)
    }
}

/// Comparaison uniquement sur les pixels communs visibles. En cas d'incertitude,
/// ne pas fusionner deux diapos : préférer une sauvegarde supplémentaire.
enum CoursePhotoIdentity {
    static func same(_ a: [UInt8], maskA: [UInt8], _ b: [UInt8], maskB: [UInt8]) -> Bool {
        let n = SlideChange.count
        guard SlideChange.valid(a), SlideChange.valid(b), maskA.count == n, maskB.count == n else { return false }
        if CourseColorEvidence.differs(a, b, maskA: maskA, maskB: maskB) { return false }
        var x = Array(a.prefix(n)), y = Array(b.prefix(n)), common = 0
        for i in 0..<n {
            if maskA[i] != 0 || maskB[i] != 0 {
                x[i] = 128; y[i] = 128
            } else { common += 1 }
        }
        guard common * 100 >= n * 65 else { return false }
        return !SlideChange.luminanceDiffers(x, y)
    }

    /// Preuve positive d'un contenu partagé, pas seulement absence de différence
    /// sur un fond uniforme. Utilisée avant déduplication et remplacement.
    static func hasSharedStructure(_ a: [UInt8], maskA: [UInt8], _ b: [UInt8], maskB: [UInt8]) -> Bool {
        let n = SlideChange.count, w = SlideChange.width, h = SlideChange.height
        guard SlideChange.valid(a), SlideChange.valid(b), maskA.count == n, maskB.count == n else { return false }
        var edges = 0
        for y in 1..<(h-1) { for x in 1..<(w-1) {
            let i = y*w+x, j = i+1, k = i+w
            if maskA[i] != 0 || maskB[i] != 0 || maskA[j] != 0 || maskB[j] != 0 || maskA[k] != 0 || maskB[k] != 0 { continue }
            let aa = max(abs(Int(a[i])-Int(a[j])), abs(Int(a[i])-Int(a[k])))
            let bb = max(abs(Int(b[i])-Int(b[j])), abs(Int(b[i])-Int(b[k])))
            if aa >= 22 && bb >= 22 { edges += 1 }
        } }
        return edges >= 24
    }

    /// Une vue nouvelle ne doit pas masquer une région précédemment visible.
    static func retainsCoverage(old: [UInt8], new: [UInt8]) -> Bool {
        guard old.count == SlideChange.count, new.count == SlideChange.count else { return false }
        return !zip(old, new).contains { $0 == 0 && $1 != 0 }
    }

    static func retryDelay(attempts: Int) -> Double? {
        switch attempts {
        case 1: return 3
        case 2: return 7
        case 3: return 15
        default: return nil
        }
    }
}

/// Mode cours : comparaison locale de la structure, indépendante de l'exposition globale.
/// RG-180 : règle commune des détecteurs de changement, sous forme de mesure continue.
/// Changement retenu à l'origine : au moins `total` cellules dans des régions d'au moins `minRegion`
/// cellules, sur deux régions ou plus, ou dans une seule région dense (`dense`). La mesure vaut
/// ≥ 1 exactement quand cette règle est satisfaite ; le bruit isolé (régions trop petites) compte 0.
enum ChangeRegions {
    static func score(_ regions: [Int], minRegion: Int, total: Int, dense: Int) -> Double {
        var sum = 0, count = 0, largest = 0
        for cells in regions where cells >= minRegion {
            sum += cells
            count += 1
            largest = max(largest, cells)
        }
        if count >= 2 { return Double(sum) / Double(max(total, 1)) }
        if count == 1 { return Double(largest) / Double(max(total, dense, 1)) }
        return 0
    }
}

enum SlideChange {
    static let width = 96
    static let height = 64
    static let count = width * height
    static let analysisInterval: TimeInterval = 1

    static func differs(_ a: [UInt8], _ b: [UInt8]) -> Bool {
        guard valid(a), valid(b) else { return a != b }
        if a == b { return false }
        if luminanceDiffers(Array(a.prefix(count)), Array(b.prefix(count))) { return true }
        return CourseColorEvidence.differs(a, b) || CourseDetailEvidence.differs(a, b)
    }

    /// RG-180 : mesure continue du changement, sans masque (1 = règle d'origine : `differs`
    /// vaut `score ≥ 1`). Plus grande des trois mesures (luminance, couleur, détails fins).
    /// `floor` : seuil de décision ; les calculs s'arrêtent dès qu'il est tranché.
    static func score(_ a: [UInt8], _ b: [UInt8], floor: Double = 0) -> Double {
        guard valid(a), valid(b) else { return a != b ? .infinity : 0 }
        if a == b { return 0 }
        var best = luminanceScore(Array(a.prefix(count)), Array(b.prefix(count)), floor: floor)
        if best >= floor, floor > 0 { return best }
        best = max(best, CourseColorEvidence.score(a, b, floor: floor))
        if best >= floor, floor > 0 { return best }
        return max(best, CourseDetailEvidence.score(a, b, floor: floor))
    }

    static func valid(_ value: [UInt8]) -> Bool { [count, count*3, count*5, count*7].contains(value.count) }
    static func hasColor(_ value: [UInt8]) -> Bool { value.count == count*3 || value.count == count*7 }
    static func hasDetail(_ value: [UInt8]) -> Bool { value.count == count*5 || value.count == count*7 }

    static func luminanceDiffers(_ a: [UInt8], _ b: [UInt8]) -> Bool {
        luminanceScore(a, b, floor: 1) >= 1
    }

    /// RG-180 : mesure de luminance (1 = règle d'origine), minimum sur les compensations.
    static func luminanceScore(_ a: [UInt8], _ b: [UInt8], floor: Double = 0) -> Double {
        guard a.count == count, b.count == count else { return a != b ? .infinity : 0 }
        // Un petit déplacement du contour ne doit pas transformer les lettres en changement de page.
        // On garde le meilleur alignement parmi les translations d'une cellule.
        let gain = contrastGain(reference: a, observed: b)
        var best = changeScore(a, b, gain: 1, dx: 0, dy: 0)
        if best < floor { return best }
        best = min(best, changeScore(a, b, gain: gain, dx: 0, dy: 0))
        if best < floor { return best }
        for dy in -1...1 {
            for dx in -1...1 where dx != 0 || dy != 0 {
                best = min(best, changeScore(a, b, gain: 1, dx: dx, dy: dy))
                if best < floor { return best }
                best = min(best, changeScore(a, b, gain: gain, dx: dx, dy: dy))
                if best < floor { return best }
            }
        }
        return best
    }

    private static func contrastGain(reference: [UInt8], observed: [UInt8]) -> Double {
        func range(_ values: [UInt8]) -> Double {
            var histogram = [Int](repeating: 0, count: 256)
            for value in values { histogram[Int(value)] += 1 }
            func percentile(_ rank: Int) -> Int {
                var accumulated = 0
                for i in histogram.indices {
                    accumulated += histogram[i]
                    if accumulated > rank { return i }
                }
                return 255
            }
            return Double(percentile(count * 99 / 100) - percentile(count / 100))
        }
        let r = range(reference), o = range(observed)
        guard r >= 40, o >= 40 else { return 1 }
        return min(1.5, max(0.67, r / o))
    }

    private static func median(_ values: [Int]) -> Int {
        let sorted = values.sorted()
        return sorted[sorted.count / 2]
    }

    private static func changeScore(_ a: [UInt8], _ b: [UInt8], gain: Double, dx: Int, dy: Int) -> Double {
        // Écart signé : compensation de l'exposition et des bandes horizontales/verticales
        // d'un écran filmé (rolling shutter). Le contenu local demeure dans le résidu.
        let w = width - 2, h = height - 2
        var residual = [Int](repeating: 0, count: w * h)
        var rowOffsets = [Int](repeating: 0, count: h)
        for y in 0..<h {
            var row = [Int]()
            row.reserveCapacity(w)
            for x in 0..<w {
                let ai = (y + 1) * width + x + 1
                let bi = (y + 1 + dy) * width + x + 1 + dx
                row.append(Int(a[ai]) - Int((Double(b[bi]) * gain).rounded()))
            }
            let offset = median(row)
            rowOffsets[y] = offset
            for x in 0..<w { residual[y * w + x] = row[x] - offset }
        }
        for x in 0..<w {
            let offset = median((0..<h).map { residual[$0 * w + x] })
            for y in 0..<h {
                let ai = (y + 1) * width + x + 1
                let bi = (y + 1 + dy) * width + x + 1 + dx
                // Le moniteur peut saturer au noir ou au blanc ; comparer la valeur
                // attendue après écrêtage plutôt que pénaliser une saturation normale.
                let predicted = min(255.0, max(0.0, (Double(a[ai]) - Double(rowOffsets[y] + offset)) / gain))
                residual[y * w + x] = Int(((predicted - Double(b[bi])) * gain).rounded())
            }
        }
        // Les petits changements de texte sont concentrés dans quelques régions.
        // Un bruit isolé ou un petit pointeur ne suffit pas à lui seul.
        let tile = 8, tilesX = (w + tile - 1) / tile
        var regions = [Int](repeating: 0, count: tilesX * ((h + tile - 1) / tile))
        for y in 0..<h {
            for x in 0..<w where abs(residual[y * w + x]) >= 22 {
                regions[(y / tile) * tilesX + x / tile] += 1
            }
        }
        return ChangeRegions.score(regions, minRegion: 5, total: 20, dense: 24)
    }

    /// Une observation isolée ne déclenche jamais une photo. Deux observations cohérentes,
    /// toutes deux différentes de la dernière photo réussie, sont nécessaires.
    struct Confirmation {
        private var candidate: [UInt8]?

        mutating func reset() { candidate = nil }

        mutating func observe(_ current: [UInt8]?, lastShot: [UInt8]?) -> Bool {
            guard let current, SlideChange.valid(current),
                  lastShot.map({ SlideChange.differs($0, current) }) ?? true else {
                reset()
                return false
            }
            if let candidate, !SlideChange.differs(candidate, current) { return true }
            candidate = current
            return false
        }
    }
}

/// Détection des diapos à la caméra : note d'un quadrilatère candidat (coins en pixels : haut-gauche, haut-droite,
/// bas-droite, bas-gauche). Favorise une forme de diapo (16:9, 16:10, 4:3, même vue un peu de côté), assez grande,
/// régulière, et pas collée aux bords de la photo (souvent le cadre de la photo elle-même).
enum SlideShape {
    static let ratios: [Double] = [16.0 / 9.0, 16.0 / 10.0, 4.0 / 3.0]

    static func score(corners c: [CGPoint], image: CGSize, confidence: Double) -> Double {
        guard c.count == 4, image.width > 0, image.height > 0 else { return 0 }
        let top: Double = dist(c[0], c[1])
        let bottom: Double = dist(c[3], c[2])
        let left: Double = dist(c[0], c[3])
        let right: Double = dist(c[1], c[2])
        let w: Double = (top + bottom) / 2
        let h: Double = (left + right) / 2
        guard w > 1, h > 1 else { return 0 }
        // Aire (formule du lacet), en part de la photo.
        var twice: Double = 0
        for i in 0..<4 {
            let p: CGPoint = c[i]
            let q: CGPoint = c[(i + 1) % 4]
            twice += Double(p.x) * Double(q.y) - Double(q.x) * Double(p.y)
        }
        let total: Double = Double(image.width) * Double(image.height)
        let area: Double = abs(twice) / 2 / total
        guard area > 0.005 else { return 0 }
        // Forme : écart au format de diapo le plus proche (échelle logarithmique).
        let r: Double = w / h
        var gap: Double = 10
        for t in ratios { gap = min(gap, abs(log(r / t))) }
        let shape: Double = 0.55 + 0.45 * exp(-(gap * gap) / 0.08)
        // Côtés opposés très différents : sans doute pas une diapo (reflet, table, fenêtre en biais).
        let skewW: Double = max(top, bottom) / max(min(top, bottom), 1)
        let skewH: Double = max(left, right) / max(min(left, right), 1)
        let regular: Double = (skewW + skewH - 2) > 1.2 ? 0.6 : 1
        // Collé à trois bords ou plus : le cadre de la photo, pas l'écran.
        let mx: Double = Double(image.width) * 0.012
        let my: Double = Double(image.height) * 0.012
        var onEdge = 0
        for p in c {
            let x = Double(p.x), y = Double(p.y)
            if x < mx || x > Double(image.width) - mx || y < my || y > Double(image.height) - my { onEdge += 1 }
        }
        let edge: Double = onEdge >= 3 ? 0.6 : 1
        return confidence * area.squareRoot() * shape * regular * edge
    }

    private static func dist(_ a: CGPoint, _ b: CGPoint) -> Double {
        let dx = Double(b.x - a.x), dy = Double(b.y - a.y)
        return (dx * dx + dy * dy).squareRoot()
    }
}


/// Photo demandée par un autre appareil (le Mac demande, l'iPhone ou l'iPad la prend) : faut-il proposer d'y répondre ?
enum CaptureRequestRules {
    /// Une demande vaut 3 minutes : plus tard, elle est oubliée (rien ne s'affiche des heures après).
    static let lifetime: TimeInterval = 180

    static func shouldAnswer(requestDevice: String, myDevice: String, requestDate: Date, now: Date, alreadyHandled: Bool) -> Bool {
        let age: TimeInterval = now.timeIntervalSince(requestDate)
        return !alreadyHandled && requestDevice != myDevice && age < lifetime && age > -60
    }
}

