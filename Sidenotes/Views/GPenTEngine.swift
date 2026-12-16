import UIKit
import UIKit.UIGestureRecognizerSubclass
import PencilKit
import QuartzCore

/// Interface sans dépendance Metal pour que Normal et les anciens systèmes
/// gardent exactement leur chemin de dessin.
@MainActor
protocol LiveInkPreviewSession: AnyObject {
    var ready: Bool { get }
    var offeredCount: Int { get }
    func offer(appending points: [LiveStrokePoint], tail: [LiveStrokePoint]) -> Bool
    func freezeForHandoff()
    func stop()
}

/// GPen T : capture et géométrie indépendantes. Les stylos utilisent le même
/// rendu PencilKit en direct et à la validation ; le marqueur garde ses passes vectorielles.
@MainActor
final class GPenTEngine: NSObject, UIGestureRecognizerDelegate {
    let gesture = GPenTGesture()

    struct Configuration {
        let inkType: PKInk.InkType
        let nib: GPenTMath.Nib
        let color: UIColor
        let width: CGFloat
        let smoothing: CGFloat
        let straight: Bool
        let shapes: Bool
        let pressure: Bool
        let tilt: Bool
        var pressureCurve: PressureCurve = .linear
    }

    struct Destination {
        let ink: PKCanvasView
        let coordinateView: UIView
        let preview: PKCanvasView
        let zoom: CGFloat
        let markerSource: PageMarkerSource
        var viewport: CGRect? = nil
    }

    var beforeBegin: ((UITouch) -> Bool)?
    var configuration: (() -> Configuration?)?
    var destination: ((UITouch) -> Destination?)?
    var onFinish: ((PKStroke, PKCanvasView, Bool) -> Void)?
    /// Le propriétaire de la page peut conserver un aperçu GPU déjà
    /// présenté jusqu'au reçu de rendu du dessin canonique natif.
    var onFinishMetal: ((PKStroke, PKCanvasView, Bool, any LiveInkPreviewSession) -> Bool)?

    private struct Sample {
        let point: CGPoint
        let time: TimeInterval
        let pressure: CGFloat
        let azimuth: CGFloat?
        let altitude: CGFloat?
    }

    private struct Dot {
        let point: CGPoint
        let time: TimeInterval
        let width: CGFloat
        // Le plafonnement local de la jonction ne doit pas se propager
        // dans le filtre temporel de la branche qui sort de l'angle.
        var filterWidth: CGFloat? = nil
    }

    private var config: Configuration?
    private var target: Destination?
    private var real: [Sample] = []
    private var settled: [Dot] = []
    private var strokePointPrefix = GPenTStrokePointPrefix()
    private var firstTime: TimeInterval = 0
    private var creationDate = Date()
    private var settledIndex = 0
    private var arcLengths: [CGFloat] = []
    private var movementTime: CFTimeInterval = 0
    private var movementPoint: CGPoint = .zero
    private var holdTimer: Timer?
    private var snapped: GPenTMath.Shape?
    private var adjustedShape: [CGPoint]?
    private var shapeReference: CGPoint = .zero
    private var pressureEstimate: CGFloat = 0.5
    private var frameLink: CADisplayLink?
    private var lastMetalOfferTime: CFTimeInterval?
    private var energyProfile: EnergyProfile = .balanced
    private var deferredSample: Sample?
    /// RG-179 : points anticipés par iOS, pour l'aperçu seulement (jamais dans le trait final).
    private var predicted: [Sample] = []
    private var lastReferenceTime: CFTimeInterval?
    private var metalPreview: (any LiveInkPreviewSession)?

    override init() {
        super.init()
        gesture.delegate = self
        gesture.cancelsTouchesInView = false
        gesture.delaysTouchesBegan = false
        gesture.delaysTouchesEnded = false
        gesture.begin = { [weak self] t, e in self?.start(t, e) ?? false }
        gesture.move = { [weak self] t, e in self?.move(t, e) }
        gesture.end = { [weak self] t, e in self?.end(t, e) }
        gesture.cancel = { [weak self] in self?.cancel() }
    }

