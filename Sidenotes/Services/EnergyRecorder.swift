import Foundation
import UIKit
import Observation
import Darwin

/// Mesure d'énergie intégrée (Réglages › Pages). Un relevé toutes les 10 s pendant la durée
/// choisie, puis un rapport texte dans « Mesures d'énergie » (visible dans l'app Fichiers).
/// Coût propre négligeable : un réveil toutes les 10 s, aucune lecture d'écran ni de GPU.
@MainActor @Observable
final class EnergyRecorder {
    static let shared = EnergyRecorder()

    struct Report: Equatable {
        let url: URL
        let headline: String
    }

    private(set) var isRunning = false
    private(set) var startDate: Date?
    private(set) var plannedMinutes = 15
    private(set) var lastReport: Report?
    private(set) var lastError: String?
    /// Vrai juste après une mesure terminée d'elle-même (bandeau de fin).
    var finishedNotice = false

    @ObservationIgnored private var samples: [EnergyTraceSample] = []
    @ObservationIgnored private var info: EnergyTraceInfo?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var foreground = true
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    private init() {
        lastReport = Self.reports().first.map { Report(url: $0, headline: "Dernier rapport enregistré") }
    }

    static var folder: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent("Mesures d'énergie", isDirectory: true)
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

    static var engineName: String {
        #if targetEnvironment(simulator)
        return "Normal"
        #else
        return UserDefaults.standard.bool(forKey: "render.metal4.experimental") ? "Metal 4 (expérimental)" : "Normal"
        #endif
    }

    func start(minutes: Int) {
        guard !isRunning else { return }
        let minutes = EnergyTraceReport.durations.contains(minutes) ? minutes : 15
        #if !targetEnvironment(macCatalyst)
        UIDevice.current.isBatteryMonitoringEnabled = true
        #endif
        let now = Date()
        plannedMinutes = minutes
        startDate = now
        samples = []
        lastError = nil
        finishedNotice = false
        foreground = UIApplication.shared.applicationState != .background
        let screen = Self.screen
        info = EnergyTraceInfo(start: now, plannedMinutes: minutes, engineAtStart: Self.engineName,
                               engineAtEnd: Self.engineName, energyProfile: EnergyProfile.stored.title,
                               device: Self.deviceName, system: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)",
                               appVersion: Self.appVersion, maxFPS: screen?.maximumFramesPerSecond ?? 60)
        isRunning = true
        observe()
        record()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(EnergyTraceReport.interval))
                guard let self, self.isRunning, !Task.isCancelled else { return }
                self.record()
                if self.elapsed >= Double(minutes * 60) {
                    self.finish(automatic: true)
                    return
                }
            }
        }
    }

    /// Arrête la mesure et écrit le rapport (si au moins deux relevés).
    func stop() {
        guard isRunning else { return }
        record()
        finish(automatic: false)
    }

    var elapsed: Double { startDate.map { Date().timeIntervalSince($0) } ?? 0 }

    /// Un relevé (batterie, processeur, mémoire, température, activité Metal), aussi utilisé par la
    /// mesure automatique. Les compteurs sont cumulés depuis le lancement de l'app.
    static func sample(since start: Date, foreground: Bool) -> EnergyTraceSample {
        let device = UIDevice.current
        #if targetEnvironment(macCatalyst)
        let battery: Double? = nil
        let charging = false
        #else
        let level = Double(device.batteryLevel)
        let battery: Double? = level >= 0 ? level : nil
        let charging = device.batteryState == .charging || device.batteryState == .full
        #endif
        let counters = RenderActivityCounters.shared.snapshot
        return EnergyTraceSample(
            elapsed: Date().timeIntervalSince(start), battery: battery, charging: charging,
            cpuSeconds: cpuSeconds(), memoryMB: memoryMB(),
            thermal: ProcessInfo.processInfo.thermalState.rawValue,
            lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled, foreground: foreground,
            brightness: Double(screen?.brightness ?? 0),
            gpuSubmissions: counters.gpuSubmissions, presents: counters.presents,
            residencyCommits: counters.residencyCommits)
    }

    // MARK: - Relevés

    private func record() {
        guard isRunning, let startDate else { return }
        let sample = Self.sample(since: startDate, foreground: foreground)
        // Deux relevés au même instant (arrêt juste après un relevé) : garder le plus récent.
        if let last = samples.last, sample.elapsed - last.elapsed < 0.5 { samples.removeLast() }
        samples.append(sample)
    }

    private func finish(automatic: Bool) {
        loop?.cancel()
        loop = nil
        isRunning = false
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers = []
        defer { startDate = nil; samples = [] }
        guard var info else { return }
        info.engineAtEnd = Self.engineName
        let end = Date()
        guard let text = EnergyTraceReport.text(info: info, samples: samples, end: end),
              let summary = EnergyTraceReport.summarize(samples) else {
            lastError = "Mesure trop courte : aucun rapport créé."
            return
        }
        do {
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            let url = Self.folder.appendingPathComponent(EnergyTraceReport.fileName(start: info.start, engine: info.engineAtStart))
            try text.write(to: url, atomically: true, encoding: .utf8)
            lastReport = Report(url: url, headline: EnergyTraceReport.headline(info: info, summary: summary))
            finishedNotice = automatic
        } catch {
            lastError = "Rapport non enregistré : " + error.localizedDescription
        }
    }

    // Arrière-plan : un relevé à la sortie et au retour (l'app est suspendue entre les deux).
    // Une mesure arrivée à échéance pendant l'arrière-plan se termine au retour.
    private func observe() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                let recorder = EnergyRecorder.shared
                recorder.record()
                recorder.foreground = false
            }
        })
        observers.append(center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                let recorder = EnergyRecorder.shared
                recorder.record()
                recorder.foreground = true
                if recorder.isRunning, recorder.elapsed >= Double(recorder.plannedMinutes * 60) {
                    recorder.finish(automatic: true)
                }
            }
        })
    }

    // MARK: - Mesures système

    static var screen: UIScreen? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first
    }

    /// Temps processeur cumulé de l'app (utilisateur + système), en secondes.
    private static func cpuSeconds() -> Double {
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { return 0 }
        func seconds(_ t: timeval) -> Double { Double(t.tv_sec) + Double(t.tv_usec) / 1_000_000 }
        return seconds(usage.ru_utime) + seconds(usage.ru_stime)
    }

    /// Empreinte mémoire de l'app (celle que surveille iPadOS), en Mo.
    private static func memoryMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let capacity = Int(count)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }

    static var deviceName: String {
        var system = utsname()
        uname(&system)
        let machine = withUnsafeBytes(of: &system.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
        return machine.isEmpty ? UIDevice.current.model : machine
    }

    static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}
