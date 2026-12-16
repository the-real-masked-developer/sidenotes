import Foundation
import UIKit
import Observation
#if !targetEnvironment(simulator)
import Metal
#endif

/// Autotest du rendu (Réglages › Pages) : exécute les vérifications sur la carte graphique de
/// l'appareil, mesure quelques temps et écrit un rapport texte dans « Autotests du rendu »
/// (visible dans l'app Fichiers). Environ 30 s, seulement à la demande ; aucun effet sur les carnets.
@MainActor @Observable
final class RenderSelfTestRunner {
    static let shared = RenderSelfTestRunner()

    struct Report: Equatable {
        let url: URL
        let headline: String
        let failed: Int
    }

    private(set) var isRunning = false
    private(set) var completed = 0
    private(set) var total = 1
    private(set) var current = ""
    private(set) var lastReport: Report?
    private(set) var lastError: String?

    @ObservationIgnored private var task: Task<Void, Never>?

    private init() {
        lastReport = Self.reports().first.map { Report(url: $0, headline: "Dernier rapport enregistré", failed: 0) }
    }

    static var folder: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent("Autotests du rendu", isDirectory: true)
    }

    /// Rapports existants, du plus récent au plus ancien.
    static func reports() -> [URL] {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
        return files.filter { $0.pathExtension == "txt" }.sorted {
            let a = (try? $0.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast
            return a > b
        }
    }

    /// Pas pendant une mesure d'énergie (manuelle ou automatique) : l'autotest fausserait ses relevés.
    var blockedByEnergyMeasurement: Bool { EnergyRecorder.shared.isRunning || EnergyBenchRunner.shared.isRunning }

    func start() {
        guard !isRunning, !blockedByEnergyMeasurement else { return }
        isRunning = true
        completed = 0
        total = 1
        current = "Préparation"
        lastError = nil
        task = Task { [weak self] in await self?.run() }
    }

    // MARK: - Déroulé

    private func run() async {
        defer {
            isRunning = false
            current = ""
            task = nil
        }
        let start = Date()
        var info = Self.info(start: start)
        var results: [RenderSelfTestResult] = []
        total = 2 + Self.deviceCheckCount

        // 1. Au repos, avant tout travail de l'autotest (qui fait lui-même travailler la carte).
        current = "Repos (3 s)"
        results.append(await Self.idleCheck())
        completed += 1

        // 2. Vérifications sur la carte graphique, puis temps mesurés.
        let device = await deviceChecks(into: &results)
        completed = total
        if device.interrupted {
            results.append(RenderSelfTestResult(id: "ARRÊT", title: "Autotest interrompu",
                                                outcome: .skipped("l'app est passée en arrière-plan ; relance l'autotest en gardant l'app ouverte"),
                                                milliseconds: 0))
        }
        info.thermalEnd = ProcessInfo.processInfo.thermalState.rawValue
        let end = Date()
        let text = RenderSelfTestReport.text(info: info, results: results, timings: device.timings, end: end)
        do {
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            let url = Self.folder.appendingPathComponent(RenderSelfTestReport.fileName(start: start))
            try text.write(to: url, atomically: true, encoding: .utf8)
            lastReport = Report(url: url, headline: RenderSelfTestReport.headline(results),
                                failed: RenderSelfTestReport.counts(results).failed)
        } catch {
            lastError = "Rapport impossible à enregistrer : \(error.localizedDescription)"
        }
    }

    /// Vérifications sur la carte graphique, une par une (le titre en cours est affiché), puis temps.
    /// Arrêt si l'app quitte le premier plan : iOS refuse le travail graphique en arrière-plan.
    private func deviceChecks(into results: inout [RenderSelfTestResult]) async -> (timings: [RenderSelfTestTiming], interrupted: Bool) {
        #if targetEnvironment(simulator)
        results.append(RenderSelfTestResult(id: "GPU", title: "Vérifications sur la carte graphique",
                                            outcome: .skipped(RenderSelfTestSkip.simulator.reason), milliseconds: 0))
        return ([], false)
        #else
        guard #available(iOS 26.0, macCatalyst 26.0, *), MetalAnnotationCompositor.hardwareSupported else {
            results.append(RenderSelfTestResult(id: "GPU", title: "Vérifications sur la carte graphique",
                                                outcome: .skipped(RenderSelfTestSkip.unavailable.reason), milliseconds: 0))
            return ([], false)
        }
        for item in RenderSelfTestCases.all {
            guard UIApplication.shared.applicationState == .active else { return ([], true) }
            current = item.title
            results.append(await RenderSelfTestCases.run(item, timeout: 30))
            completed += 1
            await Task.yield()
        }
        guard UIApplication.shared.applicationState == .active else { return ([], true) }
        current = "Mesure des temps"
        return (await RenderSelfTestCases.timings(), false)
        #endif
    }

    /// Nombre de vérifications sur la carte graphique (0 sur simulateur ou sans Metal 4).
    private static var deviceCheckCount: Int {
        #if targetEnvironment(simulator)
        return 0
        #else
        if #available(iOS 26.0, macCatalyst 26.0, *), MetalAnnotationCompositor.hardwareSupported {
            return RenderSelfTestCases.all.count
        }
        return 0
        #endif
    }

    /// Au repos, l'app n'envoie aucun travail à la carte graphique et ne présente aucune image Metal.
    static func idleCheck() async -> RenderSelfTestResult {
        let clock = ContinuousClock()
        let start = clock.now
        try? await Task.sleep(for: .seconds(1))
        let before = RenderActivityCounters.shared.snapshot
        try? await Task.sleep(for: .seconds(3))
        let after = RenderActivityCounters.shared.snapshot
        let parts = clock.now - start
        let elapsed = Double(parts.components.seconds) * 1000 + Double(parts.components.attoseconds) / 1e15
        let gpu = after.gpuSubmissions - before.gpuSubmissions
        let presents = after.presents - before.presents
        let outcome: RenderSelfTestResult.Outcome = gpu == 0 && presents == 0
            ? .passed
            : .failed("\(gpu) envoi(s) à la carte graphique et \(presents) image(s) présentée(s) en 3 s sans rien toucher")
        return RenderSelfTestResult(id: "REPOS", title: "Repos : aucun travail graphique pendant 3 s",
                                    outcome: outcome, milliseconds: elapsed)
    }

    private static func info(start: Date) -> RenderSelfTestInfo {
        var gpu = "inconnue"
        var metal4 = false
        #if !targetEnvironment(simulator)
        if let device = MTLCreateSystemDefaultDevice() {
            gpu = device.name
            if #available(iOS 26.0, macCatalyst 26.0, *) { metal4 = MetalAnnotationCompositor.hardwareSupported }
        }
        #else
        gpu = "simulateur"
        #endif
        let thermal = ProcessInfo.processInfo.thermalState.rawValue
        return RenderSelfTestInfo(start: start, device: EnergyRecorder.deviceName,
                                  system: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)",
                                  appVersion: EnergyRecorder.appVersion, engine: EnergyRecorder.engineName,
                                  energyProfile: EnergyProfile.stored.title, gpu: gpu, metal4: metal4,
                                  maxFPS: EnergyRecorder.screen?.maximumFramesPerSecond ?? 60,
                                  thermalStart: thermal, thermalEnd: thermal,
                                  lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
    }
}
