import Foundation

/// RG-152 — Comparaisons d'empreintes limitées aux cellules visibles.
/// Un masque vaut 1 sur une cellule cachée (personne), 0 sinon (grille 96 × 64).
enum SlideVisibility {
    enum Comparison: Equatable, Sendable { case same, different, unknown }

    /// En dessous de 35 % de cellules visibles en commun, aucune décision.
    static let minimumVisible = 0.35

    static func normalized(_ mask: [UInt8]?) -> [UInt8]? {
        guard let mask, mask.count == SlideChange.count else { return nil }
        guard mask.contains(where: { $0 != 0 }) else { return nil }
        return mask.map { $0 == 0 ? 0 : 1 }
    }

    static func occludedFraction(_ mask: [UInt8]?) -> Double {
        guard let mask, mask.count == SlideChange.count else { return 0 }
        return Double(mask.reduce(0) { $0 + ($1 == 0 ? 0 : 1) }) / Double(SlideChange.count)
    }

    static func union(_ a: [UInt8]?, _ b: [UInt8]?) -> [UInt8]? {
        switch (normalized(a), normalized(b)) {
        case (nil, nil): return nil
        case (let x?, nil): return x
        case (nil, let y?): return y
        case (let x?, let y?): return zip(x, y).map { $0 | $1 }
        }
    }

    /// Dilatation carrée de `radius` cellules (max séparable), sortie 0/1.
    static func dilated(_ mask: [UInt8], radius: Int) -> [UInt8] {
        let w = SlideChange.width, h = SlideChange.height
        guard mask.count == SlideChange.count, radius > 0 else { return mask.map { $0 == 0 ? 0 : 1 } }
        var rows = [UInt8](repeating: 0, count: mask.count)
        for y in 0..<h { for x in 0..<w where mask[y * w + x] != 0 {
            for xx in max(0, x - radius)...min(w - 1, x + radius) { rows[y * w + xx] = 1 }
        } }
        var out = [UInt8](repeating: 0, count: mask.count)
        for y in 0..<h { for x in 0..<w where rows[y * w + x] != 0 {
            for yy in max(0, y - radius)...min(h - 1, y + radius) { out[yy * w + x] = 1 }
        } }
        return out
    }

    /// Une silhouette change toujours la luminance : la luminance seule (sans couleur
    /// ni détails fins, plus coûteux) décide s'il faut calculer le masque personne.
    static func mayHideSomeone(_ reference: [UInt8], _ current: [UInt8]) -> Bool {
        guard SlideChange.valid(reference), SlideChange.valid(current), reference.count == current.count else { return false }
        let n = SlideChange.count
        return SlideChange.luminanceDiffers(Array(reference.prefix(n)), Array(current.prefix(n)))
    }

    /// Écran éteint, noir de transition ou page vide : aucun contenu à photographier.
    static func isBlank(_ signature: [UInt8]) -> Bool {
        guard SlideChange.valid(signature) else { return false }
        var histogram = [Int](repeating: 0, count: 256)
        for value in signature.prefix(SlideChange.count) { histogram[Int(value)] += 1 }
        func percentile(_ rank: Int) -> Int {
            var sum = 0
            for i in histogram.indices {
                sum += histogram[i]
                if sum > rank { return i }
            }
            return 255
        }
        return percentile(SlideChange.count * 995 / 1000) - percentile(SlideChange.count * 5 / 1000) < 16
    }

