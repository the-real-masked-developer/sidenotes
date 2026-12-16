import Foundation

/// Mesure d'énergie automatique (Réglages › Pages) : l'app écrit elle-même la même page avec les deux
/// moteurs, sans que l'utilisateur touche l'iPad. Calculs purs (testés dans QualityChecks) : script
/// d'écriture déterministe, ordre des phases et rapport comparatif. Le pilotage vit dans `EnergyBenchRunner`.

enum EnergyBenchEngine: String, Equatable, Sendable {
    case normal, metal

    var title: String { self == .normal ? "Normal" : "Metal" }
}

/// Ordre Normal → Metal → Metal → Normal : la chauffe et la baisse de batterie, qui augmentent au fil
/// de la mesure, pèsent autant sur chaque moteur.
struct EnergyBenchPlan: Equatable, Sendable {
    struct Phase: Equatable, Sendable {
        let engine: EnergyBenchEngine
        let seconds: Double
    }

    static let minutesChoices = [5, 10, 15]
    let phases: [Phase]

    /// `minutesPerEngine` : 5, 10 ou 15 (sinon 10). `debugSeconds` (tests de l'interface seulement) :
    /// durée d'une phase en secondes, bornée à 3…60.
    init(minutesPerEngine: Int, debugSeconds: Int? = nil) {
        let minutes = Self.minutesChoices.contains(minutesPerEngine) ? minutesPerEngine : 10
        let half = debugSeconds.map { Double(min(max($0, 3), 60)) } ?? Double(minutes * 60) / 2
        phases = [.normal, .metal, .metal, .normal].map { Phase(engine: $0, seconds: half) }
    }

    var totalSeconds: Double { phases.reduce(0) { $0 + $1.seconds } }
}

/// Un échantillon de stylet rejoué : position dans la page (points), instant depuis le début du trait,
/// pression 0…1. Fréquence de l'Apple Pencil : 240 échantillons par seconde.
struct EnergyBenchSample: Equatable, Sendable {
    let x: Double
    let y: Double
    let t: Double
    let pressure: Double
}

struct EnergyBenchStroke: Equatable, Sendable {
    /// Stylet levé avant ce trait (secondes).
    let pause: Double
    let samples: [EnergyBenchSample]

    var duration: Double { samples.last?.t ?? 0 }
}

/// Écriture cursive simulée : des mots de lettres bouclées, des points sur les i, ligne après ligne,
/// à la vitesse d'une main (environ 150 points par seconde). Toujours la même pour une même page.
enum EnergyBenchScript {
    static let rate = 240.0

    static func page(width: Double, height: Double, seed: UInt64 = 2026) -> [EnergyBenchStroke] {
        guard width.isFinite, height.isFinite, width >= 200, height >= 200 else { return [] }
        var random = SplitMix(seed)
        let left = 56.0, right = width - 40, top = 96.0, bottom = height - 56
        let lineHeight = 36.0, xHeight = 10.0
        var strokes: [EnergyBenchStroke] = []
        var y = top
        var pause = 0.4
        while y <= bottom {
            var x = left
            while true {
                let letters = 2 + Int(random.next() % 7)
                let letterWidth = 8.0 + Double(random.next() % 3)
                let wordWidth = Double(letters) * letterWidth
                guard x + wordWidth <= right else { break }
                var shapes: [Int] = []
                for _ in 0..<letters { shapes.append(Int(random.next() % 4)) }
                let path = word(x: x, baseline: y, letterWidth: letterWidth, xHeight: xHeight, shapes: shapes)
                let speed = 135.0 + Double(random.next() % 40)
                strokes.append(EnergyBenchStroke(pause: pause, samples: resample(path, speed: speed, phase: Double(random.next() % 100) / 100)))
                // Un point sur un « i » de temps en temps : petit trait isolé.
                if random.next() % 3 == 0 {
                    let dot = [(x + wordWidth * 0.4, y - xHeight * 1.8), (x + wordWidth * 0.4 + 1.2, y - xHeight * 1.8 - 0.6)]
                    strokes.append(EnergyBenchStroke(pause: 0.12, samples: resample(dot, speed: 60, phase: 0)))
                }
                x += wordWidth + 12 + Double(random.next() % 6)
                pause = 0.16 + Double(random.next() % 10) / 100
            }
            y += lineHeight
            pause = 0.45
        }
        return strokes
    }

