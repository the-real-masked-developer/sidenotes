import AVFoundation
import UIKit
import Vision
import CoreMotion

@MainActor
final class CameraService: NSObject, ObservableObject {
    @Published var authorized: Bool?
    @Published var livePoints: [CGPoint]?          // coins détectés, en coordonnées de l'aperçu
    @Published var stability: Double = 0           // 0...1, pour la capture auto
    @Published var isCapturing = false
    @Published var zoom: CGFloat = 1               // facteur affiché (1× = objectif grand-angle)
    @Published var autoCapture = false {
        didSet {
            if oldValue != autoCapture { stableSince = nil; stability = 0; automaticProgress = 0; engine.forgetObservations(); syncCourseState() }
        }
    }
    @Published private(set) var automaticProgress: Double = 0
    @Published private(set) var isZooming = false
    private var pinchActive = false
    private var zoomInFlight = false
    private var desiredZoom: CGFloat?

    var onPhoto: ((Data) -> Void)?
    var onCourseDraft: ((CourseCaptureDraft, CourseDraftStore) -> Bool)?
    private(set) var courseDraftStore: CourseDraftStore?
    private var failedCourseDraft: (draft: CourseCaptureDraft, store: CourseDraftStore)?
    var courseAutoCrop = true
    var courseSupportsRevisions = false
    var courseSupportsFusion = false
    private var fusionBase: CourseCaptureRevision?
    private var deliveredCourseLogical: UUID?
    private var deliveredCourseMedia: UUID?
    @Published private(set) var courseNotice: String?
    private var courseDraft: (draft: CourseCaptureDraft, store: CourseDraftStore, assessment: CoursePhotoAssessment?)?
    private var courseAlternates: [(id: UUID, store: CourseDraftStore, assessment: CoursePhotoAssessment)] = []
    private var lastCourseAssessment: CoursePhotoAssessment?
    private var courseAttempts = 0
    private var pendingAutomatic = false
    /// RG-181 : raison de la prise en cours (une reprise ou une meilleure vue vise la même diapo).
    private var pendingTrigger: SlideCaptureEngine.Trigger?
    private var pendingDraftStore: CourseDraftStore?
    private var pendingAutoCrop = true
    var hasCourseDraft: Bool { courseDraft != nil || failedCourseDraft != nil || !courseAlternates.isEmpty }

    func configureCourseStore(_ store: CourseDraftStore?) {
        guard store != courseDraftStore else { return }
        // Le brouillon appartient exclusivement à l'ancienne destination. Ne
        // jamais le comparer à une photo d'un autre carnet.
        if courseDraft != nil {
            courseDraft = nil; courseAttempts = 0
            courseNotice = "Photo de secours conservée dans le carnet précédent."
        }
        deliveredCourseLogical = nil; deliveredCourseMedia = nil
        fusionBase = nil
        courseAlternates.removeAll() // les fichiers restent dans leur journal
        courseDraftStore = store
        hasPendingCoursePhoto = failedCourseDraft != nil
        lastCourseAssessment = nil; recentAssessments.removeAll(); exposureProfile.reset(); engine.reset()
        syncCourseState()
    }
    @Published private(set) var hasPendingCoursePhoto = false
    var detectionPaused = false {
        didSet {
            if detectionPaused && !oldValue { resetTracking() }
            updateAnalysis()
        }
    }
    /// Mode cours : capture chaque NOUVELLE diapo toute seule (une diapo déjà prise n'est pas reprise),
    /// avec des analyses espacées pour économiser la batterie.
    var continuous = false { didSet { updateAnalysis() } }
    var courseFrequency = 0
    private var exposureProfile = CourseExposureProfile()
    private var pendingFrequency = 0
    private var recentAssessments: [CoursePhotoAssessment] = []
    /// RG-152 : décision de prise (nouvelle diapo, meilleure vue, reprise), pure et testée.
    private var engine = SlideCaptureEngine()
    /// RG-180 : réglage de sensibilité (niveau 20…80, 50 = règle d'origine), gardé sur cet appareil.
    @Published private(set) var captureLevel = CaptureSensitivity.storedLevel(
        UserDefaults.standard.object(forKey: CaptureSensitivity.key))
    /// Jauge « changement perçu » (0…100) ; publiée seulement pendant que le réglage est ouvert.
    @Published private(set) var changeLevel: Double?
    @Published private(set) var changeHidden = false
    /// Le réglage de sensibilité est affiché : mesure exacte et publication de la jauge.
    var measuringChange = false {
        didSet {
            guard measuringChange != oldValue else { return }
            engine.measuring = measuringChange
            if !measuringChange { changeLevel = nil; changeHidden = false }
        }
    }