    nonisolated func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    /// Un seul redraw de stylo par rafraîchissement écran, même si plusieurs
    /// événements coalescés arrivent dans la même frame. Aucun timer au repos.
    private func startFrameLink() {
        let proxy = GPenTFrameTarget(engine: self)
        let link = CADisplayLink(target: proxy, selector: #selector(GPenTFrameTarget.tick(_:)))
        configureFrameRate(link)
        link.isPaused = true
        link.add(to: .main, forMode: .common)
        frameLink = link
    }

    private func configureFrameRate(_ link: CADisplayLink) {
        let fps = Float(previewFPS())
        // Demander la cadence cible pendant les seules frames avec
        // des points nouveaux. iOS garde la décision ProMotion finale.
        link.preferredFrameRateRange = CAFrameRateRange(minimum: fps, maximum: fps, preferred: fps)
    }

    /// Cadence de l'aperçu du geste en cours. Metal : RG-142/RG-151. Aperçu natif (RG-179) :
    /// cadence de l'écran, sauf Autonomie maximale, page composée ou surligneur (rendu plus lourd).
    private func previewFPS() -> Int {
        let available = target?.coordinateView.window?.screen.maximumFramesPerSecond ?? 60
        if metalPreview != nil {
            return LiveStrokeCadence.preferredFPS(metal: true, profileFPS: energyProfile.previewFPS,
                                                  displayFPS: available, endurance: energyProfile == .endurance)
        }
        let heavy = target?.markerSource.needsComposite == true || config?.nib == .marker
        return LiveStrokeCadence.referenceFPS(profileFPS: energyProfile.previewFPS, displayFPS: available,
                                              endurance: energyProfile == .endurance, composite: heavy)
    }

    private func stopFrameLink() {
        frameLink?.invalidate()
        frameLink = nil
        lastMetalOfferTime = nil
        lastReferenceTime = nil
    }

    fileprivate func flushPreview() {
        frameLink?.isPaused = true
        show()
    }

    // MARK: - Écriture rejouée (mesure d'énergie automatique)

    /// Un échantillon de stylet rejoué, dans le repère de la page (`Destination.coordinateView`).
    struct ReplaySample: Equatable, Sendable {
        let point: CGPoint
        let time: TimeInterval
        let pressure: CGFloat
    }

    /// Un trait rejoué suit exactement le chemin d'un trait au stylet (profil d'énergie du stylet,
    /// aperçu natif ou Metal, stabilisation, fin du trait et enregistrement dans la page), sans UITouch.
    var isDrawing: Bool { config != nil }

    func replayBegin(_ first: ReplaySample, destination dest: Destination) -> Bool {
        guard let c = configuration?() else { return false }
        return begin(c, dest, pencil: true) { self.replaySample(first) }
    }

    /// Les échantillons d'une image (comme les touchers coalescés) et les points anticipés.
    func replayMove(_ samples: [ReplaySample], predicted: [ReplaySample]) {
        guard config != nil, let last = samples.last else { return }
        advance(current: replaySample(last), coalesced: samples.dropLast().compactMap { replaySample($0) },
                predicted: predicted.compactMap { replaySample($0) })
    }

    func replayEnd(_ lift: ReplaySample?) {
        guard config != nil else { return }
        finish(coalesced: [], lift: lift.flatMap { replaySample($0) })
    }

    func replayCancel() { cancel() }

    /// Même conversion qu'un échantillon d'Apple Pencil (courbe de pression comprise), inclinaison fixe.
    private func replaySample(_ r: ReplaySample) -> Sample? {
        guard target != nil, r.point.x.isFinite, r.point.y.isFinite, r.time.isFinite, r.pressure.isFinite else { return nil }
        let force = min(max(r.pressure, 0), 1)
        let mapped = config?.pressure == true ? (config?.pressureCurve.response(force) ?? force) : force
        return Sample(point: r.point, time: r.time, pressure: mapped, azimuth: 0.8, altitude: 1.1)
    }

    func prepareCalibration(type: PKInk.InkType) {
        GPenTCalibration.prepare(type)
    }

    private func sample(_ touch: UITouch) -> Sample? {
        guard let target else { return nil }
        let p = touch.preciseLocation(in: target.coordinateView)
        let isPencil = touch.type == .pencil
        let rawPressure = isPencil && touch.maximumPossibleForce > 0 ? touch.force / touch.maximumPossibleForce : 0.5
        guard p.x.isFinite, p.y.isFinite, rawPressure.isFinite, touch.timestamp.isFinite else { return nil }
        let force = min(max(rawPressure, 0), 1)
        let mapped = isPencil && config?.pressure == true ? (config?.pressureCurve.response(force) ?? force) : force
        return Sample(point: p, time: touch.timestamp,
                      pressure: mapped,
                      azimuth: isPencil ? touch.azimuthAngle(in: target.coordinateView) : nil,
                      altitude: isPencil ? touch.altitudeAngle : nil)
    }

    /// Un point en attente permet de garder un angle avant de sous-échantillonner.
    /// Le point final est toujours émis, même à la levée avant le prochain tick.
    private func offer(_ sample: Sample) {
        guard energyProfile.sampleInterval > 0, let last = real.last else { append(sample); return }
        guard sample.time > last.time else { return }
        if let pending = deferredSample {
            guard sample.time > pending.time else { return }
            let a = CGPoint(x: pending.point.x - last.point.x, y: pending.point.y - last.point.y)
            let b = CGPoint(x: sample.point.x - pending.point.x, y: sample.point.y - pending.point.y)
            let la = hypot(a.x, a.y), lb = hypot(b.x, b.y)
            let turn: CGFloat = la > 0.08 && lb > 0.08 ? abs(atan2(a.x * b.y - a.y * b.x, a.x * b.x + a.y * b.y)) : 0
            let tilt = max(abs((pending.altitude ?? 0) - (last.altitude ?? 0)),
                           abs((pending.azimuth ?? 0) - (last.azimuth ?? 0)))
            if energyProfile.keepIntermediate(elapsed: pending.time - last.time, distance: la,
                                               pressureDelta: abs(pending.pressure - last.pressure),
                                               turn: turn, tiltDelta: tilt) {
                append(pending)
            }
        }
        deferredSample = sample
        if let accepted = real.last, sample.time - accepted.time >= energyProfile.sampleInterval {
            flushDeferredSample()
        }
    }

    private func flushDeferredSample() {
        guard let sample = deferredSample else { return }
        deferredSample = nil
        append(sample)
    }

    private func append(_ s: Sample) {
        if let last = real.last {
            guard s.time >= last.time else { return }
            // Les coalescés peuvent répéter le dernier échantillon de l'événement précédent.
            if GPenTMath.distance(s.point, last.point) < 0.01 && abs(s.pressure - last.pressure) < 0.015 { return }
        }
        arcLengths.append((arcLengths.last ?? 0) + (real.last.map { GPenTMath.distance($0.point, s.point) } ?? 0))
        real.append(s)
        if let target, GPenTMath.distance(s.point, movementPoint) * target.zoom > 2 {
            movementPoint = s.point
            movementTime = CACurrentMediaTime()
        }
        settleAvailable()
    }

    private func makeDot(_ sample: Sample, at point: CGPoint, a: CGPoint, b: CGPoint, pressure: CGFloat) -> Dot {
        guard let c = config else { return Dot(point: point, time: sample.time, width: 1) }
        let direction = GPenTMath.distance(a, b) > 0.001 ? atan2(b.y - a.y, b.x - a.x) : 0
        let w = GPenTMath.width(c.nib, nominal: c.width, pressure: pressure, direction: direction,
                                azimuth: sample.azimuth, altitude: sample.altitude,
                                pressureEnabled: c.pressure, tiltEnabled: c.tilt)
        return Dot(point: point, time: sample.time, width: w)
    }

    /// Les deux derniers points (quatre pour les grandes plumes) restent provisoires ; les points
    /// précédents ne sont plus recalculés. Le marqueur conserve sa fenêtre historique.
    private func settleAvailable() {
        guard let c = config, let target else { return }
        let lookahead = c.nib == .marker ? 1 : (c.nib == .fountain && c.width > 14 ? 4 : 2)
        // RG-179 : un point de stylo n'est figé que lorsque sa fenêtre de stabilisation et de
        // direction est complète ; il ne change plus ensuite (aperçu et trait final identiques).
        let settleArc = GPenTMath.settleArc(radius: GPenTMath.stabilizerRadius(smoothing: c.smoothing, zoom: target.zoom),
                                            zoom: target.zoom)
        while settledIndex + lookahead < real.count {
            let i = settledIndex, s = real[i]
            // Plafond de sécurité : stylet quasi immobile (pression qui varie), queue bornée à 64 points.
            if c.nib != .marker, (arcLengths.last ?? 0) - arcLengths[i] < settleArc, real.count - i <= 64 { break }
            if c.nib == .marker {
                let a = real[max(i - 1, 0)].point, b = real[i + 1].point
                let p = i == 0 ? s.point : GPenTMath.center(a, s.point, b, amount: c.smoothing, zoom: target.zoom)
                pressureEstimate = i == 0 ? s.pressure : pressureEstimate * 0.45 + s.pressure * 0.55
                settled.append(makeDot(s, at: p, a: a, b: b, pressure: pressureEstimate))
            } else {
                var pressure = pressureEstimate
                let dot = penDot(at: i, pressure: &pressure,
                                 previousWidth: settled.last?.filterWidth ?? settled.last?.width)
                pressureEstimate = pressure
                settled.append(dot)
            }
            settledIndex += 1
        }
    }

    /// Même calcul pour les points figés et provisoires, avec une fenêtre qui
    /// se réduit naturellement à l'extrémité. La pointe réelle reste brute.
    private func penDot(at i: Int, pressure: inout CGFloat, previousWidth: CGFloat?) -> Dot {
        let s = real[i]
        guard let c = config, let target else {
            return Dot(point: s.point, time: s.time, width: 1)
        }
        let dt = i > 0 ? max(0, s.time - real[i - 1].time) : 0
        pressure = i == 0 ? s.pressure : GPenTMath.temporalBlend(
            previous: pressure, target: s.pressure, elapsed: dt,
            timeConstant: 0.012 + 0.018 * Double(c.smoothing))
        // RG-179 : stabilisation sur une longueur de trait (le début et la pointe restent bruts)
        // et direction de la plume mesurée sur ±1,5 px au moins, pas entre deux mesures voisines.
        let count = real.count
        let radius = GPenTMath.stabilizerRadius(smoothing: c.smoothing, zoom: target.zoom)
        let p = i == 0 || i == count - 1 ? s.point
            : GPenTMath.stabilize(index: i, count: count, point: { self.real[$0].point },
                                  arc: { self.arcLengths[$0] }, radius: radius)
        let (a, b) = GPenTMath.directionChord(index: i, count: count, point: { self.real[$0].point },
                                              arc: { self.arcLengths[$0] },
                                              half: GPenTMath.directionHalfWindow(radius: radius, zoom: target.zoom))
        let dot = makeDot(s, at: p, a: a, b: b, pressure: pressure)
        guard c.nib != .ball else { return dot }
        var width = previousWidth.map {
            GPenTMath.temporalBlend(previous: $0, target: dot.width, elapsed: dt, timeConstant: 0.010)
        } ?? dot.width
        if c.nib == .fountain {
            width = GPenTMath.fountainAttack(width: width, nominal: c.width, distance: arcLengths[i])
            let unjoined = width
            width = GPenTMath.fountainWideJoinWidth(width: width, nominal: c.width, pressure: pressure,
                index: i, count: real.count, point: { self.real[$0].point }, arc: { self.arcLengths[$0] },
                azimuth: s.azimuth, altitude: s.altitude, pressureEnabled: c.pressure, tiltEnabled: c.tilt)
            return Dot(point: dot.point, time: dot.time, width: width, filterWidth: unjoined)
        }
        return Dot(point: dot.point, time: dot.time, width: width)
    }

    /// RG-179 : à la suite des points réels encore provisoires, l'aperçu montre le dernier point
    /// réel mis en attente par l'échantillonnage du profil et les points anticipés par iOS.
    /// Vide au moment du trait final : `end()` retire les anticipés et vide l'attente avant.
    private var provisionalSamples: [Sample] { (deferredSample.map { [$0] } ?? []) + predicted }

    private func tail() -> [Dot] {
        guard let c = config, let last = real.last else { return [] }
        var result: [Dot] = []
        var f = pressureEstimate
        let extra = provisionalSamples
        if c.nib != .marker {
            var width = settled.last?.filterWidth ?? settled.last?.width
            for i in settledIndex..<real.count {
                let dot = penDot(at: i, pressure: &f, previousWidth: width)
                result.append(dot)
                width = dot.filterWidth ?? dot.width
            }
            // Même calcul de pression et d'épaisseur que les points réels ; la pointe reste brute.
            var previous = last
            var arc = arcLengths.last ?? 0
            let zoom = target?.zoom ?? 1
            let half = GPenTMath.directionHalfWindow(
                radius: GPenTMath.stabilizerRadius(smoothing: c.smoothing, zoom: zoom), zoom: zoom)
            let back = GPenTMath.pointAlong(index: real.count - 1, offset: -half, count: real.count,
                                            point: { self.real[$0].point }, arc: { self.arcLengths[$0] })
            for s in extra where s.time > previous.time {
                let dt = s.time - previous.time
                f = GPenTMath.temporalBlend(previous: f, target: s.pressure, elapsed: dt,
                                            timeConstant: 0.012 + 0.018 * Double(c.smoothing))
                let dot = makeDot(s, at: s.point, a: back, b: s.point, pressure: f)
                var w = dot.width
                if c.nib != .ball {
                    w = width.map { GPenTMath.temporalBlend(previous: $0, target: dot.width, elapsed: dt,
                                                            timeConstant: 0.010) } ?? dot.width
                    if c.nib == .fountain {
                        arc += GPenTMath.distance(previous.point, s.point)
                        w = GPenTMath.fountainAttack(width: w, nominal: c.width, distance: arc)
                    }
                }
                result.append(Dot(point: s.point, time: s.time, width: w))
                width = w
                previous = s
            }
            return result
        }
        var previous = real.count > 1 ? real[real.count - 2].point : last.point
        for s in [last] + extra where s.time >= last.time {
            f = f * 0.45 + s.pressure * 0.55
            result.append(makeDot(s, at: s.point, a: previous, b: s.point, pressure: f))
            previous = s.point
        }
        return result
    }

    /// Points anticipés retenus (bornés en nombre, en temps et en distance), avec la pression et
    /// l'inclinaison du dernier point réel : seule la position est extrapolée.
    private func predictedSamples(_ candidates: [Sample]) -> [Sample] {
        guard snapped == nil, adjustedShape == nil, config?.straight != true,
              let anchor = deferredSample ?? real.last, !candidates.isEmpty else { return [] }
        let count = GPenTMath.predictionCount(times: candidates.map(\.time), points: candidates.map(\.point),
                                              lastTime: anchor.time, lastPoint: anchor.point)
        return candidates.prefix(count).map {
            Sample(point: $0.point, time: $0.time, pressure: anchor.pressure,
                   azimuth: anchor.azimuth, altitude: anchor.altitude)
        }
    }

    private func show() {
        if let session = metalPreview {
            let changesGeometry = adjustedShape != nil || config?.straight == true
            if (changesGeometry && config?.nib != .marker) || !offerMetal(session) {
                stopMetalPreview()
            } else {
                lastMetalOfferTime = CACurrentMediaTime()
                if session.ready {
                    // Aucun PKStrokePath, PKDrawing ni raster CPU par frame
                    // une fois le premier drawable Metal réellement présenté.
                    return
                }
            }
        }
        showReference()
    }

    private func showReference() {
        guard let current = currentStroke() else { return }
        lastReferenceTime = CACurrentMediaTime()
        present(current)
    }

    private func stopMetalPreview() {
        let session = metalPreview
        metalPreview = nil
        session?.stop()
        if session != nil, let frameLink { configureFrameRate(frameLink) }
    }

    private func offerMetal(_ session: any LiveInkPreviewSession) -> Bool {
        guard let target, session.offeredCount <= settled.count else { return false }
        // La session fixe sa propre origine et échelle pixel ; la conversion
        // ci-dessous se fait dans le repère logique réel, sans arrondi UIKit.
        #if !targetEnvironment(simulator)
        if #available(iOS 26.0, macCatalyst 26.0, *),
           let live = session as? MetalLiveStrokePreview {
            guard live.matches(target: target) else { return false }
            func convert(_ dot: Dot) -> LiveStrokePoint? {
                LiveStrokePoint(point: dot.point, opticalWidth: dot.width,
                                scale: live.pixelScale, origin: live.viewport.origin)
            }
            if config?.nib == .marker, adjustedShape != nil || config?.straight == true {
                // Une forme aimantée ou une droite est une géométrie
                // remplaçable, pas un préfixe de trait libre.
                let dots = penDots()
                let points = dots.compactMap(convert)
                guard points.count == dots.count else { return false }
                return live.offerReplacing(points)
            }
            let delta = settled.dropFirst(session.offeredCount).compactMap(convert)
            let pending = tail()
            let provisional = pending.compactMap(convert)
            guard delta.count == settled.count - session.offeredCount,
                  provisional.count == pending.count else { return false }
            return session.offer(appending: delta, tail: provisional)
        }
        #endif
        return false
    }

    static func permitsMetalPreview(experimentalMetal: Bool, settingEnabled: Bool,
                                    nib: GPenTMath.Nib, inkType: PKInk.InkType,
                                    straight: Bool, alpha: CGFloat) -> Bool {
        experimentalMetal && settingEnabled && nib != .marker && !straight &&
            (inkType == .monoline || inkType == .pen) && alpha.isFinite && alpha >= 0.9
    }

    static func permitsMetalMarkerPreview(experimentalMetal: Bool, settingEnabled: Bool,
                                          inkType: PKInk.InkType, straight: Bool, alpha: CGFloat) -> Bool {
        // Les droites utilisent le chemin de remplacement borné.
        experimentalMetal && settingEnabled &&
            (inkType == .monoline || inkType == .pen) && alpha.isFinite && alpha > 0 && alpha < 0.9
    }

    private func beginMetalPreview(_ c: Configuration, target: Destination) {
        #if !targetEnvironment(simulator)
        let enabled = UserDefaults.standard.bool(forKey: "render.metal4.experimental")
        let marker = c.nib == .marker
        let admitted = marker
            ? Self.permitsMetalMarkerPreview(experimentalMetal: target.markerSource.experimentalMetal,
                settingEnabled: enabled, inkType: c.inkType, straight: c.straight, alpha: c.color.cgColor.alpha)
            : Self.permitsMetalPreview(experimentalMetal: target.markerSource.experimentalMetal,
                settingEnabled: enabled, nib: c.nib, inkType: c.inkType, straight: c.straight, alpha: c.color.cgColor.alpha)
        if #available(iOS 26.0, macCatalyst 26.0, *), admitted {
            // Union des capsules sans spline pour le marqueur, puis une
            // seule fusion sur le vrai fond ; jamais un trait opaque.
            metalPreview = MetalLiveStrokePreview(target: target, color: c.color, marker: marker,
                onReady: { [weak self] in
                    guard let self, self.metalPreview != nil, let dest = self.target else { return }
                    dest.preview.drawing = PKDrawing()
                    dest.markerSource.setPreviewInk(nil)
                    // Le host marqueur bascule avec son repli dans la même
                    // mise à jour SwiftUI, pas avant le reçu drawable.
                }, onFailure: { [weak self] in
                    guard let self, self.metalPreview != nil else { return }
                    // Reconstruire tous les échantillons canoniques, pas
                    // seulement le dernier segment, si le GPU est refusé.
                    self.stopMetalPreview()
                    self.showReference()
                })
        }
        #endif
    }

