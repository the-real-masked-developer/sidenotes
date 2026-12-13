import SwiftUI

/// Réglages du compagnon (le petit trombone).
enum CompanionSettings {
    static let enabledKey = "companion.enabled"
    static let bubblesKey = "companion.bubbles"
    /// Position choisie par l'utilisateur, en part de la zone libre (0 à 1) ; x < 0 : position par défaut
    /// (à gauche, dans le vide à côté de la page s'il y en a).
    static let posXKey = "companion.posX"
    static let posYKey = "companion.posY"
    static var enabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
    static var bubbles: Bool { UserDefaults.standard.object(forKey: bubblesKey) as? Bool ?? true }
    /// Une bulle au plus toutes les 2 minutes : le compagnon propose, il ne dérange pas.
    static let bubbleCooldown: TimeInterval = 120
    /// Une bulle disparaît toute seule après ce délai.
    static let bubbleDuration: Double = 8
    /// Petites figures (danse, yoga, chenille) de temps en temps : désactivables.
    static let tricksKey = "companion.tricks"
    /// Pas souvent : une figure toutes les 4 à 8 minutes environ (et jamais pendant une bulle ou un menu).
    static let trickInterval: ClosedRange<Double> = 240...480
}

/// Les figures du compagnon.
enum CompanionTrick: CaseIterable { case dance, yoga, walk }

/// Pose du trombone à un instant d'une figure (valeurs animées par images clés ; repos = valeurs par défaut).
struct BuddyPose {
    var rotation: Double = 0          // degrés, autour du pied
    var offsetY: CGFloat = 0
    var scaleX: CGFloat = 1
    var scaleY: CGFloat = 1
    var look: CGFloat = 0             // regard (ajouté au regard habituel)
    var eyesClosed: CGFloat = 0       // yoga : yeux fermés
    var unfold: CGFloat = 0           // 0 trombone, 1 déplié à plat (chenille)
    var walk: CGFloat = 0             // pas de la chenille (0 → 6 : 3 à l'aller, 3 au retour)
    var notes: CGFloat = 0            // danse : notes de musique qui montent (0 → 1)
    var disco: CGFloat = 0            // danse : la boule disco descend (0 en haut, cachée ; 1 au-dessus de lui)
    var spin: CGFloat = 0             // danse : rotation de la boule (tours)
    var arms: CGFloat = 0             // danse : petits bras visibles
    var point: CGFloat = 0            // danse : bras pointé en haut (1) ou en bas (-1), le geste disco
    var om: CGFloat = 0               // yoga : « ommm… »
    var mat: CGFloat = 0              // yoga : tapis déroulé (0 roulé, 1 à plat)
    var offsetX: CGFloat = 0          // yoga : saute sur son tapis (vers le milieu de l'écran)
    var yoga: CGFloat = 0             // yoga : étape du salut au soleil (voir `YogaPoses`)
    var yogaOn: CGFloat = 0           // yoga : petits bras et tapis présents
    var roll: CGFloat = 0             // yoga : tapis roulé tenu dans les mains (1) ou posé au sol (0)
    var sun: CGFloat = 0              // yoga : le soleil se lève devant lui

    /// Trois figures superposées (une seule joue à la fois ; les autres sont au repos).
    func combined(_ o: BuddyPose) -> BuddyPose {
        var r = self
        r.rotation += o.rotation; r.offsetY += o.offsetY
        r.scaleX *= o.scaleX; r.scaleY *= o.scaleY; r.look += o.look
        r.eyesClosed = max(eyesClosed, o.eyesClosed); r.unfold = max(unfold, o.unfold); r.walk += o.walk
        r.notes = max(notes, o.notes); r.disco = max(disco, o.disco); r.spin += o.spin
        r.arms = max(arms, o.arms); r.point += o.point
        r.om = max(om, o.om); r.mat = max(mat, o.mat)
        r.offsetX += o.offsetX; r.yoga += o.yoga; r.yogaOn = max(yogaOn, o.yogaOn)
        r.roll = max(roll, o.roll); r.sun = max(sun, o.sun)
        return r
    }
}

/// Le trombone dans une pose. Dessiné pour un trombone à gauche de l'écran (il part vers la droite) ;
/// à droite de l'écran, le dessin est retourné (il part vers la gauche, toujours vers le milieu).
struct BuddyBody: View {
    let pose: BuddyPose
    let blink: Bool
    let look: CGFloat
    let smiling: Bool
    /// 1 : figures vers la droite ; -1 : retournées (trombone à droite de l'écran).
    let walkDir: CGFloat