    /// RG-180 : nouveau niveau (curseur) ; `nil` revient au réglage d'origine.
    func setCaptureLevel(_ level: Double?) {
        let value = level.map { CaptureSensitivity.storedLevel($0) } ?? CaptureSensitivity.standardLevel
        if level == nil || value == CaptureSensitivity.standardLevel {
            UserDefaults.standard.removeObject(forKey: CaptureSensitivity.key)
        } else {
            UserDefaults.standard.set(value, forKey: CaptureSensitivity.key)
        }
        if captureLevel != value { captureLevel = value }
        engine.threshold = CaptureSensitivity.threshold(level: value)
        syncCourseState()
    }
    private var observedSignature: [UInt8]?
    private var observedOcclusion: [UInt8]?
    private var captureTurns: Int?
    private var screenDimmed = false
    private var sessionNotice: String?
    private lazy var pipeline: CameraCapturePipeline = CameraCapturePipeline(
        onReady: { [weak self] generation, limits in
            guard let self, self.wantsSession, self.sessionGeneration == generation else { return }
            self.zoomLimits = limits
            if let limits { self.zoom = limits.clamp(limits.current) }
            self.setupRotationIfPossible()
        },
        onFrame: { [weak self] generation, epoch, candidates, signature, occlusion in
            guard let self, self.pipeline.accepts(generation: generation, epoch: epoch) else { return }
            self.handleLive(candidates, signature: signature, occlusion: occlusion)
        },
        onPhoto: { [weak self] request, data in self?.completeCapture(id: request, data: data) },
        onStatus: { [weak self] generation, status in
            guard let self, self.wantsSession, self.sessionGeneration == generation else { return }
            self.handleSessionStatus(status)
        }
    )
    var session: AVCaptureSession { pipeline.session }
    @Published private var zoomLimits: CameraCapturePipeline.ZoomLimits?
    var lensStops: [CGFloat] { zoomLimits?.lensStops ?? [] }
    var canZoom: Bool { wantsSession && zoomLimits != nil && !isCapturing }
    private func updateAnalysis() {
        pipeline.setAnalysis(generation: sessionGeneration,
                             paused: detectionPaused || isZooming || !wantsSession, continuous: continuous)
        syncCourseState()
    }

    /// RG-152 : secours en attente → moteur → pipeline. Le masque personne en direct
    /// et l'analyse à 2 Hz ne servent que si la capture auto attend une diapo.
    private func syncCourseState() {
        engine.updateFallback(courseDraft.map { current -> SlideCaptureEngine.Fallback in
            guard let metrics = current.assessment?.metrics else {
                // Qualité non mesurée : reprises espacées (RG-146), jamais de rafale.
                return SlideCaptureEngine.Fallback(obscured: 0, stripes: 0, usable: false)
            }
            return SlideCaptureEngine.Fallback(obscured: metrics.obscured, stripes: metrics.stripes, usable: metrics.usable)
        })
        let active = continuous && autoCapture && wantsSession && !detectionPaused && !isCapturing
        let seeking = active && engine.seeking
        engine.threshold = CaptureSensitivity.threshold(level: captureLevel)
        pipeline.setCourse(active: active, reference: engine.referenceSignature, seeking: seeking,
                           maskThreshold: min(1, engine.threshold))
        pipeline.setSensor(continuous: continuous && wantsSession, visible: !screenDimmed, seeking: seeking)
    }

    /// RG-153 : écran assombri (veille du mode cours) → aperçu sans rendu, capteur
    /// ralenti, gyroscope espacé. L'analyse et la capture automatique continuent.
    func setScreenDimmed(_ dimmed: Bool) {
        guard screenDimmed != dimmed else { return }
        screenDimmed = dimmed
        previewLayer?.connection?.isEnabled = !dimmed
        if motion.isGyroActive { motion.gyroUpdateInterval = dimmed ? 0.25 : (continuous ? 0.1 : 1.0 / 30) }
        syncCourseState()
    }