    private func present(_ stroke: PKStroke) {
        guard let c = config, let target else { return }
        if c.nib == .marker {
            target.markerSource.setActive(stroke)
        } else if target.markerSource.needsComposite {
            target.markerSource.setPreviewInk(stroke)
        } else {
            target.preview.drawing = PKDrawing(strokes: [stroke])
        }
    }

    private func penDots() -> [Dot] {
        if let adjustedShape { return shapeDots(adjustedShape) }
        if config?.straight == true, let a = real.first, let b = real.last {
            return shapeDots([a.point, b.point])
        }
        return settled + tail()
    }

    private func shapeDots(_ pts: [CGPoint]) -> [Dot] {
        guard let c = config, let sample = real.first else { return [] }
        var outline = pts
        // PencilKit interpole les points de contrôle : renforcer les angles
        // des polygones avec des points proches et des sommets répétés.
        if (4...5).contains(pts.count), pts.first == pts.last {
            outline = []
            for (a, b) in zip(pts, pts.dropFirst()) {
                outline.append(a)
                outline.append(a)
                let n = min(512, max(2, Int(ceil(GPenTMath.distance(a, b) / 2))))
                for i in 1..<n {
                    let t = CGFloat(i) / CGFloat(n)
                    outline.append(CGPoint(x: a.x + (b.x-a.x)*t, y: a.y + (b.y-a.y)*t))
                }
            }
            if let last = pts.last { outline += [last, last] }
        }
        return outline.enumerated().map { i, p in
            Dot(point: p, time: sample.time + Double(i) * 0.004, width: c.width)
        }
    }

