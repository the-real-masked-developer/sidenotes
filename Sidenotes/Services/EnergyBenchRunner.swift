import Foundation
import UIKit
import Observation
#if !targetEnvironment(simulator)
import Metal
#endif

/// Mesure d'énergie automatique (Réglages › Pages) : l'app crée un carnet de test, y écrit la même
/// page avec le moteur Normal puis Metal (ordre Normal → Metal → Metal → Normal), relève l'énergie
/// toutes les 10 s, puis supprime le carnet, remet le moteur choisi et écrit un rapport comparatif.
/// L'utilisateur ne touche à rien. Aucun effet hors d'une mesure lancée à la demande.
@MainActor @Observable
final class EnergyBenchRunner {
    static let shared = EnergyBenchRunner()
    static let notebookTitle = "Mesure d'énergie automatique"
    private static let metalKey = "render.metal4.experimental"

    struct Report: Equatable {
        let url: URL
        let headline: String
    }

    /// Navigation voulue par la mesure ; la bibliothèque, qui possède la pile de navigation, l'applique.
    enum Navigation: Equatable {
        case closed
        case open(UUID)
    }

    private(set) var isRunning = false
    private(set) var phaseIndex = 0
    private(set) var phaseCount = 4
    private(set) var phaseEngine: EnergyBenchEngine = .normal
    private(set) var phaseEnd: Date?
    private(set) var status = ""
    private(set) var lastReport: Report?
    private(set) var lastError: String?
    /// Demande venue des réglages, prise en charge par la bibliothèque (stockage et navigation).
    private(set) var pendingMinutes: Int?
    private(set) var navigation: Navigation = .closed
    private(set) var navigationToken = 0
    /// Vrai juste après une mesure terminée (bandeau de fin).
    var finishedNotice = false

    @ObservationIgnored private weak var canvas: NotebookCanvas.Coordinator?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var stopRequested = false

    private init() {}

    /// Rapport rangé avec les mesures manuelles (Fichiers › Sidenotes › Mesures d'énergie).
    static var folder: URL { EnergyRecorder.folder }