    var body: some View {
        let yogaOn = pose.yogaOn > 0.001
        let yf = YogaPoses.frame(at: Double(pose.yoga))
        let rotation = pose.rotation + (yogaOn ? yf.rotation : 0)
        let stretch = pose.scaleY * (yogaOn ? CGFloat(yf.stretch) : 1)
        ZStack {
            if pose.disco > 0.01 {
                DiscoLights(spin: pose.spin).opacity(Double(pose.disco))
                DiscoBall(spin: pose.spin)
                    .offset(y: -122 + 66 * pose.disco)
                    .opacity(Double(min(pose.disco * 2, 1)))
            }
            if yogaOn {
                // Derrière lui : le soleil qui se lève et le tapis (retournés s'il est à droite de l'écran).
                ZStack {
                    YogaSun(spin: pose.spin).offset(x: 54, y: 26 - 80 * pose.sun).opacity(Double(pose.sun))
                    YogaMat(progress: pose.mat)
                }
                .frame(width: 54, height: 90)
                .scaleEffect(x: walkDir, y: 1)
                .opacity(Double(min(pose.yogaOn * 3, 1)))
            }
            if pose.unfold > 0.001 {
                // Chenille : le fil se déplie à plat, rampe, puis se réenroule (dessin du fil lui-même).
                UnfoldingClipView(unfold: pose.unfold, walk: pose.walk)
                    .scaleEffect(x: walkDir, y: 1)
            } else {
                ZStack {
                    PaperclipBuddy(blink: blink || pose.eyesClosed > 0.5,
                                   look: max(min(look + pose.look, 1), -1) * walkDir,
                                   smiling: smiling || pose.notes > 0.01 || pose.om > 0.01)
                        .frame(width: 31, height: 66)
                    if pose.arms > 0.01 {
                        DiscoArms(point: pose.point).opacity(Double(pose.arms))
                    }
                    if yogaOn {
                        YogaArms(step: pose.yoga).opacity(Double(min(pose.yogaOn * 3, 1)))
                    }
                }
                .frame(width: 31, height: 66)
                .scaleEffect(x: pose.scaleX * walkDir, y: stretch, anchor: .bottom)
                .rotationEffect(.degrees(rotation * Double(walkDir)), anchor: .bottom)
                .offset(x: pose.offsetX * walkDir, y: pose.offsetY)
            }
            if yogaOn, pose.mat < 0.999 || pose.roll > 0.001 {
                // Le tapis roulé : dans ses mains, puis posé au sol où il se déroule (ou se réenroule à la fin).
                YogaRoll(pose: pose, rotation: rotation, stretch: stretch)
                    .frame(width: 54, height: 90)
                    .scaleEffect(x: walkDir, y: 1)
                    .opacity(Double(min(pose.yogaOn * 3, 1)))
            }
            if pose.notes > 0.01 {
                let rise = 26 * pose.notes
                let fade = Double(sin(Double.pi * Double(pose.notes)))
                Text("♪").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.lavenderDeep)
                    .offset(x: 20 * walkDir, y: -30 - rise).opacity(fade)
                Text("♫").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.ink.opacity(0.7))
                    .offset(x: 34 * walkDir, y: -18 - rise * 1.2).opacity(fade)
            }
            if pose.om > 0.01 {
                Text("ommm…").font(.system(size: 11, weight: .semibold).italic()).foregroundStyle(Theme.ink.opacity(0.75))
                    .fixedSize()
                    .offset(x: (pose.offsetX + 4) * walkDir, y: -52)
                    .opacity(Double(pose.om))
            }
        }
    }
}

/// Yoga : petits bras (épaules sur le fil extérieur), dans le cadre du trombone (31 × 66).
struct YogaArms: View {
    let step: CGFloat

    var body: some View {
        let h = YogaPoses.hands(at: Double(step))
        let l = YogaPoses.leftShoulder, r = YogaPoses.rightShoulder
        ZStack {
            Path { p in
                p.move(to: l); p.addLine(to: h.left)
                p.move(to: r); p.addLine(to: h.right)
            }
            .stroke(Theme.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            YogaGlove().position(h.left)
            YogaGlove().position(h.right)
        }
        .frame(width: 31, height: 66)
    }
}

struct YogaGlove: View {
    var body: some View {
        Circle().fill(.white).overlay(Circle().stroke(Theme.ink, lineWidth: 1.2)).frame(width: 6, height: 6)
    }
}

/// Mesures du tapis de yoga (repère du cadre 54 × 90, centré ; départ vers la droite ; sol à y = 33).
enum YogaMatLayout {
    static let start: CGFloat = 8            // bord du tapis, juste devant ses pieds
    static let length: CGFloat = 50
    static let thickness: CGFloat = 3.5
    static let ground: CGFloat = 33
    static func rollRadius(_ progress: CGFloat) -> CGFloat { 6.5 - 4 * progress }
}

/// Le tapis à plat, déroulé jusqu'à `progress`.
struct YogaMat: View {
    let progress: CGFloat

    var body: some View {
        let w = max(YogaMatLayout.length * progress, 0.1)
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1.5).fill(Theme.lavenderDeep.opacity(0.9))
            Rectangle().fill(Color.white.opacity(0.35)).frame(height: 0.8).offset(y: -0.6)
        }
        .frame(width: w, height: YogaMatLayout.thickness)
        .offset(x: YogaMatLayout.start + w / 2, y: YogaMatLayout.ground + YogaMatLayout.thickness / 2)
        .opacity(progress > 0.01 ? 1 : 0)
    }
}

/// Le tapis roulé : tenu dans ses mains (suit ses bras et son corps penché), puis posé au sol au bout du tapis.
struct YogaRoll: View {
    let pose: BuddyPose
    let rotation: Double
    let stretch: CGFloat

    var body: some View {
        // Mains (repère du trombone 31 × 66) → repère du cadre : pied en (0, 33), corps penché et étiré autour du pied.
        let h = YogaPoses.hands(at: Double(pose.yoga))
        let mx = (h.left.x + h.right.x) / 2 - 15.5, my = (h.left.y + h.right.y) / 2 - 66
        let a = rotation * Double.pi / 180
        let sx = mx * pose.scaleX, sy = my * stretch
        let held = CGPoint(x: sx * CGFloat(cos(a)) - sy * CGFloat(sin(a)) + pose.offsetX,
                           y: sx * CGFloat(sin(a)) + sy * CGFloat(cos(a)) + YogaMatLayout.ground + pose.offsetY)
        let radius = YogaMatLayout.rollRadius(pose.mat)
        let onGround = CGPoint(x: YogaMatLayout.start + YogaMatLayout.length * pose.mat,
                               y: YogaMatLayout.ground + YogaMatLayout.thickness - radius)
        let t = pose.roll
        let c = CGPoint(x: onGround.x + (held.x - onGround.x) * t, y: onGround.y + (held.y - onGround.y) * t)
        ZStack {
            Circle().fill(Theme.lavenderDeep).frame(width: 2 * radius, height: 2 * radius)
            Circle().trim(from: 0.1, to: 0.75)
                .stroke(Color.white.opacity(0.5), lineWidth: 0.8)
                .frame(width: radius, height: radius)
                .rotationEffect(.degrees(Double(-pose.mat) * 720))
            Circle().stroke(Theme.ink.opacity(0.6), lineWidth: 0.8).frame(width: 2 * radius, height: 2 * radius)
        }
        .offset(x: c.x, y: c.y)
    }
}

/// Le soleil qui se lève pendant le salut au soleil : disque doré, rayons qui tournent doucement.
struct YogaSun: View {
    let spin: CGFloat

    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { k in
                Capsule().fill(Color.orange.opacity(0.75))
                    .frame(width: 2, height: 5)
                    .offset(y: -13)
                    .rotationEffect(.degrees(Double(k) * 45 + Double(spin) * 90))
            }
            Circle()
                .fill(LinearGradient(colors: [Color.yellow, Color.orange], startPoint: .top, endPoint: .bottom))
                .frame(width: 16, height: 16)
                .shadow(color: .orange.opacity(0.6), radius: 5)
        }
    }
}