    private func start(_ t: UITouch, _ event: UIEvent) -> Bool {
        guard beforeBegin?(t) != false, let c = configuration?(), let dest = destination?(t) else { return false }
        return begin(c, dest, pencil: t.type == .pencil) { self.sample(t) }
    }

    /// Début d'un trait, commun au stylet et à l'écriture rejouée (mesure d'énergie automatique).
    /// `makeFirst` est appelé une fois la destination connue (le repère de la page en dépend).
    private func begin(_ c: Configuration, _ dest: Destination, pencil: Bool, first makeFirst: () -> Sample?) -> Bool {
        cancel()
        config = c
        energyProfile = pencil ? .stored : .performance
        target = dest
        creationDate = Date()
        guard let first = makeFirst() else { cancel(); return false }
        firstTime = first.time
        movementTime = CACurrentMediaTime()
        movementPoint = first.point
        pressureEstimate = first.pressure
        dest.preview.drawing = PKDrawing()
        dest.markerSource.setLiveGestureActive(true, marker: c.nib == .marker)
        beginMetalPreview(c, target: dest)
        startFrameLink()
        append(first)
        show()
        if c.shapes && !c.straight {
            let timer = Timer(timeInterval: 0.06, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkHold() }
            }
            holdTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
        return true
    }

    private func move(_ t: UITouch, _ event: UIEvent) {
        guard config != nil else { return }
        // Tous les échantillons d'abord (lecture seule), puis le traitement commun.
        advance(current: sample(t),
                coalesced: (event.coalescedTouches(for: t) ?? [t]).compactMap { sample($0) },
                predicted: (event.predictedTouches(for: t) ?? []).compactMap { sample($0) })
    }