    /// Même diapo, autre diapo, ou trop masqué pour conclure. Les cellules masquées
    /// d'un côté OU de l'autre sont exclues (luminance, couleur et détails fins).
    static func compare(_ a: [UInt8], maskA: [UInt8]?, _ b: [UInt8], maskB: [UInt8]?) -> Comparison {
        guard SlideChange.valid(a), SlideChange.valid(b), a.count == b.count else { return .unknown }
        let ma = normalized(maskA), mb = normalized(maskB)
        guard ma != nil || mb != nil else { return SlideChange.differs(a, b) ? .different : .same }
        let n = SlideChange.count
        let blocked = union(ma, mb) ?? [UInt8](repeating: 0, count: n)
        let visible = blocked.reduce(0) { $0 + ($1 == 0 ? 1 : 0) }
        guard Double(visible) >= Double(n) * minimumVisible else { return .unknown }
        if luminanceDiffers(Array(a.prefix(n)), Array(b.prefix(n)), maskA: ma, maskB: mb) { return .different }
        if CourseColorEvidence.differs(a, b, maskA: ma, maskB: mb) ||
            CourseDetailEvidence.differs(a, b, maskA: ma, maskB: mb) { return .different }
        return .same
    }

    /// Même règle que SlideChange.luminanceDiffers (compensation d'exposition,
    /// bandes de lignes/colonnes, translation d'une cellule, changements locaux),
    /// calculée uniquement sur les cellules visibles des deux côtés.
    static func luminanceDiffers(_ a: [UInt8], _ b: [UInt8], maskA: [UInt8]?, maskB: [UInt8]?) -> Bool {
        let n = SlideChange.count
        guard a.count == n, b.count == n else { return a != b }
        let gain = contrastGain(a, b, maskA: maskA, maskB: maskB)
        for dy in -1...1 {
            for dx in -1...1 {
                if !hasChange(a, b, maskA: maskA, maskB: maskB, gain: 1, dx: dx, dy: dy) ||
                    !hasChange(a, b, maskA: maskA, maskB: maskB, gain: gain, dx: dx, dy: dy) { return false }
            }
        }
        return true
    }

    private static func contrastGain(_ a: [UInt8], _ b: [UInt8], maskA: [UInt8]?, maskB: [UInt8]?) -> Double {
        func range(_ values: [UInt8], mask: [UInt8]?) -> Double? {
            var histogram = [Int](repeating: 0, count: 256), total = 0
            for i in values.indices where mask?[i] != 1 { histogram[Int(values[i])] += 1; total += 1 }
            guard total >= 100 else { return nil }
            func percentile(_ rank: Int) -> Int {
                var sum = 0
                for i in histogram.indices {
                    sum += histogram[i]
                    if sum > rank { return i }
                }
                return 255
            }
            return Double(percentile(total * 99 / 100) - percentile(total / 100))
        }
        guard let r = range(a, mask: maskA), let o = range(b, mask: maskB), r >= 40, o >= 40 else { return 1 }
        return min(1.5, max(0.67, r / o))
    }

    private static func median(_ values: inout [Int]) -> Int {
        guard !values.isEmpty else { return 0 }
        values.sort()
        return values[values.count / 2]
    }

    private static func hasChange(_ a: [UInt8], _ b: [UInt8], maskA: [UInt8]?, maskB: [UInt8]?,
                                  gain: Double, dx: Int, dy: Int) -> Bool {
        let width = SlideChange.width, height = SlideChange.height
        let w = width - 2, h = height - 2
        var residual = [Int](repeating: 0, count: w * h)
        var usable = [Bool](repeating: false, count: w * h)
        var rowOffsets = [Int](repeating: 0, count: h)
        var scratch = [Int]()
        scratch.reserveCapacity(w)
        for y in 0..<h {
            scratch.removeAll(keepingCapacity: true)
            for x in 0..<w {
                let ai = (y + 1) * width + x + 1, bi = (y + 1 + dy) * width + x + 1 + dx
                guard maskA?[ai] != 1, maskB?[bi] != 1 else { continue }
                usable[y * w + x] = true
                let value = Int(a[ai]) - Int((Double(b[bi]) * gain).rounded())
                residual[y * w + x] = value
                scratch.append(value)
            }
            // Ligne trop masquée : pas d'estimation de bande, valeur neutre.
            let offset = scratch.count >= 8 ? median(&scratch) : 0
            rowOffsets[y] = offset
            for x in 0..<w where usable[y * w + x] { residual[y * w + x] -= offset }
        }
        for x in 0..<w {
            scratch.removeAll(keepingCapacity: true)
            for y in 0..<h where usable[y * w + x] { scratch.append(residual[y * w + x]) }
            let offset = scratch.count >= 8 ? median(&scratch) : 0
            for y in 0..<h where usable[y * w + x] {
                let ai = (y + 1) * width + x + 1, bi = (y + 1 + dy) * width + x + 1 + dx
                let predicted = min(255.0, max(0.0, (Double(a[ai]) - Double(rowOffsets[y] + offset)) / gain))
                residual[y * w + x] = Int(((predicted - Double(b[bi])) * gain).rounded())
            }
        }
        let tile = 8, tilesX = (w + tile - 1) / tile
        var regions = [Int](repeating: 0, count: tilesX * ((h + tile - 1) / tile))
        for y in 0..<h {
            for x in 0..<w where usable[y * w + x] && abs(residual[y * w + x]) >= 22 {
                regions[(y / tile) * tilesX + x / tile] += 1
            }
        }
        let meaningful = regions.filter { $0 >= 5 }
        return meaningful.reduce(0, +) >= 20 && (meaningful.count >= 2 || meaningful.contains { $0 >= 24 })
    }
}