/// Petits bras pour la danse disco : un bras pointé vers le ciel puis vers le sol, l'autre main sur la hanche.
/// Dessinés dans le cadre du trombone (31 × 66).
struct DiscoArms: View {
    let point: CGFloat

    var body: some View {
        let s: CGFloat = 1.1, ox: CGFloat = 0.1
        let right = CGPoint(x: ox + 24 * s, y: 24 * s)            // épaule (fil extérieur droit)
        let left = CGPoint(x: ox + 4 * s, y: 31 * s)              // épaule (fil extérieur gauche)
        // De -55° (en haut à droite) à 150° (en bas, de l'autre côté), en passant par le côté.
        let t = Double((point + 1) / 2)
        let angle = (150 + (-55 - 150) * t) * Double.pi / 180
        let hand = CGPoint(x: right.x + 15 * CGFloat(cos(angle)), y: right.y + 15 * CGFloat(sin(angle)))
        let finger = CGPoint(x: right.x + 20 * CGFloat(cos(angle)), y: right.y + 20 * CGFloat(sin(angle)))
        let elbow = CGPoint(x: left.x - 9, y: left.y + 7)
        let hip = CGPoint(x: left.x - 2, y: left.y + 14)
        ZStack {
            Path { p in
                p.move(to: right); p.addLine(to: hand)
                p.move(to: hand); p.addLine(to: finger)
                p.move(to: left); p.addLine(to: elbow); p.addLine(to: hip)
            }
            .stroke(Theme.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            glove.position(hand)
            glove.position(hip)
        }
        .frame(width: 31, height: 66)
    }

    private var glove: some View {
        Circle().fill(.white).overlay(Circle().stroke(Theme.ink, lineWidth: 1.2)).frame(width: 6, height: 6)
    }
}

/// Mini boule disco au bout de son fil : facettes qui tournent, reflets de couleur, étincelles.
struct DiscoBall: View {
    let spin: CGFloat
    private let r: CGFloat = 10

    var body: some View {
        let turn = Double(spin)
        ZStack {
            Rectangle().fill(Theme.ink.opacity(0.6)).frame(width: 1, height: 90).offset(y: -45 - r)
            Circle()
                .fill(LinearGradient(colors: [.white, Color(white: 0.72), .white, Color(white: 0.6)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 2 * r, height: 2 * r)
            // Facettes : lignes horizontales fixes, méridiens qui défilent (la boule tourne).
            Path { p in
                for y in [-0.5, 0.0, 0.5] {
                    let yy = CGFloat(y) * r, half = (r * r - yy * yy).squareRoot()
                    p.move(to: CGPoint(x: r - half, y: r + yy)); p.addLine(to: CGPoint(x: r + half, y: r + yy))
                }
                for k in 0..<6 {
                    let a = 2 * Double.pi * (turn + Double(k) / 6)
                    guard cos(a) > 0 else { continue }
                    let x = r * CGFloat(sin(a)), half = (r * r - x * x).squareRoot()
                    p.move(to: CGPoint(x: r + x, y: r - half)); p.addLine(to: CGPoint(x: r + x, y: r + half))
                }
            }
            .stroke(Color(white: 0.45), lineWidth: 0.6)
            .frame(width: 2 * r, height: 2 * r)
            // Reflets de couleur qui passent sur la boule.
            ForEach(0..<3, id: \.self) { k in
                let a = 2 * Double.pi * (turn + Double(k) / 3)
                Circle().fill([Color.pink, Color.cyan, Color.yellow][k])
                    .frame(width: 3.2, height: 3.2)
                    .offset(x: r * 0.65 * CGFloat(sin(a)), y: CGFloat(k - 1) * r * 0.45)
                    .opacity(max(cos(a), 0))
            }
            Circle().stroke(Theme.ink.opacity(0.55), lineWidth: 1).frame(width: 2 * r, height: 2 * r)
            // Étincelles autour.
            ForEach(0..<4, id: \.self) { k in
                let a = 2 * Double.pi * (turn * 0.5 + Double(k) / 4)
                Text("✦").font(.system(size: 7, weight: .bold)).foregroundStyle(Theme.lavenderDeep)
                    .offset(x: 18 * CGFloat(cos(a)), y: 18 * CGFloat(sin(a)))
                    .opacity(0.4 + 0.6 * abs(sin(a * 2)))
            }
        }
    }
}

/// Petites taches de lumière colorées qui tournent au sol pendant la danse.
struct DiscoLights: View {
    let spin: CGFloat

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { k in
                let a = 2 * Double.pi * (Double(spin) * 0.7 + Double(k) / 3)
                Ellipse().fill([Color.pink, Color.cyan, Color.yellow][k].opacity(0.55))
                    .frame(width: 9, height: 3.5)
                    .offset(x: 24 * CGFloat(sin(a)), y: 35)
            }
        }
    }
}

/// Le trombone qui se déplie pour de vrai (pour un départ vers la droite) : il bascule, se déroule à plat sur le sol,
/// rampe comme une chenille arpenteuse (3 pas, demi-tour, 3 pas), puis se réenroule en trombone.
struct UnfoldingClipView: View {
    let unfold: CGFloat
    let walk: CGFloat

    static let scale: CGFloat = 1.1                     // comme le trombone dessiné (boîte 28 × 60 dans 31 × 66)
    static let flatLength: Double = 140
    static let step: Double = 16
    static let steps = 3
    /// Le trombone (points de A à B), centré sur le cadre.
    static let base: [CGPoint] = PaperclipGeometry.points(count: 90)
        .map { CGPoint(x: ($0.x - 14) * scale, y: ($0.y - 30) * scale) }
    static let ground: CGFloat = base.map { $0.y }.max() ?? 30
    /// Bout B une fois à plat (A, la tête, est 140 plus loin vers la droite).
    static let startX: Double = -15
    /// Points du fil où sont posés les yeux du trombone.
    static let eyeIndices: [Int] = [CGPoint(x: 10, y: 26), CGPoint(x: 19.5, y: 26)].map { e in
        let target = CGPoint(x: (e.x - 14) * scale, y: (e.y - 30) * scale)
        return base.indices.min { hypot(base[$0].x - target.x, base[$0].y - target.y) < hypot(base[$1].x - target.x, base[$1].y - target.y) } ?? 0
    }