    /// Points d'un événement : coalescés dans l'ordre, puis le point courant, puis les points anticipés.
    private func advance(current: Sample?, coalesced: [Sample], predicted candidates: [Sample]) {
        guard config != nil else { return }
        if let shape = snapped, let point = current?.point {
            let a = shape.anchor, ref = shapeReference
            let r = GPenTMath.distance(a, ref)
            if r > 0.001 {
                let scale = max(0.05, GPenTMath.distance(a, point) / r)
                let angle = atan2(point.y - a.y, point.x - a.x) - atan2(ref.y - a.y, ref.x - a.x)
                let tr = CGAffineTransform(translationX: a.x, y: a.y).rotated(by: angle)
                    .scaledBy(x: scale, y: scale).translatedBy(x: -a.x, y: -a.y)
                adjustedShape = shape.points.map { $0.applying(tr) }
            }
            show()
            return
        }
        let before = real.count
        let deferredBefore = deferredSample?.time
        let hadPrediction = !predicted.isEmpty
        for s in coalesced { offer(s) }
        if let s = current { offer(s) }
        predicted = predictedSamples(candidates)
        if real.count != before || deferredSample?.time != deferredBefore || hadPrediction || !predicted.isEmpty {
            // Le flux Metal coalesce déjà les points en vol. Ne pas
            // attendre systématiquement un VSync supplémentaire avant
            // de lui remettre le dernier lot. Cadence bornée à l'écran ;
            // le display link ne sert qu'à vider le lot restant.
            let now = CACurrentMediaTime()
            let screenFPS = target?.coordinateView.window?.screen.maximumFramesPerSecond ?? 60
            // RG-151 : même plafond que le display link (60 i/s en Autonomie maximale).
            let displayFPS = LiveStrokeCadence.preferredFPS(metal: true, profileFPS: energyProfile.previewFPS,
                                                            displayFPS: screenFPS, endurance: energyProfile == .endurance)
            if metalPreview?.ready == true,
               LiveStrokeCadence.shouldOfferImmediately(now:now,last:lastMetalOfferTime,
                                                         displayFPS:displayFPS) {
                frameLink?.isPaused = true
                show()
            } else if metalPreview == nil,
                      LiveStrokeCadence.shouldOfferImmediately(now: now, last: lastReferenceTime,
                                                               displayFPS: previewFPS()) {
                // RG-179 : aperçu natif présenté dès l'événement, dans la même image
                // (au plus une fois par intervalle écran), sans attendre le VSync suivant.
                frameLink?.isPaused = true
                show()
            } else {
                frameLink?.isPaused = false
            }
        }
    }

