import Foundation

/// Autotest du rendu (Réglages › Pages) : outils de vérification, référence processeur du trait
/// et rapport texte. Calculs purs, sans Metal ni UIKit (testés dans QualityChecks).
/// Les vérifications sur la carte graphique vivent dans `RenderSelfTestCases` (appareil seulement) :
/// les tests XCTest physiques les appellent, il n'en existe qu'une copie, compilée par chaque IPA.

/// Échec d'une vérification : message lisible et ligne du fichier de la vérification.
struct RenderSelfTestFailure: Error, Equatable, Sendable {
    let message: String
    let line: Int

    init(_ message: String, line: Int = #line) {
        self.message = message
        self.line = line
    }
}

/// Vérification impossible sur cet appareil (rien n'a été vérifié, ce n'est pas un échec).
enum RenderSelfTestSkip: Error, Equatable, Sendable {
    case unavailable
    case simulator

    var reason: String {
        switch self {
        case .unavailable: return "Metal 4 indisponible sur cet appareil"
        case .simulator: return "simulateur : la carte graphique n'exécute pas Metal 4"
        }
    }
}

/// Vérifications d'une suite d'autotest. Statiques, donc appelables sans préfixe dans la suite.
protocol RenderSelfTestSuite {}

extension RenderSelfTestSuite {
    static func need<T>(_ value: T?, _ label: @autoclosure () -> String, line: Int = #line) throws -> T {
        guard let value else { throw RenderSelfTestFailure("absent : \(label())", line: line) }
        return value
    }

    static func check(_ condition: Bool, _ label: @autoclosure () -> String, line: Int = #line) throws {
        guard condition else { throw RenderSelfTestFailure("faux : \(label())", line: line) }
    }

    static func checkEqual<T: Equatable>(_ actual: T, _ expected: T, _ label: @autoclosure () -> String,
                                         line: Int = #line) throws {
        guard actual != expected else { return }
        throw RenderSelfTestFailure("\(label()) : obtenu \(RenderSelfTestReport.describe(actual)), attendu \(RenderSelfTestReport.describe(expected))",
                                    line: line)
    }

    /// Tableaux (pixels) : le premier écart et le nombre d'écarts, pas les deux tableaux entiers.
    static func checkEqual<T: Equatable>(_ actual: [T], _ expected: [T], _ label: @autoclosure () -> String,
                                         line: Int = #line) throws {
        guard actual != expected else { return }
        guard actual.count == expected.count else {
            throw RenderSelfTestFailure("\(label()) : \(actual.count) valeurs au lieu de \(expected.count)", line: line)
        }
        let differences = zip(actual, expected).filter { $0.0 != $0.1 }.count
        let first = zip(actual, expected).enumerated().first { $0.element.0 != $0.element.1 }?.offset ?? 0
        let detail = actual.count <= 8
            ? "obtenu \(RenderSelfTestReport.describe(actual)), attendu \(RenderSelfTestReport.describe(expected))"
            : "\(differences) écart(s) sur \(actual.count), premier à l'indice \(first) : \(actual[first]) au lieu de \(expected[first])"
        throw RenderSelfTestFailure("\(label()) : \(detail)", line: line)
    }

    static func checkNear<T: FloatingPoint>(_ actual: T, _ expected: T, accuracy: T,
                                            _ label: @autoclosure () -> String, line: Int = #line) throws {
        guard actual.isFinite, expected.isFinite, abs(actual - expected) <= accuracy else {
            throw RenderSelfTestFailure("\(label()) : obtenu \(actual), attendu \(expected) ± \(accuracy)", line: line)
        }
    }
}

struct RenderSelfTestResult: Equatable, Sendable {
    enum Outcome: Equatable, Sendable {
        case passed
        case failed(String)
        case skipped(String)
    }
    let id: String
    let title: String
    let outcome: Outcome
    let milliseconds: Double
    /// Mesure complémentaire d'une vérification réussie (écart de pixels…), sinon nil.
    var detail: String? = nil
}

/// Durées d'une opération répétée (millisecondes), avec le budget d'une image si pertinent.
struct RenderSelfTestTiming: Equatable, Sendable {
    let name: String
    let samples: [Double]
    let budget: Double?
    let note: String
}

