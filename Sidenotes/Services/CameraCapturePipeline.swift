import AVFoundation
import UIKit
import CoreMotion
import ImageIO
import Vision
import os

/// Frontière AVFoundation : les objets Objective-C de capture ne sont pas
/// Sendable. La conformité contrôlée manuellement ne concerne QUE ce propriétaire,
/// jamais CameraService, le modèle, ou les objets UI.
/// Invariants : toutes les mutations session/device/outputs et la table des
/// photos appartiennent à sessionQueue ; lastDetection et la requête Vision du
/// masque personne à videoQueue ; état d'analyse sous verrou. Les callbacks ne
/// transportent que des valeurs.
/// La référence session immuable est partagée avec AVCaptureVideoPreviewLayer
/// (usage documenté AVFoundation), aucune mutation de session depuis l'UI.
final class CameraCapturePipeline: NSObject, @unchecked Sendable {
    struct ZoomLimits: Sendable {
        let minimum: CGFloat
        let maximum: CGFloat
        let wide: CGFloat
        var switchFactors: [CGFloat] = []
        var current: CGFloat = 1

        func clamp(_ display: CGFloat) -> CGFloat {
            let value = display.isFinite ? display : 1
            return max(minimum, min(value * wide, maximum)) / wide
        }

        // Les seuils de la caméra virtuelle correspondent aux champs de
        // vision natifs, pas à une liste d'objectifs codée en dur.
        var lensStops: [CGFloat] {
            var result: [CGFloat] = []
            for value in ([CGFloat(1)] + switchFactors).sorted()
                where value.isFinite && value >= minimum && value <= maximum {
                let display = value / wide
                if result.last.map({ abs($0 - display) > 0.001 }) ?? true {
                    result.append(display)
                }
            }
            return result.isEmpty ? [clamp(1)] : result
        }
    }

    struct Analysis: Sendable {
        var generation: UInt64 = 0
        var epoch: UInt64 = 0
        var paused = true
        var continuous = false
        var quad: Quad?
        var signature: [UInt8]?
        // RG-152 : la capture auto attend une diapo ; dernière prise et recherche
        // d'une vue dégagée décident seules du calcul du masque personne en direct.
        var courseActive = false
        var reference: [UInt8]?
        var seeking = false
        /// RG-180 : seuil de capture réglé, au plus 1 (masque personne cherché plus tôt si plus sensible).
        var maskThreshold: Double = 1
        var quarterTurns = 1
        var lastFrame: CFTimeInterval = 0
    }

