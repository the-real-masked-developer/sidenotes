import Foundation

/// Mesure d'énergie intégrée : calculs purs (testés dans QualityChecks), sans UIKit.
/// L'enregistreur (`EnergyRecorder`) relève un échantillon toutes les 10 s ; ce module
/// résume la session et écrit un rapport texte lisible, suivi du tableau brut.

/// Un relevé. Les compteurs (`cpuSeconds`, `gpuSubmissions`, `presents`, `residencyCommits`)
/// sont cumulés depuis le lancement de l'app ; seules leurs différences ont un sens.
struct EnergyTraceSample: Equatable, Sendable {
    var elapsed: Double              // secondes depuis le début de la mesure
    var battery: Double?             // 0…1, nil si inconnu
    var charging: Bool
    var cpuSeconds: Double           // temps processeur cumulé de l'app (utilisateur + système)
    var memoryMB: Double             // empreinte mémoire de l'app
    var thermal: Int                 // 0 normale, 1 correcte, 2 élevée, 3 critique
    var lowPower: Bool
    var foreground: Bool
    var brightness: Double           // 0…1
    var gpuSubmissions: Int
    var presents: Int
    var residencyCommits: Int
}

/// Contexte de la session, relevé au début (et le moteur aussi à la fin).
struct EnergyTraceInfo: Equatable, Sendable {
    var start: Date
    var plannedMinutes: Int
    var engineAtStart: String
    var engineAtEnd: String
    var energyProfile: String
    var device: String
    var system: String
    var appVersion: String
    var maxFPS: Int
}

struct EnergyTraceSummary: Equatable, Sendable {
    var duration: Double
    var foregroundDuration: Double
    var batteryStart: Double?
    var batteryEnd: Double?
    /// Points de batterie perdus (84 % → 80 % = 4) ; nil si inconnu ou en charge.
    var batteryDrop: Double?
    /// Perte ramenée à une heure ; seulement au-delà de 5 min de mesure.
    var batteryDropPerHour: Double?
    var charging: Bool
    /// Processeur de l'app en % d'un cœur, sur les périodes au premier plan.
    var cpuAverage: Double
    var cpuPeak: Double
    var memoryAverage: Double
    var memoryPeak: Double
    var thermalMax: Int
    var lowPower: Bool
    var brightnessMin: Double
    var brightnessMax: Double
    var gpuPerSecond: Double
    var presentsPerSecond: Double
    var residencyPerSecond: Double
}

enum EnergyTraceReport {
    static let interval: Double = 10
    static let durations = [5, 15, 30]

    static func summarize(_ samples: [EnergyTraceSample]) -> EnergyTraceSummary? {
        guard let first = samples.first, let last = samples.last, samples.count >= 2 else { return nil }
        let duration = last.elapsed - first.elapsed
        guard duration > 0, duration.isFinite else { return nil }
        var foreground = 0.0, foregroundCPU = 0.0, peak = 0.0
        for (a, b) in zip(samples, samples.dropFirst()) {
            let dt = b.elapsed - a.elapsed
            guard dt > 0 else { continue }
            let cpu = max(0, b.cpuSeconds - a.cpuSeconds)
            if a.foreground && b.foreground {
                foreground += dt
                foregroundCPU += cpu
            }
            // Pic sur des intervalles d'au moins 5 s (un relevé immédiat ne fausse pas le pic).
            if dt >= 5 { peak = max(peak, cpu / dt * 100) }
        }
        let totalCPU = max(0, last.cpuSeconds - first.cpuSeconds)
        let average = foreground > 0 ? foregroundCPU / foreground * 100 : totalCPU / duration * 100
        let charging = samples.contains { $0.charging }
        let batteries = samples.compactMap(\.battery).filter { (0...1).contains($0) }
        let batteryStart = batteries.first, batteryEnd = batteries.last
        var drop: Double?
        var perHour: Double?
        if !charging, let s = batteryStart, let e = batteryEnd {
            drop = max(0, (s - e) * 100)
            if duration >= 300, let drop { perHour = drop / duration * 3600 }
        }
        let memories = samples.map(\.memoryMB)
        let brightness = samples.map(\.brightness)
        func rate(_ value: (EnergyTraceSample) -> Int) -> Double {
            Double(max(0, value(last) - value(first))) / duration
        }
        return EnergyTraceSummary(
            duration: duration, foregroundDuration: foreground,
            batteryStart: batteryStart, batteryEnd: batteryEnd, batteryDrop: drop, batteryDropPerHour: perHour,
            charging: charging, cpuAverage: average, cpuPeak: max(peak, average),
            memoryAverage: memories.reduce(0, +) / Double(memories.count), memoryPeak: memories.max() ?? 0,
            thermalMax: samples.map(\.thermal).max() ?? 0, lowPower: samples.contains { $0.lowPower },
            brightnessMin: brightness.min() ?? 0, brightnessMax: brightness.max() ?? 0,
            gpuPerSecond: rate(\.gpuSubmissions), presentsPerSecond: rate(\.presents),
            residencyPerSecond: rate(\.residencyCommits))
    }