/// RG-152 — Décision de la prise automatique en mode cours (caméra déportée et iPad).
/// Pur et déterministe : aucune API caméra, testé par scénarios dans tests/QualityChecks.
///
/// - Nouvelle diapo : deux observations cohérentes, différentes de la dernière prise
///   sur les cellules VISIBLES. Une personne masquée (prof, passant) n'est jamais un
///   changement de diapo ; une bande de rafraîchissement est compensée ligne/colonne.
/// - Secours : un cliché masqué ou à bandes reste en attente ; une meilleure vue
///   n'est photographiée que si le masque en direct est réellement plus dégagé,
///   avec un délai croissant et un budget borné (énergie).
struct SlideCaptureEngine: Sendable {
    enum Trigger: String, Equatable, Sendable { case firstSlide, newSlide, betterView, retry, manual }

    struct Observation: Sendable {
        var time: Double
        var signature: [UInt8]?
        var occlusion: [UInt8]?
        /// Cible verrouillée, téléphone immobile, stabilité atteinte.
        var ready: Bool
    }

    /// Qualité du secours en attente, mesurée sur la vraie photo.
    struct Fallback: Equatable, Sendable {
        var obscured: Double
        var stripes: Int
        var usable: Bool
    }

    static let clearOcclusion = 0.002          // même seuil que CoursePhotoMetrics.usable
    static let improvementMargin = 0.01        // 1 % de surface de diapo en plus
    static let betterViewBackoff: [Double] = [1.5, 3, 6, 12, 24, 48]
    static let maxBetterViewAttempts = 8
    static let clearViewCooldown: Double = 60  // vue entièrement dégagée après épuisement du budget
    static let retryDelays: [Double] = [3, 7, 15] // bandes, netteté (RG-146)
    static let clearStreakRequired = 2

    private struct Reference: Sendable {
        var signature: [UInt8]
        var mask: [UInt8]?      // normalisé : nil si aucune cellule masquée
        var measured: Bool      // masque personne réellement calculé pour cette vue
    }

    private var reference: Reference?
    private var candidate: Reference?
    private var pending: (trigger: Trigger, view: Reference?)?
    private var fallback: Fallback?
    private var attempts = 0
    private var retries = 0
    private var lastAttempt = -Double.infinity
    private var lastClearShot = -Double.infinity
    private var clearStreak = 0

    var hasReference: Bool { reference != nil }
    var referenceSignature: [UInt8]? { reference?.signature }
    var inFlight: Bool { pending != nil }
    /// Un secours attend une meilleure vue : le masque en direct est utile.
    var seeking: Bool { fallback.map { !$0.usable } ?? false }