struct RenderSelfTestTimingSummary: Equatable, Sendable {
    let count: Int
    let mean: Double
    let median: Double
    let p95: Double
    let max: Double
    /// Part des répétitions au-delà du budget (0…1) ; nil sans budget.
    let overBudget: Double?
}

/// Contexte de l'autotest, relevé au début (et l'état thermique aussi à la fin).
struct RenderSelfTestInfo: Equatable, Sendable {
    var start: Date
    var device: String
    var system: String
    var appVersion: String
    var engine: String
    var energyProfile: String
    var gpu: String
    var metal4: Bool
    var maxFPS: Int
    var thermalStart: Int
    var thermalEnd: Int
    var lowPower: Bool
}

enum RenderSelfTestReport {
    static func counts(_ results: [RenderSelfTestResult]) -> (passed: Int, failed: Int, skipped: Int) {
        var passed = 0, failed = 0, skipped = 0
        for result in results {
            switch result.outcome {
            case .passed: passed += 1
            case .failed: failed += 1
            case .skipped: skipped += 1
            }
        }
        return (passed, failed, skipped)
    }

    /// « 22 réussis · 0 échec · 1 ignoré ».
    static func headline(_ results: [RenderSelfTestResult]) -> String {
        let c = counts(results)
        func plural(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \(n > 1 ? many : one)" }
        var parts = [plural(c.passed, "réussi", "réussis"), plural(c.failed, "échec", "échecs")]
        if c.skipped > 0 { parts.append(plural(c.skipped, "ignoré", "ignorés")) }
        return parts.joined(separator: " · ")
    }

    static func verdict(_ results: [RenderSelfTestResult]) -> String {
        let c = counts(results)
        if c.failed > 0 {
            return c.failed == 1 ? "1 problème détecté : envoie ce rapport à l'assistant."
                                 : "\(c.failed) problèmes détectés : envoie ce rapport à l'assistant."
        }
        if c.passed == 0 { return "Rien n'a pu être vérifié sur cet appareil." }
        if c.skipped > 0 { return "Aucun problème sur ce qui a pu être vérifié." }
        return "Tout est conforme."
    }

    /// Médiane et 95e centile au rang le plus proche ; nil sans valeur finie.
    static func summarize(_ samples: [Double], budget: Double?) -> RenderSelfTestTimingSummary? {
        let values = samples.filter { $0.isFinite && $0 >= 0 }.sorted()
        guard !values.isEmpty else { return nil }
        func rank(_ p: Double) -> Double {
            let index = Int((p * Double(values.count)).rounded(.up)) - 1
            return values[min(values.count - 1, Swift.max(0, index))]
        }
        let over = budget.flatMap { b in b > 0 ? Double(values.filter { $0 > b }.count) / Double(values.count) : nil }
        return RenderSelfTestTimingSummary(count: values.count, mean: values.reduce(0, +) / Double(values.count),
                                           median: rank(0.5), p95: rank(0.95), max: values[values.count - 1],
                                           overBudget: over)
    }

    static func text(info: RenderSelfTestInfo, results: [RenderSelfTestResult],
                     timings: [RenderSelfTestTiming], end: Date) -> String {
        let n = EnergyTraceReport.number
        var lines = [
            "Sidenotes · autotest du rendu",
            "Début : \(EnergyTraceReport.stamp(info.start)) · durée \(EnergyTraceReport.duration(end.timeIntervalSince(info.start)))",
            "Appareil : \(info.device) · \(info.system) · app \(info.appVersion)",
            "Carte graphique : \(info.gpu) · Metal 4 \(info.metal4 ? "oui" : "non") · écran \(info.maxFPS) i/s",
            "Réglages : moteur \(info.engine) · profil \(info.energyProfile)\(info.lowPower ? " · mode économie d'énergie" : "")",
            "Température : \(EnergyTraceReport.thermalName(info.thermalStart)) → \(EnergyTraceReport.thermalName(info.thermalEnd))",
            "",
            "Résultat : \(headline(results))",
            verdict(results),
            "",
            "Vérifications",
        ]
        for result in results {
            let time = n(result.milliseconds, 0) + " ms"
            switch result.outcome {
            case .passed:
                lines.append("  OK      \(result.id) · \(result.title) (\(time))\(result.detail.map { " · \($0)" } ?? "")")
            case .failed(let message):
                lines.append("  ÉCHEC   \(result.id) · \(result.title) (\(time))")
                lines.append("          \(message)")
            case .skipped(let reason):
                lines.append("  IGNORÉ  \(result.id) · \(result.title) : \(reason)")
            }
        }
        if !timings.isEmpty {
            lines += ["", "Temps mesurés (millisecondes)"]
            for timing in timings {
                guard let s = summarize(timing.samples, budget: timing.budget) else {
                    lines.append("  \(timing.name) : aucune mesure")
                    continue
                }
                var row = "  \(timing.name) : moyenne \(n(s.mean, 2)) · médiane \(n(s.median, 2)) · 95 % \(n(s.p95, 2)) · max \(n(s.max, 2)) (\(s.count) fois)"
                if let budget = timing.budget, let over = s.overBudget {
                    row += " · budget \(n(budget, 2)) dépassé \(EnergyTraceReport.percent(over))"
                }
                lines.append(row)
                if !timing.note.isEmpty { lines.append("    \(timing.note)") }
            }
        }
        if info.thermalStart >= 2 || info.lowPower {
            lines += ["", "Attention : appareil chaud ou en économie d'énergie au départ, les temps peuvent être plus longs."]
        }
        lines += ["", "Ce rapport ne contient ni tes notes ni tes images : seulement des dessins de test générés par l'app."]
        return lines.joined(separator: "\n") + "\n"
    }

    /// Nom de fichier sans espace ni accent : « autotest-rendu-2026-12-16-1805.txt ».
    static func fileName(start: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: start)
        let date = String(format: "%04d-%02d-%02d-%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
        return "autotest-rendu-\(date).txt"
    }

    /// Description courte d'une valeur (au plus 120 caractères).
    static func describe<T>(_ value: T) -> String {
        let text = String(describing: value)
        return text.count <= 120 ? text : String(text.prefix(117)) + "…"
    }
}

/// Réplique processeur exacte du noyau `sidenotes_live_stroke` (LiveStroke.metal) : mêmes formules,
/// en Float. Référence indépendante de la carte graphique pour l'autotest (pixels du trait en direct).
enum LiveStrokeReference {
    struct Segment: Equatable, Sendable {
        let ax: Float, ay: Float, ra: Float
        let bx: Float, by: Float, rb: Float
    }

