import Foundation
#if canImport(MetricKit)
import MetricKit
#endif

/// RG-159 : rapports de plantage et de blocage fournis par iOS (MetricKit), copiés
/// sur l'appareil dans Fichiers › Sidenotes › Diagnostics pour pouvoir les transmettre.
/// Rien n'est envoyé automatiquement ; au plus 20 rapports sont gardés.
final class CrashDiagnostics: NSObject, @unchecked Sendable {
    static let shared = CrashDiagnostics()
    static let keep = 20

    static var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Diagnostics", isDirectory: true)
    }

    func start() {
        #if canImport(MetricKit)
        MXMetricManager.shared.add(self)
        #endif
    }

    /// Nom stable et triable, sans caractère interdit dans Fichiers.
    static func fileName(for date: Date, kind: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH-mm-ss"
        return "\(kind) \(formatter.string(from: date)).json"
    }

    /// Tri par date, quel que soit le type (« Plantage » ou « Blocage ») : les plus anciens partent d'abord.
    static func dateKey(_ url: URL) -> String {
        let name = url.lastPathComponent
        guard let space = name.firstIndex(of: " ") else { return name }
        return String(name[name.index(after: space)...])
    }

    fileprivate static func save(_ data: Data, date: Date, kind: String) {
        let fm = FileManager.default
        let folder = Self.folder
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: folder.appendingPathComponent(fileName(for: date, kind: kind)), options: .atomic)
            let reports = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == "json" }
                .sorted { dateKey($0) < dateKey($1) }
            for old in reports.dropLast(Self.keep) { try? fm.removeItem(at: old) }
        } catch {
            // Un diagnostic non écrit ne doit jamais gêner l'app.
        }
    }
}

#if canImport(MetricKit)
extension CrashDiagnostics: MXMetricManagerSubscriber {
    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            let crashed = !(payload.crashDiagnostics ?? []).isEmpty
            let hung = !(payload.hangDiagnostics ?? []).isEmpty
            guard crashed || hung else { continue }
            Self.save(payload.jsonRepresentation(), date: payload.timeStampEnd, kind: crashed ? "Plantage" : "Blocage")
        }
    }
}
#endif