    /// Analyse plus fréquente seulement pendant la recherche d'une vue dégagée.
    func analysisInterval(constrained: Bool) -> Double { Self.analysisInterval(seeking: seeking, constrained: constrained) }
    static func analysisInterval(seeking: Bool, constrained: Bool) -> Double {
        seeking && !constrained ? 0.5 : SlideChange.analysisInterval
    }

    /// Une observation non prête (cadrage pas encore stable, capture auto coupée)
    /// prépare la confirmation sans jamais déclencher de photo.
    mutating func observe(_ o: Observation) -> Trigger? {
        guard pending == nil else { return nil }
        guard let signature = o.signature, SlideChange.valid(signature), !SlideVisibility.isBlank(signature) else {
            candidate = nil; clearStreak = 0
            return nil
        }
        let current = Reference(signature: signature, mask: SlideVisibility.normalized(o.occlusion),
                                measured: o.occlusion?.count == SlideChange.count)
        guard let reference else { return confirm(current, as: .firstSlide, ready: o.ready) }
        switch SlideVisibility.compare(reference.signature, maskA: reference.mask, current.signature, maskB: current.mask) {
        case .different:
            clearStreak = 0
            return confirm(current, as: .newSlide, ready: o.ready)
        case .unknown:
            candidate = nil; clearStreak = 0
            return nil
        case .same:
            candidate = nil
            guard o.ready else { clearStreak = 0; return nil }
            return improvement(current, time: o.time)
        }
    }

    /// Une étape de confirmation est en cours (pour l'anneau de progression).
    var confirming: Bool { candidate != nil || clearStreak > 0 }

    private mutating func confirm(_ current: Reference, as trigger: Trigger, ready: Bool) -> Trigger? {
        if let previous = candidate,
           SlideVisibility.compare(previous.signature, maskA: previous.mask, current.signature, maskB: current.mask) == .same {
            guard ready else { candidate = current; return nil }
            candidate = nil
            return trigger
        }
        candidate = current
        return nil
    }

    private mutating func improvement(_ current: Reference, time: Double) -> Trigger? {
        guard let fallback, !fallback.usable else { clearStreak = 0; return nil }
        if fallback.obscured > Self.clearOcclusion {
            // Sans masque en direct, aucune preuve d'une vue plus dégagée : attendre.
            guard current.measured else { clearStreak = 0; return nil }
            let live = SlideVisibility.occludedFraction(current.mask)
            let fullyClear = live <= Self.clearOcclusion
            let better = fullyClear || live + Self.improvementMargin < fallback.obscured
            clearStreak = better ? clearStreak + 1 : 0
            guard clearStreak >= Self.clearStreakRequired else { return nil }
            if attempts < Self.maxBetterViewAttempts {
                let delay = Self.betterViewBackoff[min(attempts, Self.betterViewBackoff.count - 1)]
                return time - lastAttempt >= delay ? .betterView : nil
            }
            return fullyClear && time - lastClearShot >= Self.clearViewCooldown ? .betterView : nil
        }
        clearStreak = 0
        guard retries < Self.retryDelays.count, time - lastAttempt >= Self.retryDelays[retries] else { return nil }
        return .retry
    }

    /// À appeler quand la photo est réellement demandée au capteur.
    mutating func captureBegan(_ trigger: Trigger, signature: [UInt8]?, occlusion: [UInt8]?, time: Double) {
        let view = signature.flatMap {
            SlideChange.valid($0) ? Reference(signature: $0, mask: SlideVisibility.normalized(occlusion),
                                              measured: occlusion?.count == SlideChange.count) : nil
        }
        pending = (trigger, view)
        candidate = nil
        clearStreak = 0
        switch trigger {
        case .firstSlide, .newSlide:
            fallback = nil; attempts = 0; retries = 0; lastAttempt = time
        case .betterView:
            attempts += 1; lastAttempt = time
            if view?.measured == true, SlideVisibility.occludedFraction(view?.mask) <= Self.clearOcclusion { lastClearShot = time }
        case .retry:
            retries += 1; lastAttempt = time
        case .manual:
            break
        }
    }