    /// Segments du plan sans lissage (`LiveStrokePlan`, smoothCurves faux) : un point isolé pour le
    /// premier échantillon, puis chaque échantillon relié au précédent ; la queue part du dernier stable.
    static func polyline(settled: [(x: Float, y: Float, r: Float)],
                         tail: [(x: Float, y: Float, r: Float)] = []) -> [Segment] {
        var result: [Segment] = []
        var previous: (x: Float, y: Float, r: Float)?
        for point in settled + tail {
            let a = previous ?? point
            result.append(Segment(ax: a.x, ay: a.y, ra: a.r, bx: point.x, by: point.y, rb: point.r))
            previous = point
        }
        return result
    }

    /// `length` du langage Metal.
    static func length(_ x: Float, _ y: Float) -> Float { (x * x + y * y).squareRoot() }

    /// Distance signée à l'enveloppe des disques le long du segment (rayon linéaire).
    static func distance(_ px: Float, _ py: Float, _ s: Segment) -> Float {
        let dx = s.bx - s.ax, dy = s.by - s.ay
        let lengthD = (dx * dx + dy * dy).squareRoot()
        let dr = s.rb - s.ra
        if lengthD < 1e-5 || abs(dr) >= lengthD {
            return s.rb >= s.ra ? length(px - s.bx, py - s.by) - s.rb : length(px - s.ax, py - s.ay) - s.ra
        }
        let axisX = dx / lengthD, axisY = dy / lengthD
        let qx = px - s.ax, qy = py - s.ay
        let u = qx * axisX + qy * axisY
        let h = length(qx - u * axisX, qy - u * axisY)
        let denominator = Swift.max(lengthD * lengthD - dr * dr, 1e-8).squareRoot()
        let t = Swift.min(Swift.max(u + h * dr / denominator, 0), lengthD)
        return length(qx - t * axisX, qy - t * axisY) - (s.ra + dr * t / lengthD)
    }