    private func handleSessionStatus(_ status: CameraCapturePipeline.Status) {
        switch status {
        case .interrupted(let reason):
            let notice: String
            switch AVCaptureSession.InterruptionReason(rawValue: reason) {
            case .videoDeviceInUseByAnotherClient?: notice = "Caméra utilisée par une autre app · reprise automatique ensuite."
            case .videoDeviceNotAvailableWithMultipleForegroundApps?: notice = "Caméra en pause : passe Sidenotes en plein écran."
            case .videoDeviceNotAvailableDueToSystemPressure?: notice = "Caméra en pause : appareil trop chaud · reprise automatique."
            default: notice = "Caméra en pause · reprise automatique."
            }
            sessionNotice = notice
            courseNotice = notice
            resetTracking()
        case .resumed:
            if let notice = sessionNotice, courseNotice == notice { courseNotice = nil }
            sessionNotice = nil
        case .failed:
            sessionNotice = "Caméra arrêtée par le système · quitte puis rouvre la caméra."
            courseNotice = sessionNotice
        }
    }
    // Les entrées de cycle de vie et le résultat photo sont traités sur le fil principal.
    private var wantsSession = false
    private var sessionGeneration: UInt64 = 0
    private var activePhotoID: UUID?
    private var pendingTargetSignature: [UInt8]?
    private var pendingTargetQuad: Quad?

    private weak var previewLayer: AVCaptureVideoPreviewLayer?
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var rotationObservation: NSKeyValueObservation?
    // Seule la génération Sendable traverse le callback KVO.
    private var rotationGeneration = UUID()

    private var lastExposureUpdate: CFTimeInterval = 0
    private var lastAutoShot: CFTimeInterval = 0

    // Suivi de la diapo (logique calée par simulation sur une détection bruitée).
    private var courseAnchor: Quad?
    private var tracked: Quad?                       // position moyenne de la diapo suivie
    private var target: CGPoint?                     // point touché par l'utilisateur (repère capteur)
    private var targetUntil: CFTimeInterval = 0
    private var stableSince: CFTimeInterval?         // début de la période immobile
    private var lastSeen: CFTimeInterval = 0
    private let motion = CMMotionManager()
    /// Temps pendant lequel la diapo doit rester immobile avant la capture automatique.
    static let stableDuration: CFTimeInterval = 0.9
    private static let sameSlide: CGFloat = 0.12      // au-delà : c'est un autre rectangle
    private static let still: CGFloat = 0.03          // tremblement toléré (part de l'image)
    private static let moved: CGFloat = 0.06          // au-delà : la diapo a vraiment bougé
    private static let dropout: CFTimeInterval = 0.35 // détection perdue tolérée

    // MARK: Cycle de vie

    func attach(_ layer: AVCaptureVideoPreviewLayer) {
        if previewLayer !== layer {
            invalidateRotation()
            previewLayer = layer
            if screenDimmed { layer.connection?.isEnabled = false }
        }
        setupRotationIfPossible()
    }

    func detach(_ layer: AVCaptureVideoPreviewLayer) {
        guard previewLayer === layer else { return }
        invalidateRotation()
        previewLayer = nil
    }

    private func invalidateRotation() {
        rotationGeneration = UUID()
        rotationObservation?.invalidate()
        rotationObservation = nil
        rotationCoordinator = nil
    }