    private func checkHold() {
        guard snapped == nil, let target, CACurrentMediaTime() - movementTime >= 0.48 else { return }
        flushDeferredSample()
        guard CACurrentMediaTime() - movementTime >= 0.48,
              let shape = GPenTMath.snap(real.map(\.point), zoom: target.zoom) else { return }
        snapped = shape
        adjustedShape = shape.points
        shapeReference = real.last?.point ?? shape.anchor
        holdTimer?.invalidate()
        holdTimer = nil
        show()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// Le préfixe stabilisé est déjà définitif. Ne recréer que les points
    /// de contrôle nouvellement stabilisés et la courte queue provisoire.
    /// PencilKit doit encore reconstruire son PKStrokePath complet : ce
    /// cache ne prétend pas rendre la rasterisation incrémentale.
    private func currentStroke() -> PKStroke? {
        guard let c = config else { return nil }
        // Les formes et les marqueurs conservent leur chemin canonique exact
        // (y compris leur aller-retour de sérialisation).
        guard c.nib != .marker, adjustedShape == nil, !c.straight else {
            return stroke(penDots())
        }
        let fixed = settled
        let live = tail()
        let count = fixed.count + live.count
        guard count > 1 else { return stroke(fixed + live) }
        let curve = GPenTCalibration.curve(c.inkType)
        let ratio = InkCalibration.ratio(c.inkType)
        let start = firstTime
        let points = strokePointPrefix.makePoints(settledCount: fixed.count, totalCount: count) { index in
            let dot = index < fixed.count ? fixed[index] : live[index - fixed.count]
            return Self.makePoint(point: dot.point, time: max(0, dot.time - start),
                                  width: dot.width, curve: curve, ratio: ratio)
        }
        return PKStroke(ink: PKInk(c.inkType, color: c.color),
                        path: PKStrokePath(controlPoints: points, creationDate: creationDate),
                        transform: .identity, mask: nil)
    }

    private func stroke(_ dots: [Dot]) -> PKStroke? {
        guard let c = config, let first = dots.first else { return nil }
        var list = dots
        if list.count == 1 { list.append(Dot(point: CGPoint(x: first.point.x + 0.01, y: first.point.y), time: first.time + 0.001, width: first.width)) }
        let raw = Self.makeStroke(type: c.inkType, color: c.color,
                                  samples: list.map { ($0.point, max(0, $0.time - firstTime), $0.width) },
                                  created: creationDate, calibrate: c.nib != .marker)
        if c.nib == .marker {
            return Self.canonicalMarker(raw)
        }
        return raw
    }

    static func canonicalMarker(_ stroke: PKStroke) -> PKStroke {
        (try? PKDrawing(data: PKDrawing(strokes: [stroke]).dataRepresentation()))?.strokes.first ?? stroke
    }

    /// Fabrique commune à l'aperçu, au trait final et au test raster sur simulateur.
    static func makeStroke(type: PKInk.InkType, color: UIColor,
                           samples: [(CGPoint, TimeInterval, CGFloat)], created: Date,
                           calibrate: Bool = true) -> PKStroke {
        let curve = calibrate ? GPenTCalibration.curve(type) : nil
        let ratio = InkCalibration.ratio(type)
        let points = samples.map { point, time, width in
            makePoint(point: point, time: time, width: width, curve: curve, ratio: ratio)
        }
        return PKStroke(ink: PKInk(type, color: color),
                        path: PKStrokePath(controlPoints: points, creationDate: created), transform: .identity, mask: nil)
    }

    private static func makePoint(point: CGPoint, time: TimeInterval, width: CGFloat,
                                  curve: GPenTMath.WidthCalibration?, ratio: CGFloat) -> PKStrokePoint {
        let size = curve?.size(for: width) ?? width / ratio
        return PKStrokePoint(location: point, timeOffset: time,
                             size: CGSize(width: size, height: size),
                             opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
    }

    private func end(_ t: UITouch, _ event: UIEvent) {
        let coalesced = (event.coalescedTouches(for: t) ?? [])
            .filter { $0.phase == .moved || $0.phase == .began }
            .compactMap { sample($0) }
        finish(coalesced: coalesced, lift: sample(t))
    }

    /// Fin d'un trait : derniers points coalescés, puis le point de levée.
    private func finish(coalesced: [Sample], lift: Sample?) {
        guard let dest = target, let c = config else { cancel(); return }
        // RG-179 : le trait final ne contient que des points réels.
        predicted.removeAll()
        stopFrameLink()
        holdTimer?.invalidate()
        holdTimer = nil
        if snapped == nil {
            for s in coalesced { offer(s) }
            flushDeferredSample()
            // UIKit peut fournir une pression nulle à la levée : ce n'est pas un nouvel appui.
            // Conserver le dernier échantillon de contact, sauf si la position a réellement avancé.
            if let s = lift, let last = real.last,
               GPenTMath.distance(s.point, last.point) > 0.01 {
                append(Sample(point: s.point, time: s.time,
                              pressure: GPenTMath.contactPressure(s.pressure, previous: last.pressure, lifting: true),
                              azimuth: last.azimuth, altitude: last.altitude))
            }
        }
        let shape = snapped != nil
        let final = currentStroke()
        // Un aperçu déjà présenté sur une page native peut rester au
        // dessus du trait jusqu'au reçu PencilKit. Les pages composées
        // gardent le handoff raster canonique de référence.
        var sealed = false
        #if !targetEnvironment(simulator)
        if (c.nib == .marker || !shape), let final, onFinishMetal != nil,
           #available(iOS 26.0, macCatalyst 26.0, *),
           let live = metalPreview as? MetalLiveStrokePreview, live.matches(target: dest) {
            let dots = penDots()
            let points = dots.compactMap {
                LiveStrokePoint(point: $0.point,opticalWidth: $0.width,
                                scale: live.pixelScale,origin: live.viewport.origin)
            }
            if points.count == dots.count {
                sealed = c.nib == .marker
                    ? live.sealMarkerFinal(final,original:points,replacing:shape || c.straight)
                    : live.sealFinal(points)
            }
        }
        #endif
        let nativeHandoff = c.nib != .marker && final != nil && !shape && !dest.markerSource.needsComposite &&
            metalPreview?.ready == true && onFinishMetal != nil
        let handoff = nativeHandoff || sealed
        // Un aperçu composé déjà visible peut lui aussi être conservé.
        // Si le transfert est refusé, finishLive prépare le repli canonique.
        let markerPresented = c.nib == .marker && metalPreview?.ready == true
        if !markerPresented, !nativeHandoff, !(sealed && metalPreview?.ready == true), let final { present(final) }
        // Le rendu final est confié à la page une seule fois.
        config = nil
        target = nil
        real.removeAll(keepingCapacity: true)
        arcLengths.removeAll(keepingCapacity: true)
        settled.removeAll(keepingCapacity: true)
        strokePointPrefix.reset()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let final {
            if handoff, let session = metalPreview, let finish = onFinishMetal {
                metalPreview = nil
                session.freezeForHandoff()
                if !finish(final, dest.ink, shape, session) { session.stop() }
            } else {
                onFinish?(final, dest.ink, shape)
                stopMetalPreview()
            }
        } else { stopMetalPreview() }
        dest.markerSource.setActive(nil)
        dest.markerSource.setPreviewInk(nil)
        dest.markerSource.setLiveGestureActive(false)
        CATransaction.commit()
        let preview = dest.preview
        let wasMarker = c.nib == .marker
        DispatchQueue.main.async { [weak self] in
            if !wasMarker, self?.target?.preview !== preview { preview.drawing = PKDrawing() }
        }
    }

    private func cancel() {
        stopFrameLink()
        holdTimer?.invalidate()
        holdTimer = nil
        stopMetalPreview()
        target?.preview.drawing = PKDrawing()
        target?.markerSource.setActive(nil)
        target?.markerSource.setPreviewInk(nil)
        target?.markerSource.setLiveGestureActive(false)
        config = nil
        target = nil
        real.removeAll(keepingCapacity: true)
        arcLengths.removeAll(keepingCapacity: true)
        settled.removeAll(keepingCapacity: true)
        strokePointPrefix.reset()
        settledIndex = 0
        deferredSample = nil
        predicted.removeAll()
        snapped = nil
        adjustedShape = nil
    }
}

/// Cache limité au geste courant, jamais au carnet. La queue reste mutable
/// et n'est jamais réutilisée avant d'avoir été stabilisée par GPen T.
@MainActor
struct GPenTStrokePointPrefix {
    private var stable: [PKStrokePoint] = []

    mutating func makePoints(settledCount: Int, totalCount: Int,
                             makePoint: (Int) -> PKStrokePoint) -> [PKStrokePoint] {
        precondition(settledCount >= 0 && settledCount <= totalCount)
        if stable.count > settledCount { reset() }
        for index in stable.count..<settledCount {
            stable.append(makePoint(index))
        }
        var result = stable
        result.reserveCapacity(totalCount)
        for index in settledCount..<totalCount {
            result.append(makePoint(index))
        }
        return result
    }

    mutating func reset() {
        stable.removeAll(keepingCapacity: true)
    }
}

/// Le display link retient ce proxy, pas le moteur ni le carnet.
@MainActor
private final class GPenTFrameTarget: NSObject {
    weak var engine: GPenTEngine?
    init(engine: GPenTEngine) { self.engine = engine }
    @objc func tick(_ link: CADisplayLink) {
        guard let engine else { link.invalidate(); return }
        engine.flushPreview()
    }
}

/// Calibration GPen T, indépendante de la calibration historique de Claude.
/// Un atlas raster par type d'encre, partagé entre aperçu et trait final.
/// Mesure par couverture alpha (y compris les pixels antialiasés).
@MainActor
private enum GPenTCalibration {
    private static var cache: [String: GPenTMath.WidthCalibration] = [:]
    private static var scheduled: Set<String> = []

    static func prepare(_ type: PKInk.InkType) {
        let key = type.rawValue
        guard cache[key] == nil, scheduled.insert(key).inserted else { return }
        DispatchQueue.main.async {
            _ = curve(type)
            scheduled.remove(key)
        }
    }

    static func curve(_ type: PKInk.InkType) -> GPenTMath.WidthCalibration? {
        let key = type.rawValue
        if let stored = cache[key] { return stored.isUsable ? stored : nil }
        let fine: [CGFloat] = [0.2, 0.35, 0.6, 0.9, 1.4, 2, 3, 4.5, 6.5, 9, 13, 20, 32]
        let large: [CGFloat] = [48, 72, 108, 160, 240, 320, 480]
        let samples = measure(type, sizes: fine, band: 72, scale: 4, lineWidth: 96)
                    + measure(type, sizes: large, band: 1040, scale: 0.5, lineWidth: 1200)
        let result = GPenTMath.WidthCalibration(samples: samples)
        cache[key] = result
        return result.isUsable ? result : nil
    }

    private static func measure(_ type: PKInk.InkType, sizes: [CGFloat], band: CGFloat,
                                scale: CGFloat, lineWidth: CGFloat) -> [(size: CGFloat, optical: CGFloat)] {
        let rect = CGRect(x: 0, y: 0, width: lineWidth, height: band * CGFloat(sizes.count))
        let date = Date()
        let strokes = sizes.enumerated().map { row, size -> PKStroke in
            let y = (CGFloat(row) + 0.5) * band
            let points = (0...20).map { i in
                PKStrokePoint(location: CGPoint(x: lineWidth / 12 + CGFloat(i) * lineWidth / 24, y: y),
                              timeOffset: Double(i) * 0.01, size: CGSize(width: size, height: size),
                              opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
            }
            return PKStroke(ink: PKInk(type, color: .black),
                            path: PKStrokePath(controlPoints: points, creationDate: date),
                            transform: .identity, mask: nil)
        }
        var image = UIImage()
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            image = PKDrawing(strokes: strokes).image(from: rect, scale: scale)
        }
        var measured: [CGFloat] = []
        if let cg = image.cgImage, cg.width >= 9, cg.height >= sizes.count {
            let w = cg.width, h = cg.height
            let yScale = CGFloat(h) / rect.height
            var pixels = [UInt8](repeating: 0, count: w * h * 4)
            measured = pixels.withUnsafeMutableBytes { raw -> [CGFloat] in
                guard let context = CGContext(data: raw.baseAddress, width: w, height: h,
                                              bitsPerComponent: 8, bytesPerRow: w * 4,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return [] }
                context.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
                let bytes = raw.bindMemory(to: UInt8.self)
                return sizes.indices.map { row in
                    let lo = Int(CGFloat(row) * band * yScale)
                    let hi = min(h, Int(CGFloat(row + 1) * band * yScale))
                    var coverage: CGFloat = 0
                    for y in lo..<hi {
                        for x in (w / 2 - 4)...(w / 2 + 4) {
                            coverage += CGFloat(bytes[(y * w + x) * 4 + 3]) / 255
                        }
                    }
                    return coverage / (9 * yScale)
                }
            }
        }
        // Le bitmap peut être orienté différemment suivant le contexte.
        // Une ligne large doit être plus couvrante que la première ligne fine.
        if let first = measured.first, let last = measured.last, first > last {
            measured.reverse()
        }
        return zip(sizes, measured).map { (size: $0.0, optical: $0.1) }
    }
}

/// Un seul stylet ou doigt suivi. Un deuxième doigt annule un tracé au doigt
/// pour laisser le zoom agir ; les doigts ne parasitent pas le stylet.
final class GPenTGesture: UIGestureRecognizer {
    var begin: ((UITouch, UIEvent) -> Bool)?
    var move: ((UITouch, UIEvent) -> Void)?
    var end: ((UITouch, UIEvent) -> Void)?
    var cancel: (() -> Void)?
    private var tracked: UITouch?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let tracked {
            if tracked.type != .pencil {
                cancel?()
                self.tracked = nil
                state = .cancelled
            }
            return
        }
        guard let t = touches.first(where: { $0.type == .pencil }) ?? (touches.count == 1 ? touches.first : nil),
              begin?(t, event) == true else { state = .failed; return }
        tracked = t
        state = .began
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let t = tracked, touches.contains(t) else { return }
        move?(t, event)
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let t = tracked, touches.contains(t) else { return }
        end?(t, event)
        tracked = nil
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let t = tracked, touches.contains(t) else { return }
        cancel?()
        tracked = nil
        state = .cancelled
    }

    func cancelFingerGesture() {
        guard tracked?.type == .direct else { return }
        cancel?()
        tracked = nil
        state = .cancelled
    }

    override func reset() {
        if tracked != nil { cancel?() }
        tracked = nil
        super.reset()
    }
}