    /// Un mot d'un seul trait : chaque lettre est une boucle « e », une haute boucle « l », un arc « n »
    /// ou un rond « o », reliée à la suivante.
    static func word(x: Double, baseline: Double, letterWidth: Double, xHeight: Double, shapes: [Int]) -> [(Double, Double)] {
        var points: [(Double, Double)] = []
        let steps = 24
        for (index, shape) in shapes.enumerated() {
            let x0 = x + Double(index) * letterWidth
            for k in 0...steps where !(index > 0 && k == 0) {
                let u = Double(k) / Double(steps)
                let angle = u * 2 * Double.pi
                let px: Double, py: Double
                switch shape {
                case 0:   // e : boucle basse
                    px = x0 + letterWidth * u - letterWidth * 0.32 * sin(angle)
                    py = baseline - xHeight * 0.5 * (1 - cos(angle))
                case 1:   // l : haute boucle
                    px = x0 + letterWidth * u - letterWidth * 0.25 * sin(angle)
                    py = baseline - xHeight * 1.25 * (1 - cos(angle))
                case 2:   // n : arc
                    px = x0 + letterWidth * u
                    py = baseline - xHeight * sin(Double.pi * u)
                default:  // o : rond fermé puis liaison
                    px = x0 + letterWidth * (0.5 + 0.42 * sin(angle)) * (u < 0.92 ? 1 : 1 + (u - 0.92) * 6)
                    py = baseline - xHeight * 0.5 * (1 - cos(angle))
                }
                points.append((px, py))
            }
        }
        return points
    }

    /// Échantillons à 240 par seconde le long du tracé, à vitesse donnée ; pression qui monte, ondule
    /// puis retombe, comme un trait réel.
    static func resample(_ path: [(Double, Double)], speed: Double, phase: Double) -> [EnergyBenchSample] {
        guard let first = path.first, speed > 0 else { return [] }
        var lengths = [0.0]
        for i in 1..<max(path.count, 1) where path.count > 1 {
            let dx = path[i].0 - path[i - 1].0, dy = path[i].1 - path[i - 1].1
            lengths.append(lengths[i - 1] + (dx * dx + dy * dy).squareRoot())
        }
        let total = lengths.last ?? 0
        let duration = max(total / speed, 1 / rate)
        let count = max(2, Int((duration * rate).rounded(.up)) + 1)
        var samples: [EnergyBenchSample] = []
        var segment = 1
        for n in 0..<count {
            let t = min(Double(n) / rate, duration)
            let distance = total * t / duration
            var point = first
            if path.count > 1 {
                while segment < path.count - 1, lengths[segment] < distance { segment += 1 }
                let a = path[segment - 1], b = path[segment]
                let span = lengths[segment] - lengths[segment - 1]
                let f = span > 0 ? min(max((distance - lengths[segment - 1]) / span, 0), 1) : 0
                point = (a.0 + (b.0 - a.0) * f, a.1 + (b.1 - a.1) * f)
            }
            let progress = t / duration
            let envelope = min(1, progress * 8, (1 - progress) * 8 + 0.2)
            let pressure = (0.3 + 0.28 * envelope + 0.06 * sin((progress + phase) * 2 * Double.pi * 3))
            samples.append(EnergyBenchSample(x: point.0, y: point.1, t: t, pressure: min(max(pressure, 0.05), 1)))
        }
        return samples
    }

    /// Générateur pseudo-aléatoire reproductible (SplitMix64).
    struct SplitMix {
        private var state: UInt64
        init(_ seed: UInt64) { state = seed }
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }
}

/// Ce qu'une phase a produit : relevés d'énergie (début, toutes les 10 s, fin) et traits écrits.
struct EnergyBenchPhaseResult: Equatable, Sendable {
    let engine: EnergyBenchEngine
    let samples: [EnergyTraceSample]
    let strokes: Int
    let completed: Bool
}

/// Totaux d'un moteur sur ses deux phases.
struct EnergyBenchEngineTotals: Equatable, Sendable {
    let engine: EnergyBenchEngine
    let seconds: Double
    let strokes: Int
    /// Processeur de l'app en % d'un cœur.
    let cpu: Double
    let gpuPerSecond: Double
    let presentsPerSecond: Double
    /// Points de batterie perdus (somme des deux phases) ; nil si inconnu ou en charge.
    let batteryDrop: Double?
    let thermalMax: Int
    let memoryPeak: Double
}