    var body: some View {
        let crawling = unfold >= 0.999 && walk > 0.0001 && walk < 5.999
        let pts: [CGPoint]
        let head: CGPoint
        let facing: CGFloat
        if crawling {
            let p = InchwormMath.pose(t: Double(walk), length: Self.flatLength, step: Self.step, steps: Self.steps)
            let cx = Self.startX + Self.flatLength / 2
            let tail = CGFloat(cx + p.tail), hd = CGFloat(cx + p.head), hump = CGFloat(p.hump)
            pts = Self.worm(tail: tail, head: hd, hump: hump)
            head = CGPoint(x: hd, y: Self.ground)
            facing = hd >= tail ? 1 : -1
        } else {
            pts = WireUnfold.chain(Self.base, u: Double(unfold), flatLength: Self.flatLength, startX: Self.startX)
            // En se dépliant, la tête est le bout A (vers la droite) ; en se repliant après le retour, le bout B.
            let refolding = walk >= 5.999
            head = refolding ? (pts.last ?? .zero) : (pts.first ?? .zero)
            facing = refolding ? -1 : 1
        }
        let u = Double(unfold)
        let clipEyes = 1 - min(max(u / 0.35, 0), 1)
        let headEyes = crawling ? 1 : min(max((u - 0.55) / 0.45, 0), 1)
        return ZStack {
            WirePolyline(points: pts)
                .stroke(Theme.ink, style: StrokeStyle(lineWidth: 3.3, lineCap: .round, lineJoin: .round))
            WirePolyline(points: pts)
                .stroke(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))
                .offset(x: -0.6, y: -0.6)
            if clipEyes > 0.01, !crawling {
                ForEach(Self.eyeIndices, id: \.self) { i in
                    CompanionEye(size: 9, look: 0.5)
                        .offset(x: pts[min(i, pts.count - 1)].x, y: pts[min(i, pts.count - 1)].y)
                        .opacity(clipEyes)
                }
            }
            if headEyes > 0.01 {
                HStack(spacing: 1) { CompanionEye(size: 6.5, look: facing); CompanionEye(size: 6.5, look: facing) }
                    .offset(x: head.x - facing * 2, y: head.y - 7)
                    .opacity(headEyes)
            }
        }
        .frame(width: 54, height: 90)
    }

    /// Corps de la chenille en train de ramper : une bosse entre la queue et la tête, posée au sol.
    static func worm(tail: CGFloat, head: CGFloat, hump: CGFloat) -> [CGPoint] {
        let span = head - tail, y0 = ground
        let c1 = CGPoint(x: tail + span * 0.12, y: y0 - hump * 1.33), c2 = CGPoint(x: head - span * 0.12, y: y0 - hump * 1.33)
        return (0...40).map { i in
            let t = CGFloat(i) / 40, mt = 1 - t
            let x = mt * mt * mt * tail + 3 * mt * mt * t * c1.x + 3 * mt * t * t * c2.x + t * t * t * head
            let y = mt * mt * mt * y0 + 3 * mt * mt * t * c1.y + 3 * mt * t * t * c2.y + t * t * t * y0
            return CGPoint(x: x, y: y)
        }
    }
}

/// Un œil du compagnon (blanc cerclé, pupille qui regarde à gauche ou à droite).
struct CompanionEye: View {
    let size: CGFloat
    let look: CGFloat
    var body: some View {
        ZStack {
            Circle().fill(.white)
            Circle().stroke(Theme.ink, lineWidth: 0.9)
            Circle().fill(Theme.ink).frame(width: size * 0.42, height: size * 0.42).offset(x: look * size * 0.14)
        }
        .frame(width: size, height: size)
    }
}

/// Fil dessiné par ses points (coordonnées par rapport au centre du cadre ; il peut en sortir), lissé en courbes.
struct WirePolyline: Shape {
    let points: [CGPoint]

    func path(in r: CGRect) -> Path {
        var p = Path()
        guard points.count > 1 else { return p }
        let o = CGPoint(x: r.midX, y: r.midY)
        func at(_ i: Int) -> CGPoint { CGPoint(x: o.x + points[i].x, y: o.y + points[i].y) }
        p.move(to: at(0))
        for i in 1..<(points.count - 1) {
            let a = at(i), b = at(i + 1)
            p.addQuadCurve(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), control: a)
        }
        p.addLine(to: at(points.count - 1))
        return p
    }
}

/// Le fil du trombone : boucles d'un trombone de bureau, dessinées dans une boîte de 28 × 60.
struct PaperclipWire: Shape {
    func path(in r: CGRect) -> Path {
        let s = min(r.width / 28, r.height / 60)
        let ox = r.midX - 14 * s, oy = r.midY - 30 * s
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
        var path = Path()
        path.move(to: p(11, 42))                                          // bout intérieur
        path.addLine(to: p(11, 17))
        path.addArc(tangent1End: p(11, 13), tangent2End: p(15, 13), radius: 4 * s)     // petite boucle du haut
        path.addArc(tangent1End: p(19, 13), tangent2End: p(19, 17), radius: 4 * s)
        path.addLine(to: p(19, 50))
        path.addArc(tangent1End: p(19, 57.5), tangent2End: p(11.5, 57.5), radius: 7.5 * s)   // boucle du bas
        path.addArc(tangent1End: p(4, 57.5), tangent2End: p(4, 50), radius: 7.5 * s)
        path.addLine(to: p(4, 12))
        path.addArc(tangent1End: p(4, 2), tangent2End: p(14, 2), radius: 10 * s)        // grande boucle du haut
        path.addArc(tangent1End: p(24, 2), tangent2End: p(24, 12), radius: 10 * s)
        path.addLine(to: p(24, 36))                                       // bout extérieur
        return path
    }
}