    /// Fin de la prise (photo remise et évaluée, ou échec). Un échec laisse la
    /// référence intacte : le changement sera de nouveau confirmé puis repris.
    mutating func captureEnded(success: Bool) {
        guard let current = pending else { return }
        pending = nil
        guard success, let view = current.view else { return }
        switch current.trigger {
        case .firstSlide, .newSlide, .manual:
            reference = view
        case .betterView, .retry:
            if reference == nil ||
                SlideVisibility.occludedFraction(view.mask) < SlideVisibility.occludedFraction(reference?.mask) {
                reference = view
            }
        }
    }

    /// État du secours tenu par le service caméra (nil : aucun secours en attente).
    mutating func updateFallback(_ value: Fallback?) {
        fallback = value
        if value == nil || value?.usable == true { attempts = 0; retries = 0; clearStreak = 0 }
    }

    /// Cadre perdu, zoom, pause : la confirmation repart de zéro, la dernière prise est gardée.
    mutating func forgetObservations() {
        candidate = nil
        clearStreak = 0
    }

    /// Nouvelle destination : aucune comparaison avec un autre carnet.
    mutating func reset() { self = SlideCaptureEngine() }
}

/// RG-153 — Cadence du capteur en mode cours. Aucune analyse n'a besoin de plus de
/// 2 images par seconde : l'écran assombri (veille) ne garde que de quoi analyser.
enum CourseSensorPolicy {
    /// Images par seconde demandées au capteur ; nil : cadence d'origine du format
    /// (aperçu visible et fluide). `pressure` : 0 nominal, 1 modérée, 2 sérieuse,
    /// 3 critique (AVCaptureDevice.SystemPressureState).
    static func frameRate(visible: Bool, seeking: Bool, pressure: Int, lowPower: Bool) -> Double? {
        if pressure >= 3 { return seeking ? 4 : 2 }
        if pressure == 2 { return seeking ? 6 : 4 }
        if !visible { return seeking ? 10 : lowPower ? 4 : 5 }
        return nil
    }

    /// Cadence réellement applicable dans les plages du format actif (nil : aucune plage).
    static func clamp(_ fps: Double, ranges: [ClosedRange<Double>]) -> Double? {
        guard fps.isFinite, fps > 0 else { return nil }
        if let inside = ranges.first(where: { $0.contains(fps) }) { return min(max(fps, inside.lowerBound), inside.upperBound) }
        // Au plus près au-dessus (plus économe qu'au-dessous serait impossible).
        let above = ranges.filter { $0.lowerBound > fps }.map(\.lowerBound).min()
        let below = ranges.filter { $0.upperBound < fps }.map(\.upperBound).max()
        return above ?? below
    }

    /// Orientation de la mémoire tampon pour un angle de rotation de capture (0/90/180/270).
    static func quarterTurns(angle: Double) -> Int {
        guard angle.isFinite else { return 0 }
        return ((Int((angle / 90).rounded()) % 4) + 4) % 4
    }

    /// Point normalisé de la mémoire tampon (origine en haut à gauche) vers l'image
    /// redressée par `turns` quarts de tour horaires (repère du masque Vision).
    static func uprightPoint(x: Double, y: Double, turns: Int) -> (x: Double, y: Double) {
        switch ((turns % 4) + 4) % 4 {
        case 1: return (1 - y, x)
        case 2: return (1 - x, 1 - y)
        case 3: return (y, 1 - x)
        default: return (x, y)
        }
    }
}

/// RG-159 : indice de pixel sûr. Un point non fini ou hors image (quadrilatère presque
/// dégénéré) donne le bord le plus proche au lieu d'un plantage de conversion Int.
enum PixelIndex {
    static func clamped(_ value: Double, count: Int) -> Int {
        guard count > 0 else { return 0 }
        guard value.isFinite else { return 0 }
        return Int(min(Double(count - 1), max(0, value.rounded(.down))))
    }
}