    /// Points d'attention, en langage simple.
    static func warnings(info: EnergyTraceInfo, summary: EnergyTraceSummary) -> [String] {
        var notes: [String] = []
        if summary.charging {
            notes.append("L'iPad était en charge pendant la mesure : la batterie n'est pas interprétable. Débranche-le et recommence.")
        }
        if summary.duration < Double(info.plannedMinutes * 60) - interval * 1.5 {
            notes.append("Mesure arrêtée avant la fin prévue (\(duration(summary.duration)) sur \(info.plannedMinutes) min).")
        }
        if summary.duration - summary.foregroundDuration > 30 {
            notes.append("L'app a passé \(duration(summary.duration - summary.foregroundDuration)) en arrière-plan : ces périodes ne comptent pas dans la moyenne du processeur.")
        }
        if info.engineAtStart != info.engineAtEnd {
            notes.append("Le moteur graphique a changé pendant la mesure (\(info.engineAtStart) → \(info.engineAtEnd)) : la comparaison n'est pas fiable.")
        }
        if summary.brightnessMax - summary.brightnessMin > 0.05 {
            notes.append("La luminosité a changé pendant la mesure (\(percent(summary.brightnessMin)) → \(percent(summary.brightnessMax))) : elle pèse beaucoup sur la batterie.")
        }
        if summary.lowPower { notes.append("Le mode économie d'énergie d'iPadOS était actif.") }
        if summary.thermalMax >= 2 { notes.append("L'iPad a chauffé (\(thermalName(summary.thermalMax))) : le système a pu ralentir l'app.") }
        notes.append("La batterie est donnée par paliers par iPadOS : sur 15 min, compare surtout le processeur et l'activité graphique, puis la batterie sur plusieurs mesures.")
        return notes
    }

    /// Une ligne pour l'écran des réglages.
    static func headline(info: EnergyTraceInfo, summary: EnergyTraceSummary) -> String {
        var parts = ["\(info.engineAtStart)", "processeur \(number(summary.cpuAverage, 0)) %"]
        if let drop = summary.batteryDrop { parts.append("batterie −\(number(drop, 0)) pts") }
        parts.append(duration(summary.duration))
        return parts.joined(separator: " · ")
    }