/// Le compagnon dessiné : trombone lavande foncé, deux yeux (clignement, regard), petit sourire quand il parle.
struct PaperclipBuddy: View {
    var blink = false
    var look: CGFloat = 0            // -1 regarde à gauche, 1 à droite
    var smiling = false

    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width / 28, g.size.height / 60)
            let ox = g.size.width / 2 - 14 * s, oy = g.size.height / 2 - 30 * s
            ZStack(alignment: .topLeading) {
                PaperclipWire()
                    .stroke(Theme.ink, style: StrokeStyle(lineWidth: 3 * s, lineCap: .round, lineJoin: .round))
                PaperclipWire()          // reflet du métal
                    .stroke(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 0.9 * s, lineCap: .round))
                    .offset(x: -0.6 * s, y: -0.6 * s)
                ForEach([CGFloat(10), CGFloat(19.5)], id: \.self) { x in
                    eye(s: s)
                        .position(x: ox + x * s, y: oy + 26 * s)
                }
                if smiling {
                    Path { p in
                        p.move(to: CGPoint(x: ox + 12.6 * s, y: oy + 33 * s))
                        p.addQuadCurve(to: CGPoint(x: ox + 17 * s, y: oy + 33 * s),
                                       control: CGPoint(x: ox + 14.8 * s, y: oy + 35.6 * s))
                    }
                    .stroke(Theme.ink, style: StrokeStyle(lineWidth: 1.1 * s, lineCap: .round))
                    .transition(.opacity)
                }
            }
        }
        .aspectRatio(28.0 / 60.0, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func eye(s: CGFloat) -> some View {
        ZStack {
            Circle().fill(.white)
            Circle().stroke(Theme.ink, lineWidth: 0.9 * s)
            Circle().fill(Theme.ink)
                .frame(width: 3.8 * s, height: 3.8 * s)
                .offset(x: look * 1.3 * s, y: 0.4 * s)
        }
        .frame(width: 8.4 * s, height: 8.4 * s)
        .scaleEffect(x: 1, y: blink ? 0.12 : 1)
    }
}

/// Le compagnon flottant : par défaut à gauche, dans le vide à côté de la page ; déplaçable au doigt (position retenue). Après une nouvelle diapo, une bulle
/// propose de temps en temps une action (« Tu veux décrire cette diapo ? :) ») ; toucher la bulle ou le trombone
/// ouvre les options de la dernière diapo. Aucune animation en continu (batterie) : un clignement de temps en temps.
struct CompanionOverlay: View {
    let model: NotebookEditorModel
    var topInset: CGFloat
    var bottomInset: CGFloat = 70
    var onCamera: () -> Void

    @AppStorage(CompanionSettings.enabledKey) private var enabled = true
    @AppStorage(CompanionSettings.posXKey) private var xFraction = -1.0
    @AppStorage(CompanionSettings.posYKey) private var yFraction = 0.62
    @State private var drag: CGSize = .zero
    @State private var dragging = false
    @State private var blink = false
    @State private var hop = false
    @State private var showMenu = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(CompanionSettings.tricksKey) private var tricks = true
    // Figures : chaque changement de jeton joue la figure une fois.
    @State private var danceToken = 0
    @State private var yogaToken = 0
    @State private var walkToken = 0
    @State private var lastTrick: CompanionTrick?

    private let size = CGSize(width: 54, height: 90)
    private let bubbleWidth: CGFloat = 214
    @State private var onRight = false            // bulle et menu du côté du milieu de l'écran