    func start() {
        guard !wantsSession else { return }
        wantsSession = true
        sessionGeneration &+= 1
        detectionPaused = false
        resetTracking()
        updateAnalysis()
        let generation = sessionGeneration
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            authorized = true
            run()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async {
                    guard self.wantsSession, self.sessionGeneration == generation else { return }
                    self.authorized = ok
                    if ok { self.run() }
                }
            }
        default:
            authorized = false
        }
    }

    func stop() {
        flushCourseDraft()
        wantsSession = false
        sessionGeneration &+= 1
        detectionPaused = true
        pinchActive = false
        zoomInFlight = false
        desiredZoom = nil
        isZooming = false
        resetTracking()
        activePhotoID = nil
        // Une prise en vol n'aboutira plus : rien n'est marqué comme pris.
        engine.captureEnded(success: false)
        zoomLimits = nil
        isCapturing = false
        motion.stopGyroUpdates()
        pipeline.stop()
    }

    /// Le téléphone tourne-t-il (main qui bouge, on vise) ? Pas de capture automatique pendant ce temps.
    private var phoneMoving: Bool {
        guard let r = motion.gyroData?.rotationRate else { return false }
        return (r.x * r.x + r.y * r.y + r.z * r.z).squareRoot() > 0.35
    }

    private func run() {
        if motion.isGyroAvailable, !motion.isGyroActive {
            motion.gyroUpdateInterval = screenDimmed ? 0.25 : continuous ? 0.1 : 1.0 / 30
            motion.startGyroUpdates()
        }
        pipeline.start(generation: sessionGeneration)
    }

    private func setupRotationIfPossible() {
        guard rotationCoordinator == nil, zoomLimits != nil, let layer = previewLayer,
              let device = session.inputs.compactMap({ ($0 as? AVCaptureDeviceInput)?.device }).first else { return }
        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: layer)
        rotationCoordinator = coordinator
        let generation = rotationGeneration
        applyPreviewRotation(coordinator.videoRotationAngleForHorizonLevelPreview, generation: generation)
        rotationObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.new]) { [weak self] c, _ in
            let angle = c.videoRotationAngleForHorizonLevelPreview
            Task { @MainActor [weak self] in
                self?.applyPreviewRotation(angle, generation: generation)
            }
        }
    }

    private func applyPreviewRotation(_ angle: CGFloat, generation: UUID) {
        guard rotationGeneration == generation, rotationCoordinator != nil,
              let connection = previewLayer?.connection,
              connection.videoRotationAngle != angle,
              connection.isVideoRotationAngleSupported(angle) else { return }
        connection.videoRotationAngle = angle
    }

    // MARK: Actions

    func capture(automatic: Bool = false, trigger: SlideCaptureEngine.Trigger? = nil) {
        guard wantsSession, !isCapturing, !isZooming, zoomLimits != nil else { return }
        if continuous && failedCourseDraft != nil && !flushCourseDraft() { return }
        if !automatic && continuous && !flushCourseDraft() { return }
        if automatic && continuous && onCourseDraft != nil && courseDraftStore == nil {
            courseNotice = "Choisis le carnet de destination avant la capture automatique."
            return
        }
        pendingAutomatic = automatic && continuous && courseDraftStore != nil && onCourseDraft != nil
        pendingTrigger = trigger
        pendingDraftStore = pendingAutomatic ? courseDraftStore : nil
        pendingAutoCrop = courseAutoCrop
        stableSince = nil
        stability = 0
        automaticProgress = 0
        let id = UUID()
        activePhotoID = id
        pendingTargetSignature = continuous ? observedSignature : nil
        pendingTargetQuad = continuous ? courseAnchor : nil
        if continuous {
            // La vue (empreinte + masque) n'est retenue comme « prise » qu'après remise.
            engine.captureBegan(trigger ?? .manual, signature: observedSignature, occlusion: observedOcclusion,
                                time: CACurrentMediaTime())
        }
        isCapturing = true
        syncCourseState()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let angle = rotationCoordinator?.videoRotationAngleForHorizonLevelCapture ?? 90
        let frequency = pendingAutomatic && courseFrequency == 0 ? exposureProfile.select(retry: courseAttempts > 0) : courseFrequency
        pendingFrequency = frequency
        pipeline.capture(request: id, angle: angle,
                         flashRaw: continuous ? AVCaptureDevice.FlashMode.off.rawValue : UserDefaults.standard.integer(forKey: SettingsKeys.flashMode),
                         courseFrequency: continuous ? frequency : nil)
    }

    func beginZoomInteraction() {
        guard canZoom else { return }
        pinchActive = true
        suspendForZoom()
    }

    func endZoomInteraction() {
        pinchActive = false
        finishZoomIfIdle()
    }

    private func suspendForZoom() {
        guard !isZooming else { return }
        isZooming = true
        resetTracking()
        target = nil
        targetUntil = 0
        updateAnalysis()
    }

    private func finishZoomIfIdle() {
        guard isZooming, !pinchActive, !zoomInFlight, desiredZoom == nil else { return }
        isZooming = false
        resetTracking()
        updateAnalysis()
    }

    func setZoom(_ display: CGFloat) {
        guard canZoom, let zoomLimits, display.isFinite else { return }
        let next = zoomLimits.clamp(display)
        guard abs(next - zoom) > 0.001 else { return }
        suspendForZoom()
        zoom = next
        desiredZoom = next
        submitZoomIfNeeded()
    }

    // Une seule mutation device en vol ; le pincement remplace la demande
    // en attente plutôt que d'empiler des locks AVFoundation par frame.
    private func submitZoomIfNeeded() {
        guard !zoomInFlight, let requested = desiredZoom else { finishZoomIfIdle(); return }
        desiredZoom = nil
        zoomInFlight = true
        let generation = sessionGeneration
        pipeline.setZoom(requested, generation: generation) { [weak self] actual in
            guard let self, self.wantsSession, self.sessionGeneration == generation else { return }
            self.zoomInFlight = false
            if self.desiredZoom == nil, let actual { self.zoom = actual }
            self.submitZoomIfNeeded()
        }
    }

    func focus(at layerPoint: CGPoint) {
        guard let layer = previewLayer else { return }
        let p = layer.captureDevicePointConverted(fromLayerPoint: layerPoint)
        setPointOfInterest(p, focus: true)
        // Le point touché indique aussi la diapo voulue : on suit le rectangle qui le contient (pendant 8 s).
        target = p
        targetUntil = continuous ? .infinity : CACurrentMediaTime() + 8
        resetTracking()
    }

    private func setPointOfInterest(_ p: CGPoint, focus: Bool) {
        pipeline.setPointOfInterest(p, focus: focus)
    }

    // MARK: Détection live

    private func resetTracking() {
        courseAnchor = nil
        tracked = nil; stableSince = nil; stability = 0; automaticProgress = 0; livePoints = nil
        observedSignature = nil; observedOcclusion = nil
        engine.forgetObservations()
        pipeline.setQuad(nil)
    }

    private func handleLive(_ candidates: [Quad], signature: [UInt8]?, occlusion: [UInt8]? = nil) {
        guard wantsSession, !detectionPaused, !isZooming, zoomLimits != nil, let layer = previewLayer else { return }
        let now = CACurrentMediaTime()
        if continuous {
            handleCourse(candidates, signature: signature, occlusion: occlusion, layer: layer, now: now)
            return
        }
        guard !candidates.isEmpty else {
            // Quelques images sans détection ne remettent pas tout à zéro (reflets, quelqu'un qui passe).
            if continuous || now - lastSeen > Self.dropout { resetTracking() }
            return
        }
        lastSeen = now

        // On garde la diapo déjà suivie si elle est encore là ; sinon, le meilleur candidat.
        // Si l'utilisateur a touché l'écran : le rectangle qui contient ce point passe avant tout.
        var quad = candidates[0]
        if let p = target, now < targetUntil, let hit = candidates.first(where: { $0.contains(p) }) {
            quad = hit
            if let t = tracked, !t.contains(p) { resetTracking() }
        }
        if let t = tracked, (target == nil || now >= targetUntil),
           let near = candidates.min(by: { $0.maxDistance(to: t) < $1.maxDistance(to: t) }),
           near.maxDistance(to: t) < Self.sameSlide {
            quad = near
        }

        if let t = tracked, quad.maxDistance(to: t) < Self.sameSlide {
            let deviation = quad.maxDistance(to: t)
            tracked = t.blended(toward: quad, amount: 0.35)          // moyenne glissante : contour posé
            let moving = phoneMoving
            if deviation < Self.still && !moving {
                if stableSince == nil { stableSince = now }
            } else if continuous || deviation > Self.moved || moving {
                stableSince = nil                                    // entre les deux : on garde le chrono
            }
        } else {
            tracked = quad
            stableSince = nil
        }
        stability = stableSince.map { min(1, (now - $0) / Self.stableDuration) } ?? 0

        guard let shown = tracked else { return }
        livePoints = shown.points.map { layer.layerPointConverted(fromCaptureDevicePoint: $0) }

        // Mesure de l'exposition sur la diapo elle-même → texte bien lisible.
        if now - lastExposureUpdate > 1.0 {
            lastExposureUpdate = now
            setPointOfInterest(shown.center, focus: false)
        }

        // La caméra ponctuelle conserve sa cadence et son comportement.
        let ready = autoCapture && !isCapturing && now - lastAutoShot > 2.5
        automaticProgress = ready ? stability : 0
        if ready, stability >= 1 {
            lastAutoShot = now
            capture()
        }
    }

    private func handleCourse(_ candidates: [Quad], signature: [UInt8]?, occlusion: [UInt8]?,
                              layer: AVCaptureVideoPreviewLayer, now: CFTimeInterval) {
        if phoneMoving {
            target = nil
            resetTracking()
            return
        }
        let selected: Quad?
        if let anchor = courseAnchor {
            selected = candidates.filter { CourseTargetGeometry.matches($0.points, anchor: anchor.points) }
                .min(by: { $0.maxDistance(to: anchor) < $1.maxDistance(to: anchor) })
        } else if let target {
            selected = candidates.first(where: { $0.contains(target) })
        } else {
            selected = candidates.first
        }
        guard let selected = selected ?? (signature != nil ? courseAnchor : nil) else {
            // Ne jamais sauter sur le décor lors d'une occultation.
            stableSince = nil
            if stability != 0 { stability = 0 }
            if automaticProgress != 0 { automaticProgress = 0 }
            if livePoints != nil { livePoints = nil }
            observedSignature = nil; observedOcclusion = nil; engine.forgetObservations()
            return
        }
        if courseAnchor == nil {
            exposureProfile.reset()
            courseAnchor = selected
            target = nil
            lastExposureUpdate = now
            setPointOfInterest(selected.center, focus: true)
        }
        let anchor = courseAnchor ?? selected
        pipeline.setQuad(anchor)
        let turns = CourseSensorPolicy.quarterTurns(angle: Double(rotationCoordinator?.videoRotationAngleForHorizonLevelCapture ?? 90))
        if turns != captureTurns { captureTurns = turns; pipeline.setCaptureTurns(turns) }
        // RG-153 : publier seulement ce qui change (aucune invalidation SwiftUI au repos).
        let points = anchor.points.map { layer.layerPointConverted(fromCaptureDevicePoint: $0) }
        if livePoints != points { livePoints = points }
        if stableSince == nil { stableSince = now }
        let steady = stableSince.map { min(1, (now - $0) / Self.stableDuration) } ?? 0
        if stability != steady { stability = steady }
        observedSignature = signature
        observedOcclusion = occlusion
        // « Quand je veux » : aucune comparaison inutile (la dernière prise reste la référence).
        guard autoCapture else {
            engine.forgetObservations()
            if automaticProgress != 0 { automaticProgress = 0 }
            if measuringChange, changeLevel != nil { changeLevel = nil }
            return
        }
        let ready = !isCapturing && steady >= 1
        let trigger = engine.observe(.init(time: now, signature: signature, occlusion: occlusion, ready: ready))
        if measuringChange {
            // Valeurs arrondies : aucune invalidation SwiftUI tant que la jauge ne bouge pas.
            let level = CaptureSensitivity.level(score: engine.lastScore).map { $0.rounded() }
            if changeLevel != level { changeLevel = level }
            if changeHidden != engine.lastScoreHidden { changeHidden = engine.lastScoreHidden }
        }
        let progress = trigger != nil ? 1 : (!isCapturing && engine.confirming ? steady : 0)
        if automaticProgress != progress { automaticProgress = progress }
        if let trigger { capture(automatic: true, trigger: trigger) }
    }

    @discardableResult
    func flushCourseDraft() -> Bool {
        if let current = courseDraft {
            guard deliveredCourseMedia == current.draft.id || onCourseDraft?(current.draft, current.store) == true else {
                courseNotice = "Photo de secours conservée · envoi à réessayer"
                return false
            }
            lastCourseAssessment = current.assessment
            if let assessment = current.assessment, assessment.metrics.usable {
                recentAssessments.append(assessment)
                if recentAssessments.count > 128 { recentAssessments.removeFirst() }
            }
            // Une seule tentative de fusion, après clôture de la diapo. Le
            // récepteur garde un cadre séparé si la preuve est insuffisante.
            if courseSupportsFusion, current.draft.autoCrop, let a = current.assessment,
               a.quad != nil, a.mask != nil, !a.metrics.usable {
                fusionBase = .init(logicalID: deliveredCourseLogical ?? current.draft.id,
                                   baseMediaID: current.draft.id, combineVisibleRegions: true)
            } else { fusionBase = nil }
            courseDraft = nil; courseAttempts = 0
            deliveredCourseLogical = nil; deliveredCourseMedia = nil
            courseNotice = current.draft.warning
        }
        while let alternate = courseAlternates.first {
            do {
                if let best = lastCourseAssessment, let oldMask = alternate.assessment.mask,
                   let newMask = best.mask, best.same(as: alternate.assessment),
                   CoursePhotoIdentity.retainsCoverage(old: oldMask, new: newMask),
                   best.metrics.usable || best.metrics.improves(alternate.assessment.metrics) {
                    try alternate.store.remove(alternate.id)
                } else {
                    var draft = try alternate.store.read(alternate.id)
                    if draft.revision == nil, let fusionBase, let best = lastCourseAssessment,
                       draft.autoCrop, CoursePhotoFusion.mayCombine(base: best, donor: alternate.assessment) {
                        draft.revision = fusionBase
                        try alternate.store.save(draft)
                        self.fusionBase = nil
                    }
                    guard onCourseDraft?(draft, alternate.store) == true else {
                        courseNotice = "Vue complémentaire conservée · envoi à réessayer"
                        return false
                    }
                }
                courseAlternates.removeFirst()
            } catch {
                courseNotice = "Vue complémentaire conservée · sauvegarde à vérifier"
                return false
            }
        }
        if let failed = failedCourseDraft {
            guard failed.store == courseDraftStore else {
                courseNotice = "Reconnecte le carnet précédent pour sauvegarder la photo."
                return false
            }
            // En dernier recours, laisser l'outbox ou le carnet écrire le
            // secours, même si le journal provisoire est inaccessible.
            guard onCourseDraft?(failed.draft, failed.store) == true else {
                courseNotice = "Photo de secours non enregistrée · réessaie sans quitter."
                return false
            }
            failedCourseDraft = nil
        }
        fusionBase = nil
        hasPendingCoursePhoto = false
        syncCourseState()
        return true
    }

    private func completeCapture(id: UUID, data: Data?) {
        guard wantsSession, activePhotoID == id else { return }
        if pendingAutomatic, let data, let store = pendingDraftStore {
            let draft = CourseCaptureDraft(data: data, autoCrop: pendingAutoCrop)
            do { try store.save(draft) } catch {
                // L'original reste en mémoire tant qu'aucune voie d'écriture
                // n'a confirmé sa prise en charge ; ne jamais changer de cible.
                failedCourseDraft = (draft, store)
                hasPendingCoursePhoto = true
                let delivered = flushCourseDraft()
                engine.captureEnded(success: delivered)
                if !delivered {
                    autoCapture = false
                    detectionPaused = true
                    courseNotice = "Photo non sauvegardée · réessaie sans quitter."
                }
                activePhotoID = nil; isCapturing = false
                syncCourseState()
                return
            }
            let targetReference = pendingTargetSignature, targetQuad = pendingTargetQuad
            // RG-181 : le moteur ne demande une reprise ou une meilleure vue que pour la diapo
            // qu'il voit identique ; ce cliché ne doit jamais devenir une nouvelle diapo.
            let sameSlide = pendingTrigger == .betterView || pendingTrigger == .retry
            Task { [weak self] in
                let assessment = await Task.detached(priority: .userInitiated) {
                    CoursePhotoEvaluator.assess(data, liveReference: targetReference, liveAnchor: targetQuad)
                }.value
                guard let self, self.wantsSession, self.activePhotoID == id else { return }
                if store == self.courseDraftStore {
                    if let assessment, let seconds = assessment.exposureSeconds, self.courseFrequency == 0 {
                        let cycles = seconds * Double(self.pendingFrequency)
                        let actual = cycles.isFinite && cycles >= 0.9 && abs(cycles - cycles.rounded()) <= 0.08
                        let metrics = assessment.metrics
                        self.exposureProfile.record(frequency: self.pendingFrequency, stripes: metrics.stripes,
                                                    reliable: actual && metrics.hasCrop && metrics.hasMask && metrics.obscured < 0.02)
                    }
                    let recorded = self.acceptCourseDraft(draft, store: store, assessment: assessment, sameSlide: sameSlide)
                    self.engine.captureEnded(success: recorded)
                } else {
                    self.engine.captureEnded(success: false)
                    self.courseNotice = "Photo de secours conservée dans le carnet de destination précédent."
                }
                self.activePhotoID = nil; self.isCapturing = false
                self.syncCourseState()
            }
            return
        }
        activePhotoID = nil
        // Le résultat est remis avant le signal de fin, pour que Terminer
        // ne ferme pas une session dont la dernière photo n'est pas encore remise.
        if pendingAutomatic && data == nil { courseNotice = "Capture impossible · nouvelle tentative si la diapo reste visible." }
        engine.captureEnded(success: data != nil)
        if let data { onPhoto?(data) }
        isCapturing = false
        syncCourseState()
    }

    /// Une prise provisoire peut rejoindre le carnet immédiatement. Les
    /// améliorations suivantes sont des paquets distincts avec CAS du média.
    /// Ancien récepteur ou contour incertain : conserver le lot RG-146.
    private func publishCoursePreviewIfPossible() {
        guard let current = courseDraft, current.draft.autoCrop,
              current.assessment?.quad != nil, deliveredCourseMedia != current.draft.id,
              courseSupportsRevisions || deliveredCourseLogical != nil else { return }
        guard onCourseDraft?(current.draft, current.store) == true else { return }
        deliveredCourseLogical = deliveredCourseLogical ?? current.draft.id
        deliveredCourseMedia = current.draft.id
    }

    /// true : la vue photographiée est prise en charge (diapo connue, secours
    /// conservé ou doublon prouvé) ; false : rien n'est marqué comme pris.
    @discardableResult
    private func acceptCourseDraft(_ raw: CourseCaptureDraft, store: CourseDraftStore,
                                   assessment: CoursePhotoAssessment?, sameSlide: Bool = false) -> Bool {
        var draft = raw
        // Un contour ambigu reste entier pour ne pas couper de texte. Le récepteur
        // reçoit le cadre choisi en post-traitement avec l'original inchangé.
        draft.chosen = assessment?.quad ?? .full
        draft.warning = assessment?.metrics.warning ?? (assessment == nil ? "Qualité non vérifiée : cliché de secours." : nil)
        do { try store.save(draft) } catch {
            courseNotice = "Qualité non enregistrée : original de secours conservé."
            if !flushCourseDraft() { return false }
            _ = onCourseDraft?(raw, store)
            return false
        }
        if let current = courseDraft {
            let proven = assessment.flatMap { next in current.assessment.map { next.same(as: $0) } } == true
            // RG-181 : une reprise ou une meilleure vue vise la diapo en cours, que le moteur voit
            // identique en direct. Ombre ou silhouette mal découpée peuvent faire échouer la preuve
            // photo : ce cliché reste alors la même diapo, sauf texte clairement différent.
            let conflicting = assessment.flatMap { next in
                current.assessment.map { CourseTextEvidence.conflicts(next.text, $0.text) }
            } == true
            let same = proven || (sameSlide && !conflicting)
            // Un contour ou masque non mesuré ne prouve pas une identité :
            // conserver le nouveau contenu plutôt que l'éliminer silencieusement.
            if same {
                courseAttempts += 1
                let coverageKept: Bool = {
                    guard let newMask = assessment?.mask, let oldMask = current.assessment?.mask else { return false }
                    return CoursePhotoIdentity.retainsCoverage(old: oldMask, new: newMask)
                }()
                let unmeasured = assessment?.mask == nil || current.assessment?.mask == nil
                if let assessment, let old = current.assessment, assessment.metrics.improves(old.metrics),
                   coverageKept || (sameSlide && unmeasured) {
                    // Le candidat est déjà sur disque ; garder le meilleur UUID. Si
                    // la suppression échoue, l'ancien original reste récupérable.
                    if let logical = deliveredCourseLogical, let media = deliveredCourseMedia {
                        draft.revision = CourseCaptureRevision(logicalID: logical, baseMediaID: media)
                        do { try store.save(draft) } catch {
                            courseNotice = "Meilleur original conservé · révision à réessayer"
                            return false
                        }
                    }
                    courseDraft = (draft, store, assessment)
                    // Ne jamais supprimer le journal d'une prise déjà remise ;
                    // il appartient à la chaîne de livraison jusqu'à sa persistance.
                    if deliveredCourseMedia != current.draft.id { try? current.store.remove(current.draft.id) }
                    publishCoursePreviewIfPossible()
                } else if courseAlternates.isEmpty, let assessment, let old = current.assessment, let oldMask = old.mask,
                          let newMask = assessment.mask,
                          !CoursePhotoIdentity.retainsCoverage(old: newMask, new: oldMask) {
                    // RG-181 : une seule vue complémentaire par diapo (pas de série de doublons).
                    // Une autre région devient visible sans amélioration globale sûre.
                    // Attendre le meilleur cliché final avant d'envoyer ce secours.
                    draft.warning = "Vue complémentaire : une autre portion de la diapo est visible."
                    do {
                        try store.save(draft)
                        courseAlternates.append((draft.id, store, assessment))
                    } catch { courseNotice = "Vue complémentaire conservée · vérifie la sauvegarde." }
                } else { try? store.remove(draft.id) }
                if courseDraft?.assessment?.metrics.usable == true { flushCourseDraft() }
                else { courseNotice = "Secours conservé · recherche d’une meilleure vue" }
                return true
            }
            // Contenu distinct ou incertain : ne pas écraser la diapo précédente.
            if !flushCourseDraft() {
                autoCapture = false
                detectionPaused = true
                courseNotice = "Deux originaux conservés · envoi à réessayer"
                return false
            }
        }
        if let assessment, let newMask = assessment.mask, recentAssessments.contains(where: { previous in
            guard let oldMask = previous.mask else { return false }
            return assessment.provenDuplicate(of: previous) &&
                CoursePhotoIdentity.retainsCoverage(old: newMask, new: oldMask)
        }) {
            try? store.remove(draft.id)
            return true
        }
        courseDraft = (draft, store, assessment)
        hasPendingCoursePhoto = true
        courseAttempts = 1
        publishCoursePreviewIfPossible()
        if assessment?.metrics.usable == true { flushCourseDraft() }
        else { courseNotice = "Secours conservé · recherche d’une meilleure vue" }
        return true
    }
}