struct EnergyBenchInfo: Equatable, Sendable {
    var start: Date
    var device: String
    var system: String
    var appVersion: String
    var energyProfile: String
    var pen: String
    var metalAvailable: Bool
    var brightness: Double
    var lowPower: Bool
}

enum EnergyBenchReport {
    /// Cumul des différences entre le premier et le dernier relevé de chaque phase du moteur.
    static func totals(_ phases: [EnergyBenchPhaseResult], engine: EnergyBenchEngine) -> EnergyBenchEngineTotals? {
        var seconds = 0.0, cpu = 0.0, gpu = 0.0, presents = 0.0, strokes = 0, thermal = 0, memory = 0.0
        var drop: Double? = 0
        for phase in phases where phase.engine == engine {
            guard let first = phase.samples.first, let last = phase.samples.last, last.elapsed > first.elapsed else { continue }
            seconds += last.elapsed - first.elapsed
            cpu += max(0, last.cpuSeconds - first.cpuSeconds)
            gpu += Double(max(0, last.gpuSubmissions - first.gpuSubmissions))
            presents += Double(max(0, last.presents - first.presents))
            strokes += phase.strokes
            thermal = max(thermal, phase.samples.map(\.thermal).max() ?? 0)
            memory = max(memory, phase.samples.map(\.memoryMB).max() ?? 0)
            if let a = first.battery, let b = last.battery, !phase.samples.contains(where: \.charging), let current = drop {
                drop = current + max(0, (a - b) * 100)
            } else {
                drop = nil
            }
        }
        guard seconds > 0 else { return nil }
        return EnergyBenchEngineTotals(engine: engine, seconds: seconds, strokes: strokes, cpu: cpu / seconds * 100,
                                       gpuPerSecond: gpu / seconds, presentsPerSecond: presents / seconds,
                                       batteryDrop: drop, thermalMax: thermal, memoryPeak: memory)
    }

    /// Écart relatif de Metal par rapport à Normal (−0,4 = 40 % de moins) ; nil si Normal est nul.
    static func change(normal: Double, metal: Double) -> Double? {
        guard normal.isFinite, metal.isFinite, normal > 0.0001 else { return nil }
        return (metal - normal) / normal
    }

    static func verdict(normal: EnergyBenchEngineTotals?, metal: EnergyBenchEngineTotals?, metalAvailable: Bool) -> String {
        guard metalAvailable else { return "Metal 4 indisponible sur cet appareil : les deux moteurs ont tourné en Normal." }
        guard let normal, let metal else { return "Mesure incomplète : relance-la en gardant l'app ouverte." }
        guard let delta = change(normal: normal.cpu, metal: metal.cpu) else { return "Processeur trop peu sollicité pour comparer." }
        let percent = EnergyTraceReport.number(abs(delta) * 100, 0)
        if abs(delta) < 0.05 { return "Même consommation de processeur avec les deux moteurs (écart de \(percent) %)." }
        return delta < 0
            ? "Metal utilise \(percent) % de processeur en moins que Normal pour la même écriture."
            : "Metal utilise \(percent) % de processeur en plus que Normal pour la même écriture."
    }

    static func headline(normal: EnergyBenchEngineTotals?, metal: EnergyBenchEngineTotals?, metalAvailable: Bool) -> String {
        guard metalAvailable, let normal, let metal, let delta = change(normal: normal.cpu, metal: metal.cpu) else {
            return verdict(normal: normal, metal: metal, metalAvailable: metalAvailable)
        }
        let sign = delta <= 0 ? "−" : "+"
        return "Processeur : Normal \(EnergyTraceReport.number(normal.cpu, 1)) %, Metal \(EnergyTraceReport.number(metal.cpu, 1)) % (\(sign)\(EnergyTraceReport.number(abs(delta) * 100, 0)) %)"
    }