    var body: some View {
        if enabled {
            GeometryReader { g in
                let area = CGRect(x: 0, y: topInset, width: g.size.width,
                                  height: max(g.size.height - topInset - bottomInset, size.height + 20))
                let home = homePoint(in: area)
                let pos = clamped(CGPoint(x: home.x + drag.width, y: home.y + drag.height), in: area)
                let right = pos.x > area.midX
                ZStack(alignment: .topLeading) {
                    if let nudge = model.companionNudge, !showMenu, !dragging {
                        bubble(nudge)
                            .position(x: onRight ? pos.x - size.width / 2 - 6 - bubbleWidth / 2
                                                 : pos.x + size.width / 2 + 6 + bubbleWidth / 2,
                                      y: pos.y - 14)
                            .transition(.scale(scale: 0.6, anchor: onRight ? .trailing : .leading).combined(with: .opacity))
                            .task(id: nudge.token) {
                                try? await Task.sleep(for: .seconds(CompanionSettings.bubbleDuration))
                                withAnimation(Motion.snappy) {
                                    if model.companionNudge?.token == nudge.token { model.companionNudge = nil }
                                }
                            }
                    }
                    buddy
                        .position(pos)
                        .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global)
                            .onChanged { v in
                                dragging = true
                                drag = v.translation
                            }
                            .onEnded { v in
                                // Posé où on l'a lâché, et retenu (en part de l'écran : il garde sa place en tournant l'iPad).
                                let end = clamped(CGPoint(x: home.x + v.translation.width, y: home.y + v.translation.height), in: area)
                                let spanX = max(area.width - size.width, 1), spanY = max(area.height - size.height, 1)
                                var transaction = Transaction(animation: nil)
                                transaction.disablesAnimations = true
                                withTransaction(transaction) {
                                    xFraction = Double(min(max((end.x - area.minX - size.width / 2) / spanX, 0), 1))
                                    yFraction = Double(min(max((end.y - area.minY - size.height / 2) / spanY, 0), 1))
                                    drag = .zero
                                    dragging = false
                                }
                            })
                }
                .animation(Motion.snappy, value: model.companionNudge?.token)
                .onAppear { onRight = right }
                .onChange(of: right) { _, r in onRight = r }
            }
            .onChange(of: model.companionNudge?.token) { _, token in
                guard token != nil, !reduceMotion else { return }
                withAnimation(.spring(response: 0.28, dampingFraction: 0.45)) { hop = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { hop = false }
                }
            }
            .task {
                // Clignement de temps en temps : une seule petite animation toutes les quelques secondes.
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(Double.random(in: 3.5...7)))
                    guard !Task.isCancelled else { break }
                    // RG-151 / ME-11 : pas d'animation d'ambiance hors scène active, avec
                    // « Réduire les animations », en Mode économie d'énergie ou pendant un déplacement.
                    guard InterfaceEnergyPolicy.ambientAnimationAllowed(
                        active: scenePhase == .active, reduceMotion: reduceMotion,
                        lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled, gestureActive: dragging) else { continue }
                    withAnimation(.easeInOut(duration: 0.09)) { blink = true }
                    try? await Task.sleep(for: .milliseconds(130))
                    withAnimation(.easeInOut(duration: 0.12)) { blink = false }
                }
            }
            .task {
                // De temps en temps, pas souvent : une petite figure toutes les 4 à 8 minutes (désactivable).
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(Double.random(in: CompanionSettings.trickInterval)))
                    guard !Task.isCancelled else { break }
                    if tricks, !reduceMotion, scenePhase == .active, !dragging, !showMenu, model.companionNudge == nil {
                        perform(nil)
                    }
                }
            }
        }
    }

    /// Joue une figure (au hasard, jamais deux fois la même de suite ; ou la suivante pour « Fais une figure ! »).
    private func perform(_ trick: CompanionTrick?) {
        let all = CompanionTrick.allCases
        let next: CompanionTrick
        if let trick {
            next = trick
        } else {
            next = all.filter { $0 != lastTrick }.randomElement() ?? .dance
        }
        lastTrick = next
        switch next {
        case .dance: danceToken += 1
        case .yoga: yogaToken += 1
        case .walk: walkToken += 1
        }
    }

    /// Figure suivante dans l'ordre danse → yoga → chenille (bouton « Fais une figure ! »).
    private func performNext() {
        let all = CompanionTrick.allCases
        let i = lastTrick.flatMap { all.firstIndex(of: $0) }.map { ($0 + 1) % all.count } ?? 0
        perform(all[i])
    }

    /// Position retenue, sinon par défaut : à gauche, au milieu du vide entre le bord de l'écran et la page
    /// (s'il est assez large pour lui), sinon contre le bord gauche.
    private func homePoint(in area: CGRect) -> CGPoint {
        let y = area.minY + size.height / 2 + CGFloat(yFraction) * max(area.height - size.height, 0)
        if xFraction >= 0 {
            return CGPoint(x: area.minX + size.width / 2 + CGFloat(xFraction) * max(area.width - size.width, 0), y: y)
        }
        let pageWidth = (model.currentPageID.flatMap { model.slide($0) }?.pageWidth ?? PageMetrics.width) * model.viewZoom
        let gap = (area.width - pageWidth) / 2
        let x = gap >= 38 ? area.minX + gap / 2 : area.minX + size.width / 2 + 4
        return CGPoint(x: x, y: y)
    }

    private func clamped(_ p: CGPoint, in area: CGRect) -> CGPoint {
        CGPoint(x: min(max(p.x, area.minX + size.width / 2), area.maxX - size.width / 2),
                y: min(max(p.y, area.minY + size.height / 2), area.maxY - size.height / 2))
    }

    private var buddy: some View {
        // Sans fond : juste le trombone (une ombre légère le détache de la page, même sur papier Nuit).
        KeyframeAnimator(initialValue: BuddyPose(), trigger: danceToken) { dance in
            KeyframeAnimator(initialValue: BuddyPose(), trigger: yogaToken) { yoga in
                KeyframeAnimator(initialValue: BuddyPose(), trigger: walkToken) { walk in
                    BuddyBody(pose: dance.combined(yoga).combined(walk), blink: blink, look: onRight ? -1 : 1,
                              smiling: model.companionNudge != nil || showMenu, walkDir: onRight ? -1 : 1)
                } keyframes: { _ in
                    // Chenille : le fil bascule et se déroule à plat sur le sol, rampe (3 pas vers le milieu de
                    // l'écran, demi-tour, 3 pas), puis se réenroule en trombone, à sa place.
                    KeyframeTrack(\.unfold) {
                        LinearKeyframe(1, duration: 1.7)
                        LinearKeyframe(1, duration: 4.2)
                        LinearKeyframe(0, duration: 1.7)
                    }
                    KeyframeTrack(\.walk) {
                        LinearKeyframe(0, duration: 1.7)
                        LinearKeyframe(6, duration: 4.2)
                        LinearKeyframe(6, duration: 1.7)
                        MoveKeyframe(0)
                    }
                }
            } keyframes: { _ in
                // Yoga : il déroule son tapis avec ses petits bras, saute dessus, fait le salut au soleil
                // (mains jointes, bras vers le ciel, pince avant, dos plat…), puis le tapis se réenroule.
                KeyframeTrack(\.yogaOn) {
                    LinearKeyframe(1, duration: 0.2)
                    LinearKeyframe(1, duration: 8.9)
                    LinearKeyframe(0, duration: 0.3)
                }
                KeyframeTrack(\.yoga) {
                    LinearKeyframe(0, duration: 0.2)
                    CubicKeyframe(1, duration: 0.5)      // il se penche pour poser le tapis
                    CubicKeyframe(2, duration: 0.5)      // il le pousse : le tapis se déroule
                    LinearKeyframe(2, duration: 0.8)     // saute dessus
                    CubicKeyframe(3, duration: 0.5)      // mains jointes
                    CubicKeyframe(4, duration: 0.8)      // bras vers le soleil
                    CubicKeyframe(5, duration: 0.9)      // pince avant
                    CubicKeyframe(6, duration: 0.6)      // dos plat
                    CubicKeyframe(7, duration: 0.6)      // pince avant
                    CubicKeyframe(8, duration: 0.8)      // bras vers le soleil
                    CubicKeyframe(9, duration: 0.6)      // mains jointes
                    CubicKeyframe(10, duration: 0.4)     // petit salut
                    CubicKeyframe(11, duration: 0.4)
                    CubicKeyframe(12, duration: 0.4)     // bras relâchés
                    LinearKeyframe(12, duration: 0.9)
                    MoveKeyframe(0)
                }
                KeyframeTrack(\.roll) {
                    MoveKeyframe(1)
                    LinearKeyframe(1, duration: 0.6)
                    CubicKeyframe(0, duration: 0.45)    // posé au sol
                    LinearKeyframe(0, duration: 8.3)
                }
                KeyframeTrack(\.mat) {
                    LinearKeyframe(0, duration: 1.1)
                    CubicKeyframe(1, duration: 0.7)     // il roule et se déroule
                    LinearKeyframe(1, duration: 6.6)
                    CubicKeyframe(0, duration: 0.8)     // il se réenroule à la fin
                }
                KeyframeTrack(\.offsetX) {
                    LinearKeyframe(0, duration: 1.8)
                    CubicKeyframe(26, duration: 0.4)    // hop, sur le tapis
                    LinearKeyframe(26, duration: 5.9)
                    CubicKeyframe(0, duration: 0.4)     // hop, à côté
                }
                KeyframeTrack(\.offsetY) {
                    LinearKeyframe(0, duration: 1.8)
                    CubicKeyframe(-10, duration: 0.2)
                    CubicKeyframe(0, duration: 0.2)
                    LinearKeyframe(0, duration: 5.9)
                    CubicKeyframe(-10, duration: 0.2)
                    CubicKeyframe(0, duration: 0.2)
                }
                KeyframeTrack(\.eyesClosed) {
                    LinearKeyframe(0, duration: 2.3)
                    MoveKeyframe(1)
                    LinearKeyframe(1, duration: 5.4)
                    MoveKeyframe(0)
                }
                KeyframeTrack(\.sun) {
                    LinearKeyframe(0, duration: 2.5)
                    CubicKeyframe(1, duration: 1.0)     // le soleil se lève quand il lève les bras
                    LinearKeyframe(1, duration: 4.4)
                    CubicKeyframe(0, duration: 1.0)
                }
                KeyframeTrack(\.spin) {
                    LinearKeyframe(2, duration: 9.4)
                    MoveKeyframe(0)
                }
                KeyframeTrack(\.om) {
                    LinearKeyframe(0, duration: 2.4)
                    LinearKeyframe(1, duration: 0.3)
                    LinearKeyframe(1, duration: 0.5)
                    LinearKeyframe(0, duration: 0.3)
                    LinearKeyframe(0, duration: 3.3)
                    LinearKeyframe(1, duration: 0.3)
                    LinearKeyframe(1, duration: 0.6)
                    LinearKeyframe(0, duration: 0.3)
                }
            }
        } keyframes: { _ in
            // Danse disco : la boule descend au-dessus de lui et tourne ; il pointe le ciel puis le sol, en rythme.
            KeyframeTrack(\.disco) {
                CubicKeyframe(1, duration: 0.8)
                LinearKeyframe(1, duration: 3.4)
                CubicKeyframe(0, duration: 0.8)
            }
            KeyframeTrack(\.spin) {
                LinearKeyframe(4, duration: 5.0)
                MoveKeyframe(0)
            }
            KeyframeTrack(\.arms) {
                LinearKeyframe(0, duration: 0.6)
                CubicKeyframe(1, duration: 0.25)
                LinearKeyframe(1, duration: 3.4)
                CubicKeyframe(0, duration: 0.35)
            }
            KeyframeTrack(\.point) {
                LinearKeyframe(0, duration: 0.8)
                CubicKeyframe(1, duration: 0.18)
                LinearKeyframe(1, duration: 0.22)
                CubicKeyframe(-1, duration: 0.18)
                LinearKeyframe(-1, duration: 0.22)
                CubicKeyframe(1, duration: 0.18)
                LinearKeyframe(1, duration: 0.22)
                CubicKeyframe(-1, duration: 0.18)
                LinearKeyframe(-1, duration: 0.22)
                CubicKeyframe(1, duration: 0.18)
                LinearKeyframe(1, duration: 0.22)
                CubicKeyframe(-1, duration: 0.18)
                LinearKeyframe(-1, duration: 0.22)
                CubicKeyframe(1, duration: 0.18)
                LinearKeyframe(1, duration: 0.42)
                CubicKeyframe(0, duration: 0.3)
            }
            KeyframeTrack(\.rotation) {
                LinearKeyframe(0, duration: 0.8)
                CubicKeyframe(-8, duration: 0.2)
                CubicKeyframe(8, duration: 0.4)
                CubicKeyframe(-8, duration: 0.4)
                CubicKeyframe(8, duration: 0.4)
                CubicKeyframe(-8, duration: 0.4)
                CubicKeyframe(8, duration: 0.4)
                CubicKeyframe(-6, duration: 0.4)
                SpringKeyframe(0, duration: 0.5)
            }
            KeyframeTrack(\.offsetY) {
                LinearKeyframe(0, duration: 0.8)
                CubicKeyframe(-6, duration: 0.2)
                CubicKeyframe(0, duration: 0.2)
                CubicKeyframe(-6, duration: 0.2)
                CubicKeyframe(0, duration: 0.2)
                CubicKeyframe(-6, duration: 0.2)
                CubicKeyframe(0, duration: 0.2)
                CubicKeyframe(-6, duration: 0.2)
                CubicKeyframe(0, duration: 0.2)
                CubicKeyframe(-6, duration: 0.2)
                CubicKeyframe(0, duration: 0.2)
                CubicKeyframe(-6, duration: 0.2)
                CubicKeyframe(0, duration: 0.2)
                SpringKeyframe(0, duration: 0.4)
            }
            KeyframeTrack(\.look) {
                LinearKeyframe(0, duration: 0.8)
                LinearKeyframe(1, duration: 0.4)
                LinearKeyframe(-1, duration: 0.4)
                LinearKeyframe(1, duration: 0.4)
                LinearKeyframe(-1, duration: 0.4)
                LinearKeyframe(1, duration: 0.4)
                LinearKeyframe(-1, duration: 0.4)
                LinearKeyframe(0, duration: 0.4)
            }
            KeyframeTrack(\.notes) {
                LinearKeyframe(0, duration: 1.0)
                LinearKeyframe(1, duration: 3.0)
                MoveKeyframe(0)
            }
        }
            .shadow(color: .white.opacity(0.9), radius: 1)
            .shadow(color: .black.opacity(dragging ? 0.3 : 0.18), radius: dragging ? 6 : 2.5, y: dragging ? 3 : 1)
            .frame(width: size.width, height: size.height)
            .scaleEffect(dragging ? 1.1 : 1)
            .offset(y: hop ? -8 : 0)
            .contentShape(Rectangle())
            .onTapGesture { openMenu() }
            // Flèche du côté du trombone : le menu s'ouvre vers le milieu de l'écran (jamais hors de l'écran).
            .popover(isPresented: $showMenu, arrowEdge: onRight ? .trailing : .leading) {
                CompanionMenu(model: model, onCamera: onCamera, onTrick: { performNext() },
                              onHide: {
                                  enabled = false
                                  model.toast = "Compagnon masqué · Réglages › App pour le revoir"
                              }) { showMenu = false }
                    .presentationCompactAdaptation(.popover)
                    .lavenderPanel()
            }
            .accessibilityElement()
            .accessibilityLabel("Compagnon")
            .accessibilityHint("Options de la dernière diapo")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { openMenu() }
    }

    private func bubble(_ nudge: NotebookEditorModel.CompanionNudge) -> some View {
        Button { openMenu() } label: {
            Text(nudge.message)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(
                    BubbleShape(tailOnRight: onRight)
                        .fill(Color.white)
                        .overlay(BubbleShape(tailOnRight: onRight).stroke(Theme.lavenderDeep, lineWidth: 1.2))
                        .shadow(color: .black.opacity(0.14), radius: 6, y: 2)
                )
        }
        .buttonStyle(PressStyle())
        .frame(width: bubbleWidth, alignment: onRight ? .trailing : .leading)
        .environment(\.colorScheme, .light)
        .accessibilityLabel(nudge.message)
    }

    private func openMenu() {
        withAnimation(Motion.snappy) { model.companionNudge = nil }
        showMenu = true
    }
}