    /// RG-153 : événements de session remontés à l'interface (valeurs seulement).
    enum Status: Sendable, Equatable {
        case interrupted(reason: Int)
        case resumed
        case failed
    }

    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "sidenotes.session")
    private let videoQueue = DispatchQueue(label: "sidenotes.video")
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private var device: AVCaptureDevice?
    private var configured = false
    private var wideFactor: CGFloat = 1
    private var photoRequests: [Int64: UUID] = [:]
    private var exposureRequest: UUID?
    private var exposurePhotoID: Int64?
    private var lastDetection: CFTimeInterval = 0
    private var lastContourCheck: CFTimeInterval = 0
    private var contourEpoch: UInt64?
    // Masque personne (videoQueue) : requête réutilisée, modèle chargé une seule fois.
    private let personRequest: VNGeneratePersonSegmentationRequest = {
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .balanced
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        return request
    }()
    private let personHandler = VNSequenceRequestHandler()
    // Cadence capteur et reprise de session (sessionQueue).
    private var wantsRunning = false
    private var sensorContinuous = false
    private var sensorVisible = true
    private var sensorSeeking = false
    private var pressureLevel = 0
    private var appliedFrameRate: Double?
    private var interrupted = false
    private var restartAttempts = 0
    private var watchdogScheduled = false
    private var pressureObservation: NSKeyValueObservation?
    private var sessionObservers: [NSObjectProtocol] = []
    private let analysis = OSAllocatedUnfairLock(initialState: Analysis())
    private let onReady: @MainActor @Sendable (UInt64, ZoomLimits?) -> Void
    private let onFrame: @MainActor @Sendable (UInt64, UInt64, [Quad], [UInt8]?, [UInt8]?) -> Void
    private let onPhoto: @MainActor @Sendable (UUID, Data?) -> Void
    private let onStatus: @MainActor @Sendable (UInt64, Status) -> Void

    init(onReady: @escaping @MainActor @Sendable (UInt64, ZoomLimits?) -> Void,
         onFrame: @escaping @MainActor @Sendable (UInt64, UInt64, [Quad], [UInt8]?, [UInt8]?) -> Void,
         onPhoto: @escaping @MainActor @Sendable (UUID, Data?) -> Void,
         onStatus: @escaping @MainActor @Sendable (UInt64, Status) -> Void = { _, _ in }) {
        self.onReady = onReady
        self.onFrame = onFrame
        self.onPhoto = onPhoto
        self.onStatus = onStatus
        super.init()
        observeSession()
    }

    deinit {
        sessionObservers.forEach { NotificationCenter.default.removeObserver($0) }
        pressureObservation?.invalidate()
    }

    func setAnalysis(generation: UInt64, paused: Bool, continuous: Bool) {
        analysis.withLock { state in
            guard state.generation != generation || state.paused != paused ||
                state.continuous != continuous else { return }
            if state.generation != generation || state.continuous != continuous || state.paused != paused {
                state.quad = nil
                state.signature = nil
            }
            state.generation = generation
            state.paused = paused
            state.continuous = continuous
            state.epoch &+= 1
        }
    }

    func accepts(generation: UInt64, epoch: UInt64) -> Bool {
        analysis.withLock { !$0.paused && $0.generation == generation && $0.epoch == epoch }
    }

    func setQuad(_ quad: Quad?) {
        analysis.withLock { state in
            guard state.quad != quad else { return }
            state.quad = quad; state.signature = nil; state.epoch &+= 1
        }
    }
    /// RG-152 : dernière prise (référence) et recherche d'une vue dégagée.
    func setCourse(active: Bool, reference: [UInt8]?, seeking: Bool, maskThreshold: Double = 1) {
        analysis.withLock { state in
            state.courseActive = active
            state.reference = active ? reference : nil
            state.seeking = active && seeking
            state.maskThreshold = min(max(maskThreshold.isFinite ? maskThreshold : 1, 0.000_1), 1)
        }
    }
    /// Quarts de tour horaires qui redressent l'image (orientation du masque Vision).
    func setCaptureTurns(_ turns: Int) {
        analysis.withLock { $0.quarterTurns = ((turns % 4) + 4) % 4 }
    }
    func currentSignature() -> [UInt8]? { analysis.withLock { $0.signature } }

    /// RG-153 : cadence du capteur. Mode cours seulement ; ailleurs, cadence d'origine.
    func setSensor(continuous: Bool, visible: Bool, seeking: Bool) {
        sessionQueue.async { [self] in
            guard sensorContinuous != continuous || sensorVisible != visible || sensorSeeking != seeking else { return }
            sensorContinuous = continuous; sensorVisible = visible; sensorSeeking = seeking
            applySensorRate()
        }
    }

    func start(generation: UInt64) {
        sessionQueue.async { [self] in
            dispatchPrecondition(condition: .onQueue(sessionQueue))
            guard analysis.withLock({ $0.generation == generation }) else { return }
            if !configured { configure() }
            guard analysis.withLock({ $0.generation == generation }) else { return }
            wantsRunning = true
            restartAttempts = 0
            if configured, !session.isRunning { session.startRunning() }
            applySensorRate()
            scheduleWatchdog()
            let limits: ZoomLimits? = session.isRunning ? device.map {
                ZoomLimits(minimum: $0.minAvailableVideoZoomFactor,
                           maximum: min($0.maxAvailableVideoZoomFactor, wideFactor * 15),
                           wide: wideFactor,
                           switchFactors: $0.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat(truncating: $0) },
                           current: $0.videoZoomFactor / wideFactor)
            } : nil
            let ready = onReady
            DispatchQueue.main.async { ready(generation, limits) }
        }
    }

    func stop() {
        sessionQueue.async { [self] in
            wantsRunning = false
            photoRequests.removeAll()
            restoreCourseExposure()
            // Le périphérique est partagé : rendre sa cadence d'origine aux autres écrans.
            sensorContinuous = false
            applySensorRate()
            if session.isRunning { session.stopRunning() }
        }
    }

    // MARK: RG-153 — cadence capteur, pression système, interruptions

    private func applySensorRate() {
        dispatchPrecondition(condition: .onQueue(sessionQueue))
        guard configured, let device else { return }
        let ranges = device.activeFormat.videoSupportedFrameRateRanges
        let wanted = sensorContinuous
            ? CourseSensorPolicy.frameRate(visible: sensorVisible, seeking: sensorSeeking, pressure: pressureLevel,
                                           lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
            : nil
        let target = wanted.flatMap { fps in
            CourseSensorPolicy.clamp(fps, ranges: ranges.map { $0.minFrameRate...$0.maxFrameRate })
        }
        guard target != appliedFrameRate, (try? device.lockForConfiguration()) != nil else { return }
        if let target, let range = ranges.first(where: { $0.minFrameRate <= target && target <= $0.maxFrameRate }) {
            // Valeurs exactes de la plage aux bornes : aucune exception de plage.
            let duration = target >= range.maxFrameRate ? range.minFrameDuration
                : target <= range.minFrameRate ? range.maxFrameDuration
                : CMTime(value: 1, timescale: CMTimeScale(target.rounded()))
            // Ordre qui garde toujours min ≤ max pendant le changement.
            if CMTimeCompare(duration, device.activeVideoMaxFrameDuration) > 0 {
                device.activeVideoMaxFrameDuration = duration
                device.activeVideoMinFrameDuration = duration
            } else {
                device.activeVideoMinFrameDuration = duration
                device.activeVideoMaxFrameDuration = duration
            }
            appliedFrameRate = target
        } else {
            // kCMTimeInvalid : cadence d'origine du format actif.
            device.activeVideoMinFrameDuration = .invalid
            device.activeVideoMaxFrameDuration = .invalid
            appliedFrameRate = nil
        }
        device.unlockForConfiguration()
    }

    private static func pressure(_ level: AVCaptureDevice.SystemPressureState.Level) -> Int {
        switch level {
        case .nominal: return 0
        case .fair: return 1
        case .serious: return 2
        case .critical: return 3
        case .shutdown: return 4
        default: return 0
        }
    }

    private func observeSession() {
        let center = NotificationCenter.default
        sessionObservers.append(center.addObserver(forName: AVCaptureSession.runtimeErrorNotification,
                                                   object: session, queue: nil) { [weak self] _ in
            guard let self else { return }
            self.sessionQueue.async { [self] in self.recoverSession() }
        })
        sessionObservers.append(center.addObserver(forName: AVCaptureSession.wasInterruptedNotification,
                                                   object: session, queue: nil) { [weak self] note in
            let reason = (note.userInfo?[AVCaptureSessionInterruptionReasonKey] as? NSNumber)?.intValue ?? 0
            guard let self else { return }
            self.sessionQueue.async { [self] in
                self.interrupted = true
                self.notify(.interrupted(reason: reason))
            }
        })
        sessionObservers.append(center.addObserver(forName: AVCaptureSession.interruptionEndedNotification,
                                                   object: session, queue: nil) { [weak self] _ in
            guard let self else { return }
            self.sessionQueue.async { [self] in
                self.interrupted = false
                self.restartAttempts = 0
                self.notify(.resumed)
            }
        })
    }

    private func notify(_ status: Status) {
        let generation = analysis.withLock { $0.generation }
        let callback = onStatus
        DispatchQueue.main.async { callback(generation, status) }
    }

    /// Erreur d'exécution (services média réinitialisés…) : relancer la session,
    /// au plus trois fois avec un délai croissant, sans jamais toucher aux photos.
    private func recoverSession() {
        dispatchPrecondition(condition: .onQueue(sessionQueue))
        guard wantsRunning, configured else { return }
        restartAttempts += 1
        guard restartAttempts <= 3 else {
            if restartAttempts == 4 { notify(.failed) } // un seul message, pas toutes les 15 s
            return
        }
        sessionQueue.asyncAfter(deadline: .now() + Double(restartAttempts)) { [self] in
            guard wantsRunning, configured, !interrupted, !session.isRunning else { return }
            session.startRunning()
            if session.isRunning { notify(.resumed) }
        }
    }

    /// Filet de sécurité d'un cours de plusieurs heures : session arrêtée sans
    /// interruption signalée (aucune image depuis 20 s) → relance.
    private func scheduleWatchdog() {
        dispatchPrecondition(condition: .onQueue(sessionQueue))
        guard !watchdogScheduled else { return }
        watchdogScheduled = true
        sessionQueue.asyncAfter(deadline: .now() + 15) { [weak self] in self?.watchdog() }
    }

    private func watchdog() {
        dispatchPrecondition(condition: .onQueue(sessionQueue))
        watchdogScheduled = false
        guard wantsRunning, configured else { return }
        let silence = CACurrentMediaTime() - analysis.withLock { $0.lastFrame }
        if silence < 5 { restartAttempts = 0 }
        if silence > 20, !interrupted, !session.isRunning { recoverSession() }
        scheduleWatchdog()
    }

    private func configure() {
        dispatchPrecondition(condition: .onQueue(sessionQueue))
        session.beginConfiguration()
        session.sessionPreset = .photo

        // Caméra virtuelle multi-objectifs : bascule seule vers le téléobjectif quand on zoome.
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera],
            mediaType: .video, position: .back)
        guard let device = discovery.devices.first,
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            session.commitConfiguration()
            return
        }
        self.device = device
        session.addInput(input)

        if device.deviceType == .builtInTripleCamera || device.deviceType == .builtInDualWideCamera {
            wideFactor = device.virtualDeviceSwitchOverVideoZoomFactors.first.map { CGFloat(truncating: $0) } ?? 1
        }

        if (try? device.lockForConfiguration()) != nil {
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
            if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
            device.isSubjectAreaChangeMonitoringEnabled = true
            // Écran de projection lumineux dans une salle sombre : on sous-expose légèrement.
            device.setExposureTargetBias(-0.3, completionHandler: nil)
            device.videoZoomFactor = wideFactor
            device.unlockForConfiguration()
        }
        // Chaleur : la cadence du capteur baisse avant que le système ne coupe la caméra.
        pressureObservation = device.observe(\.systemPressureState, options: [.initial, .new]) { [weak self] device, _ in
            let level = Self.pressure(device.systemPressureState.level)
            guard let self else { return }
            self.sessionQueue.async { [self] in
                guard self.pressureLevel != level else { return }
                self.pressureLevel = level
                self.applySensorRate()
            }
        }

        if session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
            photoOutput.maxPhotoQualityPrioritization = .quality
            let dims = device.activeFormat.supportedMaxPhotoDimensions
                .filter { Int($0.width) * Int($0.height) <= 13_000_000 }
            if let best = dims.max(by: { Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height) }) {
                photoOutput.maxPhotoDimensions = best
            }
        }

        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }

        session.commitConfiguration()
        configured = true
    }


    func capture(request: UUID, angle: CGFloat, flashRaw: Int, courseFrequency: Int? = nil) {
        sessionQueue.async { [self] in
            guard configured, session.isRunning,
                  let connection = photoOutput.connection(with: .video), connection.isActive else {
                deliver(request, nil)
                return
            }
            if let courseFrequency, let device, flashRaw == AVCaptureDevice.FlashMode.off.rawValue,
               device.isExposureModeSupported(.custom),
               let plan = CourseExposure.plan(seconds: CMTimeGetSeconds(device.exposureDuration), iso: Double(device.iso),
                                              minDuration: CMTimeGetSeconds(device.activeFormat.minExposureDuration),
                                              maxDuration: CMTimeGetSeconds(device.activeFormat.maxExposureDuration),
                                              minISO: Double(device.activeFormat.minISO), maxISO: Double(device.activeFormat.maxISO),
                                              frequency: courseFrequency),
               (try? device.lockForConfiguration()) != nil {
                exposureRequest = request
                device.setExposureModeCustom(duration: CMTime(seconds: plan.duration, preferredTimescale: 60_000),
                                             iso: Float(plan.iso)) { [weak self] _ in
                    guard let self else { return }
                    self.sessionQueue.async { [self] in
                        guard exposureRequest == request, exposurePhotoID == nil else { return }
                        submitPhoto(request: request, angle: angle, flashRaw: flashRaw, customExposure: true)
                    }
                }
                device.unlockForConfiguration()
                // Ne jamais bloquer « Terminer » si le matériel ne confirme pas le réglage.
                sessionQueue.asyncAfter(deadline: .now() + 1.0) { [self] in
                    guard exposureRequest == request, exposurePhotoID == nil else { return }
                    restoreCourseExposure()
                    submitPhoto(request: request, angle: angle, flashRaw: flashRaw, customExposure: false)
                }
                return
            }
            submitPhoto(request: request, angle: angle, flashRaw: flashRaw, customExposure: false)
        }
    }

    private func submitPhoto(request: UUID, angle: CGFloat, flashRaw: Int, customExposure: Bool) {
        guard configured, session.isRunning, let connection = photoOutput.connection(with: .video),
              connection.isActive else {
            if customExposure { restoreCourseExposure() }
            deliver(request, nil)
            return
        }
        let settings = AVCapturePhotoSettings()
        if connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
        settings.maxPhotoDimensions = photoOutput.maxPhotoDimensions
        // Apple : .speed est nécessaire pour respecter durée et ISO imposés.
        settings.photoQualityPrioritization = customExposure ? .speed : .balanced
        let mode = AVCaptureDevice.FlashMode(rawValue: flashRaw) ?? .off
        settings.flashMode = photoOutput.supportedFlashModes.contains(mode) ? mode : .off
        photoRequests[settings.uniqueID] = request
        if customExposure { exposurePhotoID = settings.uniqueID }
        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    private func restoreCourseExposure() {
        guard exposureRequest != nil else { return }
        exposureRequest = nil
        exposurePhotoID = nil
        guard let device, (try? device.lockForConfiguration()) != nil else { return }
        if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
        device.unlockForConfiguration()
    }

    func setZoom(_ display: CGFloat, generation: UInt64,
                 completion: @escaping @MainActor @Sendable (CGFloat?) -> Void) {
        sessionQueue.async { [self] in
            guard analysis.withLock({ $0.generation == generation }), let device else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            if (try? device.lockForConfiguration()) != nil {
                let maximum = min(device.maxAvailableVideoZoomFactor, wideFactor * 15)
                device.videoZoomFactor = max(device.minAvailableVideoZoomFactor, min(display * wideFactor, maximum))
                device.unlockForConfiguration()
            }
            let actual = device.videoZoomFactor / wideFactor
            analysis.withLock { state in
                guard state.generation == generation else { return }
                state.quad = nil
                state.signature = nil
                state.epoch &+= 1
            }
            DispatchQueue.main.async { completion(actual) }
        }
    }

    func setPointOfInterest(_ p: CGPoint, focus: Bool) {
        sessionQueue.async { [self] in
            guard exposureRequest == nil, let device, (try? device.lockForConfiguration()) != nil else { return }
            if focus, device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = p
                device.focusMode = .continuousAutoFocus
            }
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = p
                device.exposureMode = .continuousAutoExposure
            }
            device.unlockForConfiguration()
        }
    }

    private func deliver(_ request: UUID, _ data: Data?) {
        let callback = onPhoto
        DispatchQueue.main.async { callback(request, data) }
    }
}