    static func text(info: EnergyBenchInfo, phases: [EnergyBenchPhaseResult], interrupted: String?, end: Date) -> String {
        let n = EnergyTraceReport.number
        let normal = totals(phases, engine: .normal), metal = totals(phases, engine: .metal)
        func cell(_ totals: EnergyBenchEngineTotals?, _ value: (EnergyBenchEngineTotals) -> String) -> String {
            totals.map(value) ?? "–"
        }
        func pad(_ text: String, _ width: Int) -> String {
            text.count >= width ? text : text + String(repeating: " ", count: width - text.count)
        }
        func row(_ label: String, _ a: String, _ b: String, _ c: String = "") -> String {
            "  " + pad(label, 26) + pad(a, 14) + pad(b, 14) + c
        }
        func delta(_ a: Double?, _ b: Double?) -> String {
            guard let a, let b, let d = change(normal: a, metal: b) else { return "" }
            return (d <= 0 ? "−" : "+") + n(abs(d) * 100, 0) + " %"
        }
        var lines = [
            "Sidenotes · mesure d'énergie automatique (même écriture, deux moteurs)",
            "Début : \(EnergyTraceReport.stamp(info.start)) · durée \(EnergyTraceReport.duration(end.timeIntervalSince(info.start)))",
            "Appareil : \(info.device) · \(info.system) · app \(info.appVersion)",
            "Profil : \(info.energyProfile) · stylo : \(info.pen) · luminosité \(EnergyTraceReport.percent(info.brightness))\(info.lowPower ? " · mode économie d'énergie" : "")",
            "Ordre : Normal → Metal → Metal → Normal (la chauffe et la batterie pèsent autant sur chaque moteur)",
            "",
            verdict(normal: normal, metal: metal, metalAvailable: info.metalAvailable),
        ]
        if let interrupted { lines.append("Mesure interrompue : \(interrupted)") }
        lines += [
            "",
            row("", "Normal", "Metal", "Écart"),
            row("Durée mesurée", cell(normal) { EnergyTraceReport.duration($0.seconds) }, cell(metal) { EnergyTraceReport.duration($0.seconds) }),
            row("Traits écrits", cell(normal) { "\($0.strokes)" }, cell(metal) { "\($0.strokes)" }),
            row("Processeur (% d'un cœur)", cell(normal) { n($0.cpu, 1) + " %" }, cell(metal) { n($0.cpu, 1) + " %" }, delta(normal?.cpu, metal?.cpu)),
            row("Travaux GPU par seconde", cell(normal) { n($0.gpuPerSecond, 1) }, cell(metal) { n($0.gpuPerSecond, 1) }),
            row("Images Metal par seconde", cell(normal) { n($0.presentsPerSecond, 1) }, cell(metal) { n($0.presentsPerSecond, 1) }),
            row("Batterie perdue", cell(normal) { $0.batteryDrop.map { n($0, 0) + " pt" } ?? "?" }, cell(metal) { $0.batteryDrop.map { n($0, 0) + " pt" } ?? "?" }),
            row("Température maximale", cell(normal) { EnergyTraceReport.thermalName($0.thermalMax) }, cell(metal) { EnergyTraceReport.thermalName($0.thermalMax) }),
            row("Mémoire maximale", cell(normal) { n($0.memoryPeak, 0) + " Mo" }, cell(metal) { n($0.memoryPeak, 0) + " Mo" }),
            "",
            "Le processeur est le chiffre le plus fiable : iPadOS donne la batterie par paliers, il faut des mesures longues pour la départager.",
            "Les travaux GPU et les images Metal sont à zéro en Normal : ce moteur passe par le rendu d'Apple, non compté ici.",
            "",
            "Phases",
        ]
        for (index, phase) in phases.enumerated() {
            let seconds = (phase.samples.last?.elapsed ?? 0) - (phase.samples.first?.elapsed ?? 0)
            lines.append("  \(index + 1). \(phase.engine.title) · \(EnergyTraceReport.duration(seconds)) · \(phase.strokes) traits\(phase.completed ? "" : " · interrompue")")
        }
        lines += ["", "Relevés toutes les 10 s (tableur, séparateur « ; »)", "phase;moteur;" + EnergyTraceReport.csv([])]
        for (index, phase) in phases.enumerated() {
            for line in EnergyTraceReport.csv(phase.samples).split(separator: "\n").dropFirst() {
                lines.append("\(index + 1);\(phase.engine.title);\(line)")
            }
        }
        lines += ["", "Ce rapport ne contient ni tes notes ni tes images : le carnet de test est supprimé à la fin."]
        return lines.joined(separator: "\n") + "\n"
    }

    /// « mesure-auto-2026-12-16-2030.txt ».
    static func fileName(start: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: start)
        return String(format: "mesure-auto-%04d-%02d-%02d-%02d%02d.txt", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
    }
}