    static func text(info: EnergyTraceInfo, samples: [EnergyTraceSample], end: Date) -> String? {
        guard let summary = summarize(samples) else { return nil }
        var lines: [String] = []
        lines.append("Sidenotes — mesure d'énergie")
        lines.append("Début : \(stamp(info.start)) · fin : \(stamp(end)) · durée \(duration(summary.duration)) (prévue \(info.plannedMinutes) min)")
        lines.append("Appareil : \(info.device) · \(info.system) · Sidenotes \(info.appVersion)")
        lines.append("Moteur graphique : \(info.engineAtStart)" + (info.engineAtStart == info.engineAtEnd ? "" : " → \(info.engineAtEnd)"))
        lines.append("Profil d'énergie : \(info.energyProfile) · écran jusqu'à \(info.maxFPS) Hz · luminosité \(percent(summary.brightnessMin))" + (summary.brightnessMax - summary.brightnessMin > 0.005 ? " à \(percent(summary.brightnessMax))" : ""))
        lines.append("")
        lines.append("Résultats")
        if let s = summary.batteryStart, let e = summary.batteryEnd {
            var battery = "- Batterie : \(percent(s)) → \(percent(e))"
            if let drop = summary.batteryDrop {
                battery += " (−\(number(drop, 0)) points"
                if let hour = summary.batteryDropPerHour { battery += ", ≈ \(number(hour, 1)) points par heure" }
                battery += ")"
            } else if summary.charging {
                battery += " (en charge : non interprétable)"
            }
            lines.append(battery)
        } else {
            lines.append("- Batterie : non disponible sur cet appareil")
        }
        lines.append("- Processeur de l'app : \(number(summary.cpuAverage, 1)) % d'un cœur en moyenne au premier plan (pic \(number(summary.cpuPeak, 0)) %)")
        lines.append("- Mémoire de l'app : \(number(summary.memoryAverage, 0)) Mo en moyenne (pic \(number(summary.memoryPeak, 0)) Mo)")
        lines.append("- Température : au plus \(thermalName(summary.thermalMax))")
        if summary.gpuPerSecond > 0 || summary.presentsPerSecond > 0 {
            lines.append("- Activité graphique Metal : \(number(summary.gpuPerSecond, 1)) travaux GPU/s · \(number(summary.presentsPerSecond, 1)) affichages/s · \(number(summary.residencyPerSecond, 2)) mises à jour de résidence/s")
        } else {
            lines.append("- Activité graphique Metal : aucune (moteur Normal, ou rien à dessiner en Metal)")
        }
        lines.append("- Temps au premier plan : \(duration(summary.foregroundDuration))")
        lines.append("")
        lines.append("À savoir")
        for note in warnings(info: info, summary: summary) { lines.append("- " + note) }
        lines.append("")
        lines.append("Pour comparer : refais la même mesure (même page, même luminosité, même durée, iPad débranché) avec l'autre moteur graphique.")
        lines.append("")
        lines.append("Données brutes (un relevé toutes les \(Int(interval)) s, séparateur « ; »)")
        lines.append(csv(samples))
        return lines.joined(separator: "\n") + "\n"
    }

    static func csv(_ samples: [EnergyTraceSample]) -> String {
        var rows = ["temps_s;batterie_pct;en_charge;cpu_cumule_s;cpu_pct;memoire_mo;thermique;economie;premier_plan;luminosite_pct;travaux_gpu;affichages;residence"]
        var previous: EnergyTraceSample?
        for sample in samples {
            var cpu = ""
            if let previous, sample.elapsed > previous.elapsed {
                cpu = number(max(0, sample.cpuSeconds - previous.cpuSeconds) / (sample.elapsed - previous.elapsed) * 100, 1)
            }
            rows.append([number(sample.elapsed, 0), sample.battery.map { number($0 * 100, 0) } ?? "",
                         sample.charging ? "1" : "0", number(sample.cpuSeconds, 2), cpu, number(sample.memoryMB, 0),
                         String(sample.thermal), sample.lowPower ? "1" : "0", sample.foreground ? "1" : "0",
                         number(sample.brightness * 100, 0), String(sample.gpuSubmissions), String(sample.presents),
                         String(sample.residencyCommits)].joined(separator: ";"))
            previous = sample
        }
        return rows.joined(separator: "\n")
    }

    /// Nom de fichier sans espace ni accent : « mesure-energie-2026-12-13-1532-metal.txt ».
    static func fileName(start: Date, engine: String, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: start)
        let date = String(format: "%04d-%02d-%02d-%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
        let slug = engine.lowercased().contains("metal") ? "metal" : "normal"
        return "mesure-energie-\(date)-\(slug).txt"
    }

    // MARK: - Mise en forme française, indépendante de la langue de l'appareil

    static func number(_ value: Double, _ digits: Int) -> String {
        guard value.isFinite else { return "–" }
        return String(format: "%.\(max(0, digits))f", value).replacingOccurrences(of: ".", with: ",")
    }

    static func percent(_ fraction: Double) -> String { number(fraction * 100, 0) + " %" }

    static func duration(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        let minutes = total / 60, rest = total % 60
        if minutes == 0 { return "\(rest) s" }
        return rest == 0 ? "\(minutes) min" : String(format: "%d min %02d s", minutes, rest)
    }

    static func thermalName(_ state: Int) -> String {
        switch state {
        case ..<1: return "normale"
        case 1: return "correcte"
        case 2: return "élevée"
        default: return "critique"
        }
    }

    static func stamp(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(format: "%02d/%02d/%04d %02d:%02d", c.day ?? 0, c.month ?? 0, c.year ?? 0, c.hour ?? 0, c.minute ?? 0)
    }
}