    /// Tests de l'interface seulement : `-SidenotesBenchSeconds N` raccourcit chaque phase à N secondes.
    static var debugSeconds: Int? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-SidenotesBenchSeconds"), i + 1 < args.count else { return nil }
        return Int(args[i + 1])
    }

    static var metalAvailable: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        if #available(iOS 26.0, macCatalyst 26.0, *) { return MetalAnnotationCompositor.hardwareSupported }
        return false
        #endif
    }

    var blocked: Bool { isRunning || EnergyRecorder.shared.isRunning || RenderSelfTestRunner.shared.isRunning }

    /// Depuis les réglages (qui se ferment ensuite) : la bibliothèque démarre la mesure.
    func request(minutesPerEngine: Int) {
        guard !blocked, pendingMinutes == nil else { return }
        lastError = nil
        pendingMinutes = minutesPerEngine
    }

    func start(store: LibraryStore) {
        guard let minutes = pendingMinutes, !isRunning else { return }
        pendingMinutes = nil
        isRunning = true
        stopRequested = false
        finishedNotice = false
        status = "Préparation"
        task = Task { [weak self] in await self?.run(store: store, minutes: minutes) }
    }

    func stop() {
        guard isRunning else { return }
        stopRequested = true
        status = "Arrêt en cours…"
    }

    /// Appelé par la page du carnet à son ouverture, seulement pendant une mesure.
    func canvasAppeared(_ coordinator: NotebookCanvas.Coordinator) {
        canvas = coordinator
    }

    // MARK: - Déroulé

    private func setNavigation(_ next: Navigation) {
        navigation = next
        navigationToken &+= 1
    }

    private func run(store: LibraryStore, minutes: Int) async {
        let plan = EnergyBenchPlan(minutesPerEngine: minutes, debugSeconds: Self.debugSeconds)
        phaseCount = plan.phases.count
        let defaults = UserDefaults.standard
        let originalMetal = defaults.bool(forKey: Self.metalKey)
        let start = Date()
        UIApplication.shared.isIdleTimerDisabled = true
        #if !targetEnvironment(macCatalyst)
        UIDevice.current.isBatteryMonitoringEnabled = true
        #endif
        var info = EnergyBenchInfo(start: start, device: EnergyRecorder.deviceName,
                                   system: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)",
                                   appVersion: EnergyRecorder.appVersion, energyProfile: EnergyProfile.stored.title,
                                   pen: "?", metalAvailable: Self.metalAvailable,
                                   brightness: Double(EnergyRecorder.screen?.brightness ?? 0),
                                   lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
        var phases: [EnergyBenchPhaseResult] = []
        var interrupted: String?

        // Laisser les réglages se fermer, puis un carnet neuf, toujours le même contenu au départ.
        try? await Task.sleep(for: .seconds(1))
        let document = store.createDocument(title: Self.notebookTitle, paper: .lined)

        for (index, phase) in plan.phases.enumerated() {
            if stopRequested { interrupted = "arrêtée depuis le bandeau"; break }
            phaseIndex = index
            phaseEngine = phase.engine
            status = "Ouverture du carnet de test"
            // Le moteur se choisit carnet fermé : les pages le lisent à leur création.
            setNavigation(.closed)
            try? await Task.sleep(for: .seconds(1.5))
            defaults.set(phase.engine == .metal, forKey: Self.metalKey)
            self.canvas = nil
            setNavigation(.open(document.id))
            guard let page = await waitForCanvas(timeout: 15) else {
                interrupted = "le carnet de test ne s'est pas ouvert"
                break
            }
            // Le stylo (pas la gomme ni le lasso), puis première image, caches et miniatures avant le relevé.
            if page.model.tool != .pen { page.model.tool = .pen }
            try? await Task.sleep(for: .seconds(2))
            if info.pen == "?" { info.pen = Self.penDescription(page.gpenConfig()) }
            let result = await writePhase(phase, canvas: page)
            phases.append(result)
            if !result.completed {
                interrupted = stopRequested ? "arrêtée depuis le bandeau" : "l'app a quitté le premier plan ou la page a disparu"
                break
            }
        }

        // Remise en état : carnet fermé, moteur d'origine, écran à nouveau en veille automatique.
        status = "Rapport"
        setNavigation(.closed)
        defaults.set(originalMetal, forKey: Self.metalKey)
        UIApplication.shared.isIdleTimerDisabled = false
        phaseEnd = nil
        try? await Task.sleep(for: .seconds(1.5))
        await deleteNotebook(document.id, store: store)

        let text = EnergyBenchReport.text(info: info, phases: phases, interrupted: interrupted, end: Date())
        do {
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            let url = Self.folder.appendingPathComponent(EnergyBenchReport.fileName(start: start))
            try text.write(to: url, atomically: true, encoding: .utf8)
            let normal = EnergyBenchReport.totals(phases, engine: .normal)
            let metal = EnergyBenchReport.totals(phases, engine: .metal)
            lastReport = Report(url: url, headline: EnergyBenchReport.headline(normal: normal, metal: metal,
                                                                               metalAvailable: info.metalAvailable))
        } catch {
            lastError = "Rapport impossible à enregistrer : \(error.localizedDescription)"
        }
        status = ""
        isRunning = false
        finishedNotice = true
        task = nil
    }

    private func waitForCanvas(timeout: Double) async -> NotebookCanvas.Coordinator? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline, !stopRequested {
            if let canvas, canvas.gpenReplayTarget() != nil { return canvas }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return nil
    }

    /// Une phase : la page de test, vidée, écrite trait après trait jusqu'à la durée prévue (le trait en
    /// cours se termine) ; page pleine, elle est effacée et réécrite. Relevé au début, toutes les 10 s, à la fin.
    private func writePhase(_ phase: EnergyBenchPlan.Phase, canvas: NotebookCanvas.Coordinator) async -> EnergyBenchPhaseResult {
        // Chaque phase part d'une page vide et écrit les mêmes traits dans le même ordre : aucun moteur
        // n'hérite de l'encre de la phase précédente.
        if let target = canvas.gpenReplayTarget() {
            canvas.clearReplayPage(target.destination)
            try? await Task.sleep(for: .seconds(1))
        }
        let start = Date()
        phaseEnd = start.addingTimeInterval(phase.seconds)
        status = "Écriture en cours"
        var samples = [EnergyRecorder.sample(since: start, foreground: true)]
        var lastSample = start
        var strokes = 0
        var completed = true
        var script: [EnergyBenchStroke] = []
        var next = 0
        while Date().timeIntervalSince(start) < phase.seconds {
            guard !stopRequested, UIApplication.shared.applicationState == .active,
                  let target = canvas.gpenReplayTarget() else { completed = false; break }
            if next >= script.count {
                if !script.isEmpty {
                    canvas.clearReplayPage(target.destination)
                    try? await Task.sleep(for: .milliseconds(500))
                }
                // Seulement la partie visible de la page, comme une main qui écrit à l'écran.
                script = EnergyBenchScript.page(width: Double(target.area.width), height: Double(target.area.height))
                next = 0
                guard !script.isEmpty else { completed = false; break }
            }
            let stroke = script[next]
            next += 1
            try? await Task.sleep(for: .seconds(stroke.pause))
            if await replay(stroke, engine: canvas.gpen, destination: target.destination, origin: target.area.origin) { strokes += 1 }
            if Date().timeIntervalSince(lastSample) >= EnergyTraceReport.interval {
                samples.append(EnergyRecorder.sample(since: start, foreground: true))
                lastSample = Date()
            }
        }
        samples.append(EnergyRecorder.sample(since: start, foreground: completed))
        phaseEnd = nil
        return EnergyBenchPhaseResult(engine: phase.engine, samples: samples, strokes: strokes, completed: completed)
    }

    /// Un trait rejoué au rythme de l'écran (120 images/s) : à chaque image, les échantillons arrivés
    /// depuis l'image précédente (comme les touchers coalescés d'iOS) et deux points anticipés.
    private func replay(_ stroke: EnergyBenchStroke, engine: GPenTEngine, destination: GPenTEngine.Destination,
                        origin area: CGPoint) async -> Bool {
        guard let first = stroke.samples.first else { return false }
        let origin = ProcessInfo.processInfo.systemUptime
        func sample(_ s: EnergyBenchSample) -> GPenTEngine.ReplaySample {
            GPenTEngine.ReplaySample(point: CGPoint(x: area.x + s.x, y: area.y + s.y), time: origin + s.t,
                                     pressure: CGFloat(s.pressure))
        }
        guard engine.replayBegin(sample(first), destination: destination) else { return false }
        let clock = ContinuousClock()
        var deadline = clock.now
        var next = 1
        while next < stroke.samples.count {
            deadline += .microseconds(8_333)
            try? await Task.sleep(until: deadline, clock: clock)
            guard engine.isDrawing else { return false }
            if stopRequested || UIApplication.shared.applicationState != .active {
                engine.replayCancel()
                return false
            }
            let elapsed = ProcessInfo.processInfo.systemUptime - origin
            var batch: [GPenTEngine.ReplaySample] = []
            while next < stroke.samples.count, stroke.samples[next].t <= elapsed {
                batch.append(sample(stroke.samples[next]))
                next += 1
            }
            guard !batch.isEmpty else { continue }
            let predicted = stroke.samples[next..<min(next + 2, stroke.samples.count)].map { sample($0) }
            engine.replayMove(batch, predicted: predicted)
        }
        engine.replayEnd(stroke.samples.last.map { sample($0) })
        return true
    }

    /// Le carnet de test est supprimé (après l'enregistrement de ses derniers traits) ; à défaut, il va
    /// à la corbeille pour ne rien laisser dans la bibliothèque.
    private func deleteNotebook(_ id: UUID, store: LibraryStore) async {
        for _ in 0..<20 {
            guard store.document(id) != nil else { return }
            store.finishAsyncInkWrite()
            if !store.hasPendingWrites(for: id) {
                store.deletePermanently(id)
                if store.document(id) == nil { return }
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
        store.deleteDocument(id)
    }

    static func penDescription(_ configuration: GPenTEngine.Configuration?) -> String {
        guard let configuration else { return "?" }
        let nib: String
        switch configuration.nib {
        case .ball: nib = "bille"
        case .fountain: nib = "plume"
        case .brush: nib = "pinceau"
        case .marker: nib = "surligneur"
        }
        return "\(nib) \(EnergyTraceReport.number(Double(configuration.width), 1)) pt"
    }
}