    static func coverage(_ px: Float, _ py: Float, _ s: Segment) -> Float {
        let lowerX = Swift.min(s.ax - s.ra, s.bx - s.rb) - 1, lowerY = Swift.min(s.ay - s.ra, s.by - s.rb) - 1
        let upperX = Swift.max(s.ax + s.ra, s.bx + s.rb) + 1, upperY = Swift.max(s.ay + s.ra, s.by + s.rb) + 1
        if px < lowerX || py < lowerY || px > upperX || py > upperY { return 0 }
        let d = distance(px, py, s)
        if d <= -0.75 { return 1 }
        if d >= 0.75 { return 0 }
        let offsets: [(Float, Float)] = [(-0.375, -0.125), (0.125, -0.375), (0.375, 0.125), (-0.125, 0.375)]
        var total: Float = 0
        for (ox, oy) in offsets {
            total += Swift.min(Swift.max(0.5 - 2 * distance(px + ox, py + oy, s), 0), 1)
        }
        return total * 0.25
    }

    /// Couverture R8 d'une tuile (origine en pixels), maximum sur tous les segments.
    static func raster(originX: Int, originY: Int, width: Int, height: Int, segments: [Segment]) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: Swift.max(0, width * height))
        for y in 0..<height {
            for x in 0..<width {
                let px = Float(originX + x) + 0.5, py = Float(originY + y) + 0.5
                var value: Float = 0
                for segment in segments where value < 1 {
                    value = Swift.max(value, coverage(px, py, segment))
                }
                bytes[y * width + x] = UInt8((Swift.min(Swift.max(value, 0), 1) * 255).rounded())
            }
        }
        return bytes
    }

    /// Écart entre la couverture de la carte graphique et la référence : maximum et nombre de pixels
    /// différant de plus d'un niveau (l'arrondi 8 bits peut différer d'un niveau).
    static func compare(_ actual: [UInt8], _ expected: [UInt8]) -> (maxDifference: Int, beyondOne: Int)? {
        guard actual.count == expected.count else { return nil }
        var maximum = 0, beyond = 0
        for (a, b) in zip(actual, expected) {
            let d = abs(Int(a) - Int(b))
            maximum = Swift.max(maximum, d)
            if d > 1 { beyond += 1 }
        }
        return (maximum, beyond)
    }
}

/// Demi-flottants IEEE 754 (16 bits) des textures RGBA16F, sans le type `Float16`
/// (absent de la version Mac pour processeur Intel).
enum RenderSelfTestHalf {
    static func value(_ bits: UInt16) -> Float {
        let sign: Float = bits & 0x8000 != 0 ? -1 : 1
        let exponent = Int((bits >> 10) & 0x1F)
        let mantissa = Float(bits & 0x3FF)
        switch exponent {
        case 0: return sign * mantissa / 1024 * pow(2, -14)
        case 31: return mantissa == 0 ? sign * .infinity : .nan
        default: return sign * (1 + mantissa / 1024) * pow(2, Float(exponent - 15))
        }
    }

    /// Valeurs normales et zéro (arrondi au plus proche) ; suffisant pour les couleurs de test.
    static func bits(_ value: Float) -> UInt16 {
        guard value.isFinite else { return value.isNaN ? 0x7E00 : (value < 0 ? 0xFC00 : 0x7C00) }
        let sign: UInt16 = value < 0 || (value == 0 && value.sign == .minus) ? 0x8000 : 0
        let magnitude = abs(value)
        guard magnitude >= pow(2, -14) else { return sign }
        guard magnitude < 65520 else { return sign | 0x7C00 }
        var exponent = Int(floor(log2(magnitude)))
        var mantissa = Int(((magnitude / pow(2, Float(exponent)) - 1) * 1024).rounded())
        if mantissa == 1024 { mantissa = 0; exponent += 1 }
        return sign | UInt16(exponent + 15) << 10 | UInt16(mantissa)
    }
}