extension CameraCapturePipeline: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        dispatchPrecondition(condition: .onQueue(videoQueue))
        let now = CACurrentMediaTime()
        let state = analysis.withLock { current -> Analysis in
            current.lastFrame = now
            return current
        }
        guard !state.paused else { return }
        let constrained = ProcessInfo.processInfo.isLowPowerModeEnabled ||
            ProcessInfo.processInfo.thermalState == .serious || ProcessInfo.processInfo.thermalState == .critical
        // Mode cours : 1 Hz, 2 Hz seulement pendant la recherche d'une vue dégagée (RG-152).
        let interval = state.continuous
            ? SlideCaptureEngine.analysisInterval(seeking: state.seeking, constrained: constrained)
            : (ProcessInfo.processInfo.isLowPowerModeEnabled ? 0.125 : 0.066)
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        // Tolérance d'une centaine de microsecondes : capteur ralenti (5 i/s) sans image sautée.
        guard now - lastDetection >= interval - 0.01 else { return }
        lastDetection = now
        let contourInterval = CourseWorkPolicy.contourInterval(locked: state.quad != nil,
                                                               seekingBetterView: state.seeking, constrained: constrained)
        let checkContour = !state.continuous || state.quad == nil || contourEpoch != state.epoch || now-lastContourCheck >= contourInterval
        let candidates: [Quad]
        if checkContour {
            contourEpoch = state.epoch; lastContourCheck = now
            candidates = QuadDetector.detectLiveCandidates(in: buffer, locked: state.continuous ? state.quad : nil, course: state.continuous)
        } else { candidates = [] }
        // Même image pour la géométrie et l'empreinte. La zone suivie lissée
        // évite le scintillement des contours ; aucun résultat ancien si elle disparaît.
        var signature: [UInt8]?
        if state.continuous, let quad = state.quad,
           (candidates.isEmpty || candidates.contains(where: { CourseTargetGeometry.matches($0.points, anchor: quad.points) })) {
            signature = Self.signature(buffer, quad: quad)
        }
        // RG-152 : masque personne de la MÊME image, seulement quand il peut servir :
        // vue différente de la dernière prise, première diapo, ou secours masqué.
        var occlusion: [UInt8]?
        if state.continuous, state.courseActive, let quad = state.quad, let signature,
           state.seeking || state.reference.map({ SlideVisibility.mayHideSomeone($0, signature, threshold: state.maskThreshold) }) ?? !SlideVisibility.isBlank(signature) {
            occlusion = personMask(buffer, quad: quad, turns: state.quarterTurns)
        }
        let observedSignature = signature, observedOcclusion = occlusion
        analysis.withLock { current in
            if current.generation == state.generation && current.epoch == state.epoch {
                current.signature = observedSignature
            }
        }
        guard accepts(generation: state.generation, epoch: state.epoch) else { return }
        let callback = onFrame
        DispatchQueue.main.async { callback(state.generation, state.epoch, candidates, observedSignature, observedOcclusion) }
    }

    /// Masque 96 × 64 (1 = personne) aux centres des cellules de l'empreinte.
    /// Vision travaille sur l'image redressée : les points de la mémoire tampon
    /// sont tournés vers ce repère. nil si Vision échoue (repli RG-143).
    private func personMask(_ buffer: CVPixelBuffer, quad: Quad, turns: Int) -> [UInt8]? {
        dispatchPrecondition(condition: .onQueue(videoQueue))
        guard let projection = CourseTargetGeometry.Projection(quad.points) else { return nil }
        let orientations: [CGImagePropertyOrientation] = [.up, .right, .down, .left]
        do {
            try personHandler.perform([personRequest], on: buffer, orientation: orientations[((turns % 4) + 4) % 4])
        } catch { return nil }
        guard let mask = personRequest.results?.first?.pixelBuffer else { return nil }
        CVPixelBufferLockBaseAddress(mask, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(mask) else { return nil }
        let mw = CVPixelBufferGetWidth(mask), mh = CVPixelBufferGetHeight(mask), row = CVPixelBufferGetBytesPerRow(mask)
        guard mw > 0, mh > 0 else { return nil }
        // Masque rendu dans le sens de la mémoire tampon (proportions identiques) : aucune rotation.
        let landscapeBuffer = CVPixelBufferGetWidth(buffer) >= CVPixelBufferGetHeight(buffer)
        let mapping = turns % 2 == 1 && landscapeBuffer == (mw >= mh) ? 0 : turns
        let p = base.assumingMemoryBound(to: UInt8.self)
        let gw = SlideChange.width, gh = SlideChange.height
        var raw = [UInt8](repeating: 0, count: SlideChange.count)
        for y in 0..<gh {
            let v = 0.025 + 0.95 * (CGFloat(y) + 0.5) / CGFloat(gh)
            for x in 0..<gw {
                let point = projection.point(u: 0.025 + 0.95 * (CGFloat(x) + 0.5) / CGFloat(gw), v: v)
                guard point.x.isFinite, point.y.isFinite else { return nil }
                let upright = CourseSensorPolicy.uprightPoint(x: Double(point.x), y: Double(point.y), turns: mapping)
                // RG-159 : bornage avant conversion (un point hors image ne fait jamais planter).
                let sx = PixelIndex.clamped(upright.x * Double(mw), count: mw)
                let sy = PixelIndex.clamped(upright.y * Double(mh), count: mh)
                raw[y * gw + x] = p[sy * row + sx] >= 100 ? 1 : 0
            }
        }
        // Bords incertains (cheveux, mains, flou de bougé) : deux cellules de marge.
        return SlideVisibility.dilated(raw, radius: 2)
    }

    /// Échantillonnage surfacique 96 × 64, à l'intérieur du quadrilatère suivi.
    /// 16 points répartis dans chaque cellule réduisent l'aliasing et le moiré.
    static func signature(_ buffer: CVPixelBuffer, quad: Quad) -> [UInt8]? {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard CVPixelBufferGetPlaneCount(buffer) > 0, let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else { return nil }
        let w = CVPixelBufferGetWidthOfPlane(buffer, 0), h = CVPixelBufferGetHeightOfPlane(buffer, 0)
        let row = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        guard w > 8, h > 8 else { return nil }
        let px = base.assumingMemoryBound(to: UInt8.self)
        let corners = quad.points
        guard corners.count == 4, corners.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { return nil }
        guard let projection = CourseTargetGeometry.Projection(corners) else { return nil }
        let gx = SlideChange.width, gy = SlideChange.height, samples = 4
        let uvBase = CVPixelBufferGetPlaneCount(buffer) > 1 ? CVPixelBufferGetBaseAddressOfPlane(buffer, 1) : nil
        let uv = uvBase?.assumingMemoryBound(to: UInt8.self)
        let uw = uv == nil ? 0 : CVPixelBufferGetWidthOfPlane(buffer, 1)
        let uh = uv == nil ? 0 : CVPixelBufferGetHeightOfPlane(buffer, 1)
        let ur = uv == nil ? 0 : CVPixelBufferGetBytesPerRowOfPlane(buffer, 1)
        let color = uv != nil && uw > 0 && uh > 0 && ur >= uw * 2
        let detailStart = gx * gy * (color ? 3 : 1), detailWidth = gx * 2
        var out = [UInt8](repeating: 0, count: detailStart + gx * gy * 4)
        for j in 0..<gy {
            for i in 0..<gx {
                var sum = 0, cb = 0, cr = 0
                var d00 = 0, d01 = 0, d10 = 0, d11 = 0
                for sy in 0..<samples {
                    let v = 0.025 + 0.95 * (CGFloat(j) + (CGFloat(sy) + 0.5) / CGFloat(samples)) / CGFloat(gy)
                    for sx in 0..<samples {
                        let u = 0.025 + 0.95 * (CGFloat(i) + (CGFloat(sx) + 0.5) / CGFloat(samples)) / CGFloat(gx)
                        let point = projection.point(u: u, v: v)
                        let x = PixelIndex.clamped(Double(point.x) * Double(w), count: w)
                        let y = PixelIndex.clamped(Double(point.y) * Double(h), count: h)
                        let luminance = Int(px[y * row + x])
                        sum += luminance
                        if sy < 2 { if sx < 2 { d00 += luminance } else { d01 += luminance } }
                        else { if sx < 2 { d10 += luminance } else { d11 += luminance } }
                        if color, let uv {
                            let cx = PixelIndex.clamped(Double(point.x) * Double(uw), count: uw)
                            let cy = PixelIndex.clamped(Double(point.y) * Double(uh), count: uh)
                            cb += Int(uv[cy * ur + cx * 2]); cr += Int(uv[cy * ur + cx * 2 + 1])
                        }
                    }
                }
                let index = j * gx + i
                out[index] = UInt8(sum / (samples * samples))
                let detail = detailStart + j * 2 * detailWidth + i * 2
                out[detail] = UInt8(d00 / 4); out[detail + 1] = UInt8(d01 / 4)
                out[detail + detailWidth] = UInt8(d10 / 4); out[detail + detailWidth + 1] = UInt8(d11 / 4)
                if color {
                    out[gx * gy + index] = UInt8(cb / (samples * samples))
                    out[2 * gx * gy + index] = UInt8(cr / (samples * samples))
                }
            }
        }
        return out
    }
}

extension CameraCapturePipeline: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        let id = photo.resolvedSettings.uniqueID
        sessionQueue.async { [self] in
            if exposurePhotoID == id { restoreCourseExposure() }
            guard let request = photoRequests.removeValue(forKey: id) else { return }
            deliver(request, data)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        let id = resolvedSettings.uniqueID
        // Une erreur finale sans callback de traitement doit aussi libérer l'UI.
        guard error != nil else { return }
        sessionQueue.async { [self] in
            if exposurePhotoID == id { restoreCourseExposure() }
            guard let request = photoRequests.removeValue(forKey: id) else { return }
            deliver(request, nil)
        }
    }
}