/// Bulle de bande dessinée, avec une petite pointe vers le compagnon.
struct BubbleShape: Shape {
    var tailOnRight: Bool

    func path(in r: CGRect) -> Path {
        let body = r.insetBy(dx: 6, dy: 0)
        var p = Path(roundedRect: body, cornerRadius: 14, style: .continuous)
        let y = min(max(r.midY + 6, body.minY + 14), body.maxY - 10)
        if tailOnRight {
            p.move(to: CGPoint(x: body.maxX - 1, y: y - 7))
            p.addLine(to: CGPoint(x: r.maxX, y: y + 2))
            p.addLine(to: CGPoint(x: body.maxX - 1, y: y + 5))
        } else {
            p.move(to: CGPoint(x: body.minX + 1, y: y - 7))
            p.addLine(to: CGPoint(x: r.minX, y: y + 2))
            p.addLine(to: CGPoint(x: body.minX + 1, y: y + 5))
        }
        return p
    }
}

/// Options proposées par le compagnon : celles de la dernière diapo ajoutée, sinon de quoi commencer.
struct CompanionMenu: View {
    let model: NotebookEditorModel
    let onCamera: () -> Void
    let onTrick: () -> Void
    let onHide: () -> Void
    let close: () -> Void
    @AppStorage(CompanionSettings.bubblesKey) private var bubbles = true
    @AppStorage(CompanionSettings.tricksKey) private var tricks = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let id = model.companionPhoto, let p = model.photo(id) {
                Label("La dernière diapo", systemImage: "rectangle.on.rectangle")
                    .font(.headline)
                    .padding(.bottom, 6)
                if p.notes.isEmpty {
                    row("Décrire la diapo", detail: "Notes de l'IA : compléments, explication simple…", icon: "sparkles") {
                        model.generateNotes(for: id)
                    }
                } else {
                    let onPage = model.hasNotesBox(id)
                    row(onPage ? "Retirer les notes de la page" : "Afficher les notes de l'IA", icon: "note.text") {
                        model.toggleNotesBox(id)
                    }
                }
                if !p.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !p.ocrText.isEmpty {
                    row(p.showText ? "Masquer le texte lu" : "Afficher le texte lu", icon: "text.below.photo") {
                        model.togglePhotoText(id)
                    }
                }
                row("Corriger le texte", icon: "character.cursor.ibeam") { model.photoRequest = .editText(id) }
                row("Rogner", icon: "crop") { model.photoRequest = .crop(id) }
                row("Poser une question à l'IA", icon: "bubble.left.and.text.bubble.right") { model.photoRequest = .ai(id) }
                row("Aller à la diapo", icon: "scope") { model.revealPhoto(id) }
            } else {
                Label("Coucou ! :)", systemImage: "hand.wave")
                    .font(.headline)
                Text("Prends une diapo en photo : je te proposerai ses options ici.")
                    .font(.caption).foregroundStyle(Theme.ink.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 6)
                row("Photographier une diapo", icon: "camera") { onCamera() }
            }
            Divider().padding(.vertical, 6)
            Toggle(isOn: $bubbles) {
                Label("Bulles de temps en temps", systemImage: "bubble.left")
                    .font(.subheadline.weight(.medium))
            }
            .tint(Theme.lavenderDeep)
            .padding(.horizontal, 8)
            Toggle(isOn: $tricks) {
                Label("Petites figures de temps en temps", systemImage: "figure.dance")
                    .font(.subheadline.weight(.medium))
            }
            .tint(Theme.lavenderDeep)
            .padding(.horizontal, 8)
            if !reduceMotion {
                row("Fais une figure !", detail: "Danse, yoga ou chenille, chacun son tour", icon: "sparkles") { onTrick() }
            }
            // Masquer ne présente aucune autre fenêtre : l'état du parent peut être changé immédiatement.
            row("Masquer le compagnon", icon: "eye.slash", deferAction: false, action: onHide)
        }
        .foregroundStyle(Theme.ink)
        .padding(14)
        .frame(width: 300)
    }

    /// Une ligne d'action : le menu se ferme d'abord (une fenêtre ne peut pas s'ouvrir pendant qu'une autre se ferme).
    private func row(_ title: String, detail: String? = nil, icon: String,
                     deferAction: Bool = true, action: @escaping () -> Void) -> some View {
        Button {
            close()
            model.finalizeSelection()
            if deferAction {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { action() }
            } else {
                action()
            }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: icon).font(.system(size: 15, weight: .semibold)).frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.subheadline.weight(.semibold))
                    if let detail { Text(detail).font(.caption2).foregroundStyle(Theme.ink.opacity(0.6)) }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 7).padding(.horizontal, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(title)
        .accessibilityHint(detail ?? "")
    }
}
