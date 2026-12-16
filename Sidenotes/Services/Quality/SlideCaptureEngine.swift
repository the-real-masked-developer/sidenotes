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
    /// RG-180 : `threshold` = seuil de capture réglé (au plus 1) ; un réglage plus sensible
    /// cherche la silhouette plus tôt, pour qu'une personne ne compte jamais comme changement.
    static func mayHideSomeone(_ reference: [UInt8], _ current: [UInt8], threshold: Double = 1) -> Bool {
        guard SlideChange.valid(reference), SlideChange.valid(current), reference.count == current.count else { return false }
        let n = SlideChange.count, floor = min(max(threshold, 0.000_1), 1)
        return SlideChange.luminanceScore(Array(reference.prefix(n)), Array(current.prefix(n)), floor: floor) >= floor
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
    /// `threshold` (RG-180) : seuil sur la mesure normalisée ; 1 = règle d'origine.
    static func compare(_ a: [UInt8], maskA: [UInt8]?, _ b: [UInt8], maskB: [UInt8]?,
                        threshold: Double = 1) -> Comparison {
        guard let value = score(a, maskA: maskA, b, maskB: maskB, floor: threshold) else { return .unknown }
        return value >= threshold ? .different : .same
    }

    /// RG-180 : mesure continue du changement sur les cellules visibles des deux côtés
    /// (1 = règle d'origine ; nil = trop masqué pour conclure). Plus grande des mesures de
    /// luminance, couleur et détails fins. `floor` : seuil de décision, calcul écourté au-delà.
    static func score(_ a: [UInt8], maskA: [UInt8]?, _ b: [UInt8], maskB: [UInt8]?,
                      floor: Double = 0, unmeasurableColor: Double = .infinity) -> Double? {
        guard SlideChange.valid(a), SlideChange.valid(b), a.count == b.count else { return nil }
        let ma = normalized(maskA), mb = normalized(maskB)
        guard ma != nil || mb != nil else { return SlideChange.score(a, b, floor: floor) }
        let n = SlideChange.count
        let blocked = union(ma, mb) ?? [UInt8](repeating: 0, count: n)
        let visible = blocked.reduce(0) { $0 + ($1 == 0 ? 1 : 0) }
        guard Double(visible) >= Double(n) * minimumVisible else { return nil }
        var best = luminanceScore(Array(a.prefix(n)), Array(b.prefix(n)), maskA: ma, maskB: mb, floor: floor)
        if floor > 0, best >= floor { return best }
        best = max(best, CourseColorEvidence.score(a, b, maskA: ma, maskB: mb, floor: floor, unmeasurable: unmeasurableColor))
        if floor > 0, best >= floor { return best }
        return max(best, CourseDetailEvidence.score(a, b, maskA: ma, maskB: mb, floor: floor))
    }

    /// Même règle que SlideChange.luminanceDiffers (compensation d'exposition,
    /// bandes de lignes/colonnes, translation d'une cellule, changements locaux),
    /// calculée uniquement sur les cellules visibles des deux côtés.
    static func luminanceDiffers(_ a: [UInt8], _ b: [UInt8], maskA: [UInt8]?, maskB: [UInt8]?) -> Bool {
        luminanceScore(a, b, maskA: maskA, maskB: maskB, floor: 1) >= 1
    }

    /// RG-180 : mesure de luminance sur les cellules visibles, minimum sur les compensations.
    static func luminanceScore(_ a: [UInt8], _ b: [UInt8], maskA: [UInt8]?, maskB: [UInt8]?,
                               floor: Double = 0) -> Double {
        let n = SlideChange.count
        guard a.count == n, b.count == n else { return a != b ? .infinity : 0 }
        let gain = contrastGain(a, b, maskA: maskA, maskB: maskB)
        var best = Double.infinity
        for dy in -1...1 {
            for dx in -1...1 {
                best = min(best, changeScore(a, b, maskA: maskA, maskB: maskB, gain: 1, dx: dx, dy: dy))
                if best < floor { return best }
                best = min(best, changeScore(a, b, maskA: maskA, maskB: maskB, gain: gain, dx: dx, dy: dy))
                if best < floor { return best }
            }
        }
        return best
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

    private static func changeScore(_ a: [UInt8], _ b: [UInt8], maskA: [UInt8]?, maskB: [UInt8]?,
                                    gain: Double, dx: Int, dy: Int) -> Double {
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
        return ChangeRegions.score(regions, minRegion: 5, total: 20, dense: 24)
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
    /// RG-181 : 2 observations concordantes pour une nouvelle diapo (règle d'origine). Quand
    /// quelqu'un est devant l'écran, la vue doit en plus rester stable `occludedHold` secondes
    /// (une silhouette mal découpée ou son ombre bougent), et `burstHold` après une rafale.
    static let confirmations = 2
    static let occludedHold: Double = 2
    static let burstHold: Double = 10
    /// Rafale : au moins `burstShots` nouvelles diapos prises en `burstWindow` secondes.
    static let burstShots = 3
    static let burstWindow: Double = 120
    /// Zone autour d'une personne où un changement peut venir d'elle (ombre portée, bras) :
    /// un changement seulement là exige `burstHold` secondes de vue stable.
    static let nearPersonRadius = 12

    private struct Reference: Sendable {
        var signature: [UInt8]
        var mask: [UInt8]?      // normalisé : nil si aucune cellule masquée
        var measured: Bool      // masque personne réellement calculé pour cette vue
    }

    private var reference: Reference?
    private var candidate: Reference?
    /// RG-181 : observations concordantes déjà vues pour le candidat (1 = le candidat seul),
    /// et instant de sa première observation.
    private var candidateStreak = 0
    private var candidateSince: Double?
    /// RG-181 : instants des dernières prises de nouvelles diapos (fenêtre anti-rafale).
    private var recentShots: [Double] = []
    private var pending: (trigger: Trigger, view: Reference?)?
    private var fallback: Fallback?
    private var attempts = 0
    private var retries = 0
    private var lastAttempt = -Double.infinity
    private var lastClearShot = -Double.infinity
    private var clearStreak = 0

    /// RG-180 : seuil de capture réglé par l'utilisateur (1 = règle d'origine). Ne s'applique
    /// qu'à la comparaison avec la dernière photo ; la cohérence de deux vues reste d'origine.
    var threshold: Double = 1
    /// Jauge affichée : calcule la mesure exacte même sous le seuil (sinon calcul écourté).
    var measuring = false
    /// Dernière mesure par rapport à la dernière photo (nil : pas encore de photo, pas de diapo
    /// visible, ou diapo trop masquée pour conclure).
    private(set) var lastScore: Double?
    private(set) var lastScoreHidden = false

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
            lastScore = nil; lastScoreHidden = false
            return nil
        }
        let current = Reference(signature: signature, mask: SlideVisibility.normalized(o.occlusion),
                                measured: o.occlusion?.count == SlideChange.count)
        guard let reference else {
            lastScore = nil; lastScoreHidden = false
            return confirm(current, as: .firstSlide, ready: o.ready, time: o.time)
        }
        let limit = Self.validThreshold(threshold)
        let value = SlideVisibility.score(reference.signature, maskA: reference.mask, current.signature,
                                          maskB: current.mask, floor: measuring ? 0 : limit)
        lastScore = value
        lastScoreHidden = value == nil
        let comparison: SlideVisibility.Comparison = value.map { $0 >= limit ? .different : .same } ?? .unknown
        switch comparison {
        case .different:
            clearStreak = 0
            return confirm(current, as: .newSlide, ready: o.ready, time: o.time)
        case .unknown:
            candidate = nil; clearStreak = 0
            return nil
        case .same:
            candidate = nil
            guard o.ready else { clearStreak = 0; return nil }
            return improvement(current, time: o.time)
        }
    }

    static func validThreshold(_ value: Double) -> Double {
        value.isFinite && value > 0 ? min(max(value, CaptureSensitivity.minimumThreshold), CaptureSensitivity.maximumThreshold) : 1
    }

    /// Une étape de confirmation est en cours (pour l'anneau de progression).
    var confirming: Bool { candidate != nil || clearStreak > 0 }
    /// Frein anti-rafale actif à l'instant `now` (diagnostic, tests).
    func braking(at now: Double) -> Bool { Self.isBurst(recentShots, now: now) }

    private mutating func confirm(_ current: Reference, as trigger: Trigger, ready: Bool, time: Double) -> Trigger? {
        if let previous = candidate, coherent(previous, current, as: trigger) {
            candidateStreak += 1
            candidate = current
            guard ready, stableEnough(previous, current, as: trigger, time: time) else { return nil }
            candidate = nil
            candidateStreak = 0
            candidateSince = nil
            return trigger
        }
        candidate = current
        candidateStreak = 1
        candidateSince = time
        return nil
    }

    /// Deux vues successives montrent-elles la même chose ? Règle d'origine, plus (RG-181) : pour une
    /// vraie nouvelle diapo (changement loin des personnes), la partie de l'écran loin des personnes
    /// suffit. Un prof qui bouge sans arrêt devant ne fait donc jamais rater une diapo.
    private func coherent(_ previous: Reference, _ current: Reference, as trigger: Trigger) -> Bool {
        if SlideVisibility.compare(previous.signature, maskA: previous.mask, current.signature, maskB: current.mask) == .same {
            return true
        }
        guard trigger == .newSlide, Self.occluded(previous, current), !changeOnlyNearPeople(current),
              let far = Self.farScore(previous, current, floor: 1) else { return false }
        return far < 1
    }

    private static func occluded(_ a: Reference, _ b: Reference) -> Bool {
        SlideVisibility.occludedFraction(a.mask) > clearOcclusion || SlideVisibility.occludedFraction(b.mask) > clearOcclusion
    }

    /// Mesure du changement en écartant une zone autour des personnes des deux vues : la plus
    /// large possible (12, 6 puis 3 cases) qui laisse assez de diapo visible ; nil sinon.
    private static func farScore(_ a: Reference, _ b: Reference, floor: Double) -> Double? {
        for radius in [nearPersonRadius, nearPersonRadius / 2, nearPersonRadius / 4] where radius > 0 {
            let ma = a.mask.map { SlideVisibility.dilated($0, radius: radius) }
            let mb = b.mask.map { SlideVisibility.dilated($0, radius: radius) }
            // Couleur non mesurable sur cette zone réduite : elle ne compte pas (luminance et détails décident).
            if let value = SlideVisibility.score(a.signature, maskA: ma, b.signature, maskB: mb, floor: floor,
                                                 unmeasurableColor: 0) {
                return value
            }
        }
        return nil
    }

    /// RG-181 : 2 observations concordantes (règle d'origine). Pour une nouvelle diapo vue
    /// alors que quelqu'un est devant l'écran, la vue doit aussi être restée stable 2 s, et 10 s
    /// après une rafale de prises : une silhouette mal découpée ou son ombre ne passent plus pour
    /// une diapo à chaque pause. Sans personne devant, rien ne change.
    private func stableEnough(_ previous: Reference, _ current: Reference, as trigger: Trigger, time: Double) -> Bool {
        guard candidateStreak >= Self.confirmations else { return false }
        guard trigger == .newSlide, Self.occluded(previous, current) else { return true }
        let held = time - (candidateSince ?? time)
        let hold = Self.isBurst(recentShots, now: time) || changeOnlyNearPeople(current) ? Self.burstHold : Self.occludedHold
        return held >= hold
    }

    /// RG-181 : le changement par rapport à la dernière photo disparaît-il quand on écarte aussi une
    /// large zone autour des personnes ? Alors il peut venir d'elles (ombre, bras), pas de la diapo.
    private func changeOnlyNearPeople(_ current: Reference) -> Bool {
        guard let reference else { return false }
        let limit = Self.validThreshold(threshold)
        // Personne trop grande pour juger loin d'elle : règle normale (ne jamais rater une diapo).
        guard let far = Self.farScore(reference, current, floor: limit) else { return false }
        return far < limit
    }

    /// Au moins `burstShots` prises de nouvelles diapos dans les `burstWindow` dernières secondes.
    static func isBurst(_ shots: [Double], now: Double) -> Bool {
        shots.filter { now - $0 <= burstWindow && now >= $0 }.count >= burstShots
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
        candidateStreak = 0
        candidateSince = nil
        clearStreak = 0
        switch trigger {
        case .firstSlide, .newSlide:
            fallback = nil; attempts = 0; retries = 0; lastAttempt = time
            recentShots = recentShots.filter { time - $0 <= Self.burstWindow } + [time]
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
        candidateStreak = 0
        candidateSince = nil
        clearStreak = 0
    }

    /// Nouvelle destination : aucune comparaison avec un autre carnet.
    /// Le réglage de sensibilité (RG-180) et l'état de la jauge sont gardés.
    mutating func reset() {
        let (keptThreshold, keptMeasuring) = (threshold, measuring)
        self = SlideCaptureEngine()
        threshold = keptThreshold
        measuring = keptMeasuring
    }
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

/// RG-180 — Sensibilité de la capture automatique, réglée par un curseur sur la même échelle
/// que la jauge « changement perçu » (0…100, logarithmique comme un vu-mètre).
/// Niveau 50 = règle d'origine (mesure normalisée 1). Sous 50, une décade ≈ 38 niveaux (0,05 → 0) ;
/// au-dessus, l'échelle s'étire jusqu'à 400 → 100 pour séparer une ligne ajoutée (≈ 20) d'une
/// nouvelle diapo entière. Curseur 20…85 : seuil ÷6 (très sensible) à ×66 (peu sensible).
enum CaptureSensitivity {
    static let key = "lecture.captureSensitivity"
    static let standardLevel: Double = 50
    static let levelRange: ClosedRange<Double> = 20...85
    static let minimumThreshold = threshold(level: 20)
    static let maximumThreshold = threshold(level: 85)
    private static let lowBase: Double = 20
    private static let highBase: Double = 400

    /// Seuil (mesure normalisée) d'un niveau de curseur ; hors bornes ou invalide : règle d'origine.
    static func threshold(level: Double) -> Double {
        guard level.isFinite else { return 1 }
        let l = min(max(level, levelRange.lowerBound), levelRange.upperBound)
        return pow(l < standardLevel ? lowBase : highBase, (l - standardLevel) / standardLevel)
    }

    /// Niveau affiché (0…100) d'une mesure ; nil si inconnue.
    static func level(score: Double?) -> Double? {
        guard let score, !score.isNaN else { return nil }
        guard score > 0 else { return 0 }
        guard score.isFinite else { return 100 }
        let base = score < 1 ? lowBase : highBase
        return min(100, max(0, standardLevel + standardLevel * log(score) / log(base)))
    }

    /// Niveau enregistré, borné ; règle d'origine si absent ou illisible.
    static func storedLevel(_ value: Any?) -> Double {
        guard let number = value as? Double, number.isFinite else { return standardLevel }
        return min(max(number, levelRange.lowerBound), levelRange.upperBound)
    }
}
