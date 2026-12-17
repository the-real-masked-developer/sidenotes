import Foundation
import CoreGraphics

func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        FileHandle.standardError.write(Data(("FAIL: " + message + "\n").utf8))
        exit(1)
    }
}

let samples = ["", "A", "123456789", "Line one\nLine two\nLast", "αβγ 👩🏽‍🔬 é\n e\u{301}", String(repeating: "Diapo 1 — IL-1β\n", count: 1000)]
for sample in samples {
    for limit in [1, 2, 5, 10, 100, 6000, 15000] {
        let chunks = TextChunks.split(sample, limit: limit)
        require(chunks.joined() == sample, "lossless splitting at \(limit)")
        require(chunks.allSatisfy { !$0.isEmpty && $0.count <= limit }, "chunk bounds at \(limit)")
    }
}
require(TextChunks.split("abc", limit: 0).isEmpty, "invalid limit")
require(TextChunks.split("1234567\nabcdefgh", limit: 10).first == "1234567\n", "line boundary")

let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
let library = root.appendingPathComponent("Sidenotes Library", isDirectory: true)
let notebook = library.appendingPathComponent(UUID().uuidString, isDirectory: true)
let other = root.appendingPathComponent("External", isDirectory: true)
let similar = root.appendingPathComponent("Sidenotes Library copy", isDirectory: true)
let backup = library.appendingPathComponent("Sauvegardes", isDirectory: true)
try FileManager.default.createDirectory(at: notebook, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: similar, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: root) }
require(BackupDestination.resolve(library, library: library).path == backup.path, "library root")
require(BackupDestination.resolve(notebook, library: library).path == notebook.appendingPathComponent("Sauvegardes").path, "notebook root")
require(BackupDestination.resolve(backup, library: library).path == backup.path, "no nested backups")
require(BackupDestination.resolve(other, library: library).path == other.path, "external folder")
require(!BackupDestination.isOutsideLibrary(library, library: library), "snapshot cannot copy into its source")
require(!BackupDestination.isOutsideLibrary(backup, library: library), "snapshot cannot recurse into backup folder")
require(BackupDestination.isOutsideLibrary(other, library: library), "snapshot distinct folder")
require(BackupDestination.isOutsideLibrary(similar, library: library), "snapshot similar prefix allowed")
require(BackupDestination.resolve(similar, library: library).path == similar.path, "similar prefix")
let alias = root.appendingPathComponent("Alias", isDirectory: true)
try FileManager.default.createDirectory(at: backup, withIntermediateDirectories: true)
try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: library)
require(BackupDestination.resolve(alias, library: library).resolvingSymlinksInPath().path == backup.resolvingSymlinksInPath().path, "library alias")
require(!BackupDestination.isOutsideLibrary(alias, library: library), "snapshot cannot recurse via symlink")

// MARK: Non-régression : épaisseurs (curseur logarithmique)
let widthRange: ClosedRange<CGFloat> = 0.1...60
require(WidthScale.position(of: 0.1, in: widthRange) == 0, "épaisseur minimale au début du curseur")
require(WidthScale.position(of: 60, in: widthRange) == 1, "épaisseur maximale au bout du curseur")
var lastPosition: CGFloat = -1
for v in [0.1, 0.3, 0.5, 0.8, 1.2, 2, 3.5, 10, 30, 60] as [CGFloat] {
    let t = WidthScale.position(of: v, in: widthRange)
    require(t > lastPosition, "curseur d'épaisseur croissant (\(v))")
    lastPosition = t
    let back = WidthScale.value(at: t, in: widthRange)
    require(abs(back - v) / v < 0.06, "aller-retour du curseur d'épaisseur (\(v) → \(back))")
}

// MARK: Non-régression : lissage du moteur d'écriture (le trait déjà écrit ne bouge plus)
var seed: UInt64 = 42
func nextRandom() -> CGFloat {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    let high = Double(seed >> 33)
    return CGFloat(high / 2147483648.0)
}
var walk: [CGPoint] = [CGPoint(x: 100, y: 100)]
for _ in 0..<599 {
    let p = walk.last!
    let dx: CGFloat = nextRandom() * 2 - 0.6
    let dy: CGFloat = nextRandom() * 2 - 1
    walk.append(CGPoint(x: p.x + dx, y: p.y + dy))
}
for sigma in [0, 2, 4.5, 10] as [CGFloat] {
    let kernel = InkMath.kernel(sigma: sigma)
    let radius = kernel.count - 1
    let short = 400, long = 600
    for i in 0..<(short - 1 - radius) {
        let a = InkMath.smoothed(i, count: short, kernel: kernel) { walk[$0] }
        let b = InkMath.smoothed(i, count: long, kernel: kernel) { walk[$0] }
        require(a == b, "point figé inchangé quand le trait s'allonge (σ \(sigma), \(i))")
        if i >= radius + 40 {
            let c = InkMath.smoothed(i, count: long, kernel: kernel, minIndex: i - radius) { walk[$0] }
            require(c == b, "calcul partiel identique au calcul complet (σ \(sigma), \(i))")
        }
    }
    require(InkMath.smoothed(0, count: short, kernel: kernel) { walk[$0] } == walk[0], "début du trait fixe (σ \(sigma))")
    require(InkMath.smoothed(short - 1, count: short, kernel: kernel) { walk[$0] } == walk[short - 1], "pointe du trait sous le stylet (σ \(sigma))")
}
require(InkMath.kernel(sigma: 0) == [1], "lissage 0 % = tracé brut")

// MARK: Non-régression : « gribouiller pour effacer » ne se déclenche pas en écrivant
func zigzag(passes: Int, width: CGFloat = 100, drift: CGFloat = 20, n: Int = 400) -> [CGPoint] {
    (0..<n).map { i -> CGPoint in
        let u: CGFloat = CGFloat(i) / CGFloat(n - 1)
        let t: CGFloat = u * CGFloat(passes)
        let k = Int(t)
        let f: CGFloat = t - CGFloat(k)
        let x: CGFloat = k % 2 == 0 ? width * f : width * (1 - f)
        return CGPoint(x: x, y: drift * u)
    }
}
func cursive(length: CGFloat = 150, n: Int = 500) -> [CGPoint] {
    (0..<n).map { i -> CGPoint in
        let t: CGFloat = CGFloat(i) / CGFloat(n - 1) * length
        let x: CGFloat = t + 4 * sin(t * 0.8)
        let y1: CGFloat = 8 * sin(t / 3)
        let y2: CGFloat = 3 * cos(t * 0.8)
        return CGPoint(x: x, y: y1 + y2)
    }
}
func arches(_ count: Int, n: Int = 300) -> [CGPoint] {          // « mmm »
    (0..<n).map { i -> CGPoint in
        let u: CGFloat = CGFloat(i) / CGFloat(n - 1)
        let t: CGFloat = u * CGFloat(count) * CGFloat.pi
        let y: CGFloat = -abs(sin(t)) * 15
        return CGPoint(x: t * 6, y: y)
    }
}
func loops(_ count: Int, n: Int = 300) -> [CGPoint] {           // « lll »
    (0..<n).map { i -> CGPoint in
        let u: CGFloat = CGFloat(i) / CGFloat(n - 1)
        let t: CGFloat = u * CGFloat(count) * 2 * CGFloat.pi
        let x: CGFloat = t * 1.6 + 4 * sin(t)
        let y: CGFloat = -30 * abs(sin(t / 2))
        return CGPoint(x: x, y: y)
    }
}
require(ScribbleShape.isZigzag(zigzag(passes: 10)), "vrai gribouillage horizontal reconnu")
require(ScribbleShape.isZigzag(zigzag(passes: 10).map { CGPoint(x: $0.y, y: $0.x) }), "vrai gribouillage vertical reconnu")
require(ScribbleShape.isZigzag(zigzag(passes: 8)), "4 allers-retours suffisent")
require(ScribbleShape.isZigzag(zigzag(passes: 6)), "3 allers-retours francs suffisent")
require(ScribbleShape.isZigzag(zigzag(passes: 6).map { CGPoint(x: $0.y, y: $0.x) }), "3 allers-retours verticaux francs suffisent")
require(!ScribbleShape.isZigzag(zigzag(passes: 4)), "2 allers-retours ne suffisent pas")
require(!ScribbleShape.isZigzag(cursive()), "écriture liée jamais prise pour un gribouillage")
require(!ScribbleShape.isZigzag(cursive(length: 400, n: 150)), "écriture rapide jamais prise pour un gribouillage")
require(!ScribbleShape.isZigzag(arches(3)) && !ScribbleShape.isZigzag(arches(6)), "« mmm » jamais pris pour un gribouillage")
require(!ScribbleShape.isZigzag(loops(3)) && !ScribbleShape.isZigzag(loops(6)), "« lll » jamais pris pour un gribouillage")
func circle() -> [CGPoint] {
    (0..<200).map { i -> CGPoint in
        let a: CGFloat = 2 * CGFloat.pi * CGFloat(i) / 200
        return CGPoint(x: 50 + 40 * cos(a), y: 50 + 40 * sin(a))
    }
}
func straightLine() -> [CGPoint] { (0..<100).map { i -> CGPoint in CGPoint(x: CGFloat(i), y: CGFloat(i) / 2) } }
require(!ScribbleShape.isZigzag(circle()), "cercle")
require(!ScribbleShape.isZigzag(straightLine()), "trait droit")

// MARK: Non-régression : réorganiser les couleurs en glissant
require(ReorderMath.gap(from: 2, dx: 0, slot: 30, count: 8) == 3 || ReorderMath.gap(from: 2, dx: 0, slot: 30, count: 8) == 2, "sans glisser : même place")
require(ReorderMath.destination(from: 2, gap: ReorderMath.gap(from: 2, dx: 0, slot: 30, count: 8)) == nil, "sans glisser : rien ne bouge")
require(ReorderMath.destination(from: 0, gap: ReorderMath.gap(from: 0, dx: 90, slot: 30, count: 8)) == 3, "glisser de 3 cases vers la droite")
require(ReorderMath.destination(from: 5, gap: ReorderMath.gap(from: 5, dx: -180, slot: 30, count: 8)) == 0, "glisser jusqu'au début")
require(ReorderMath.destination(from: 6, gap: ReorderMath.gap(from: 6, dx: 900, slot: 30, count: 8)) == 7, "glisser au-delà de la fin")

// RG-32 : un carnet plus court que l'écran n'est pas déjà en dépassement.
require(PagePullMath.overscroll(offset: -60, viewport: 900, content: 240, leading: 60, trailing: 90) == 0, "carnet court au repos")
require(PagePullMath.overscroll(offset: 55, viewport: 900, content: 240, leading: 60, trailing: 90) == 115, "vrai dépassement carnet court")
require(PagePullMath.progress(armed: false, overscroll: 400, forward: 400, cross: 0, threshold: 110) == 0, "zoom invalide le swipe")
require(PagePullMath.progress(armed: true, overscroll: 400, forward: 5, cross: 0, threshold: 110) < 1, "pas d'ajout sans déplacement volontaire")
require(PagePullMath.progress(armed: true, overscroll: 140, forward: 150, cross: 10, threshold: 110) == 1, "tirage volontaire")
require(PagePullMath.progress(armed: true, overscroll: 140, forward: 120, cross: 160, threshold: 110) == 0, "geste transversal exclu")
// RG-33 : déplacement multiple, y compris non contigu, ordre relatif conservé.
require(ReorderMath.moving([0, 1, 2, 3, 4], sources: IndexSet([1, 3]), gap: 5) == [0, 2, 4, 1, 3], "groupe vers la fin")
require(ReorderMath.moving([0, 1, 2, 3, 4], sources: IndexSet([1, 3]), gap: 0) == [1, 3, 0, 2, 4], "groupe vers le début")
require(ReorderMath.moving([0, 1, 2, 3], sources: IndexSet([1, 2]), gap: 2) == [0, 1, 2, 3], "groupe déjà à destination")
require(ReorderMath.movingIDs([0, 1, 2, 3, 4], selected: [1, 3], target: 4, after: true) == [0, 2, 4, 1, 3], "déplacement groupé par ID")
require(ReorderMath.movingIDs([4, 0, 1, 2, 3], selected: [1, 3], target: 4, after: false) == [1, 3, 4, 0, 2], "ordre modifié avant le dépôt")
require(ReorderMath.movingIDs([0, 1, 2], selected: [1, 3], target: 2, after: true) == [0, 1, 2], "source disparue : annulation")
require(ReorderMath.movingIDs([0, 1, 2], selected: [1], target: 3, after: false) == [0, 1, 2], "cible disparue : annulation")
require(ReorderMath.movingIDs([0, 1, 1], selected: [1], target: 0, after: false) == [0, 1, 1], "ID dupliqué : annulation")

// MARK: RG-143 : changement de diapo à 1 Hz, bruit d'écran et texte sur thème constant.
let sw = SlideChange.width, sh = SlideChange.height
var slideA = [UInt8](repeating: 230, count: SlideChange.count)
for y in 8..<14 {
    for x in 8..<75 where x % 4 != 0 { slideA[y * sw + x] = 45 }
}
var noisy = slideA
for i in noisy.indices { noisy[i] = UInt8(max(0, min(255, Int(noisy[i]) + (i % 7) - 3))) }
var slideB = slideA
for y in 30..<34 {
    for x in 12..<36 where x % 4 != 0 { slideB[y * sw + x] = 45 }
}
let dimmed = slideA.map { UInt8(Int($0) * 9 / 10) }
let banded = slideA.enumerated().map { i, value in
    UInt8(max(0, min(255, Int(value) - (i / sw % 9 < 4 ? 55 : 0) - (i % sw % 11 < 3 ? 15 : 0))))
}
var cursor = slideA
for y in 40..<43 { for x in 40..<43 { cursor[y * sw + x] = 20 } }
var shifted = [UInt8](repeating: 230, count: SlideChange.count)
for y in 0..<sh { for x in 1..<sw { shifted[y * sw + x] = slideA[y * sw + x - 1] } }
require(SlideChange.analysisInterval == 1, "une analyse par seconde en mode cours")
require(!SlideChange.differs(slideA, noisy), "même diapo malgré le bruit : pas de nouvelle capture")
require(!SlideChange.differs(slideA, dimmed), "même diapo malgré une lumière un peu différente")
require(!SlideChange.differs(slideA, banded), "bandes de rafraîchissement du moniteur")
require(!SlideChange.differs(slideA, cursor), "petit curseur isolé")
require(!SlideChange.differs(slideA, shifted), "léger déplacement du cadrage")
require(SlideChange.differs(slideA, slideB), "nouvelle diapo avec thème et titre inchangés")
require(SlideChange.differs(slideA, []), "pas d'empreinte précédente : capture")
var confirmation = SlideChange.Confirmation()
require(!confirmation.observe(slideB, lastShot: slideA), "une observation ne déclenche pas")
require(!confirmation.observe(slideA, lastShot: slideA), "retour à la référence annule le candidat")
require(!confirmation.observe(slideB, lastShot: slideA), "nouveau candidat après transition")
require(confirmation.observe(slideB, lastShot: slideA), "deux observations cohérentes déclenchent")
require(!confirmation.observe(slideB, lastShot: slideB), "aucun doublon de la dernière photo")
require(!confirmation.observe(slideA, lastShot: nil), "première photo attend confirmation")
confirmation.reset()
require(!confirmation.observe(slideA, lastShot: nil), "pause ou perte du cadre invalide le candidat")
require(confirmation.observe(slideA, lastShot: nil), "première photo stable confirmée")

// RG-144 : écran éloigné, décor et perspective, exposition compatible.
let courseCorners = [CGPoint(x: 0.3, y: 0.2), CGPoint(x: 0.6, y: 0.23),
                     CGPoint(x: 0.59, y: 0.42), CGPoint(x: 0.31, y: 0.39)]
let courseShifted = courseCorners.map { CGPoint(x: $0.x + 0.004, y: $0.y) }
let courseOutside = courseCorners.map { CGPoint(x: $0.x + 0.3, y: $0.y) }
require(CourseTargetGeometry.matches(courseShifted, anchor: courseCorners), "petite variation de contour")
require(!CourseTargetGeometry.matches(courseOutside, anchor: courseCorners), "décor distant rejeté")
require(!CourseTargetGeometry.matches(courseCorners.map { CGPoint(x: $0.x * 0.5 + 0.2, y: $0.y * 0.5 + 0.15) }, anchor: courseCorners), "rectangle intérieur rejeté")
require(CourseTargetGeometry.visionROI(courseCorners).map { $0.minX >= 0 && $0.maxY <= 1 && $0.width < 1 } == true, "ROI bornée")
if let projection = CourseTargetGeometry.Projection(courseCorners) {
    for (i, uv) in [(0, 0), (1, 0), (1, 1), (0, 1)].enumerated() {
        let result = projection.point(u: CGFloat(uv.0), v: CGFloat(uv.1))
        require(hypot(result.x - courseCorners[i].x, result.y - courseCorners[i].y) < 0.00001, "coin projectif exact")
    }
} else { require(false, "projection valide") }
let coursePlan = CourseExposure.plan(seconds: 1.0 / 120, iso: 200, minDuration: 0.001, maxDuration: 0.1, minISO: 20, maxISO: 800, frequency: 60)
require(coursePlan.map { abs($0.duration - 1.0 / 60) < 0.00001 && abs($0.iso - 100) < 0.01 } == true, "60 Hz et compensation ISO")
require(CourseExposure.plan(seconds: 0.001, iso: 20, minDuration: 0.001, maxDuration: 0.1, minISO: 20, maxISO: 800, frequency: 50) == nil, "repli si exposition incompatible")

// Détection des diapos : forme de diapo, taille, cadre de la photo.
func rectCorners(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> [CGPoint] {
    [CGPoint(x: x, y: y), CGPoint(x: x + w, y: y), CGPoint(x: x + w, y: y + h), CGPoint(x: x, y: y + h)]
}
let photo = CGSize(width: 4000, height: 3000)
let slide169: Double = SlideShape.score(corners: rectCorners(800, 700, 2400, 1350), image: photo, confidence: 0.8)
let square: Double = SlideShape.score(corners: rectCorners(1000, 500, 1800, 1800), image: photo, confidence: 0.8)
let tiny: Double = SlideShape.score(corners: rectCorners(100, 100, 320, 180), image: photo, confidence: 0.8)
let frame: Double = SlideShape.score(corners: rectCorners(5, 5, 3990, 2990), image: photo, confidence: 0.8)
let halfSlide: Double = SlideShape.score(corners: rectCorners(600, 600, 2800, 1575), image: photo, confidence: 0.8)
let sideView: [CGPoint] = [CGPoint(x: 900, y: 800), CGPoint(x: 3000, y: 650), CGPoint(x: 3000, y: 2050), CGPoint(x: 900, y: 1900)]
let side: Double = SlideShape.score(corners: sideView, image: photo, confidence: 0.8)
let sliver: [CGPoint] = [CGPoint(x: 900, y: 1400), CGPoint(x: 3000, y: 200), CGPoint(x: 3000, y: 2800), CGPoint(x: 900, y: 1500)]
let skewed: Double = SlideShape.score(corners: sliver, image: photo, confidence: 0.8)
require(slide169 > square, "diapo 16:9 préférée à un carré de taille voisine")
require(slide169 > tiny, "grande diapo préférée à un petit rectangle")
require(halfSlide > frame, "l'écran est préféré au cadre de la photo")
require(side > 0.5 * slide169, "diapo vue de côté toujours bien notée")
require(skewed < side, "forme très déformée moins bien notée")
require(SlideShape.score(corners: [], image: photo, confidence: 1) == 0, "pas de coins : note nulle")

// RG-145 : poignées de côté et preuve de bord.
let cropHandleStart = [CGPoint(x: 0.2, y: 0.2), CGPoint(x: 0.8, y: 0.2),
                       CGPoint(x: 0.8, y: 0.8), CGPoint(x: 0.2, y: 0.8)]
let cropHandleMoved = CropHandleGeometry.drag(cropHandleStart, handle: 4,
                                               translation: CGSize(width: 80, height: 50),
                                               display: CGSize(width: 400, height: 250))
require(abs(cropHandleMoved[0].y - 0.4) < 0.0001 && abs(cropHandleMoved[1].y - 0.4) < 0.0001,
        "côté supérieur : deux coins déplacés selon la normale")
require(cropHandleMoved[0].x == cropHandleStart[0].x && cropHandleMoved[2] == cropHandleStart[2] &&
        cropHandleMoved[3] == cropHandleStart[3], "pas de glissement tangent ni de déplacement des coins opposés")
for handle in 0..<8 {
    for translation in [CGSize(width: -900, height: -800), CGSize(width: 900, height: 800),
                        CGSize(width: 400, height: -800)] {
        let moved = CropHandleGeometry.drag(cropHandleStart, handle: handle, translation: translation,
                                            display: CGSize(width: 400, height: 250))
        require(CropHandleGeometry.valid(moved), "cadre convexe et borné même avec grand glissé")
    }
}
let cropEvidence = PhotoCropEvidence.boundary(cropHandleStart) { point in
    point.x >= 0.2 && point.x <= 0.8 && point.y >= 0.2 && point.y <= 0.8 ? 220 : 30
}
require(cropEvidence > 0.95, "vrai contour lumineux reconnu sur quatre côtés")
require(PhotoCropEvidence.boundary(cropHandleStart) { _ in 150 } == 0, "pas de preuve sur surface uniforme")
require(PhotoCropEvidence.overlap(cropHandleStart, cropHandleStart) > 0.999, "recouvrement identique")

// RG-146 : meilleur cliché sans sacrifier couverture, identité masquée et bandes.
let courseGood = CoursePhotoMetrics(obscured: 0, sharpness: 40, stripes: 0, contrast: 100,
                                    sourceWidth: 1400, hasCrop: true, hasMask: true)
let courseBlocked = CoursePhotoMetrics(obscured: 0.2, sharpness: 80, stripes: 0, contrast: 100,
                                       sourceWidth: 1400, hasCrop: true, hasMask: true)
require(courseGood.usable && !courseBlocked.usable, "secours distingué du cliché exploitable")
require(courseGood.improves(courseBlocked) && !courseBlocked.improves(courseGood), "couverture prioritaire")
let courseBlurred = CoursePhotoMetrics(obscured: 0, sharpness: 5, stripes: 0, contrast: 100,
                                      sourceWidth: 1400, hasCrop: true, hasMask: true)
require(!courseBlurred.improves(courseBlocked), "image très floue refusée malgré une meilleure couverture")
let courseCleanMask = [UInt8](repeating: 0, count: SlideChange.count)
var courseMask = courseCleanMask, courseVisible = [UInt8](repeating: 190, count: SlideChange.count)
var courseMasked = courseVisible
for y in 20..<40 { for x in 20..<40 {
    courseMask[y * SlideChange.width + x] = 1
    courseMasked[y * SlideChange.width + x] = 20
} }
require(CoursePhotoIdentity.same(courseVisible, maskA: courseCleanMask, courseMasked, maskB: courseMask),
        "silhouette exclue de la comparaison")
for y in 5..<10 { for x in 5..<30 { courseVisible[y * SlideChange.width + x] = 20 } }
require(!CoursePhotoIdentity.same(courseVisible, maskA: courseCleanMask, courseMasked, maskB: courseMask),
        "nouveau contenu visible non fusionné")
require(!CoursePhotoIdentity.same(courseVisible, maskA: [UInt8](repeating: 1, count: SlideChange.count),
                                  courseMasked, maskB: courseMask), "couverture commune insuffisante")
let courseBandPixels = (0..<64).flatMap { y in [UInt8](repeating: y / 8 % 2 == 0 ? 180 : 50, count: 96) }
require(CoursePhotoMetrics.measure(courseBandPixels, width: 96, height: 64, mask: courseCleanMask,
                                   sourceWidth: 1000, hasCrop: true).stripes >= 3, "bandes récurrentes")
require(CoursePhotoIdentity.retainsCoverage(old: courseMask, new: courseCleanMask) &&
        !CoursePhotoIdentity.retainsCoverage(old: courseCleanMask, new: courseMask), "aucune nouvelle zone masquée")
require(CoursePhotoIdentity.retryDelay(attempts: 1) == 3 && CoursePhotoIdentity.retryDelay(attempts: 4) == nil,
        "reprises temporisées et bornées")

// RG-147 : chrominance, OCR conservateur et apprentissage anti-bandes.
var courseColorA = [UInt8](repeating: 170, count: SlideChange.count) + [UInt8](repeating: 128, count: SlideChange.count*2)
var courseColorB = courseColorA
for y in 12..<25 { for x in 20..<35 { courseColorB[SlideChange.count + y*SlideChange.width+x] = 180 } }
require(SlideChange.differs(courseColorA, courseColorB), "changement uniquement chromatique")
require(!SlideChange.differs(courseColorA, courseColorA), "empreinte couleur identique")
for i in SlideChange.count..<(SlideChange.count*3) { courseColorA[i] = 132 }
require(!SlideChange.differs(courseColorA, [UInt8](repeating: 170, count: SlideChange.count) + [UInt8](repeating: 128, count: SlideChange.count*2)), "petite dérive de balance des blancs")
let textBoxRG147 = CGRect(x: 0.1, y: 0.2, width: 0.4, height: 0.06)
require(CourseTextEvidence.conflicts([.init(text: "5 mg", box: textBoxRG147)], [.init(text: "50 mg", box: textBoxRG147)]), "un chiffre modifié n'est pas un doublon")
require(!CourseTextEvidence.conflicts([.init(text: "5  mg", box: textBoxRG147)], [.init(text: "5 mg", box: textBoxRG147)]), "espaces OCR ignorés")
require(CourseTextEvidence.corroborates([.init(text: "5 mg", box: textBoxRG147)], [.init(text: "5 mg", box: textBoxRG147)]), "preuve OCR positive")
require(!CoursePhotoIdentity.hasSharedStructure(courseMasked, maskA: courseMask, courseMasked, maskB: courseMask), "fond uniforme masqué : pas de preuve d'identité")
var flickerProfileRG147 = CourseExposureProfile()
let initialRG147 = flickerProfileRG147.select(retry: false)
flickerProfileRG147.record(frequency: initialRG147, stripes: 8, reliable: true)
let alternativeRG147 = flickerProfileRG147.select(retry: true)
require(alternativeRG147 != initialRG147, "explorer une autre exposition si bandes")
flickerProfileRG147.record(frequency: alternativeRG147, stripes: 0, reliable: true)
require(flickerProfileRG147.select(retry: false) == alternativeRG147, "réutiliser le profil propre")

// RG-152 : la sonde de visibilité RG-147 est remplacée par le masque personne en direct (SlideCaptureEngine).

// Le détail partage exactement les échantillons de la grille luma.
let detailN = SlideChange.count, detailW = SlideChange.width * 2
let detailBaseRG147 = [UInt8](repeating: 170, count: detailN*5)
var detailChangeRG147 = detailBaseRG147
for y in 20..<32 { for x in 30..<44 {
    detailChangeRG147[detailN + y*detailW+x] = (x+y).isMultiple(of: 2) ? 120 : 220
} }
require(SlideChange.differs(detailBaseRG147, detailChangeRG147), "détail fin malgré luma moyenne inchangée")
require(!SlideChange.differs(detailBaseRG147, detailBaseRG147), "détails identiques")

// RG-148 : reconnaissance de la cible réelle et preuve de fusion conservatrice.
do {
    let w=96,h=64,n=w*h
    var target=[UInt8](repeating: 210,count:n)
    for (x0,y0) in [(7,8),(42,11),(18,37),(65,42),(74,20)] {
        for y in y0..<(y0+5) { for x in x0..<(x0+12) { target[y*w+x]=35 } }
    }
    let dim=target.map{UInt8(max(0,Int($0)-20))}
    require(CourseStillEvidence.score(reference:target,candidate:dim) != nil,"RG-148 cible avec exposition différente")
    require(CourseStillEvidence.score(reference:target,candidate:[UInt8](repeating:120,count:n)) == nil,"RG-148 rectangle uniforme")
    var wrong=[UInt8](repeating:210,count:n)
    for (x0,y0) in [(25,15),(60,5),(5,47),(40,53)] {
        for y in y0..<(y0+5) { for x in x0..<(x0+12) { wrong[y*w+x]=35 } }
    }
    require(CourseStillEvidence.score(reference:target,candidate:wrong) == nil,"RG-148 autre écran")
    var shift=[UInt8](repeating:210,count:n)
    for y in 1..<h {for x in 1..<w {shift[y*w+x]=target[(y-1)*w+x-1]}}
    require(CourseStillEvidence.score(reference:target,candidate:shift) != nil,"RG-148 translation")
    var a=[UInt8](repeating:0,count:n),b=a
    for y in 0..<h {for x in 0..<w {a[y*w+x]=(x/3+y/3).isMultiple(of:2) ? 205:80 }}
    b=a
    var ma=[UInt8](repeating:0,count:n),mb=ma
    for y in 15..<24 {for x in 10..<20 {ma[y*w+x]=1;a[y*w+x]=0}}
    for y in 38..<48 {for x in 64..<74 {mb[y*w+x]=1;b[y*w+x]=0}}
    let plan=CourseFusionEvidence.plan(base:a,donor:b,baseMask:ma,donorMask:mb,width:w,height:h)
    require(plan?.repaired==90,"RG-148 vues complémentaires")
    require(plan?.donor==ma,"RG-148 provenance exacte")
    mb[18*w+15]=1
    require(CourseFusionEvidence.plan(base:a,donor:b,baseMask:ma,donorMask:mb,width:w,height:h)==nil,"RG-148 région jamais visible")
    mb[18*w+15]=0
    var changed=b
    for y in 1..<12 {for x in 35..<55 {changed[y*w+x]=0}}
    require(CourseFusionEvidence.plan(base:a,donor:changed,baseMask:ma,donorMask:mb,width:w,height:h)==nil,"RG-148 contenu distinct")
    require(CourseFusionEvidence.plan(base:[UInt8](repeating:100,count:n),donor:[UInt8](repeating:100,count:n),baseMask:ma,donorMask:mb,width:w,height:h)==nil,"RG-148 aucune preuve positive")
    require(CourseWorkPolicy.contourInterval(locked:true,seekingBetterView:false,constrained:false)==4,"RG-148 budget stable")
    require(CourseWorkPolicy.contourInterval(locked:true,seekingBetterView:true,constrained:true)==1,"RG-148 budget secours")
}
do {
    let bw=320,bh=240
    let bands=(0..<bw*bh).map { i in UInt8(160 + Int(35*sin(Double(i/bw)*2*Double.pi/36))) }
    require(CourseBandEvidence.severity(bands,width:bw,height:bh)>=3,"RG-148 bandes progressives")
    let ramp=(0..<bw*bh).map { UInt8(90+($0/bw)/2) }
    require(CourseBandEvidence.severity(ramp,width:bw,height:bh)<3,"RG-148 dégradé")
    let step=(0..<bw*bh).map { UInt8($0/bw<bh/2 ? 80:190) }
    require(CourseBandEvidence.severity(step,width:bw,height:bh)<3,"RG-148 bord isolé")
}
do {
    let a = [CGPoint(x:0.1,y:0.2),CGPoint(x:0.5,y:0.2),CGPoint(x:0.5,y:0.5),CGPoint(x:0.1,y:0.5)]
    let rotated = a.map { CGPoint(x:1-$0.y,y:$0.x) }
    require(CourseTargetGeometry.stillAffinity(rotated, anchor:a) > 0.99, "RG-148 cible tournée EXIF")
    let wrong = a.map { CGPoint(x:$0.x+0.4,y:$0.y+0.35) }
    require(CourseTargetGeometry.stillAffinity(wrong, anchor:a) < 0.78, "RG-148 autre rectangle")
}
require(!CourseCaptureCompatibility.canGenerateMediaRevisions && !CourseCaptureCompatibility.canGenerateComposites,
        "RG-148 compatibilité : pas de migration automatique avant validation")
// Couverture : étiquette choisie, « Auto », anciens fichiers, couleur du texte.
require(CoverLayout.label(style: "classic", chosen: nil) == "card", "Auto : carte pour le style Classique (comme avant)")
require(CoverLayout.label(style: "minimal", chosen: nil) == "none", "Auto : pas d'étiquette pour le style Minimal (comme avant)")
require(CoverLayout.label(style: nil, chosen: nil) == "card", "ancien carnet sans style : carte")
require(CoverLayout.label(style: "band", chosen: "tag") == "tag", "étiquette choisie respectée")
require(CoverLayout.label(style: "classic", chosen: "none") == "none", "« Aucune » respectée")
require(CoverLayout.label(style: "gradient", chosen: "inconnue") == "none", "valeur inconnue : celle du style")
for st in CoverLayout.styles {
    for lb in CoverLayout.labels {
        require(CoverLayout.label(style: st, chosen: lb) == lb, "toute combinaison style × étiquette est possible")
        let filled: Bool = lb != "none" && lb != "outline" && lb != "finePill" && !Collection2026.unfilledLabels.contains(lb)
        if filled { require(!CoverLayout.titleOnColor(style: st, label: lb), "étiquette pleine : texte sur le papier") }
    }
}
require(CoverLayout.titleOnColor(style: "classic", label: "none"), "sans étiquette sur couleur : texte blanc")
require(!CoverLayout.titleOnColor(style: "framed", label: "none"), "style Encadré (fond papier) : texte foncé")
require(CoverLayout.lightText(style: "framed", label: "card", darkPaper: true), "papier Nuit : texte clair, jamais noir sur noir")
require(!CoverLayout.lightText(style: "classic", label: "card", darkPaper: false), "carte sur papier blanc : texte foncé")

// Compagnon : marche en chenille (aller, demi-tour, retour à sa place, sans saut ni étirement).
let wormL: Double = 46, wormD: Double = 16
let w0 = InchwormMath.pose(t: 0, length: wormL, step: wormD, steps: 3)
require(abs(w0.tail + 23) < 1e-9 && abs(w0.head - 23) < 1e-9 && w0.hump < 1e-9, "chenille : à plat, à sa place au départ")
let w3 = InchwormMath.pose(t: 3, length: wormL, step: wormD, steps: 3)
require(abs(w3.tail - (48 - 23)) < 1e-9 && abs(w3.head - (48 + 23)) < 1e-9 && w3.hump < 1e-9, "chenille : 3 pas en avant, à plat")
let w6 = InchwormMath.pose(t: 6, length: wormL, step: wormD, steps: 3)
require(abs(min(w6.tail, w6.head) + 23) < 1e-9 && abs(max(w6.tail, w6.head) - 23) < 1e-9 && w6.hump < 1e-9, "chenille : revenue exactement à sa place")
let wHalf = InchwormMath.pose(t: 0.5, length: wormL, step: wormD, steps: 3)
require(wHalf.hump > 10, "chenille : une vraie bosse au milieu du pas")
var wormPrev = InchwormMath.pose(t: 0, length: wormL, step: wormD, steps: 3)
var wormOK = true
for i in 1...600 {
    let t: Double = Double(i) / 100
    let w = InchwormMath.pose(t: t, length: wormL, step: wormD, steps: 3)
    let span: Double = abs(w.head - w.tail)
    if span < wormL - wormD - 1e-9 || span > wormL + 1e-9 || w.hump < 0 || w.hump > wormL / 2 { wormOK = false }
    // Extrémités du corps (au demi-tour, la tête passe de l'autre côté : on compare les deux bouts).
    let lo: Double = min(w.tail, w.head), hi: Double = max(w.tail, w.head)
    let plo: Double = min(wormPrev.tail, wormPrev.head), phi: Double = max(wormPrev.tail, wormPrev.head)
    if abs(lo - plo) > 1.5 || abs(hi - phi) > 1.5 { wormOK = false }
    wormPrev = w
}
require(wormOK, "chenille : jamais étirée ni écrasée, aucun saut (demi-tour compris)")
require(InchwormMath.pose(t: 99, length: wormL, step: wormD, steps: 3).hump < 1e-9, "chenille : au-delà de la fin, elle reste à plat")

// Compagnon : le trombone se déplie pour de vrai (bascule, se déroule à plat), puis se replie à l'identique.
require(abs(PaperclipGeometry.totalLength - 187.544) < 0.01, "fil du trombone : longueur attendue")
let clipPts: [CGPoint] = PaperclipGeometry.points(count: 90)
require(clipPts.count == 91, "fil : 91 points")
require(abs(clipPts[0].x - 11) < 1e-9 && abs(clipPts[0].y - 42) < 1e-9, "fil : commence au bout intérieur A")
require(abs(clipPts[90].x - 24) < 1e-9 && abs(clipPts[90].y - 36) < 1e-9, "fil : finit au bout extérieur B")
let clipBase: [CGPoint] = clipPts.map { CGPoint(x: ($0.x - 14) * 1.1, y: ($0.y - 30) * 1.1) }
let clipGround: Double = Double(clipBase.map { $0.y }.max() ?? 0)
let u0: [CGPoint] = WireUnfold.chain(clipBase, u: 0, flatLength: 140, startX: -15)
var unfoldSame = true
for (a, b) in zip(u0, clipBase) where abs(Double(a.x - b.x)) > 1e-6 || abs(Double(a.y - b.y)) > 1e-6 { unfoldSame = false }
require(unfoldSame, "dépliage : au départ, exactement le trombone")
let u1: [CGPoint] = WireUnfold.chain(clipBase, u: 1, flatLength: 140, startX: -15)
var flatOK = true
for p in u1 where abs(Double(p.y) - clipGround) > 1e-6 { flatOK = false }
require(flatOK, "dépliage : à la fin, tout à plat sur le sol")
require(abs(Double(u1[90].x) + 15) < 1e-6 && abs(Double(u1[0].x) - 125) < 1e-6, "dépliage : bout B à gauche, bout A (la tête) à droite, 140 de long")
var unfoldPrev: [CGPoint] = u0
var unfoldOK = true
for step in 1...200 {
    let u: Double = Double(step) / 200
    let c: [CGPoint] = WireUnfold.chain(clipBase, u: u, flatLength: 140, startX: -15)
    let lowest: Double = Double(c.map { $0.y }.max() ?? 0)
    if abs(lowest - clipGround) > 1e-6 { unfoldOK = false }                       // jamais sous le sol
    for (a, b) in zip(c, unfoldPrev) {
        let dx: Double = Double(a.x - b.x), dy: Double = Double(a.y - b.y)
        if (dx * dx + dy * dy).squareRoot() > 6 { unfoldOK = false }               // aucun saut
    }
    unfoldPrev = c
}
require(unfoldOK, "dépliage : toujours posé sur le sol, sans saut")

// Compagnon, yoga : mains jointes quand il faut (tapis tenu, prière, bras vers le soleil), bras écartés en pince avant,
// aucun saut entre deux poses.
func handGap(_ step: Double) -> Double {
    let h = YogaPoses.hands(at: step)
    let dx: Double = Double(h.left.x - h.right.x), dy: Double = Double(h.left.y - h.right.y)
    return (dx * dx + dy * dy).squareRoot()
}
for step in [0.0, 1, 2, 3, 4, 8, 9, 10, 11] {
    require(handGap(step) < 1, "yoga : mains jointes à l'étape \(step)")
}
require(Double(YogaPoses.hands(at: 4).left.y) < 0 && Double(YogaPoses.hands(at: 8).left.y) < 0, "yoga : bras levés au-dessus de la tête vers le soleil")
require(Double(YogaPoses.hands(at: 5).left.y) > 40 && Double(YogaPoses.hands(at: 7).right.y) > 40, "yoga : en pince avant, les mains descendent vers le sol")
require(YogaPoses.frame(at: -3).rotation == YogaPoses.frames[0].rotation && YogaPoses.frame(at: 99).leftAngle == YogaPoses.frames[12].leftAngle, "yoga : étapes bornées")
var yogaPrev = YogaPoses.hands(at: 0)
var yogaSmooth = true
for k in 1...240 {
    let h = YogaPoses.hands(at: Double(k) * 0.05)
    let dl: Double = Double(hypot(h.left.x - yogaPrev.left.x, h.left.y - yogaPrev.left.y))
    let dr: Double = Double(hypot(h.right.x - yogaPrev.right.x, h.right.y - yogaPrev.right.y))
    if dl > 7 || dr > 7 { yogaSmooth = false }
    yogaPrev = h
}
require(yogaSmooth, "yoga : les mains ne sautent jamais d'une pose à l'autre")

// Photo demandée par le Mac : l'iPhone / l'iPad la propose une fois, jamais à l'appareil qui demande, jamais trop tard.
let reqNow = Date(timeIntervalSince1970: 1_000_000)
require(CaptureRequestRules.shouldAnswer(requestDevice: "mac", myDevice: "ipad", requestDate: reqNow.addingTimeInterval(-10), now: reqNow, alreadyHandled: false), "demande récente d'un autre appareil : proposée")
require(!CaptureRequestRules.shouldAnswer(requestDevice: "mac", myDevice: "mac", requestDate: reqNow, now: reqNow, alreadyHandled: false), "jamais proposée à l'appareil qui la fait")
require(!CaptureRequestRules.shouldAnswer(requestDevice: "mac", myDevice: "ipad", requestDate: reqNow.addingTimeInterval(-200), now: reqNow, alreadyHandled: false), "demande trop ancienne : oubliée")
require(!CaptureRequestRules.shouldAnswer(requestDevice: "mac", myDevice: "ipad", requestDate: reqNow, now: reqNow, alreadyHandled: true), "demande déjà traitée : plus proposée")
require(CaptureRequestRules.shouldAnswer(requestDevice: "mac", myDevice: "ipad", requestDate: reqNow.addingTimeInterval(30), now: reqNow, alreadyHandled: false), "horloges un peu décalées : proposée quand même")

// Trousseau indisponible (Mac sans compte développeur) : jamais un secret sur le disque.
require(SecretPlacement.choose(keychainAvailable: true, secret: true) == .keychain, "trousseau disponible : secret dans le trousseau")
require(SecretPlacement.choose(keychainAvailable: true, secret: false) == .keychain, "trousseau disponible : signet dans le trousseau")
require(SecretPlacement.choose(keychainAvailable: false, secret: true) == .memory, "sans trousseau : secret en mémoire seulement")
require(SecretPlacement.choose(keychainAvailable: false, secret: false) == .preferences, "sans trousseau : signet du dossier dans les préférences")

// Mode cours : cadres des diapos et notes alignées.
func lectureChecks() {
    let portrait = CGSize(width: 595, height: 842), landscape = CGSize(width: 842, height: 595)
    for (page, land) in [(portrait, false), (landscape, true)] {
        for n in 1...4 {
            for aspect in [16.0 / 9.0, 4.0 / 3.0, 3.0 / 4.0] as [CGFloat] {
                for large in [true, false] {
                    let f = LectureGrid.frames(page: page, landscape: land, count: n, aspect: aspect, large: large)
                    let bounds = CGRect(origin: .zero, size: page)
                    let all = f.slots + f.notes + (f.extra.map { [$0] } ?? [])
                    require(f.slots.count == n, "un cadre par diapo (\(n))")
                    require(PageContentExtent.height(minimum: page.height,
                        bottom: f.slots.map(\.maxY).max() ?? 0, margin: 40) == page.height,
                        "RG-139 : les cadres de cours contenus ne prolongent pas la page")
                    require(all.allSatisfy { bounds.contains($0) && $0.width > 20 && $0.height > 20 }, "cadres dans la page (\(n), \(land))")
                    for (i, a) in all.enumerated() {
                        for b in all[(i + 1)...] { require(a.intersection(b).width < 0.5 || a.intersection(b).height < 0.5, "cadres sans chevauchement (\(n), \(land))") }
                    }
                    if !(n == 1 && large) {
                        for (s, z) in zip(f.slots, f.notes) {
                            if n == 1 { require(abs(s.minY - z.minY) < 0.5 && z.minX > s.maxX, "une diapo compacte : notes à côté") }
                            else if land { require(z.minX <= s.minX + 0.5 && s.maxX <= z.maxX + 0.5 && z.minY > s.maxY, "paysage : notes sous leur diapo") }
                            else { require(abs(s.minY - z.minY) < 0.5 && z.minX > s.maxX, "portrait : notes à droite, même rangée") }
                        }
                    }
                    if n >= 2 { require(f.slots.map(\.minX).min()! <= 12.5 || land, "marges réduites à 2 diapos et plus") }
                }
            }
        }
    }
    // Les diapos remplissent la place : colonne pleine en portrait, rangée pleine en paysage.
    let p4 = LectureGrid.frames(page: portrait, landscape: false, count: 4, aspect: 4.0 / 3.0, large: false)
    require(p4.slots.last!.maxY > 842 - 12 - 60, "4 diapos 4:3 en portrait : la colonne est remplie")
    require(abs(p4.slots.last!.maxY - 830) < 0.001, "RG-139 : reproduction 4:3 × 4")
    require(PageContentExtent.height(minimum: 842, bottom: 830, margin: 40) == 842,
            "RG-139 : 830 + 40 ne doit pas produire une page de 870")
    require(PageContentExtent.height(minimum: 842, bottom: 900, margin: 40) == 940,
            "RG-139 : préserver le contenu réellement hors page")
    require(PageContentExtent.height(minimum: 842, bottom: 842.5, margin: 40) == 842,
            "RG-139 : conserver la tolérance géométrique historique")
    // RG-93 : cas du carnet utilisateur, ratios de rognage différents.
    let sourceRatios: [CGFloat] = [1.3285859613, 1.2911611785, 1.3292929293, 1.3076923077]
    for (slot, ratio) in zip(p4.slots, sourceRatios) {
        require(slot.minX == p4.slots[0].minX && slot.size == p4.slots[0].size, "RG-93 : géométrie commune des cadres")
        let content = LectureGrid.fit(aspect: ratio, in: slot)
        require(abs(content.width / content.height - ratio) < 0.00001, "RG-93 : aucun étirement")
        require(abs(content.midX - slot.midX) < 0.00001 && abs(content.midY - slot.midY) < 0.00001, "RG-93 : contenu centré")
    }
    let l4 = LectureGrid.frames(page: landscape, landscape: true, count: 4, aspect: 16.0 / 9.0, large: false)
    require(l4.slots.allSatisfy { $0.width > 195 } && l4.slots.last!.maxX > 842 - 12 - 1, "4 diapos 16:9 en paysage : grandes, rangée remplie")
    require(l4.notes.allSatisfy { $0.minY > l4.slots[0].maxY }, "paysage : notes sous les diapos")
    let big = LectureGrid.frames(page: portrait, landscape: false, count: 1, aspect: 16.0 / 9.0, large: true)
    require(big.slots[0].width > 550 && big.slots[0].maxY < 842 / 2 + 10 && big.extra != nil, "une grande diapo : moitié haute de la page")
    let fitted = LectureGrid.fit(aspect: 3.0 / 4.0, in: CGRect(x: 0, y: 0, width: 200, height: 100))
    require(abs(fitted.height - 100) < 0.01 && abs(fitted.midX - 100) < 0.01, "photo d'un autre format : ajustée et centrée dans son cadre")
    require(LectureGrid.slot(at: CGPoint(x: l4.slots[2].midX, y: l4.slots[2].midY), in: l4) == 2, "diapo lâchée sur le 3e cadre")
    require(LectureGrid.slot(at: CGPoint(x: l4.notes[0].midX, y: l4.notes[0].midY), in: l4) == nil, "lâchée dans les notes : aucun cadre")
    // RG-162 : photo libre ou image lâchée au centre d'un cadre libre.
    let c2 = CGPoint(x: l4.slots[2].midX, y: l4.slots[2].midY)
    require(LectureGrid.centralFreeSlot(at: c2, in: l4, filled: []) == 2, "RG-162 : centre du 3e cadre libre")
    require(LectureGrid.centralFreeSlot(at: c2, in: l4, filled: [2]) == nil, "RG-162 : cadre déjà occupé, objet laissé libre")
    let edge2 = CGPoint(x: l4.slots[2].minX + l4.slots[2].width * 0.1, y: l4.slots[2].midY)
    require(LectureGrid.centralFreeSlot(at: edge2, in: l4, filled: []) == nil, "RG-162 : posé sur le bord, pas inséré")
    require(LectureGrid.centralFreeSlot(at: CGPoint(x: l4.notes[0].midX, y: l4.notes[0].midY), in: l4, filled: []) == nil,
            "RG-162 : dans les notes, aucun cadre")
    require(LectureGrid.centralFreeSlot(at: CGPoint(x: CGFloat.nan, y: 10), in: l4, filled: []) == nil, "RG-162 : point invalide")
    require(LectureGrid.nextSlot(filled: [], count: 3) == 0 && LectureGrid.nextSlot(filled: [0, 2], count: 3) == nil
            && LectureGrid.nextSlot(filled: [0], count: 3) == 1, "cadre suivant après le dernier rempli")
    // RG-157 : la diapo suivante va à la suite de la dernière, pas sur une page ajoutée plus loin.
    typealias PS = LectureGrid.PageSlots
    let added: [PS] = [PS(count: 3, filled: [0, 1, 2]), PS(count: 3, filled: [0]), PS(count: 3), PS(count: nil), PS(count: 3)]
    require(LectureGrid.placement(pages: added) == .slot(page: 1, slot: 1), "RG-157 : cadre libre après la dernière diapo")
    let fullThenAdded: [PS] = [PS(count: 2, filled: [0, 1]), PS(count: nil), PS(count: 2), PS(count: 2)]
    require(LectureGrid.placement(pages: fullThenAdded) == .slot(page: 2, slot: 0), "RG-157 : page pleine → page à cadres suivante")
    require(LectureGrid.placement(pages: [PS(count: 2, filled: [1]), PS(count: nil)]) == .newPage(after: 0),
            "RG-157 : plus de cadre libre → nouvelle page après la dernière page à cadres")
    require(LectureGrid.placement(pages: [PS(count: nil), PS(count: 2), PS(count: 2)]) == .slot(page: 1, slot: 0),
            "RG-157 : aucun cliché → première page à cadres")
    require(LectureGrid.placement(pages: [PS(count: nil)]) == .newPage(after: nil), "RG-157 : aucune page à cadres")
    require(LectureGrid.placement(pages: [PS(count: 2, filled: [0]), PS(count: 4)], preferred: 1) == .slot(page: 1, slot: 0),
            "RG-157 : page visée explicitement")
    require(LectureGrid.placement(pages: [PS(count: 2, filled: [0], current: false), PS(count: nil), PS(count: 3)]) == .slot(page: 2, slot: 0),
            "RG-157 : une page d'un ancien réglage n'est pas complétée")
    require(LectureGrid.placement(pages: [PS(count: 2, filled: [0], current: false)]) == .newPage(after: 0),
            "RG-157 : nouveau réglage → nouvelle page")
    require(LectureGrid.placement(pages: [PS(count: 2, filled: [0, 1]), PS(count: 2, filled: [1])]) == .newPage(after: 1),
            "RG-157 : un trou plus haut n'est jamais bouché")
}
lectureChecks()

// #55 B03 : géométrie indépendante des zones de notes, sans modifier les cadres de diapo.
func lectureNoteRegionChecks() {
    let portrait = CGSize(width: 595, height: 842)
    let landscape = CGSize(width: 842, height: 595)
    for count in 1...4 {
        for aspect in [16.0 / 9.0, 4.0 / 3.0, 3.0 / 4.0] as [CGFloat] {
            for large in [true, false] {
                let f = LectureGrid.frames(page: portrait, landscape: false, count: count, aspect: aspect, large: large)
                let regions = LectureGrid.noteRegions(page: portrait, landscape: false, count: count, aspect: aspect, large: large)
                require(regions.count == f.slots.count, "B03 : une région par cadre portrait")
                let margin = LectureGrid.margin(count: count)
                let inner = CGRect(x: margin, y: margin, width: portrait.width - 2 * margin, height: portrait.height - 2 * margin)
                for (i, region) in regions.enumerated() {
                    let slot = f.slots[i]
                    let bottom = i + 1 < f.slots.count ? f.slots[i + 1].minY - LectureGrid.gap : inner.maxY
                    require(region.rectangles.allSatisfy { inner.contains($0) && $0.width > 0 && $0.height > 0 }, "B03 : zone utile dans les marges")
                    for rect in region.rectangles {
                        require(f.slots.allSatisfy { $0.intersection(rect).isNull || $0.intersection(rect).isEmpty }, "B03 : aucune intersection avec une diapo")
                        require(rect.minY >= slot.minY && rect.maxY <= bottom + 0.001, "B03 : zone limitée à sa rangée")
                        for other in regions.enumerated() where other.offset != i {
                            require(other.element.rectangles.allSatisfy { $0.intersection(rect).isNull || $0.intersection(rect).isEmpty }, "B03 : zones indépendantes")
                        }
                    }
                    if bottom > slot.maxY + LectureGrid.gap + 0.001 {
                        require(region.contains(CGPoint(x: inner.midX, y: (slot.maxY + LectureGrid.gap + bottom) / 2)), "B03 : espace libre sous la diapo utilisé")
                    }
                    if inner.maxX > slot.maxX + LectureGrid.gap + 0.001 {
                        require(region.contains(CGPoint(x: (slot.maxX + LectureGrid.gap + inner.maxX) / 2, y: slot.midY)), "B03 : espace à droite utilisé")
                    }
                    require(!region.contains(CGPoint(x: slot.midX, y: slot.midY)), "B03 : pas de note sur la diapo")
                    if region.rectangles.count == 2 {
                        require(region.outline.count == 6 && region.rectangles[0].maxY == region.rectangles[1].minY, "B03 : contour en L continu")
                    }
                }
                let old = LectureGrid.frames(page: landscape, landscape: true, count: count, aspect: aspect, large: large)
                let new = LectureGrid.noteRegions(page: landscape, landscape: true, count: count, aspect: aspect, large: large)
                require(new.flatMap(\.rectangles) == old.notes + (old.extra.map { [$0] } ?? []), "B03 : paysage strictement inchangé")
            }
        }
    }
}
lectureNoteRegionChecks()
// #55 B03 : géométrie clavier enregistrée et indépendante des médias.
let noteRegion = LectureGrid.NoteRegion(upper: CGRect(x: 300, y: 12, width: 283, height: 100),
                                       lower: CGRect(x: 12, y: 112, width: 571, height: 70))
let noteLayout = LectureNoteLayout(index: 2, region: noteRegion)
require(noteLayout.index == 2 && noteLayout.bounds == CGRect(x: 12, y: 12, width: 571, height: 170), "B03 fixed bounds")
require(noteLayout.cutout == CGRect(x: 0, y: 0, width: 288, height: 100), "B03 exclusion")
require(!noteLayout.contains(CGPoint(x: 100, y: 50)) && noteLayout.contains(CGPoint(x: 400, y: 50)) && noteLayout.contains(CGPoint(x: 100, y: 130)), "B03 hit shape")
require(noteLayout.textExclusion?.width == 288 && noteLayout.textExclusion?.height == 100, "B03 text exclusion margin")
// RG-178 : l'éditeur clavier a toujours exactement la taille du bloc (jamais celle du texte tapé).
require(noteLayout.editorSize == CGSize(width: 571, height: 170), "RG-178 : éditeur = bloc")
let degenerateNote = LectureNoteLayout(index: 0, region: LectureGrid.NoteRegion(rectangle: CGRect(x: 5, y: 5, width: 0, height: 0)))
require(degenerateNote.editorSize == CGSize(width: 1, height: 1), "RG-178 : bloc vide → taille minimale, jamais nulle")
let noteLayoutData = try! JSONEncoder().encode(noteLayout)
require((try? JSONDecoder().decode(LectureNoteLayout.self, from: noteLayoutData)) == noteLayout, "B03 layout persistence")
// #55 B05 : le masque général ne détruit pas les préférences, fusion par champ.
var appearance = LectureNoteAppearance(visible: true, fill: false, border: true)
let override = LectureNoteOverride(fill: true, border: false)
require(appearance.resolved(override).drawsFill && !appearance.resolved(override).drawsBorder, "B05 local priority")
appearance.visible = false
require(!appearance.resolved(override).drawsFill && !appearance.resolved(override).drawsBorder, "B05 master OFF")
appearance.visible = true
require(appearance.resolved(override).drawsFill && !appearance.resolved(override).drawsBorder, "B05 restore local")
let mergedAppearance = LectureNoteAppearance.merged(base: .init(), ours: .init(fill: false), theirs: .init(border: false))
require(mergedAppearance == LectureNoteAppearance(fill: false, border: false), "B05 independent sync fields")
let mergedOverrides = LectureNoteOverride.merged(base: nil, ours: [0: .init(fill: false)], theirs: [0: .init(border: false), 1: .init(fill: true)])
require(mergedOverrides?[0] == LectureNoteOverride(fill: false, border: false) && mergedOverrides?[1]?.fill == true, "B05 concurrent regional prefs")
let appearanceData = try! JSONEncoder().encode(appearance)
require((try? JSONDecoder().decode(LectureNoteAppearance.self, from: appearanceData)) == appearance, "B05 persistence roundtrip")
// #55 E03 : cadence distincte de l'aperçu ; préserver les points significatifs.
require(EnergyProfile.performance.sampleInterval == 0 && EnergyProfile.performance.previewFPS == 120, "E03 performance")
require(EnergyProfile.balanced.sampleInterval == 1.0 / 120 && EnergyProfile.endurance.sampleInterval == 1.0 / 60, "E03 cadences")
require(EnergyProfile.balanced.previewFPS == 60 && EnergyProfile.endurance.previewFPS == 60, "E03 preview")
let eco = EnergyProfile.endurance
require(!eco.keepIntermediate(elapsed: 0.002, distance: 0.2, pressureDelta: 0, turn: 0, tiltDelta: 0), "E03 skip redundant point")
require(eco.keepIntermediate(elapsed: 0.002, distance: 0.2, pressureDelta: 0.1, turn: 0, tiltDelta: 0), "E03 preserve pressure")
require(eco.keepIntermediate(elapsed: 0.002, distance: 0.2, pressureDelta: 0, turn: .pi / 2, tiltDelta: 0), "E03 preserve corner")
require(eco.keepIntermediate(elapsed: 0.002, distance: 0.2, pressureDelta: 0, turn: 0, tiltDelta: 0.2), "E03 preserve tilt")
require(eco.keepIntermediate(elapsed: 0.02, distance: 0.2, pressureDelta: 0, turn: 0, tiltDelta: 0), "E03 deadline")
// #55 D07 : les choix explicites restent prioritaires, y compris OFF.
require(!CaptureDisplayDefaults.resolvedSchemaText(notebook: nil, device: nil), "D07 : schémas masqués par défaut")
require(CaptureDisplayDefaults.resolvedSchemaText(notebook: nil, device: true), "D07 : choix appareil ON conservé")
require(!CaptureDisplayDefaults.resolvedSchemaText(notebook: false, device: true), "D07 : choix carnet OFF prioritaire")
require(CaptureDisplayDefaults.resolvedSchemaText(notebook: true, device: false), "D07 : choix carnet ON prioritaire")
// Garde de version : un appareil plus ancien ne réécrit jamais un carnet plus récent.
require(NotebookFormat.canWrite(stored: nil, app: 2) && NotebookFormat.canWrite(stored: 2, app: 2), "carnet ancien ou du même format : modifiable")
require(!NotebookFormat.canWrite(stored: 3, app: 2), "carnet d'une version plus récente : lecture seule")
require(NotebookFormat.canWrite(stored: 1, app: 2), "carnet plus ancien : modifiable (il passe au format de l'app)")

// Nouvelle page comme la précédente.
func newPageChecks() {
    typealias Look = NewPageRule.Look<String>
    let notebook = Look(paper: "lined", tone: nil, landscape: false)
    let keyboard = NewPageRule.next(after: Look(paper: "keyboard", tone: "night", landscape: false, keyboardMargin: 30), notebook: notebook)
    require(keyboard.paper == "keyboard" && keyboard.tone == "night" && keyboard.keyboardMargin == 30, "page clavier noire → page clavier noire, même marge")
    let grid = NewPageRule.next(after: Look(paper: "grid", tone: nil, landscape: true), notebook: notebook)
    require(grid.paper == "grid" && grid.landscape, "quadrillage paysage → quadrillage paysage")
    let course = NewPageRule.next(after: Look(paper: "lined", tone: "cream", landscape: true, lecture: "paysage-4-16:9"), notebook: notebook)
    require(course.lecture == "paysage-4-16:9" && course.landscape && course.tone == "cream", "page de cours → page de cours, mêmes cadres")
    let inherit = NewPageRule.next(after: Look(paper: nil, tone: nil, landscape: false), notebook: Look(paper: "dotted", tone: nil, landscape: false))
    require(inherit.paper == "dotted", "page sans papier propre → papier du carnet")
    let afterCover = NewPageRule.next(after: Look(paper: "blank", tone: "night", landscape: false, isCover: true), notebook: Look(paper: "grid", tone: nil, landscape: true))
    require(afterCover.paper == "grid" && afterCover.landscape && afterCover.tone == nil && afterCover.lecture == nil, "après la couverture : réglages du carnet")
    let afterPDF = NewPageRule.next(after: Look(paper: "blank", tone: nil, landscape: true, isPDF: true), notebook: notebook)
    require(afterPDF.paper == "lined" && !afterPDF.landscape, "après une page de PDF : réglages du carnet")
    require(NewPageRule.next(after: nil, notebook: notebook) == Look(paper: "lined", tone: nil, landscape: false), "carnet vide : réglages du carnet")
}
newPageChecks()

/// AUTO-21 : collection Horizons 2026 (couleurs, palettes, lisibilité des titres, formes de dossier).
func horizonsChecks() {
    require(HexColor.mix("#000000", "#FFFFFF", 0.5) == "#808080", "mélange à mi-chemin")
    require(HexColor.hueShift("#FF0000", degrees: 120) == "#00FF00", "rotation de teinte (rouge → vert)")
    require(HexColor.hueShift("#3A7BD5", degrees: 360) == "#3A7BD5", "un tour complet ne change rien")
    require(abs(HexColor.contrast("#000000", "#FFFFFF") - 21) < 0.01, "contraste noir / blanc = 21")
    let classic = ["#4F6D8F", "#1F6F5C", "#8FA98A", "#C4704F", "#8A6A55", "#9C8FC9",
                   "#E3A5AE", "#D9A441", "#1F5F66", "#6F7D4E", "#D8C3A0", "#2B3240"]
    let classicNames = ["Ardoise", "Phtalo", "Sauge", "Terracotta", "Moka", "Lavande",
                        "Rose poudré", "Ocre", "Pétrole", "Olive", "Sable", "Encre"]
    let covers = Collection2026.coverFamilies
    require(covers.count == 5 && covers.allSatisfy { $0.swatches.count == 8 }, "5 familles de 8 couleurs de couverture")
    let allHex = classic + covers.flatMap(\.hexes), allNames = classicNames + covers.flatMap(\.names)
    require(Set(allHex).count == allHex.count, "aucune couleur de couverture en double")
    require(Set(allNames).count == allNames.count, "aucun nom de couleur en double (le nom s'affiche sous la pastille)")
    require(allHex.allSatisfy { HexColor.rgb($0) != nil }, "couleurs hexadécimales valides")
    require(classic.allSatisfy { !Collection2026.folderGlyphIsDark($0) }, "les 12 couleurs historiques gardent l'icône blanche")
    require(Collection2026.folderGlyphIsDark("#F0EEE9") && !Collection2026.folderGlyphIsDark("#035256"), "icône foncée sur couleur claire")
    for family in Collection2026.inkPalettes {
        require(family.swatches.count == 8 && Set(family.hexes).count == 8, "palette \(family.name) : 8 encres distinctes")
        for ink in family.swatches {
            require(HexColor.contrast(ink.hex, Collection2026.whitePaper) >= 4.5 &&
                    HexColor.contrast(ink.hex, Collection2026.ivoryPaper) >= 4.5,
                    "encre \(ink.name) (\(family.name)) lisible sur blanc et ivoire")
        }
    }
    require(Collection2026.nightInks.hexes.allSatisfy { HexColor.contrast($0, Collection2026.nightPaper) >= 7 },
            "encres de nuit : contraste ≥ 7:1 sur le papier Nuit")
    require(Collection2026.highlighters.swatches.count == 10, "10 surligneurs 2026")
    for hex in allHex {
        for style in ["aurora", "topo", "wave"] {
            let ink = Collection2026.titleInk(style: style, hex: hex)
            require(HexColor.contrast(ink, Collection2026.titleBackground(style: style, hex: hex)) >= 3.0,
                    "titre lisible (≥ 3:1) sur \(style) \(hex)")
        }
        require(Collection2026.waveTones(hex).count == 3, "trois vagues")
    }
    for style in ["bauhaus", "arch", "riso"] {
        require(Collection2026.titleInk(style: style, hex: "#1D2229") == Collection2026.paperInk, "style papier : titre foncé")
    }
    require(Collection2026.styles.allSatisfy { CoverLayout.styleDefault($0) == "none" }, "Auto : pas d'étiquette sur les styles Horizons")
    require(!CoverLayout.titleOnColor(style: "bauhaus", label: "stamp"), "tampon sur papier : texte foncé")
    require(CoverLayout.titleOnColor(style: "wave", label: "underline"), "trait sur couleur : texte sur la couleur")
    require(!CoverLayout.titleOnColor(style: "wave", label: "tab"), "onglet : texte sur le papier")
    require(CoverLayout.label(style: "aurora", chosen: "ticket") == "ticket", "étiquette Horizons acceptée")
    require(Collection2026.halftoneRadius(progress: 0) == 0.4 && abs(Collection2026.halftoneRadius(progress: 1) - 6) < 1e-9,
            "trame : de 0,4 à 6 pt")
    require(Collection2026.waveY(0, baseline: 500, amplitude: 20, wavelength: 300, phase: 0) == 500, "vague : départ sur la ligne de base")
    require(Collection2026.folderStyle(nil) == "classic" && Collection2026.folderStyle("inconnue") == "classic" &&
            Collection2026.folderStyle("box") == "box", "forme de dossier inconnue : classique")
}
horizonsChecks()

/// AUTO-22 : 90 pictogrammes maison (50 de sciences, 40 d'autres matières ; petit langage de dessin
/// partagé avec la planche HTML).
func scienceGlyphChecks() {
    let all = ScienceGlyphs.all
    require(all.count == 90, "90 pictogrammes maison")
    require(Set(all.map(\.id)).count == 90 && all.allSatisfy { $0.id.hasPrefix("sci.") }, "identifiants uniques « sci. »")
    require(Set(all.map(\.name)).count == 90 && all.allSatisfy { !$0.name.isEmpty }, "noms uniques (lus par VoiceOver)")
    require(ScienceGlyphs.groups.map(\.name) == ["Biologie", "Anatomie", "Chimie", "Physique", "Terre et univers", "Mathématiques",
                                                 "Animaux", "Lettres et langues", "Histoire et société", "Vie étudiante", "Arts et sport"],
            "onze groupes, dans l'ordre (sciences d'abord, inchangées)")
    require(ScienceGlyphs.groups.dropFirst(6).allSatisfy { $0.ids.count == 8 }, "8 icônes par nouveau groupe")
    // Aucun doublon avec les symboles Apple déjà proposés pour les dossiers.
    let apple: Set<String> = ["fish.fill", "bird.fill", "hare.fill", "pawprint.fill", "music.note", "paintpalette.fill",
                              "dumbbell.fill", "cup.and.saucer.fill", "headphones", "guitars.fill", "hourglass", "map.fill"]
    require(!all.contains { apple.contains($0.id) }, "les nouvelles icônes ne copient pas un symbole Apple")
    require(ScienceGlyphs.groups.flatMap(\.ids) == all.map(\.id), "chaque pictogramme dans un seul groupe")
    require(ScienceGlyphs.elements.count == 90, "les 90 dessins sont lisibles (\(ScienceGlyphs.all.filter { ScienceGlyphs.elements[$0.id] == nil }.map(\.id)))")
    for glyph in all {
        guard let elements = ScienceGlyphs.elements[glyph.id] else { require(false, "dessin lisible : \(glyph.id)"); continue }
        require(elements.contains { !$0.clear }, "\(glyph.id) dessine quelque chose")
        let box = ScienceGlyphs.extent(elements)
        require(box.minX >= -0.5 && box.minY >= -0.5 && box.maxX <= 24.5 && box.maxY <= 24.5, "\(glyph.id) reste dans son carré 24 × 24")
        require(max(box.maxX - box.minX, box.maxY - box.minY) >= 14, "\(glyph.id) occupe assez de place pour être lisible")
    }
    require(ScienceGlyphs.commands("M1 2 H5 V7 Z") == [.move(1, 2), .line(5, 2), .line(5, 7), .close], "H et V depuis le point courant")
    require(ScienceGlyphs.commands("M1 2 3 4") == [.move(1, 2), .line(3, 4)], "couples après M : lignes")
    require(ScienceGlyphs.commands("M1 2 Q3") == nil && ScienceGlyphs.parse("C 1 2") == nil && ScienceGlyphs.parse("W 1") == nil,
            "dessin mal écrit refusé")
    require(ScienceGlyphs.parse("XC 1 2 3")?.first == .init(figure: .circle(1, 2, 3), stroke: nil, clear: true), "X : effacer")
    require(ScienceGlyphs.parse("S 1.5 M0 0 L1 1")?.first?.stroke == 1.5, "épaisseur de trait")
}
scienceGlyphChecks()

print("PASS: lossless text chunks, Unicode, limits, line boundaries, backup destinations, width scale, ink smoothing, scribble detection, color reordering, lecture slide change, slide shape, cover labels, inchworm walk, paperclip unfold, yoga poses, capture requests, secret placement, lecture frames, notebook format guard, new page like previous, Horizons collection, science glyphs")

// GPen T : le lissage est borné, indépendant du futur lointain, sans altération à 0 %.
let gpA = CGPoint(x: 0, y: 0), gpB = CGPoint(x: 1, y: 0.6), gpC = CGPoint(x: 2, y: 0)
require(GPenTMath.center(gpA, gpB, gpC, amount: 0, zoom: 1) == gpB, "GPen T 0 % brut")
let gpSmooth = GPenTMath.center(gpA, gpB, gpC, amount: 0.8, zoom: 1)
require(gpSmooth.y < gpB.y && gpSmooth.y >= 0, "GPen T réduit le tremblement")
let gpCorner = CGPoint(x: 10, y: 0)
require(GPenTMath.center(.zero, gpCorner, CGPoint(x: 10, y: 10), amount: 1, zoom: 2).x >= 9.5, "GPen T protège les angles")
let gpFar = GPenTMath.center(.zero, CGPoint(x: 10, y: 5), CGPoint(x: 20, y: 0), amount: 1, zoom: 4)
require(GPenTMath.distance(gpFar, CGPoint(x: 10, y: 5)) * 4 <= 1.8001, "déplacement écran borné")
// Fenêtre large : meilleure correction d'une dérive lente, angle et zéro préservés.
let wideA = CGPoint(x: 0, y: 0), wideB = CGPoint(x: 1, y: 0.5)
let wideC = CGPoint(x: 2, y: 0.8), wideD = CGPoint(x: 3, y: 0.5), wideE = CGPoint(x: 4, y: 0)
let narrow = GPenTMath.center(wideB, wideC, wideD, amount: 0.8, zoom: 1)
let wide = GPenTMath.smoothCenter(wideB, wideC, wideD, outerLeft: wideA, outerRight: wideE, amount: 0.8, zoom: 1)
require(wide.y < narrow.y && wide.y >= 0, "lissage élargi sur courbe régulière")
require(GPenTMath.smoothCenter(wideB, wideC, wideD, outerLeft: wideA, outerRight: wideE, amount: 0, zoom: 1) == wideC, "fenêtre large à 0 %")
let cornerWide = GPenTMath.smoothCenter(.zero, gpCorner, CGPoint(x: 10, y: 10), outerLeft: CGPoint(x: -10, y: 0), outerRight: CGPoint(x: 10, y: 20), amount: 1, zoom: 2)
require(cornerWide == gpCorner, "fenêtre large conserve angle marqué")
for zoom in [CGFloat(0.5), 1, 2, 4] {
    let point = GPenTMath.smoothCenter(wideB, wideC, wideD, outerLeft: wideA, outerRight: wideE, amount: 0.8, zoom: zoom)
    require(GPenTMath.distance(point, wideC) * zoom <= 1.8 * 0.8 + 0.0001, "fenêtre large : déplacement borné")
}
func pressureAfter(_ rate: Int) -> CGFloat {
    var pressure: CGFloat = 0.1
    for _ in 0..<(rate / 10) {
        pressure = GPenTMath.temporalBlend(previous: pressure, target: 0.9, elapsed: 1 / Double(rate), timeConstant: 0.025)
    }
    return pressure
}
require(abs(pressureAfter(60) - pressureAfter(240)) < 0.00001, "pression indépendante de la fréquence")
require(GPenTMath.temporalBlend(previous: 0.4, target: 1, elapsed: 0, timeConstant: 0.025) == 0.4, "timestamp dupliqué")
require(pressureAfter(120) > 0.8 && pressureAfter(120) < 0.9, "transition de pression sans dépassement")
func gpWidth(_ nib: GPenTMath.Nib, _ f: CGFloat, _ dir: CGFloat = 0) -> CGFloat {
    GPenTMath.width(nib, nominal: 2, pressure: f, direction: dir, azimuth: nil, altitude: nil, pressureEnabled: true, tiltEnabled: true)
}
require(gpWidth(.brush, 0.9) > gpWidth(.brush, 0.1) * 2, "pinceau expressif")
require(gpWidth(.marker, 0) == gpWidth(.marker, 1), "surligneur constant")
require(gpWidth(.fountain, 0.5, .pi / 4) > gpWidth(.fountain, 0.5, -.pi / 4) * 3, "plume directionnelle")
require(gpWidth(.ball, 0) == 2 && gpWidth(.ball, 1) == 2, "bille sans pression")
require(GPenTMath.contactPressure(0, previous: 0.7, lifting: true) == 0.7, "levée sans nouvelle pression")
require(GPenTMath.contactPressure(0.2, previous: 0.7, lifting: false) == 0.2, "pression pendant le contact")
for nib in [GPenTMath.Nib.ball, .fountain, .brush] {
    let range = GPenTMath.nominalRange(nib)
    for pressure in stride(from: CGFloat(0), through: 1, by: 0.05) {
        for direction in stride(from: CGFloat(0), through: .pi, by: 0.2) {
            var previous: CGFloat = 0
            for i in 0...100 {
                let nominal = range.lowerBound + (range.upperBound - range.lowerBound) * CGFloat(i) / 100
                let width = GPenTMath.width(nib, nominal: nominal, pressure: pressure, direction: direction, azimuth: nil, altitude: 0.6, pressureEnabled: true, tiltEnabled: true)
                require(width.isFinite && range.contains(width) && width + 0.000001 >= previous, "GPen T : épaisseur visible, bornée et monotone")
                previous = width
            }
        }
    }
}
require(gpWidth(.brush, 0.5) == 2, "pinceau calibré à pression moyenne")
let calibration = GPenTMath.WidthCalibration(samples: [(size: 0.1, optical: 0),
    (size: 0.5, optical: 0.3), (size: 1, optical: 0.6),
    (size: 1.5, optical: 0.6), (size: 2, optical: 1.4),
    (size: 3, optical: 1.2), (size: 4, optical: 3)])
require(calibration.isUsable, "calibration optique utilisable")
require(abs((calibration.size(for: 1) ?? 0) - 1.5) < 0.00001, "inverse interpolé")
require(calibration.size(for: 0.1) == 0.5 && calibration.size(for: 10) == 4, "inverse borné")
var previousCalibrationSize: CGFloat = 0
for i in 1...400 {
    let size = calibration.size(for: CGFloat(i) / 100) ?? 0
    require(size >= previousCalibrationSize && size.isFinite, "inverse monotone malgré plateaux")
    previousCalibrationSize = size
}
require(!GPenTMath.WidthCalibration(samples: [(size: 1, optical: 0)]).isUsable, "calibration vide : fallback")
require(GPenTMath.snap((0...20).map { CGPoint(x: $0 * 2, y: 3) }, zoom: 1)?.points.count == 2, "maintien ligne")
let gpCircle = (0...64).map { i -> CGPoint in
    let a = CGFloat(i) * 2 * .pi / 64
    return CGPoint(x: 50 + 25 * cos(a), y: 50 + 25 * sin(a))
}
require((GPenTMath.snap(gpCircle, zoom: 1)?.points.count ?? 0) >= 48, "maintien cercle")
let gpLasso = InkHitGeometry.rectangle(CGRect(x: 0, y: 0, width: 10, height: 10))
require(InkHitGeometry.touches([CGPoint(x: -100, y: 5), CGPoint(x: 100, y: 5)], radii: [0, 0], polygon: gpLasso), "lasso croisement sans point intérieur")
require(InkHitGeometry.touches([CGPoint(x: 10.8, y: 2), CGPoint(x: 10.8, y: 9)], radii: [1, 1], polygon: gpLasso), "lasso touche l'épaisseur")
require(!InkHitGeometry.touches([CGPoint(x: 12, y: 0), CGPoint(x: 12, y: 9)], radii: [1, 1], polygon: gpLasso), "lasso voisin non touché")
require(InkHitGeometry.polygonsOverlap(gpLasso, InkHitGeometry.rectangle(CGRect(x: 9, y: 9, width: 30, height: 30))), "lasso mord un objet")
require(!InkHitGeometry.polygonsOverlap(gpLasso, InkHitGeometry.rectangle(CGRect(x: 13, y: 13, width: 8, height: 8), rotation: .pi / 4)), "lasso ne prend pas objet éloigné")
print("PASS: GPen T geometry, stabilization, nib response, shape snap, lasso intersections")

// Migration des quatre mines : préserve la sélection et les extrêmes.
for active in 0...4 {
    let old: [CGFloat] = [0.6, 1, 2, 3, 8]
    let removed = GPenTMath.removedPresetIndex(active: active)
    let migrated = GPenTMath.fourPresets(old, removing: removed)
    require(migrated.count == 4 && migrated.first == old.first && migrated.last == old.last, "4 mines : extrêmes conservés")
    require(migrated[active - (active > removed ? 1 : 0)] == old[active], "4 mines : sélection conservée")
}
require(GPenTMath.nominalRange(.ball).upperBound == 300, "grande largeur de page")
require(WidthScale.value(at: 1, in: GPenTMath.nominalRange(.ball)) == 300, "maximum du curseur")
// Régression #40 : attaque plume limitée seulement pour les grandes mines.
require(GPenTMath.fountainAttack(width: 4, nominal: 5.9, distance: 0) == 4, "petite plume inchangée")
require(GPenTMath.fountainAttack(width: 10, nominal: 10, distance: 0) < 5, "attaque large sans pâté")
require(GPenTMath.fountainAttack(width: 10, nominal: 10, distance: 8) == 10, "largeur atteinte")
func polygonSamples(_ vertices: [CGPoint]) -> [CGPoint] {
    var points: [CGPoint] = []
    let closed = vertices + [vertices[0]]
    for (a,b) in zip(closed, closed.dropFirst()) {
        for j in 0..<12 {
            let t = CGFloat(j) / 12
            points.append(CGPoint(x: a.x+(b.x-a.x)*t, y: a.y+(b.y-a.y)*t))
        }
    }
    return points + [vertices[0]]
}
let triangle = polygonSamples([CGPoint(x: 0, y: 60), CGPoint(x: 35, y: 0), CGPoint(x: 78, y: 60)])
require(GPenTMath.snap(triangle, zoom: 1)?.points.count == 4, "triangle reconnu")
let rectangle = polygonSamples([CGPoint(x: 10, y: 10), CGPoint(x: 70, y: 12), CGPoint(x: 72, y: 69), CGPoint(x: 9, y: 70)])
require(GPenTMath.snap(rectangle, zoom: 1)?.points.count == 5, "carré reconnu")
print("PASS: GPen T large fountain attack and polygon recognition")

// Ordre des objets : les deux extrêmes et les déplacements d'un rang.
let layerIDs = (0..<5).map { _ in UUID() }
let layerOrder = ObjectLayerOrder.sorted([(layerIDs[0], nil), (layerIDs[1], 2), (layerIDs[2], 0), (layerIDs[3], 1), (layerIDs[4], nil)])
require(layerOrder == [layerIDs[2], layerIDs[3], layerIDs[1], layerIDs[0], layerIDs[4]], "ordre stable des objets")
let pickedLayers: Set<UUID> = [layerIDs[3], layerIDs[1]]
require(ObjectLayerOrder.move(layerOrder, selected: pickedLayers, action: .front) == [layerIDs[2], layerIDs[0], layerIDs[4], layerIDs[3], layerIDs[1]], "premier plan")
require(ObjectLayerOrder.move(layerOrder, selected: pickedLayers, action: .back) == [layerIDs[3], layerIDs[1], layerIDs[2], layerIDs[0], layerIDs[4]], "arrière-plan")
require(ObjectLayerOrder.move(layerOrder, selected: pickedLayers, action: .forward) == [layerIDs[2], layerIDs[0], layerIDs[3], layerIDs[1], layerIDs[4]], "avancer d'un rang")
require(ObjectLayerOrder.move(layerOrder, selected: pickedLayers, action: .backward) == [layerIDs[3], layerIDs[1], layerIDs[2], layerIDs[0], layerIDs[4]], "reculer d'un rang")
let behindID = layerIDs[0], middleID = layerIDs[1], frontID = layerIDs[2]
let planes = [behindID, ObjectLayerOrder.keyboardBoundary, middleID, ObjectLayerOrder.inkBoundary, frontID]
require(ObjectLayerOrder.move(planes, selected: [frontID], action: .back) == [frontID, behindID, ObjectLayerOrder.keyboardBoundary, middleID, ObjectLayerOrder.inkBoundary], "image derrière texte et encre")
require(ObjectLayerOrder.move(planes, selected: [behindID], action: .front) == [ObjectLayerOrder.keyboardBoundary, middleID, ObjectLayerOrder.inkBoundary, frontID, behindID], "image devant texte et encre")
require(ObjectLayerOrder.move(planes, selected: [frontID], action: .backward) == [behindID, ObjectLayerOrder.keyboardBoundary, middleID, frontID, ObjectLayerOrder.inkBoundary], "reculer franchit l'encre")
require(ObjectLayerOrder.moveWithinPlanes(planes, selected: [frontID, middleID], action: .back) == planes, "sélection mixte garde ses plans")
require(CoverLayout.studioStyles == ["edition", "silence", "colophon", "intervalle"] &&
        Array(CoverLayout.styles[6..<10]) == CoverLayout.studioStyles, "collection Studio approuvée, à sa place")
require(CoverLayout.studioLabels == ["cartouche", "finePill"] &&
        Array(CoverLayout.labels[6..<8]) == CoverLayout.studioLabels, "deux étiquettes Studio approuvées, à leur place")
require(CoverLayout.styles.count == 16 && Array(CoverLayout.styles.suffix(6)) == Collection2026.styles,
        "collection Horizons (validée) : six styles ajoutés en fin de liste, aucun retiré")
require(CoverLayout.labels.count == 14 && Array(CoverLayout.labels.suffix(6)) == Collection2026.labels,
        "collection Horizons (validée) : six étiquettes ajoutées, aucune retirée")
require(CoverLayout.studioCartoucheRadius(width: 190) == 5, "cartouche 5 px à la taille de référence")
require(CoverLayout.studioCartoucheRadius(width: 380) == 10, "proportions conservées")
require(CoverLayout.studioLightText("#34433e") && !CoverLayout.studioLightText("#eeeeee"), "contraste Studio")
require(!CoverLayout.lightText(style: "silence", label: "cartouche", darkPaper: true), "cartouche ivoire : texte foncé")
require(CoverLayout.label(style: "edition", chosen: "glass") == "none", "choix refusé : repli Auto")
print("PASS: object layer ordering and new cover variants")

// MARK: RG-29 / #55 — Cycle unique de 20 minutes (horloge simulée)
var batch = SaveBatch()
require(batch.delay(at: 0) == nil, "clean batch has no timer")
batch.record(at: 100)
for i in 1...10000 { batch.record(at: 100 + Double(i) / 100) }
require(batch.firstChange == 100 && batch.delay(at: 105) == 1195, "continuous edits never postpone deadline")
require(batch.delay(at: 1299) == 1 && batch.delay(at: 1300) == 0, "20 minutes without object threshold")
batch.markSaved()
require(!batch.isDirty && batch.delay(at: 1300) == nil, "successful flush clears")
batch.record(at: 2000)
require(batch.delay(at: 3199) == 1 && batch.delay(at: 3200) == 0, "next cycle uses same deadline")
var batteryTracker = EmergencySavePolicy.Tracker()
require(!batteryTracker.crossed(level: 0.06, charging: false), "above thresholds")
require(batteryTracker.crossed(level: 0.05, charging: false), "first threshold")
require(!batteryTracker.crossed(level: 0.04, charging: false), "no repeated save")
require(!batteryTracker.crossed(level: -1, charging: false), "unknown does not rearm")
require(batteryTracker.crossed(level: 0.01, charging: false), "second threshold")
require(!batteryTracker.crossed(level: 0, charging: false), "no repeated second threshold")
require(!batteryTracker.crossed(level: 0.02, charging: true), "charging rearms")
require(batteryTracker.crossed(level: 0.05, charging: false), "new discharge")
require(EmergencySavePolicy.needsSave(level: 0.05, charging: false), "5 percent emergency")
require(EmergencySavePolicy.needsSave(level: 0, charging: false), "empty battery emergency")
require(!EmergencySavePolicy.needsSave(level: 0.06, charging: false), "no unnecessary save above threshold")
require(!EmergencySavePolicy.needsSave(level: 0.03, charging: true), "charging is not critical")
require(!EmergencySavePolicy.needsSave(level: -1, charging: false), "unknown battery not critical")
let d1 = UUID(), d2 = UUID()
var archives = BackupRevisions(pending: [d1])
let firstRevision = archives.dirty[d1]
require(firstRevision != nil && SaveBatch.maxDelay == 1200, "restore pending archive and unified twenty-minute interval")
archives.markChanged(d1)
archives.markChanged(d2)
require(!archives.markSaved(d1, revision: firstRevision), "old archive cannot clear newer edits")
let newestRevision = archives.dirty[d1]
require(archives.markSaved(d1, revision: newestRevision), "matching archive clears dirty")
require(archives.dirty[d1] == nil && archives.dirty[d2] != nil, "per-notebook isolation")
require(archives.markSaved(d1, revision: nil), "manual clean archive")
print("PASS: unified save deadline, battery crossings, backup generations")


// MARK: RG-30 — Plume : jonctions locales et diamètre du survol
func joinWidth(_ width: CGFloat, nominal: CGFloat, _ a: CGPoint, _ b: CGPoint, _ c: CGPoint,
               left: CGPoint? = nil, right: CGPoint? = nil) -> CGFloat {
    GPenTMath.fountainJoinWidth(width: width, nominal: nominal, pressure: 0.5,
        a: a, b: b, c: c, outerLeft: left, outerRight: right, azimuth: nil, altitude: nil,
        pressureEnabled: true, tiltEnabled: false)
}
let apex = CGPoint(x: 60, y: 40)
let incoming = CGPoint(x: 56, y: 38.8), outgoing = CGPoint(x: 56, y: 41.2)
for nominal in [CGFloat(2), 9, 12] {
    let corrected = joinWidth(nominal, nominal: nominal, incoming, apex, outgoing,
                              left: CGPoint(x: 52, y: 37.6), right: CGPoint(x: 52, y: 42.4))
    require(corrected < nominal && corrected >= 0.6, "acute fountain join at \(nominal)")
    require(joinWidth(nominal, nominal: nominal, .zero, CGPoint(x: 4, y: 0), CGPoint(x: 8, y: 0)) == nominal, "straight unchanged")
    let curve = (0...4).map { i in CGPoint(x: 20 * cos(Double(i) * .pi / 12), y: 20 * sin(Double(i) * .pi / 12)) }
    require(joinWidth(nominal, nominal: nominal, curve[1], curve[2], curve[3], left: curve[0], right: curve[4]) == nominal, "smooth curve unchanged")
}
require(joinWidth(1.2, nominal: 1.2, incoming, apex, outgoing) == 1.2, "fine fountain unchanged")
require(joinWidth(9, nominal: 9, apex, apex, outgoing) == 9, "coincident samples safe")
require(GPenTMath.hoverDiameter(width: 14, zoom: 2) == 28, "marker hover size")
require(GPenTMath.hoverDiameter(width: 300, zoom: 5) == 1500, "wide pen hover not clipped in sizing")
require(GPenTMath.hoverDiameter(width: 0.6, zoom: 0.5) == 0.3, "fine nib optical diameter")
require(GPenTMath.hoverDiameter(width: .nan, zoom: 1) == nil, "invalid hover width")
let lightBrush = GPenTMath.hoverWidth(.brush, nominal: 12, azimuth: nil, altitude: nil, pressureEnabled: true, tiltEnabled: false)
let fixedBrush = GPenTMath.hoverWidth(.brush, nominal: 12, azimuth: nil, altitude: nil, pressureEnabled: false, tiltEnabled: false)
require(lightBrush < fixedBrush && fixedBrush == 12, "hover pinceau : attaque légère si pression")
require(GPenTMath.hoverWidth(.fountain, nominal: 12, azimuth: nil, altitude: nil, pressureEnabled: true, tiltEnabled: false) <= 4.3, "hover plume : plafond attaque")
require(GPenTMath.hoverWidth(.ball, nominal: 12, azimuth: nil, altitude: nil, pressureEnabled: true, tiltEnabled: false) == 12, "hover bille constant")
print("PASS: localized fountain joins and hover diameter")

require(NotebookFormat.current == 7, "format des révisions de capture")
require(NotebookFormat.required(hasAITranscription: false, hasCaptureRevision: true) == 7, "protection des médias révisés")
require(!NotebookFormat.canWrite(stored: 7, app: 6), "ancien client protégé après révision")
require(NotebookFormat.required(hasAITranscription: false) == 5, "carnet sans retranscription : format antérieur")
require(NotebookFormat.required(hasAITranscription: true) == 6, "protéger la retranscription des clients antérieurs")
require(!NotebookFormat.canWrite(stored: 6, app: 5), "ancien client en lecture seule")
require(NotebookFormat.canWrite(stored: 2), "format cours précédent encore lisible et modifiable")
require(NotebookFormat.canWrite(stored: 4), "format des notes précédent modifiable")
require(!NotebookFormat.canWrite(stored: 8), "format futur : lecture seule")
require(!NotebookFormat.canWrite(stored: 5, app: 4), "les anciens clients ne peuvent pas effacer les préférences typographiques")

// MARK: RG-47 — Texte au bord de page
for size in [CGSize(width: 600, height: 900), CGSize(width: 900, height: 600)] {
    let normal = CGRect(x: 100, y: 120, width: 180, height: 70)
    require(PageContainment.translation(for: normal, in: size, inset: 12) == .zero, "no move inside page")
    let beyond = CGRect(x: -100, y: size.height + 200, width: 180, height: 70)
    let d = PageContainment.translation(for: beyond, in: size, inset: 12)
    let fitted = beyond.offsetBy(dx: d.x, dy: d.y)
    require(fitted.minX == 12 && fitted.maxY == size.height - 12 && fitted.size == beyond.size, "bottom text kept without shrinking")
    let huge = CGRect(x: 30, y: 50, width: 120, height: size.height + 300)
    let hd = PageContainment.translation(for: huge, in: size, inset: 12)
    require(huge.minY + hd.y == 12, "oversize object anchored")
}
print("PASS: text placement")

// MARK: RG-48 — Nouvelles pages après arrêt du cours
let stoppedCourse = NewPageRule.Look<String>(paper: "lined", tone: "white", landscape: true, lecture: "course")
let defaultLookAfterStop = NewPageRule.Look<String>(paper: "lined", tone: nil, landscape: false)
let normalAfterStop = NewPageRule.next(after: stoppedCourse, notebook: defaultLookAfterStop, lectureActive: false)
require(normalAfterStop.lecture == nil && normalAfterStop.landscape && normalAfterStop.paper == "lined", "stop lecture prevents copying slots, preserves paper and orientation")
require(NewPageRule.next(after: stoppedCourse, notebook: defaultLookAfterStop).lecture == "course", "active course inherits slots")
print("PASS: inactive lecture new page rule")

// MARK: RG-49 — Sélection photo : coordonnées de l'image, pas de l'écran
let cropA = CameraCropGeometry.normalizedRect(from: CGPoint(x: 250, y: 200), to: CGPoint(x: 750, y: 600), imageSize: CGSize(width: 1000, height: 800))
let cropB = CameraCropGeometry.normalizedRect(from: CGPoint(x: 1500, y: 1200), to: CGPoint(x: 500, y: 400), imageSize: CGSize(width: 2000, height: 1600))
require(cropA == cropB && cropA == CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5), "crop stable across scale and drag direction")
require(CameraCropGeometry.normalizedRect(from: CGPoint(x: -10, y: -10), to: CGPoint(x: 2000, y: 2000), imageSize: CGSize(width: 1000, height: 800)) == CGRect(x: 0, y: 0, width: 1, height: 1), "crop clipped to original image")
require(CameraCropGeometry.isValid(cropA) && !CameraCropGeometry.isValid(.zero), "only nonempty crop confirmed")
print("PASS: normalized camera crop")

// MARK: RG-50 — Déplacement des diapos par insertion, pas échange
let fullSlots: [String?] = ["A", "B", "C", "D"]
require(LectureSlotInsertion.moving(fullSlots, from: 3, to: 1) == ["A", "D", "B", "C"], "insert later slide between existing slots")
require(LectureSlotInsertion.moving(fullSlots, from: 0, to: 2) == ["B", "C", "A", "D"], "insert forward preserves interval order")
let partialSlots: [String?] = ["A", nil, "B", "C", nil]
require(LectureSlotInsertion.moving(partialSlots, from: 3, to: 1) == ["A", "C", nil, "B", nil], "empty slots preserved")
require(LectureSlotInsertion.moving(partialSlots, from: 1, to: 2) == nil, "empty source rejected")
require(LectureSlotInsertion.moving(fullSlots, from: 0, to: 4) == nil, "invalid target rejected")
require(LectureSlotInsertion.moving(fullSlots, from: 2, to: 2) == fullSlots, "same slot unchanged")
print("PASS: ordered lecture slot insertion")

// MARK: RG-51 — Grande plume : correction de l'angle et des voisins, préfixe stable
// Construit en deux boucles typées : même géométrie, et le compilateur Linux la vérifie vite.
var wideCornerPoints: [CGPoint] = []
for i in 0...20 { wideCornerPoints.append(CGPoint(x: 20 + 2 * CGFloat(i), y: 28 + 0.6 * CGFloat(i))) }
for i in 1...20 { wideCornerPoints.append(CGPoint(x: 60 - 2 * CGFloat(i), y: 40 + 0.6 * CGFloat(i))) }
let wideCorner = wideCornerPoints
var wideArc: [CGFloat] = [0]
for i in 1..<wideCorner.count { wideArc.append(wideArc[i-1] + GPenTMath.distance(wideCorner[i-1], wideCorner[i])) }
for nominal in [CGFloat(14), 20, 40, 100, 300] {
    func capped(_ i: Int, _ count: Int) -> CGFloat {
        GPenTMath.fountainWideJoinWidth(width: nominal, nominal: nominal, pressure: 0.5,
            index: i, count: count, point: { wideCorner[$0] }, arc: { wideArc[$0] },
            azimuth: nil, altitude: nil, pressureEnabled: true, tiltEnabled: false)
    }
    let count = wideCorner.count
    require(capped(20, count) < nominal && capped(20, count) >= 0.6, "wide corner reduced")
    require(capped(10, count) == nominal && capped(30, count) == nominal, "branches unchanged")
    if nominal > 14 {
        require(capped(19, count) < nominal && capped(21, count) < nominal, "adjacent discs taper")
    } else {
        require(capped(19, count) == nominal && capped(21, count) == nominal, "historical fine join")
    }
    for i in 0..<21 { require(capped(i, 25) == capped(i, count), "settled wide prefix unchanged") }
}
print("PASS: wide fountain joins and stable prefix")

// RG-53 — Courbe de pression monotone et compatible.
require(PressureCurve(nil) == .linear, "legacy curve")
require(PressureCurve([0, 0.8, 0.2, 0.9, 1]) == .linear, "reject nonmonotone")
require(PressureCurve(encoded: PressureCurve.soft.encoded) == .soft, "roundtrip curve")
var adjustedCurve = PressureCurve.linear
adjustedCurve.move(2, to: 0.99)
require(adjustedCurve.values[2] == 0.75, "clamp to neighbour")
for curve in [PressureCurve.linear, .soft, .firm, adjustedCurve] {
    var previous: CGFloat = 0
    for i in 0...100 {
        let v = curve.response(CGFloat(i)/100)
        require(v >= previous && v <= 1, "monotone bounded curve")
        previous = v
    }
}
require(PressureCurve.soft.response(0.25) > 0.25 && PressureCurve.firm.response(0.25) < 0.25, "curve response")
print("PASS: pressure curves")

// RG-53 — Continuité des tangentes et identité d'usine.
let smoothCurves = [PressureCurve.linear, .soft, .firm, adjustedCurve,
                    PressureCurve([0, 0, 0, 1, 1]),
                    PressureCurve([0, 0.52, 0.98, 0.99, 1]),
                    PressureCurve([0, 0.01, 0.99, 0.99, 1])]
for curve in smoothCurves {
    var previous: CGFloat = 0
    for i in 0...4096 {
        let x = CGFloat(i)/4096, y = curve.response(x)
        require(y >= previous - 1e-12 && y >= 0 && y <= 1, "smooth monotone bounds")
        if curve == .linear { require(x == y, "factory identity exact") }
        previous = y
    }
    for i in 0...4 {
        require(abs(curve.response(CGFloat(i)/4) - CGFloat(curve.values[i])) < 1e-12, "exact control")
    }
    for i in 1...3 {
        let a = curve.segment(i-1), b = curve.segment(i)
        require(abs((a.end-a.control2) - (b.control1-b.start)) < 1e-12, "continuous tangent")
    }
}
var resetPressureCurve = PressureCurve.soft
resetPressureCurve.move(1, to: 0.1)
resetPressureCurve = .linear
require(resetPressureCurve == .linear && resetPressureCurve.response(0.137) == 0.137, "factory reset")
print("PASS: smooth pressure response and factory reset")

// RG-72 : sélection à deux doigts, balayage continu et hiérarchie restaurable.
let sweepRect = CGRect(x: 10, y: 10, width: 20, height: 20)
require(SweepMath.crosses(sweepRect, from: CGPoint(x: 0, y: 20), to: CGPoint(x: 40, y: 20)), "sélection entre deux événements")
require(!SweepMath.crosses(sweepRect, from: CGPoint(x: 0, y: 5), to: CGPoint(x: 40, y: 5)), "ne pas sélectionner la ligne voisine")
require(SweepMath.crosses(sweepRect, from: CGPoint(x: 20, y: 20), to: CGPoint(x: 20, y: 20)), "départ dans une case")
require(!SweepMath.crosses(sweepRect, from: CGPoint(x: 0, y: 0), to: CGPoint(x: 9, y: 9)), "pas de sélection par boîte englobante seule")
let trashParent = UUID(), trashChild = UUID(), unrelatedFolder = UUID()
let folderParents = [trashChild: trashParent]
require(FolderHierarchy.hasAncestor(trashChild, parent: { folderParents[$0] }, matches: { $0 == trashParent }), "enfant masqué par le dossier dans la corbeille")
require(!FolderHierarchy.hasAncestor(unrelatedFolder, parent: { folderParents[$0] }, matches: { $0 == trashParent }), "dossier voisin intact")
require(!FolderHierarchy.hasAncestor(trashChild, parent: { $0 }, matches: { $0 == unrelatedFolder }), "cycle de dossiers sans boucle infinie")

 // RG-83 — Index de layout : caractérisation de l'ancien parcours exhaustif.
for horizontal in [false, true] {
    for count in [0, 1, 10, 100, 500] {
        var origins: [CGPoint] = [], lengths: [CGFloat] = []
        var cursor: CGFloat = 0
        for i in 0..<count {
            let length = CGFloat(350 + (i % 7) * 83)
            origins.append(horizontal ? CGPoint(x: cursor, y: 0) : CGPoint(x: 0, y: cursor))
            lengths.append(length)
            cursor += length + 28
        }
        let index = PageLayoutIndex(origins: origins, lengths: lengths, horizontal: horizontal)
        let starts = origins.map { horizontal ? $0.x : $0.y }
        for value in stride(from: CGFloat(-100), through: cursor + 100, by: 137) {
            let expected = starts.indices.reversed().first { value >= starts[$0] - 14 } ?? 0
            require(index.page(at: value, gap: 28) == expected, "index page identique au parcours inversé")
            let upper = value + 950
            let exhaustive = starts.indices.filter { starts[$0] + lengths[$0] >= value && starts[$0] <= upper }
            require(Array(index.candidates(minimum: value, maximum: upper)) == exhaustive, "fenêtre indexée identique au parcours intégral")
        }
        for start in starts {
            require(index.page(at: start - 14, gap: 28) == (starts.indices.reversed().first { start - 14 >= starts[$0] - 14 } ?? 0), "milieu exact du gap")
        }
    }
}
let layoutIDs = (0..<500).map { _ in UUID() }
let indexedIDs = PageIDIndex(layoutIDs)
require(layoutIDs.enumerated().allSatisfy { indexedIDs[$0.element] == $0.offset }, "index UUID complet")
require(indexedIDs[UUID()] == nil, "UUID absent")
let reorderedIDs = Array(layoutIDs.reversed().dropFirst())
let reorderedIndex = PageIDIndex(reorderedIDs)
require(reorderedIDs.enumerated().allSatisfy { reorderedIndex[$0.element] == $0.offset }, "index reconstruit après réorganisation")
require(reorderedIndex[layoutIDs.last!] == nil, "page supprimée de l'index")
print("PASS: RG-83 indexed page layout and identities")

 // RG-83 — invalidation ciblée et prévention des boucles d'ancêtres.
let firstPage = UUID(), secondPage = UUID()
var thumbnailRevisions = PageThumbnailRevisions()
let firstBefore = thumbnailRevisions.key(for: firstPage)
let secondBefore = thumbnailRevisions.key(for: secondPage)
thumbnailRevisions.invalidate(firstPage)
require(thumbnailRevisions.key(for: firstPage) != firstBefore, "nouveau trait invalide sa page")
require(thumbnailRevisions.key(for: secondPage) == secondBefore, "page voisine non invalidée")
let firstEdited = thumbnailRevisions.key(for: firstPage)
thumbnailRevisions.invalidateAll()
require(thumbnailRevisions.key(for: firstPage) != firstEdited && thumbnailRevisions.key(for: secondPage) != secondBefore, "mutation complexe invalide toutes les pages")
let rootFolder = UUID(), childFolder = UUID(), cycleA = UUID(), cycleB = UUID()
let moveParents = [childFolder: rootFolder, cycleA: cycleB, cycleB: cycleA]
require(!FolderHierarchy.canMove(rootFolder, to: childFolder, parent: { moveParents[$0] }), "refus d'un descendant")
require(!FolderHierarchy.canMove(rootFolder, to: rootFolder, parent: { moveParents[$0] }), "refus de soi-même")
require(!FolderHierarchy.canMove(rootFolder, to: cycleA, parent: { moveParents[$0] }), "refus d'un cycle préexistant")
require(FolderHierarchy.canMove(childFolder, to: nil, parent: { moveParents[$0] }), "déplacement vers racine")
require(FolderHierarchy.canMove(childFolder, to: rootFolder, parent: { moveParents[$0] }), "parent valide")
print("PASS: RG-83 thumbnail revisions and cycle-safe folder move")

 // RG-84 — les politiques de persistance et la géométrie restent composables après séparation des sources.
var modularBatch = SaveBatch()
var modularRevisions = BackupRevisions()
let modularPage = UUID()
modularBatch.record(at: 100)
modularRevisions.markChanged(modularPage)
let capturedRevision = modularRevisions.dirty[modularPage]
modularBatch.record(at: 110)
modularRevisions.markChanged(modularPage)
require(modularBatch.delay(at: 110) == SaveBatch.maxDelay - 10, "RG-84 : délai initial conservé")
require(!modularRevisions.markSaved(modularPage, revision: capturedRevision), "RG-84 : un nouveau changement reste à sauvegarder")
require(modularRevisions.markSaved(modularPage, revision: modularRevisions.dirty[modularPage]), "RG-84 : génération courante confirmée")
modularBatch.markSaved()
require(!modularBatch.isDirty && modularRevisions.dirty.isEmpty, "RG-84 : fin du lot")
require(PagePullMath.progress(armed: true, overscroll: 60, forward: 80, cross: 10, threshold: 120) == 0.5, "RG-84 : géométrie de tirage conservée")
print("PASS: RG-84 independent quality modules")

 // RG-85 — composants autonomes : historique, géométrie et caches.
var autonomousHistory = UndoHistory(initial: 0, limit: 3)
for i in 1...5 { autonomousHistory.record(i) }
require(autonomousHistory.undoCount == 3 && autonomousHistory.current == 5, "RG-85 historique borné")
require(autonomousHistory.undo() == 4 && autonomousHistory.undo() == 3 && autonomousHistory.undo() == 2, "RG-85 ordre undo")
require(autonomousHistory.undo() == nil && autonomousHistory.current == 2, "RG-85 limite undo")
require(autonomousHistory.redo() == 3 && autonomousHistory.redo() == 4, "RG-85 ordre redo")
autonomousHistory.record(9)
require(!autonomousHistory.canRedo && autonomousHistory.undo() == 4, "RG-85 nouvelle branche efface redo")
autonomousHistory.reset(to: 20)
require(!autonomousHistory.canUndo && !autonomousHistory.canRedo && autonomousHistory.current == 20, "RG-85 reset")

let minNotebook = CGSize(width: 100, height: 150)
let verticalNotebook = NotebookLayoutGeometry(widths: [100, 200], heights: [150, 300],
                                              horizontal: false, gap: 28, minimumSize: minNotebook)
require(verticalNotebook.frame(0) == CGRect(x: 50, y: 0, width: 100, height: 150), "RG-85 centrage vertical")
require(verticalNotebook.frame(1) == CGRect(x: 0, y: 178, width: 200, height: 300), "RG-85 origine verticale")
require(verticalNotebook.totalSize == CGSize(width: 200, height: 478), "RG-85 taille verticale")
require(verticalNotebook.page(at: CGPoint(x: 0, y: 164)) == 1, "RG-85 milieu du gap")
let horizontalNotebook = NotebookLayoutGeometry(widths: [100, 200], heights: [150, 300],
                                                horizontal: true, gap: 28, minimumSize: minNotebook)
require(horizontalNotebook.frame(1) == CGRect(x: 128, y: 0, width: 200, height: 300), "RG-85 origine horizontale")
require(horizontalNotebook.totalSize == CGSize(width: 328, height: 300), "RG-85 taille horizontale")
require(Array(horizontalNotebook.candidates(in: CGRect(x: 140, y: 0, width: 10, height: 50))) == [1], "RG-85 visibilité")
require(!horizontalNotebook.matches(widths: [100, 200], heights: [150, 301], horizontal: true), "RG-85 changement de taille")
require(horizontalNotebook.frame(9) == nil, "RG-85 cadre absent")
let viewport = CGSize(width: 120, height: 200)
let viewOffset = CGPoint(x: 0, y: 60)
let viewportCenter = PageLayoutIndex.viewportCenter(offset: viewOffset, viewport: viewport, occludedTop: 40, zoom: 0.5)
require(viewportCenter == CGPoint(x: 120, y: 360), "RG-122 centre sous la barre fixe et zoom")
require(PageLayoutIndex.viewportCenter(offset: viewOffset, viewport: viewport, occludedTop: -10, zoom: 1).y == 160, "RG-122 barre hors écran")
require(PageLayoutIndex.viewportCenter(offset: viewOffset, viewport: viewport, occludedTop: 400, zoom: 1).y == 260, "RG-122 borne hauteur")

let mediaPageA = UUID(), mediaPageB = UUID()
var mediaResources = PageResourceCache<Int>()
var mediaLoads = 0
func nextMedia() -> Int? { mediaLoads += 1; return mediaLoads }
require(mediaResources.value(page: mediaPageA, version: 1, key: "image", load: nextMedia) == 1, "RG-85 chargement initial")
require(mediaResources.value(page: mediaPageA, version: 1, key: "image", load: nextMedia) == 1 && mediaLoads == 1, "RG-85 cache hit")
require(mediaResources.value(page: mediaPageB, version: 1, key: "image", load: nextMedia) == 2, "RG-85 pages indépendantes")
require(mediaResources.value(page: mediaPageA, version: 2, key: "image", load: nextMedia) == 3, "RG-85 nouvelle génération")
mediaResources.release(mediaPageA)
require(mediaResources.value(page: mediaPageB, version: 1, key: "image", load: nextMedia) == 2 && mediaLoads == 3, "RG-85 libération locale")
require(mediaResources.value(page: mediaPageA, version: 2, key: "absent", load: { nil }) == nil, "RG-85 absence non cachée")
require(mediaResources.value(page: mediaPageA, version: 2, key: "absent", load: nextMedia) == 4, "RG-85 retry média")
var mediaPreviews = PagePreviewCache<Int>(limit: 1)
mediaPreviews.store(1, page: mediaPageA, key: "v1")
require(mediaPreviews.value(page: mediaPageA, key: "v2") == nil, "RG-85 miniature obsolète")
mediaPreviews.store(2, page: mediaPageB, key: "v1")
require(mediaPreviews.count == 1 && mediaPreviews.value(page: mediaPageA, key: "v1") == nil, "RG-85 miniature bornée")
print("PASS: RG-85 independent history, layout and media caches")
mediaResources.retainPages([mediaPageB])
require(mediaResources.value(page: mediaPageB, version: 1, key: "image", load: nextMedia) == 2, "RG-115 média conservé")
require(mediaResources.value(page: mediaPageA, version: 2, key: "absent", load: nextMedia) == 5, "RG-115 média supprimé libéré")
mediaPreviews.retainPages([mediaPageA])
require(mediaPreviews.count == 0, "RG-115 miniature supprimée libérée")
print("PASS: RG-115 cache pruning")

 // RG-85 — écritures de préférences idempotentes, isolées du domaine réel.
let preferenceSuite = "Sidenotes.RG85." + UUID().uuidString
if let isolatedPreferences = UserDefaults(suiteName: preferenceSuite) {
    defer { isolatedPreferences.removePersistentDomain(forName: preferenceSuite) }
    require(PreferenceWriter.setIfChanged(1, key: "width", in: isolatedPreferences), "RG-85 première écriture")
    require(!PreferenceWriter.setIfChanged(1, key: "width", in: isolatedPreferences), "RG-85 valeur identique ignorée")
    require(PreferenceWriter.setIfChanged(["pen": [1.0, 2.0]], key: "presets", in: isolatedPreferences), "RG-85 dictionnaire")
    require(!PreferenceWriter.setIfChanged(["pen": [1.0, 2.0]], key: "presets", in: isolatedPreferences), "RG-85 dictionnaire identique ignoré")
    require(PreferenceWriter.setIfChanged(2, key: "width", in: isolatedPreferences), "RG-85 valeur modifiée")
    require(isolatedPreferences.dictionary(forKey: "presets") != nil, "RG-85 autre clé préservée")
    require(PreferenceWriter.setIfChanged(nil, key: "width", in: isolatedPreferences), "RG-85 suppression optionnelle")
    require(!PreferenceWriter.setIfChanged(nil, key: "width", in: isolatedPreferences), "RG-85 suppression idempotente")
} else {
    require(false, "RG-85 suite de préférences indisponible")
}
print("PASS: RG-85 idempotent preference writes")

 // RG-89 — historique réellement différentiel ; le nombre d'entrées
 // retenues dépend des clés modifiées, pas du nombre de pages du carnet.
let deltaBefore = Dictionary(uniqueKeysWithValues: (0..<500).map { ($0, $0) })
var deltaAfter = deltaBefore
deltaAfter[42] = 900
deltaAfter[43] = nil
deltaAfter[500] = 100
let sparseDelta = DictionaryDelta(before: deltaBefore, after: deltaAfter)
require(sparseDelta.count == 3, "RG-89 trois entrées modifiées sur 500")
var deltaRoundTrip = deltaBefore
sparseDelta.apply(to: &deltaRoundTrip, forward: true)
require(deltaRoundTrip == deltaAfter, "RG-89 delta avant")
sparseDelta.apply(to: &deltaRoundTrip, forward: false)
require(deltaRoundTrip == deltaBefore, "RG-89 delta inverse, suppression et ajout")
var sparseHistory = UndoHistory(initial: deltaBefore, limit: 3, makeStep: { before, after in
    let patch = DictionaryDelta(before: before, after: after)
    return .init(undo: { patch.apply(to: &$0, forward: false) },
                 redo: { patch.apply(to: &$0, forward: true) })
})
sparseHistory.record(deltaAfter)
require(sparseHistory.undo() == deltaBefore, "RG-89 undo différentiel")
require(sparseHistory.redo() == deltaAfter, "RG-89 redo différentiel")
_ = sparseHistory.undo()
var branched = deltaBefore
branched[0] = -1
sparseHistory.record(branched)
require(!sparseHistory.canRedo && sparseHistory.undo() == deltaBefore, "RG-89 branche historique")
for i in 1...5 { var next = deltaBefore; next[0] = -i; sparseHistory.record(next) }
require(sparseHistory.undoCount == 3, "RG-89 historique différentiel borné")
print("PASS: RG-89 sparse reversible history (500 pages)")

// RG-94 : journal exact des UUID et confirmation générationnelle.
func pageMutationJournalChecks() {
    var journal = PageMutationJournal()
    let a = UUID(), b = UUID()
    let initial = journal.capture()
    require(initial.pages == nil, "RG-94 : état initial à réconcilier")
    require(journal.confirm(initial), "RG-94 : référence confirmée")
    journal.mark(a); journal.mark(a)
    let first = journal.capture()
    require(first.pages == [a], "RG-94 : une seule page sale")
    journal.mark(b)
    require(!journal.confirm(first), "RG-94 : une ancienne confirmation ne perd pas une mutation")
    let next = journal.capture()
    require(next.pages == [a, b], "RG-94 : mutations conservées")
    require(journal.confirm(next) && journal.capture().pages == [], "RG-94 : lot confirmé")
    journal.invalidate()
    require(journal.capture().pages == nil, "RG-94 : repli structurel")
}
pageMutationJournalChecks()

// RG-97 : conserver exactement l'ancienne politique d'ordre, même avec pages distantes non téléchargées.
func scopedPageOrderChecks() {
    let ids = (0..<500).map { _ in UUID() }
    let base = ids
    require(PageOrderReconciliation.preservingMissing(ours: ids, base: base, deleted: []) == ids, "RG-97 : ordre intact")
    let ours = [ids[4], ids[0], ids[2]]
    let deleted: Set<UUID> = [ids[3]]
    let prefix = Array(ids.prefix(6))
    let actual = PageOrderReconciliation.preservingMissing(ours: ours, base: prefix, deleted: deleted)
    require(actual == [ids[4], ids[5], ids[0], ids[1], ids[2]], "RG-97 : insertion des pages distantes au bon endroit")
}
scopedPageOrderChecks()

// RG-101 : délai de rétention local et éviction cloud strictement conditionnée.
func revisionRetentionChecks() {
    let now = Date(timeIntervalSince1970: 10_000_000)
    let old = now.addingTimeInterval(-31 * 86_400)
    let recent = now.addingTimeInterval(-29 * 86_400)
    require(!RevisionRetentionPolicy.removableLocal(modified: old, firstUnreferenced: nil, now: now), "RG-101 : première observation conserve")
    require(!RevisionRetentionPolicy.removableLocal(modified: old, firstUnreferenced: recent, now: now), "RG-101 : délai d'orphelin")
    require(!RevisionRetentionPolicy.removableLocal(modified: recent, firstUnreferenced: old, now: now), "RG-101 : réutilisation récente")
    require(RevisionRetentionPolicy.removableLocal(modified: old, firstUnreferenced: old, now: now), "RG-101 : ancienne révision locale non référencée")
    require(!RevisionRetentionPolicy.evictableCloud(uploaded: false, uploading: false, conflict: false, current: true), "RG-101 : upload non confirmé")
    require(!RevisionRetentionPolicy.evictableCloud(uploaded: true, uploading: true, conflict: false, current: true), "RG-101 : upload actif")
    require(!RevisionRetentionPolicy.evictableCloud(uploaded: true, uploading: false, conflict: true, current: true), "RG-101 : conflit")
    require(!RevisionRetentionPolicy.evictableCloud(uploaded: true, uploading: false, conflict: false, current: false), "RG-101 : cache non courant")
    require(RevisionRetentionPolicy.evictableCloud(uploaded: true, uploading: false, conflict: false, current: true), "RG-101 : éviction réversible")
}
revisionRetentionChecks()

// RG-151 : interface sobre (plan Metal économe, M-H) — lueurs précalculées et animations bornées.
func interfaceEnergyChecks() {
    // Disque flouté : pic au centre = 1 - e^{-R²/2σ²}, décroissance monotone, invisible à 3σ.
    let r = 160.0, s = 90.0
    let center = GlowProfile.intensity(at: 0, radius: r, sigma: s)
    require(abs(center - (1 - exp(-r * r / (2 * s * s)))) < 0.01, "RG-151 : pic exact de la lueur")
    let stops = GlowProfile.stops(radius: r, sigma: s)
    require(stops.count == 24 && stops.first?.location == 0 && stops.last?.location == 1, "RG-151 : bornes du dégradé")
    require(zip(stops, stops.dropFirst()).allSatisfy { $0.intensity >= $1.intensity - 1e-9 }, "RG-151 : décroissance monotone")
    require(stops.last?.intensity == 0 && GlowProfile.intensity(at: r + 3 * s, radius: r, sigma: s) < 0.01,
            "RG-151 : étendue à 3 écarts types")
    // À la distance du bord du disque d'origine, la moitié de la lumière environ (bord flou symétrique).
    let edge = GlowProfile.intensity(at: r, radius: r, sigma: s)
    require(edge > 0.3 && edge < 0.5, "RG-151 : demi-intensité au bord du disque")
    require(GlowProfile.intensity(at: 10, radius: 100, sigma: 0) == 1 && GlowProfile.intensity(at: 101, radius: 100, sigma: 0) == 0,
            "RG-151 : sans flou, disque net")
    require(GlowProfile.extent(radius: 150, sigma: 90) == 420, "RG-151 : étendue de la petite lueur")
    // Politique : mode sobre et animations d'ambiance.
    require(InterfaceEnergyPolicy.sober(metalEngine: true, lowPower: false, thermalSerious: false), "RG-151 : Metal sobre")
    require(InterfaceEnergyPolicy.sober(metalEngine: false, lowPower: true, thermalSerious: false), "RG-151 : économie d'énergie sobre")
    require(!InterfaceEnergyPolicy.sober(metalEngine: false, lowPower: false, thermalSerious: false), "RG-151 : Normal inchangé")
    require(InterfaceEnergyPolicy.waitingPulseRepeats(sober: true) == 3 && InterfaceEnergyPolicy.waitingPulseRepeats(sober: false) == nil,
            "RG-151 : pulsation finie seulement en mode sobre")
    require(InterfaceEnergyPolicy.ambientAnimationAllowed(active: true, reduceMotion: false, lowPower: false, gestureActive: false),
            "RG-151 : clignement au repos actif")
    for (active, reduce, low, gesture) in [(false, false, false, false), (true, true, false, false),
                                           (true, false, true, false), (true, false, false, true)] {
        require(!InterfaceEnergyPolicy.ambientAnimationAllowed(active: active, reduceMotion: reduce, lowPower: low, gestureActive: gesture),
                "RG-151 : aucune animation d'ambiance hors conditions")
    }
    print("PASS: RG-151 sober interface glows and bounded ambient animations")
}
interfaceEnergyChecks()

// MARK: RG-152 — Moteur de prise automatique : scénarios simulés de cours.
// Empreintes synthétiques au format du flux (luma 96×64, chroma, détails 192×128),
// prof/passants, bandes de rafraîchissement mobiles, écran noir. Le masque
// personne n'est calculé que lorsque la vue diffère de la dernière prise ou
// pendant la recherche d'une meilleure vue (même règle que le pipeline caméra).
struct CourseSimRNG {
    var state: UInt64
    mutating func next() -> UInt64 { state = state &* 6364136223846793005 &+ 1442695040888963407; return state >> 33 }
    mutating func unit() -> Double { Double(next() % 1_000_000) / 1_000_000 }
}

struct CourseSimSlide {
    let id: Int
    let detail: [UInt8]   // 192 × 128
    let cb: [UInt8], cr: [UInt8]
    static let dw = SlideChange.width * 2, dh = SlideChange.height * 2

    /// Même thème (bandeau de titre), contenu propre à `id` ; `lines` lignes de texte.
    static func make(id: Int, lines: Int, extraLine: Bool = false, blank: UInt8? = nil) -> CourseSimSlide {
        var detail = [UInt8](repeating: blank ?? 228, count: dw * dh)
        var cb = [UInt8](repeating: 128, count: SlideChange.count), cr = cb
        if blank == nil {
            for y in 0..<14 { for x in 0..<dw { detail[y * dw + x] = 92 } }
            for y in 0..<7 { for x in 0..<SlideChange.width { cb[y * SlideChange.width + x] = 150; cr[y * SlideChange.width + x] = 112 } }
            var rng = CourseSimRNG(state: UInt64(id) &* 7919 &+ 17)
            let count = lines + (extraLine ? 1 : 0)
            for k in 0..<count {
                let y0 = 28 + k * 13
                guard y0 + 6 < dh else { break }
                var line = CourseSimRNG(state: UInt64(k) &* 104729 &+ (extraLine && k == count - 1 ? 999 : UInt64(id) &* 31))
                let length = 50 + Int(line.next() % 120)
                for x in 12..<min(dw - 8, 12 + length) {
                    let letter = (x / 3 + Int(line.next() % 2)) % 3 != 0
                    guard letter else { continue }
                    for y in y0..<(y0 + 6) { detail[y * dw + x] = 40 + UInt8(rng.next() % 12) }
                }
            }
        }
        return CourseSimSlide(id: id, detail: detail, cb: cb, cr: cr)
    }
}

struct CourseSimPerson {
    var x: Double          // centre, en cellules (0...96)
    var width: Double = 12
    var height: Double = 34 // depuis le bas de la diapo, en cellules (0...64)
    func covers(_ cx: Double, _ cy: Double) -> Bool {
        let top = Double(SlideChange.height) - height
        if cy >= top + 6 { return abs(cx - x) <= width / 2 }
        let hx = cx - x, hy = cy - (top + 3)
        return hx * hx + hy * hy <= 16
    }
}

/// RG-181 : partie de la personne que la silhouette n'a pas couverte (bras, tête, épaule) ou
/// ombre portée : assombrit la diapo sans être dans le masque personne.
struct CourseSimShadow {
    var x: Double, y: Double, width: Double, height: Double
    var factor: Double = 0.5
    func covers(_ cx: Double, _ cy: Double) -> Bool { abs(cx - x) <= width / 2 && abs(cy - y) <= height / 2 }
}

struct CourseSimScene {
    var slide: CourseSimSlide
    var person: CourseSimPerson? = nil
    var shadow: CourseSimShadow? = nil
    var bandAmplitude: Double = 0
    var photoStripes = 0
}

/// Rendu d'une observation : gain d'exposition, bruit, bandes mobiles, personne.
/// La base (diapo + personne, masque) est mise en cache ; le bruit vient d'une table
/// pré-tirée décalée à chaque image (contrôles rapides même sans optimisation).
struct CourseSimRenderer {
    private struct Base { let detail: [UInt8]; let mask: [UInt8]; let cb: [UInt8]; let cr: [UInt8] }
    private var bases: [String: Base] = [:]
    private let noise: [Int]
    private static let pixels = CourseSimSlide.dw * CourseSimSlide.dh

    init(seed: UInt64) {
        var r = CourseSimRNG(state: seed &+ 99)
        noise = (0..<(Self.pixels + 4096)).map { _ in Int(r.next() % 7) - 3 }
    }

    private mutating func base(_ scene: CourseSimScene) -> Base {
        let key = "\(scene.slide.id)|" + (scene.person.map { "\($0.x)|\($0.width)|\($0.height)" } ?? "-") +
            (scene.shadow.map { "|\($0.x)|\($0.y)|\($0.width)|\($0.height)|\($0.factor)" } ?? "")
        if let cached = bases[key] { return cached }
        let w = SlideChange.width, h = SlideChange.height, dw = CourseSimSlide.dw, dh = CourseSimSlide.dh
        var detail = scene.slide.detail, cb = scene.slide.cb, cr = scene.slide.cr
        var mask = [UInt8](repeating: 0, count: w * h)
        if let shadow = scene.shadow {
            for y in 0..<dh { for x in 0..<dw where shadow.covers(Double(x) / 2, Double(y) / 2) {
                detail[y * dw + x] = UInt8(Double(detail[y * dw + x]) * shadow.factor)
            } }
        }
        if let person = scene.person {
            for y in 0..<dh { for x in 0..<dw where person.covers(Double(x) / 2, Double(y) / 2) {
                detail[y * dw + x] = UInt8(70 + ((x / 3 + y / 4) % 3) * 8)
            } }
            for y in 0..<h { for x in 0..<w where person.covers(Double(x) + 0.5, Double(y) + 0.5) {
                cb[y * w + x] = 118; cr[y * w + x] = 150
                for yy in max(0, y - 1)...min(h - 1, y + 1) { for xx in max(0, x - 1)...min(w - 1, x + 1) { mask[yy * w + xx] = 1 } }
            } }
        }
        let value = Base(detail: detail, mask: mask, cb: cb, cr: cr)
        bases[key] = value
        return value
    }

    mutating func render(_ scene: CourseSimScene, rng: inout CourseSimRNG) -> (signature: [UInt8], mask: [UInt8]) {
        let w = SlideChange.width, h = SlideChange.height, dw = CourseSimSlide.dw, dh = CourseSimSlide.dh
        let source = base(scene)
        let gain = 0.94 + rng.unit() * 0.1
        let phase = rng.unit()
        let offset = Int(rng.next() % 4096)
        // Le raster 192 × 128 est déjà dans l'ordre des détails de l'empreinte.
        var detail = [UInt8](repeating: 0, count: Self.pixels)
        for y in 0..<dh {
            let band = scene.bandAmplitude * sin(2 * Double.pi * (Double(y) / 18 + phase))
            let row = y * dw
            for x in 0..<dw {
                let value = Double(source.detail[row + x]) * gain + band + Double(noise[offset + row + x])
                detail[row + x] = UInt8(max(0, min(255, value.rounded())))
            }
        }
        var luma = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h { for x in 0..<w {
            let i = y * 2 * dw + x * 2
            luma[y * w + x] = UInt8((Int(detail[i]) + Int(detail[i + 1]) + Int(detail[i + dw]) + Int(detail[i + dw + 1])) / 4)
        } }
        return (luma + source.cb + source.cr + detail, source.mask)
    }
}

struct CourseSimResult {
    var delivered: [(slide: Int, usable: Bool)] = []
    var photos: [Int: Int] = [:]
    var segmentations = 0
    var observations = 0
    var totalPhotos: Int { photos.values.reduce(0, +) }
    func deliveredSlides() -> [Int] { delivered.map(\.slide) }
}

/// `timeline(t)` décrit la scène ; `segmentation` false simule l'absence de masque Vision.
func runCourseSimulation(duration: Double, segmentation: Bool = true, seed: UInt64 = 1, threshold: Double = 1,
                         timeline: (Double) -> CourseSimScene) -> CourseSimResult {
    var engine = SlideCaptureEngine()
    engine.threshold = threshold
    var rng = CourseSimRNG(state: seed)
    var renderer = CourseSimRenderer(seed: seed)
    var result = CourseSimResult()
    var draft: (slide: Int, metrics: CoursePhotoMetrics)?
    var recentUsable = Set<Int>()
    var busyUntil = -1.0
    var t = 0.0
    func metrics(_ scene: CourseSimScene) -> CoursePhotoMetrics {
        var covered = 0
        if let person = scene.person {
            for y in 0..<SlideChange.height { for x in 0..<SlideChange.width
                where person.covers(Double(x) + 0.5, Double(y) + 0.5) { covered += 1 } }
        }
        return CoursePhotoMetrics(obscured: Double(covered) / Double(SlideChange.count), sharpness: 30,
                                  stripes: scene.photoStripes, contrast: 120, sourceWidth: 1400, hasCrop: true, hasMask: true)
    }
    func deliver(_ slide: Int, _ m: CoursePhotoMetrics) {
        // Déduplication longue durée (preuve positive) des clichés exploitables.
        if m.usable && recentUsable.contains(slide) { return }
        if m.usable { recentUsable.insert(slide) }
        result.delivered.append((slide, m.usable))
    }
    while t <= duration {
        let scene = timeline(t)
        if t >= busyUntil {
            result.observations += 1
            let rendered = renderer.render(scene, rng: &rng)
            // Même règle que le pipeline : masque seulement si la vue diffère ou pendant la recherche.
            var occlusion: [UInt8]? = nil
            if segmentation, engine.seeking ||
                (engine.referenceSignature.map { SlideVisibility.mayHideSomeone($0, rendered.signature, threshold: min(1, threshold)) } ?? !SlideVisibility.isBlank(rendered.signature)) {
                occlusion = rendered.mask
                result.segmentations += 1
            }
            if let trigger = engine.observe(.init(time: t, signature: rendered.signature, occlusion: occlusion, ready: true)) {
                engine.captureBegan(trigger, signature: rendered.signature, occlusion: occlusion, time: t)
                let photoScene = timeline(t + 0.4)
                var m = metrics(photoScene)
                if trigger == .retry && engine.inFlight { m = CoursePhotoMetrics(obscured: m.obscured, sharpness: m.sharpness,
                    stripes: max(0, m.stripes - 1), contrast: m.contrast, sourceWidth: m.sourceWidth, hasCrop: true, hasMask: true) }
                let slide = photoScene.slide.id
                result.photos[slide, default: 0] += 1
                if let current = draft {
                    if current.slide == slide {
                        if m.improves(current.metrics) { draft = (slide, m) }
                    } else {
                        deliver(current.slide, current.metrics)
                        draft = (slide, m)
                    }
                } else { draft = (slide, m) }
                if let current = draft, current.metrics.usable { deliver(current.slide, current.metrics); draft = nil }
                engine.captureEnded(success: true)
                engine.updateFallback(draft.map { .init(obscured: $0.metrics.obscured, stripes: $0.metrics.stripes, usable: $0.metrics.usable) })
                busyUntil = t + 1.0
            }
        }
        t += engine.analysisInterval(constrained: false)
    }
    if let current = draft { deliver(current.slide, current.metrics) }
    return result
}

func slideCaptureEngineChecks() {
    let a = CourseSimSlide.make(id: 1, lines: 5), b = CourseSimSlide.make(id: 2, lines: 6)
    let c = CourseSimSlide.make(id: 3, lines: 4), black = CourseSimSlide.make(id: 99, lines: 0, blank: 8)
    let extended = CourseSimSlide.make(id: 1, lines: 5, extraLine: true)
    let aPlus = CourseSimSlide(id: 11, detail: extended.detail, cb: extended.cb, cr: extended.cr) // même diapo + une ligne
    var rng = CourseSimRNG(state: 42)
    var renderer = CourseSimRenderer(seed: 42)
    func courseSimSignature(_ scene: CourseSimScene, rng: inout CourseSimRNG) -> (signature: [UInt8], mask: [UInt8]) {
        renderer.render(scene, rng: &rng)
    }

    // Comparaisons limitées aux cellules visibles.
    let cleanA = courseSimSignature(.init(slide: a), rng: &rng).signature
    let profA = courseSimSignature(.init(slide: a, person: .init(x: 20)), rng: &rng)
    require(SlideChange.differs(cleanA, profA.signature), "RG-152 : sans masque, le prof ressemble à un changement")
    require(SlideVisibility.compare(cleanA, maskA: nil, profA.signature, maskB: profA.mask) == .same,
            "RG-152 : prof devant la même diapo = même diapo")
    let profB = courseSimSignature(.init(slide: b, person: .init(x: 20)), rng: &rng)
    require(SlideVisibility.compare(cleanA, maskA: nil, profB.signature, maskB: profB.mask) == .different,
            "RG-152 : nouvelle diapo malgré le prof devant")
    let huge = courseSimSignature(.init(slide: b, person: .init(x: 48, width: 80, height: 62)), rng: &rng)
    require(SlideVisibility.compare(cleanA, maskA: nil, huge.signature, maskB: huge.mask) == .unknown,
            "RG-152 : diapo presque entièrement masquée : pas de décision")
    let bandedA = courseSimSignature(.init(slide: a, bandAmplitude: 28), rng: &rng).signature
    require(SlideVisibility.compare(cleanA, maskA: nil, bandedA, maskB: nil) == .same, "RG-152 : bandes de rafraîchissement compensées")
    let plusA = courseSimSignature(.init(slide: aPlus), rng: &rng).signature
    require(SlideVisibility.compare(cleanA, maskA: nil, plusA, maskB: nil) == .different, "RG-152 : une ligne ajoutée est détectée")
    require(SlideVisibility.isBlank(courseSimSignature(.init(slide: black), rng: &rng).signature), "RG-152 : écran noir vide")
    require(!SlideVisibility.isBlank(cleanA), "RG-152 : diapo avec texte non vide")

    var dot = [UInt8](repeating: 0, count: SlideChange.count); dot[10 * SlideChange.width + 10] = 7
    let grown = SlideVisibility.dilated(dot, radius: 2)
    require(grown.reduce(0) { $0 + Int($1) } == 25 && grown[8 * SlideChange.width + 8] == 1 && grown[7 * SlideChange.width + 10] == 0 &&
            SlideVisibility.dilated([UInt8](repeating: 0, count: SlideChange.count), radius: 2).allSatisfy { $0 == 0 } &&
            SlideVisibility.dilated(dot, radius: 0)[10 * SlideChange.width + 10] == 1, "RG-152 : marge du masque personne")
    var edgeDot = [UInt8](repeating: 0, count: SlideChange.count); edgeDot[0] = 1
    require(SlideVisibility.dilated(edgeDot, radius: 2).reduce(0) { $0 + Int($1) } == 9, "RG-152 : marge bornée aux bords")

    // Observation non prête : prépare la confirmation sans photo ; la première prête déclenche.
    var warm = SlideCaptureEngine()
    let s1 = courseSimSignature(.init(slide: a), rng: &rng).signature, s2 = courseSimSignature(.init(slide: a), rng: &rng).signature
    require(warm.observe(.init(time: 0, signature: s1, occlusion: nil, ready: false)) == nil &&
            warm.observe(.init(time: 1, signature: s2, occlusion: nil, ready: false)) == nil && warm.confirming,
            "RG-152 : jamais de photo avant stabilité")
    require(warm.observe(.init(time: 2, signature: s1, occlusion: nil, ready: true)) == .firstSlide, "RG-152 : première diapo dès la stabilité")
    warm.captureBegan(.firstSlide, signature: s1, occlusion: nil, time: 2)
    require(warm.inFlight && warm.observe(.init(time: 3, signature: cleanA, occlusion: nil, ready: true)) == nil, "RG-152 : une seule prise en vol")
    warm.captureEnded(success: false)
    require(!warm.hasReference, "RG-152 : échec de prise : rien n'est marqué comme pris")
    let black0 = courseSimSignature(.init(slide: black), rng: &rng).signature
    require(warm.observe(.init(time: 4, signature: black0, occlusion: nil, ready: true)) == nil &&
            warm.observe(.init(time: 5, signature: black0, occlusion: nil, ready: true)) == nil, "RG-152 : écran noir jamais pris")

    // 1. Diapos successives, bruit et exposition variables : une photo exploitable par diapo.
    for seed in UInt64(1)...UInt64(2) {
        let clean = runCourseSimulation(duration: 70, seed: seed) { t in .init(slide: t < 20 ? a : t < 40 ? b : c) }
        require(clean.deliveredSlides() == [1, 2, 3] && clean.delivered.allSatisfy(\.usable) && clean.totalPhotos == 3,
                "RG-152 : trois diapos, trois photos (tirage \(seed) : \(clean.deliveredSlides()), \(clean.totalPhotos))")
        require(clean.segmentations <= 10, "RG-152 : masque personne seulement autour des transitions (\(clean.segmentations))")
    }

    // 2. Le prof fait des allers-retours devant une diapo déjà prise : aucune photo parasite.
    let walking = runCourseSimulation(duration: 60) { t in
        guard t >= 10 else { return .init(slide: a) }
        let phase = (t - 10).truncatingRemainder(dividingBy: 24) / 24
        return .init(slide: a, person: .init(x: ((6 + 84 * (phase < 0.5 ? phase * 2 : 2 - phase * 2)) * 2).rounded() / 2))
    }
    require(walking.deliveredSlides() == [1] && walking.totalPhotos == 1, "RG-152 : passages devant la diapo ignorés (\(walking.totalPhotos))")

    // 3. Le prof reste immobile devant une diapo déjà prise, puis part.
    let standing = runCourseSimulation(duration: 50) { t in .init(slide: a, person: t >= 10 && t < 35 ? .init(x: 22) : nil) }
    require(standing.deliveredSlides() == [1] && standing.totalPhotos == 1, "RG-152 : prof immobile = aucune photo (\(standing.totalPhotos))")

    // 4. Nouvelle diapo pendant que le prof est devant : secours immédiat, remplacé dès qu'il part.
    let hidden = runCourseSimulation(duration: 70) { t in
        t < 15 ? .init(slide: a) : .init(slide: b, person: t < 40 ? .init(x: 24) : nil)
    }
    require(hidden.deliveredSlides() == [1, 2] && hidden.delivered.last?.usable == true,
            "RG-152 : secours masqué remplacé par la vue dégagée (\(hidden.delivered))")
    require((hidden.photos[2] ?? 0) <= 3, "RG-152 : peu de photos pour obtenir la vue dégagée (\(hidden.photos[2] ?? 0))")

    // 4 bis. Le prof est déjà devant la toute première diapo, puis s'écarte.
    let firstHidden = runCourseSimulation(duration: 50) { t in .init(slide: a, person: t < 20 ? .init(x: 30) : nil) }
    require(firstHidden.deliveredSlides() == [1] && firstHidden.delivered[0].usable && firstHidden.totalPhotos <= 3,
            "RG-152 : première diapo masquée puis dégagée (\(firstHidden.delivered), \(firstHidden.totalPhotos))")

    // 5. Le prof ne part jamais : le secours est livré au changement suivant, sans rafale.
    let never = runCourseSimulation(duration: 80) { t in
        t < 15 ? .init(slide: a) : t < 65 ? .init(slide: b, person: .init(x: 24)) : .init(slide: c)
    }
    require(never.deliveredSlides() == [1, 2, 3] && never.delivered[1].usable == false && never.delivered[2].usable,
            "RG-152 : secours livré quand la diapo change (\(never.delivered))")
    require((never.photos[2] ?? 0) == 1, "RG-152 : aucune rafale tant que la vue ne s'améliore pas (\(never.photos[2] ?? 0))")

    // 6. Budget des meilleures vues : vue en direct plus dégagée que le secours, photos jamais meilleures.
    var budget = SlideCaptureEngine()
    var leftHidden = [UInt8](repeating: 0, count: SlideChange.count)
    for y in 0..<SlideChange.height { for x in 0..<10 { leftHidden[y * SlideChange.width + x] = 1 } }   // ~10 %
    var sliver = [UInt8](repeating: 0, count: SlideChange.count)
    for y in 0..<SlideChange.height { for x in 0..<3 { sliver[y * SlideChange.width + x] = 1 } }        // ~3 %
    let base = courseSimSignature(.init(slide: a), rng: &rng).signature
    _ = budget.observe(.init(time: 0, signature: base, occlusion: leftHidden, ready: true))
    require(budget.observe(.init(time: 1, signature: base, occlusion: leftHidden, ready: true)) == .firstSlide, "RG-152 : première diapo")
    budget.captureBegan(.firstSlide, signature: base, occlusion: leftHidden, time: 1)
    budget.captureEnded(success: true)
    budget.updateFallback(.init(obscured: 0.11, stripes: 0, usable: false))
    require(budget.seeking && budget.analysisInterval(constrained: false) == 0.5 && budget.analysisInterval(constrained: true) == 1,
            "RG-152 : recherche à 2 Hz, 1 Hz sous contrainte")
    var shots: [Double] = []
    var clock = 1.0
    while clock < 400 {
        clock += 0.5
        // Masque non mesuré : jamais de tentative.
        if Int(clock * 2) % 7 == 0 {
            require(budget.observe(.init(time: clock, signature: base, occlusion: nil, ready: true)) == nil, "RG-152 : sans masque, attendre")
            continue
        }
        if let trigger = budget.observe(.init(time: clock, signature: base, occlusion: sliver, ready: true)) {
            require(trigger == .betterView, "RG-152 : meilleure vue")
            shots.append(clock)
            budget.captureBegan(trigger, signature: base, occlusion: sliver, time: clock)
            budget.captureEnded(success: true)
            budget.updateFallback(.init(obscured: 0.11, stripes: 0, usable: false)) // la photo n'était pas meilleure
        }
    }
    let gaps = zip(shots.dropFirst(), shots).map { $0 - $1 }
    require(shots.count == SlideCaptureEngine.maxBetterViewAttempts, "RG-152 : budget de tentatives (\(shots.count))")
    require(zip(gaps, Array(SlideCaptureEngine.betterViewBackoff.dropFirst()) + [48, 48]).allSatisfy { $0 >= $1 - 0.01 }, "RG-152 : délais croissants (\(gaps))")
    // Après le budget : seulement une vue entièrement dégagée, au plus une par minute.
    var late = 0
    clock = 400
    while clock < 600 {
        clock += 0.5
        if let trigger = budget.observe(.init(time: clock, signature: base, occlusion: [UInt8](repeating: 0, count: SlideChange.count), ready: true)) {
            late += 1
            budget.captureBegan(trigger, signature: base, occlusion: [UInt8](repeating: 0, count: SlideChange.count), time: clock)
            budget.captureEnded(success: true)
            budget.updateFallback(.init(obscured: 0.11, stripes: 0, usable: false))
        }
    }
    require(late >= 2 && late <= 4, "RG-152 : vue dégagée au plus une fois par minute (\(late))")
    budget.updateFallback(.init(obscured: 0, stripes: 0, usable: true))
    require(!budget.seeking && budget.observe(.init(time: 700, signature: base, occlusion: nil, ready: true)) == nil, "RG-152 : secours exploitable : recherche finie")

    // 7. Fortes bandes mobiles sur une diapo stable, plusieurs tirages : aucune nouvelle photo.
    for seed in UInt64(1)...UInt64(3) {
        let bands = runCourseSimulation(duration: 40, seed: seed) { _ in .init(slide: a, bandAmplitude: 40) }
        require(bands.deliveredSlides() == [1] && bands.totalPhotos == 1, "RG-152 : bandes mobiles ignorées (tirage \(seed) : \(bands.totalPhotos))")
    }
    // Détails fins : le décalage ligne par ligne d'une bande est retiré, un mot effacé reste visible.
    var eraseWord = a.detail
    for x in 120..<130 where (x / 3) % 3 != 0 { for y in 67..<73 { eraseWord[y * CourseSimSlide.dw + x] = 228 } }
    let word = CourseSimSlide(id: 12, detail: eraseWord, cb: a.cb, cr: a.cr)
    var bandFalse = 0, wordMissed = 0
    for _ in 0..<15 {
        let x = courseSimSignature(.init(slide: a, bandAmplitude: 40), rng: &rng).signature
        let y = courseSimSignature(.init(slide: a, bandAmplitude: 40), rng: &rng).signature
        let z = courseSimSignature(.init(slide: word, bandAmplitude: 20), rng: &rng).signature
        if SlideChange.differs(x, y) { bandFalse += 1 }
        if !SlideChange.differs(x, z) { wordMissed += 1 }
    }
    require(bandFalse == 0 && wordMissed == 0, "RG-152 : bandes compensées (\(bandFalse)), mot effacé détecté (\(wordMissed) manqués)")

    // 7 bis. Le prof entre pendant une transition et reste sur le côté : chaque diapo livrée une fois.
    let side = runCourseSimulation(duration: 70) { t in
        .init(slide: t < 20 ? a : t < 50 ? b : c, person: t > 18 && t < 60 ? .init(x: 80, width: 10) : nil)
    }
    require(side.deliveredSlides() == [1, 2, 3] && side.totalPhotos <= 5, "RG-152 : prof sur le côté (\(side.delivered), \(side.totalPhotos))")

    // 8. Bandes sur la photo elle-même : reprises 3/7/15 s, une seule diapo livrée.
    let photoBands = runCourseSimulation(duration: 60) { _ in .init(slide: a, photoStripes: 4) }
    require(photoBands.deliveredSlides() == [1] && photoBands.totalPhotos <= 1 + SlideCaptureEngine.retryDelays.count,
            "RG-152 : reprises bornées contre les bandes (\(photoBands.totalPhotos))")

    // 9. Petite modification du texte sur le même thème : nouvelle photo.
    let small = runCourseSimulation(duration: 50) { t in .init(slide: t < 25 ? a : aPlus) }
    require(small.totalPhotos == 2 && small.delivered.count == 2, "RG-152 : ligne ajoutée capturée (\(small.totalPhotos))")

    // 10. Écran noir entre deux diapos : jamais photographié.
    let blackout = runCourseSimulation(duration: 60) { t in .init(slide: t < 20 ? a : t < 26 ? black : b) }
    require(blackout.deliveredSlides() == [1, 2] && blackout.photos[99] == nil, "RG-152 : écran noir ignoré (\(blackout.photos))")

    // 11. Diapo brève (2 s) : capturée ; retour à une diapo déjà prise : pas de doublon livré.
    let brief = runCourseSimulation(duration: 60) { t in .init(slide: t < 20 ? a : t < 22 ? b : t < 40 ? c : a) }
    require(brief.deliveredSlides() == [1, 2, 3], "RG-152 : diapo de 2 s capturée, retour sans doublon (\(brief.deliveredSlides()))")

    // 12. Masque personne indisponible : comportement RG-143 de repli, jamais de doublon livré.
    let noMask = runCourseSimulation(duration: 50, segmentation: false) { t in .init(slide: a, person: t >= 10 && t < 30 ? .init(x: 22) : nil) }
    require(noMask.deliveredSlides() == [1], "RG-152 : sans masque, aucune diapo en double (\(noMask.deliveredSlides()))")

    // Politique capteur : cadence minimale utile, plages du format respectées, orientation du masque.
    require(CourseSensorPolicy.frameRate(visible: true, seeking: false, pressure: 0, lowPower: false) == nil &&
            CourseSensorPolicy.frameRate(visible: true, seeking: true, pressure: 1, lowPower: true) == nil, "RG-153 : aperçu fluide d'origine")
    require(CourseSensorPolicy.frameRate(visible: false, seeking: false, pressure: 0, lowPower: true) == 4, "RG-153 : veille économe")
    require(CourseSensorPolicy.frameRate(visible: false, seeking: false, pressure: 0, lowPower: false) == 5, "RG-153 : veille économe")
    require(CourseSensorPolicy.frameRate(visible: false, seeking: true, pressure: 0, lowPower: false) == 10, "RG-153 : recherche d'une vue")
    require(CourseSensorPolicy.frameRate(visible: true, seeking: false, pressure: 2, lowPower: false) == 4, "RG-153 : chaleur sérieuse")
    require(CourseSensorPolicy.frameRate(visible: true, seeking: true, pressure: 3, lowPower: false) == 4, "RG-153 : chaleur critique")
    require(CourseSensorPolicy.clamp(5, ranges: [1...30]) == 5 && CourseSensorPolicy.clamp(5, ranges: [15...30]) == 15 &&
            CourseSensorPolicy.clamp(5, ranges: [24...24, 30...30]) == 24 && CourseSensorPolicy.clamp(5, ranges: []) == nil,
            "RG-153 : cadence dans les plages du format")
    // RG-159 : indice de pixel sûr (aucun plantage de conversion pour un point hors image ou non fini).
    require(PixelIndex.clamped(.nan, count: 10) == 0 && PixelIndex.clamped(.infinity, count: 10) == 0
            && PixelIndex.clamped(1e30, count: 10) == 9 && PixelIndex.clamped(-1e30, count: 10) == 0
            && PixelIndex.clamped(-0.4, count: 10) == 0 && PixelIndex.clamped(3.99, count: 10) == 3
            && PixelIndex.clamped(9.5, count: 10) == 9 && PixelIndex.clamped(5, count: 0) == 0,
            "RG-159 : indices de pixel bornés avant conversion")
    require(CourseSensorPolicy.quarterTurns(angle: .nan) == 0, "RG-159 : angle non fini")
    require(CourseSensorPolicy.quarterTurns(angle: 90) == 1 && CourseSensorPolicy.quarterTurns(angle: 270) == 3 &&
            CourseSensorPolicy.quarterTurns(angle: -90) == 3 && CourseSensorPolicy.quarterTurns(angle: 0) == 0, "RG-152 : quarts de tour")
    let upright = CourseSensorPolicy.uprightPoint(x: 0, y: 0, turns: 1), corner = CourseSensorPolicy.uprightPoint(x: 1, y: 0, turns: 1)
    require(upright.x == 1 && upright.y == 0 && corner.x == 1 && corner.y == 1, "RG-152 : repère du masque en portrait")
    print("PASS: RG-152 slide capture engine scenarios (occlusion, bands, blank, fallback budget) and RG-153 sensor policy")
}
slideCaptureEngineChecks()

// NRJ-01 : mesure d'énergie intégrée — résumé, avertissements, rapport et tableau.
func energyMeasurementChecks() {
    func sample(_ t: Double, battery: Double? = 0.84, charging: Bool = false, cpu: Double, memory: Double = 300,
                thermal: Int = 0, foreground: Bool = true, brightness: Double = 0.5,
                gpu: Int = 0, presents: Int = 0, residency: Int = 0) -> EnergyTraceSample {
        EnergyTraceSample(elapsed: t, battery: battery, charging: charging, cpuSeconds: cpu, memoryMB: memory,
                          thermal: thermal, lowPower: false, foreground: foreground, brightness: brightness,
                          gpuSubmissions: gpu, presents: presents, residencyCommits: residency)
    }
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let info = EnergyTraceInfo(start: start, plannedMinutes: 15, engineAtStart: "Metal 4 (expérimental)",
                               engineAtEnd: "Metal 4 (expérimental)", energyProfile: "Équilibré",
                               device: "iPad14,3", system: "iPadOS 26.2", appVersion: "1.0.347 (347)", maxFPS: 120)
    require(EnergyTraceReport.summarize([]) == nil && EnergyTraceReport.summarize([sample(0, cpu: 1)]) == nil,
            "NRJ-01 : au moins deux relevés")
    require(EnergyTraceReport.summarize([sample(5, cpu: 1), sample(5, cpu: 2)]) == nil, "NRJ-01 : durée nulle refusée")

    // 15 min, 25 % d'un cœur, batterie 84 → 80 %, 30 travaux GPU/s.
    var trace: [EnergyTraceSample] = []
    for i in 0...90 {
        let t = Double(i) * 10
        trace.append(sample(t, battery: 0.84 - 0.04 * t / 900, cpu: 100 + 0.25 * t, memory: i == 45 ? 420 : 300,
                            gpu: Int(30 * t), presents: Int(60 * t), residency: i))
    }
    guard let full = EnergyTraceReport.summarize(trace) else { require(false, "NRJ-01 : résumé"); return }
    require(abs(full.duration - 900) < 1e-9 && abs(full.foregroundDuration - 900) < 1e-9, "NRJ-01 : durée")
    require(abs(full.cpuAverage - 25) < 1e-6 && abs(full.cpuPeak - 25) < 1e-6, "NRJ-01 : processeur moyen et pic (\(full.cpuAverage))")
    require(abs((full.batteryDrop ?? -1) - 4) < 1e-6 && abs((full.batteryDropPerHour ?? -1) - 16) < 1e-6,
            "NRJ-01 : batterie −4 pts, 16 pts/h")
    require(abs(full.gpuPerSecond - 30) < 1e-6 && abs(full.presentsPerSecond - 60) < 1e-6 && abs(full.residencyPerSecond - 0.1) < 1e-6,
            "NRJ-01 : activité graphique par seconde")
    require(full.memoryPeak == 420 && full.memoryAverage > 300 && full.memoryAverage < 302, "NRJ-01 : mémoire moyenne et pic")

    // Arrière-plan exclu de la moyenne du processeur ; pic mesuré sur des intervalles d'au moins 5 s.
    let background = [sample(0, cpu: 0), sample(10, cpu: 5), sample(20, cpu: 5.2, foreground: false),
                      sample(620, cpu: 5.4, foreground: false), sample(630, cpu: 5.4), sample(640, cpu: 10.4)]
    guard let bg = EnergyTraceReport.summarize(background) else { require(false, "NRJ-01 : arrière-plan"); return }
    require(abs(bg.foregroundDuration - 20) < 1e-9 && abs(bg.cpuAverage - 50) < 1e-6,
            "NRJ-01 : moyenne au premier plan seulement (\(bg.cpuAverage))")
    require(abs(bg.cpuPeak - 50) < 1e-6, "NRJ-01 : pic du processeur")
    require(bg.batteryDropPerHour == nil || bg.duration >= 300, "NRJ-01 : perte par heure seulement au-delà de 5 min")
    let quick = [sample(0, cpu: 0), sample(0.5, cpu: 1), sample(10, cpu: 1.5)]
    // Sans la règle des 5 s, l'intervalle de 0,5 s donnerait un pic absurde de 200 %.
    require(abs((EnergyTraceReport.summarize(quick)?.cpuPeak ?? 0) - 15) < 1e-6, "NRJ-01 : relevé immédiat sans pic absurde")
    require((EnergyTraceReport.summarize(quick)?.batteryDropPerHour) == nil, "NRJ-01 : pas d'extrapolation sur 10 s")

    // En charge : batterie non interprétable, avertie.
    let plugged = [sample(0, charging: true, cpu: 0), sample(600, battery: 0.9, charging: true, cpu: 60)]
    guard let charge = EnergyTraceReport.summarize(plugged) else { require(false, "NRJ-01 : en charge"); return }
    require(charge.charging && charge.batteryDrop == nil && charge.batteryDropPerHour == nil, "NRJ-01 : pas de perte calculée en charge")
    var shortInfo = info
    shortInfo.engineAtEnd = "Normal"
    let notes = EnergyTraceReport.warnings(info: shortInfo, summary: charge)
    require(notes.contains { $0.contains("en charge") } && notes.contains { $0.contains("arrêtée avant la fin") } &&
            notes.contains { $0.contains("moteur graphique a changé") }, "NRJ-01 : avertissements charge, arrêt anticipé, moteur")
    let clean = EnergyTraceReport.warnings(info: info, summary: full)
    require(!clean.contains { $0.contains("en charge") || $0.contains("arrêtée") || $0.contains("moteur graphique a changé") },
            "NRJ-01 : aucun faux avertissement sur une mesure propre")
    let dim = trace.enumerated().map { i, s in var s = s; s.brightness = i < 45 ? 0.5 : 0.8; return s }
    require(EnergyTraceReport.warnings(info: info, summary: EnergyTraceReport.summarize(dim)!).contains { $0.contains("luminosité") },
            "NRJ-01 : luminosité modifiée signalée")
    let noBattery = [sample(0, battery: nil, cpu: 0), sample(60, battery: nil, cpu: 3)]
    require(EnergyTraceReport.summarize(noBattery)?.batteryStart == nil, "NRJ-01 : batterie inconnue (Mac, simulateur)")

    // Rapport complet, tableau et nom de fichier.
    guard let text = EnergyTraceReport.text(info: info, samples: trace, end: start.addingTimeInterval(900)) else {
        require(false, "NRJ-01 : rapport"); return
    }
    require(text.contains("Moteur graphique : Metal 4 (expérimental)") && text.contains("84 % → 80 % (−4 points, ≈ 16,0 points par heure)"),
            "NRJ-01 : rapport lisible en français")
    require(text.contains("25,0 % d'un cœur") && text.contains("30,0 travaux GPU/s"), "NRJ-01 : décimales françaises")
    let table = EnergyTraceReport.csv(trace).split(separator: "\n")
    require(table.count == 92 && table[0].hasPrefix("temps_s;batterie_pct") && table[1].split(separator: ";", omittingEmptySubsequences: false).count == 13,
            "NRJ-01 : tableau complet, 13 colonnes")
    require(table[2].split(separator: ";", omittingEmptySubsequences: false)[4] == "25,0", "NRJ-01 : processeur par relevé")
    require(EnergyTraceReport.text(info: info, samples: [trace[0]], end: start) == nil, "NRJ-01 : pas de rapport vide")
    let utc = { () -> Calendar in var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    require(EnergyTraceReport.fileName(start: start, engine: "Metal 4 (expérimental)", calendar: utc) == "mesure-energie-2027-01-15-0800-metal.txt" &&
            EnergyTraceReport.fileName(start: start, engine: "Normal", calendar: utc).hasSuffix("-normal.txt"), "NRJ-01 : nom de fichier sans accent")
    require(EnergyTraceReport.duration(905) == "15 min 05 s" && EnergyTraceReport.duration(42) == "42 s" &&
            EnergyTraceReport.duration(900) == "15 min" && EnergyTraceReport.number(.nan, 1) == "–", "NRJ-01 : durées et nombres")
    print("PASS: NRJ-01 integrated energy measurement (summary, warnings, report, table)")
}
energyMeasurementChecks()

// RG-169 : photos en attente pour un carnet supprimé (iPad, iPhone ou les deux).
func directCaptureQueueChecks() {
    typealias P = DirectCaptureQueuePolicy
    let device = UUID(), a = UUID(), b = UUID(), c = UUID()
    let many = (0..<100).map { _ in UUID() }
    require(P.asked([a, a, b]).count == 2 && P.asked(many).count == P.maxAsked && P.asked([]).isEmpty,
            "RG-169 : demande sans doublon et bornée")
    let states: [UUID: DirectCaptureNotebookState] = [a: .present, b: .trashed, c: .missing]
    let classified = P.classify([a, b, c, b]) { states[$0] ?? .missing }
    require(classified.trashed == [b] && classified.missing == [c], "RG-169 : l'iPad classe corbeille / introuvable")
    require(P.classify(many) { _ in .missing }.missing.count == P.maxAsked, "RG-169 : réponse bornée")

    // iPhone : fusion de la réponse.
    var stored = P.merge([:], device: device, asked: [a, b, c], trashed: [b], missing: [c])
    require(P.state(stored, device: device, notebook: a) == .present && P.state(stored, device: device, notebook: b) == .trashed
            && P.state(stored, device: device, notebook: c) == .missing, "RG-169 : états mémorisés")
    require(P.state(stored, device: UUID(), notebook: b) == .present, "RG-169 : état propre à chaque iPad")
    require(P.merge(stored, device: device, asked: [a, b, c], trashed: nil, missing: nil) == stored,
            "RG-169 : un ancien iPad (sans réponse) ne change rien")
    require(P.merge(stored, device: device, asked: [a], trashed: [b], missing: []) == stored,
            "RG-169 : réponse sur un carnet non demandé ignorée")
    require(P.merge(stored, device: device, asked: [b], trashed: [b], missing: [b]) == stored,
            "RG-169 : carnet dans les deux listes ignoré")
    stored = P.merge(stored, device: device, asked: [b], trashed: [], missing: [])
    require(P.state(stored, device: device, notebook: b) == .present && P.state(stored, device: device, notebook: c) == .missing,
            "RG-169 : carnet restauré → normal ; les autres gardent leur état")
    let pruned = P.prune(stored, keeping: [])
    require(pruned.isEmpty && P.prune(stored, keeping: [P.key(device: device, notebook: c)]).count == 1,
            "RG-169 : un état ne survit pas à sa file")

    // Export « Garder dans Fichiers » : extension, nom de dossier, nom de fichier.
    require(P.fileExtension(for: Data([0xFF, 0xD8, 0xFF, 0xE0])) == "jpg"
            && P.fileExtension(for: Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0])) == "png"
            && P.fileExtension(for: Data([0, 0, 0, 0x18] + Array("ftypheic".utf8))) == "heic"
            && P.fileExtension(for: Data()) == "jpg", "RG-169 : extension d'après le contenu")
    require(P.folderName("Bio/Chimie: TD 1") == "Bio-Chimie- TD 1" && P.folderName("..caché") == "caché"
            && P.folderName("   ") == "Carnet" && P.folderName(String(repeating: "x", count: 90)).count == 60,
            "RG-169 : nom de dossier sûr dans Fichiers")
    let id = UUID(uuidString: "12345678-0000-0000-0000-000000000000")!
    let utc = TimeZone(identifier: "UTC")!
    let name = P.exportName(queueFile: "00001797242400000000-" + id.uuidString + ".photo", id: id,
                            data: Data([0xFF, 0xD8, 0xFF]), timeZone: utc)
    require(name == "2026-12-14 10-00-00 12345678.jpg", "RG-169 : nom chronologique lisible (\(name))")
    require(P.exportName(queueFile: "abc", id: id, data: Data([1]), timeZone: utc) == "Photo 12345678.jpg",
            "RG-169 : nom de file inattendu → nom simple")
    print("PASS: RG-169 queued photos for deleted notebooks (states, merge, export names)")
}
directCaptureQueueChecks()

// RG-170 : réponses IA en markdown affichées proprement (aucun symbole brut, aucun mot perdu).
func aiMarkdownChecks() {
    typealias M = AIMarkdown
    require(M.patternsCompile, "RG-170 : motifs valides")
    let sample = """
    ## Points clés
    - **Glycolyse** : glucose → pyruvate
    * deuxième point avec __gras__ et _italique_
      - sous-point
    1. Étape un
    2) Étape deux
    > Citation importante
    ---
    | Enzyme | Rôle |
    |---|:---:|
    | Hexokinase | phosphoryle |
    Texte avec `code` et [lien](https://exemple.fr).
    ```
    let x = a * b * c
    ```
    """
    let blocks = M.blocks(sample)
    require(blocks.first == .heading(level: 2, text: "Points clés"), "RG-170 : titre")
    require(blocks.contains(.bullet(depth: 0, text: "**Glycolyse** : glucose → pyruvate"))
            && blocks.contains(.bullet(depth: 1, text: "sous-point")), "RG-170 : puces et sous-puces")
    require(blocks.contains(.numbered(depth: 0, marker: "1.", text: "Étape un"))
            && blocks.contains(.numbered(depth: 0, marker: "2)", text: "Étape deux")), "RG-170 : listes numérotées")
    require(blocks.contains(.quote("Citation importante")) && blocks.contains(.rule), "RG-170 : citation et séparateur")
    require(blocks.contains(.table([["Enzyme", "Rôle"], ["Hexokinase", "phosphoryle"]])), "RG-170 : tableau sans ligne de séparation")
    require(blocks.contains(.code(["let x = a * b * c"])), "RG-170 : bloc de code intact")

    let shown = M.inlineMarkdown(sample)
    require(!shown.contains("##") && !shown.contains("|---") && !shown.contains("```") && !shown.contains("__")
            && !shown.contains("\n- ") && !shown.contains("> "), "RG-170 : aucun marqueur de bloc affiché (\(shown))")
    require(shown.hasPrefix("**Points clés**\n• **Glycolyse**") && shown.contains("    • sous-point")
            && shown.contains("• deuxième point avec **gras** et *italique*"), "RG-170 : titres en gras, puces •")
    require(shown.contains("**Enzyme  │  Rôle**\nHexokinase  │  phosphoryle"), "RG-170 : tableau lisible")
    require(shown.contains("`let x = a * b * c`") && shown.contains("lien (https://exemple.fr)"), "RG-170 : code et lien")

    let plain = M.plain(sample)
    require(!plain.contains("*") || plain.contains("a * b * c"), "RG-170 : texte brut sans gras ni italique")
    require(plain.contains("Points clés\n• Glycolyse : glucose → pyruvate") && plain.contains("Texte avec code et lien (https://exemple.fr).")
            && plain.contains("let x = a * b * c") && plain.contains("Enzyme │ Rôle"), "RG-170 : texte brut complet")
    // Aucun mot perdu : chaque mot du texte source apparaît dans le texte brut.
    let words = sample.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count > 2 && $0 != "https" }
    require(words.allSatisfy { plain.contains($0) }, "RG-170 : aucun mot perdu")

    // Pas de faux positifs : multiplications, noms_composés, prix, dièse non suivi d'espace.
    require(M.plain("a*b*c et snake_case_name") == "a*b*c et snake_case_name", "RG-170 : * et _ internes conservés")
    require(M.plain("coûte 5$ ou 10$") == "coûte 5$ ou 10$" && M.plain("#include <stdio.h>") == "#include <stdio.h>",
            "RG-170 : prix et dièse conservés")
    require(M.plain("Le pH = 7 * 2") == "Le pH = 7 * 2", "RG-170 : étoile isolée conservée")

    // Formules simples lisibles.
    require(M.plain("$\\frac{1}{2}mv^2$") == "1/2mv²" && M.plain("$H_2O$ et $CO_2$") == "H₂O et CO₂", "RG-170 : fraction, exposant, indice")
    require(M.plain("\\(\\Delta G \\leq 0\\)") == "Δ G ≤ 0" && M.plain("$$\\sqrt{x+1}$$") == "√(x+1)", "RG-170 : symboles et racine")
    require(M.plain("$\\text{Na}^{+}$ → $10^{-3}$") == "Na⁺ → 10⁻³", "RG-170 : ions et puissances")
    require(M.plain("$x^{ab}$") == "x^(ab)", "RG-170 : exposant non convertible gardé lisible")

    // Robustesse : vide, bloc non refermé, échappements.
    require(M.plain("") == "" && M.inlineMarkdown("") == "", "RG-170 : texte vide")
    require(M.blocks("```\ncode ouvert") == [.code(["code ouvert"])], "RG-170 : bloc de code non refermé gardé")
    require(M.plain("\\*pas en italique\\*") == "*pas en italique*", "RG-170 : échappements")
    require(M.inlineMarkdown("`a`b``").isEmpty == false, "RG-170 : accents graves multiples")
    require(M.plain("| a<br>b | c |") == "a b │ c", "RG-170 : balise <br> des tableaux")
    print("PASS: RG-170 AI markdown rendering (blocks, inline, plain text, formulas, no lost words)")
}
aiMarkdownChecks()

// RG-171 : ouvrir ou fermer un volet (largeur du carnet modifiée) ne fait ni sauter le zoom ni défiler.
func panelResizeAnchorChecks() {
    typealias L = PageLayoutIndex
    // Ajusté à la largeur → reste ajusté ; zoom personnel → même rapport, borné.
    require(L.resizedZoom(current: 0.8, oldFit: 0.8, newFit: 1.0, minZoom: 0.22, maxZoom: 5) == 1.0, "RG-171 : ajusté reste ajusté")
    require(abs(L.resizedZoom(current: 1.6, oldFit: 0.8, newFit: 1.0, minZoom: 0.22, maxZoom: 5) - 2.0) < 1e-9, "RG-171 : zoom relatif gardé")
    require(L.resizedZoom(current: 4, oldFit: 0.8, newFit: 1.0, minZoom: 0.22, maxZoom: 3) == 3, "RG-171 : zoom borné")
    require(L.resizedZoom(current: .nan, oldFit: 0.8, newFit: 1.0, minZoom: 0.22, maxZoom: 5) == 1.0
            && L.resizedZoom(current: 1, oldFit: 0, newFit: 1.0, minZoom: 0.22, maxZoom: 5) == 1.0, "RG-171 : valeurs invalides")
    // Volet IA fermé : largeur 700 → 1000, zoom 0.8 → 1.0 ; la ligne lue sous la barre (y = 120) ne bouge pas.
    let old = CGPoint(x: 0, y: 4000), anchorOld = CGPoint(x: 350, y: 120), anchorNew = CGPoint(x: 500, y: 120)
    let next = L.anchoredOffset(offset: old, oldZoom: 0.8, newZoom: 1.0, oldAnchor: anchorOld, newAnchor: anchorNew)
    let readBefore = (old.y + 120) / 0.8, readAfter = (next.y + 120) / 1.0
    require(abs(readBefore - readAfter) < 1e-9, "RG-171 : même point de page sous la barre")
    require(abs((old.x + 350) / 0.8 - (next.x + 500) / 1.0) < 1e-9, "RG-171 : même point horizontal au centre")
    let top = L.anchoredOffset(offset: CGPoint(x: 0, y: -120), oldZoom: 0.8, newZoom: 1.0, oldAnchor: anchorOld, newAnchor: anchorNew)
    require(top.y == -120, "RG-171 : en haut du carnet, on reste en haut")
    require(L.anchoredOffset(offset: old, oldZoom: 0, newZoom: 1, oldAnchor: anchorOld, newAnchor: anchorNew) == old,
            "RG-171 : zoom invalide → aucun déplacement")
    let clamped = L.clampedOffset(CGPoint(x: 900, y: 99_999), content: CGSize(width: 1000, height: 8000),
                                  viewport: CGSize(width: 1000, height: 700), insetTop: 120, insetLeft: 0, insetBottom: 90, insetRight: 0)
    require(clamped.y == 8000 - 700 + 90 && clamped.x == 0, "RG-171 : borné à la fin du carnet")
    require(L.clampedOffset(CGPoint(x: CGFloat.nan, y: -500), content: CGSize(width: 500, height: 300), viewport: CGSize(width: 1000, height: 700),
                            insetTop: 120, insetLeft: 250, insetBottom: 90, insetRight: 250) == CGPoint(x: -250, y: -120),
            "RG-171 : petit contenu → position de départ")
    print("PASS: RG-171 panel open/close keeps zoom ratio and reading position")
}
panelResizeAnchorChecks()

// RG-173 : zones de texte (notes de l'IA comprises) : A− / A+, coins qui agrandissent le texte,
// et une zone déposée près du bas reste dans la page.
func textBoxSizingChecks() {
    typealias S = TextBoxSizing
    require(S.clamped(3) == 6 && S.clamped(200) == 72 && S.clamped(12.26) == 12.5, "RG-173 : taille bornée, au demi-point")
    require(S.clamped(CGFloat.nan) == 12 && S.clamped(CGFloat.infinity) == 12, "RG-173 : taille invalide → 12 pt")
    require(S.stepped(12, up: true) == 14 && S.stepped(12, up: false) == 11, "RG-173 : pas de 2 au-dessus, 1 en dessous de 12")
    require(S.stepped(11.5, up: true) == 12 && S.stepped(13, up: false) == 12 && S.stepped(14, up: false) == 12,
            "RG-173 : retour exact sur 12 pt")
    require(S.stepped(6, up: false) == 6 && S.stepped(72, up: true) == 72, "RG-173 : bornes respectées")
    // Aller-retour : une suite de A+ puis autant de A− revient à la taille de départ (ou à la borne).
    for start in [CGFloat(6), 8, 9.5, 12, 15, 30] {
        var v = start
        var ups = 0
        while ups < 5, S.stepped(v, up: true) != v { v = S.stepped(v, up: true); ups += 1 }
        for _ in 0..<ups { v = S.stepped(v, up: false) }
        require(abs(v - S.clamped(start).rounded(.down)) <= 1, "RG-173 : aller-retour A+ / A− depuis \(start)")
    }
    var v: CGFloat = 6
    var seen: [CGFloat] = [v]
    for _ in 0..<60 { v = S.stepped(v, up: true); seen.append(v) }
    require(zip(seen, seen.dropFirst()).allSatisfy { $0 <= $1 } && seen.last == 72, "RG-173 : A+ monotone jusqu'à 72 pt")
    // Coins : rapport identique (à 1 % près) ; côté tiré ou simple déplacement : pas de changement de taille.
    require(S.isProportional(sx: 1.5, sy: 1.5) && S.isProportional(sx: 0.5, sy: 0.502), "RG-173 : coin = proportionnel")
    require(!S.isProportional(sx: 1.5, sy: 1) && !S.isProportional(sx: 1, sy: 1) && !S.isProportional(sx: CGFloat.nan, sy: 1)
            && !S.isProportional(sx: 0, sy: 0), "RG-173 : côté, déplacement ou valeur invalide ≠ coin")
    require(S.scaled(12, by: 1.5) == 18 && S.scaled(12, by: 0.1) == 6 && S.scaled(12, by: 10) == 72 && S.scaled(12, by: -1) == 12,
            "RG-173 : texte agrandi par le coin, borné")
    // Zone de notes (haut 700, 300 de haut) sur une page de 842 : la zone remonte juste assez (marge 20).
    let d = PageContainment.translation(for: CGRect(x: 40, y: 700, width: 300, height: 300),
                                        in: CGSize(width: 595, height: 842), inset: 20)
    require(d.x == 0 && d.y == 842 - 20 - 300 - 700, "RG-173 : remontée minimale pour garder la taille choisie")
    let none = PageContainment.translation(for: CGRect(x: 40, y: 500, width: 300, height: 300),
                                           in: CGSize(width: 595, height: 842), inset: 20)
    require(none == .zero, "RG-173 : zone déjà dans la page → reste où on l'a lâchée")
    print("PASS: RG-173 text box sizing (A−/A+, corners, placement)")
}
textBoxSizingChecks()

func pencilPalmGuardChecks() {
    typealias G = PencilPalmGuard
    require(G.allowsFingerHold(pencilInContact: false, lastLift: nil, now: 100), "RG-175 : sans Pencil, maintenir une diapo au doigt marche")
    require(!G.allowsFingerHold(pencilInContact: true, lastLift: nil, now: 100)
            && !G.allowsFingerHold(pencilInContact: true, lastLift: 10, now: 100), "RG-175 : Pencil sur l'écran → paume, pas de déplacement")
    require(!G.allowsFingerHold(pencilInContact: false, lastLift: 100, now: 100.3)
            && !G.allowsFingerHold(pencilInContact: false, lastLift: 100, now: 100 + G.quietAfterLift - 0.01),
            "RG-175 : main posée entre deux traits → pas de déplacement")
    require(G.allowsFingerHold(pencilInContact: false, lastLift: 100, now: 100 + G.quietAfterLift + 0.01)
            && G.allowsFingerHold(pencilInContact: false, lastLift: 100, now: 160), "RG-175 : Pencil posé depuis un moment → doigt accepté")
    require(!G.allowsFingerHold(pencilInContact: false, lastLift: 100, now: 99), "RG-175 : horloge incohérente → prudence")
    require(G.allowsFingerHold(pencilInContact: false, lastLift: .nan, now: 100)
            && G.allowsFingerHold(pencilInContact: false, lastLift: 100, now: .infinity), "RG-175 : valeur invalide → pas de blocage durable")
    require(G.quietAfterLift > 0.5 && G.quietAfterLift < 1.5, "RG-175 : délai court, ne gêne pas un déplacement voulu")
    print("PASS: RG-175 palm guard (finger hold after Pencil)")
}
pencilPalmGuardChecks()

func textPlacementMarginChecks() {
    typealias M = TextPlacementMargins
    require(M.inset(lecture: false) == 20 && M.fitBottom(stored: nil) == 40 && M.bottomToStore(lecture: false) == nil,
            "RG-177 : page ordinaire et anciennes zones : marges d'avant inchangées")
    require(M.maxTextWidth(pageWidth: 595, lecture: false) == 595 - 52 && M.maxBoxHeight(pageHeight: 842, lecture: false) == 802,
            "RG-177 : page ordinaire : largeur et hauteur maximales d'avant")
    require(M.inset(lecture: true) == 4 && M.bottomToStore(lecture: true) == 4 && M.fitBottom(stored: 4) == 4,
            "RG-177 : page de cours : le texte va jusqu'à 4 pt du bord")
    require(M.inset(lecture: true) < 12, "RG-177 : page de cours : texte au moins aussi près du bord que les diapos (12 pt)")
    require(M.maxTextWidth(pageWidth: 595, lecture: true) == 575 && M.maxBoxHeight(pageHeight: 842, lecture: true) == 834,
            "RG-177 : page de cours : presque toute la largeur et la hauteur")
    require(M.fitBottom(stored: .nan) == 40 && M.fitBottom(stored: .infinity) == 40 && M.fitBottom(stored: 500) == 40
            && M.fitBottom(stored: -3) == 0, "RG-177 : marge enregistrée invalide → bornée, jamais plus grande qu'avant")
    require(M.maxTextWidth(pageWidth: 30, lecture: true) == 60 && M.maxBoxHeight(pageHeight: 10, lecture: false) == 30,
            "RG-177 : page minuscule → tailles minimales, jamais négatives")
    // Zone posée contre le bord gauche d'une page de cours : elle reste à 4 pt, pas à 20 pt.
    let page = CGSize(width: 595, height: 842)
    let frame = CGRect(x: -10, y: 830, width: 200, height: 30)
    let lecture = PageContainment.translation(for: frame, in: page, inset: M.inset(lecture: true))
    let ordinary = PageContainment.translation(for: frame, in: page, inset: M.inset(lecture: false))
    require(frame.minX + lecture.x == 4 && frame.maxY + lecture.y == 838, "RG-177 : page de cours : zone gardée à 4 pt du bord")
    require(frame.minX + ordinary.x == 20 && frame.maxY + ordinary.y == 822, "RG-177 : page ordinaire : toujours 20 pt")
    print("PASS: RG-177 text placement margins")
}
textPlacementMarginChecks()

// RG-179 : écriture plus fluide, plus stable et plus belle (GPen T).
func penFluidityChecks() {
    // Points anticipés : postérieurs, dans l'horizon, proches de la pointe, au plus 4.
    let tip = CGPoint(x: 100, y: 100)
    require(GPenTMath.predictionCount(times: [1.004, 1.008, 1.012], points: [CGPoint(x: 101, y: 100), CGPoint(x: 102, y: 100), CGPoint(x: 103, y: 100)],
                                      lastTime: 1, lastPoint: tip) == 3, "RG-179 : anticipés retenus")
    require(GPenTMath.predictionCount(times: [1.004, 1.003], points: [tip, tip], lastTime: 1, lastPoint: tip) == 1, "RG-179 : temps non croissant arrêté")
    require(GPenTMath.predictionCount(times: [1.01, 1.05], points: [tip, tip], lastTime: 1, lastPoint: tip) == 1, "RG-179 : horizon de 25 ms")
    require(GPenTMath.predictionCount(times: [1.004], points: [CGPoint(x: 200, y: 100)], lastTime: 1, lastPoint: tip) == 0, "RG-179 : saut aberrant refusé")
    require(GPenTMath.predictionCount(times: [0.99], points: [tip], lastTime: 1, lastPoint: tip) == 0, "RG-179 : point plus ancien refusé")
    require(GPenTMath.predictionCount(times: Array(stride(from: 1.001, through: 1.02, by: 0.001)), points: Array(repeating: tip, count: 20),
                                      lastTime: 1, lastPoint: tip) == 4, "RG-179 : au plus 4 anticipés")
    require(GPenTMath.predictionCount(times: [.nan], points: [tip], lastTime: 1, lastPoint: tip) == 0, "RG-179 : valeur non finie")

    // Rayon : 0 % brut, 45 % ≈ 2,7 px, 100 % = 6 px à l'écran.
    require(GPenTMath.stabilizerRadius(smoothing: 0, zoom: 1) == 0 && abs(GPenTMath.stabilizerRadius(smoothing: 1, zoom: 2) - 3) < 1e-9,
            "RG-179 : rayon à l'écran")
    require(GPenTMath.settleArc(radius: 0, zoom: 1) == 1.5 && GPenTMath.directionHalfWindow(radius: 4, zoom: 1) == 3 &&
            GPenTMath.settleArc(radius: 6, zoom: 1) == 9, "RG-179 : fenêtres")

    func arcs(_ pts: [CGPoint]) -> [CGFloat] {
        var a: [CGFloat] = [0]
        for (p, q) in zip(pts, pts.dropFirst()) { a.append(a.last! + GPenTMath.distance(p, q)) }
        return a
    }
    func stabilized(_ pts: [CGPoint], radius: CGFloat) -> [CGPoint] {
        let a = arcs(pts)
        return pts.indices.map { GPenTMath.stabilize(index: $0, count: pts.count, point: { pts[$0] }, arc: { a[$0] }, radius: radius) }
    }
    // Interpolation le long du trait.
    let line = (0...10).map { CGPoint(x: CGFloat($0), y: 0) }
    let lineArc = arcs(line)
    let along = GPenTMath.pointAlong(index: 5, offset: 2.5, count: line.count, point: { line[$0] }, arc: { lineArc[$0] })
    require(abs(along.x - 7.5) < 1e-9 && GPenTMath.pointAlong(index: 5, offset: -99, count: line.count, point: { line[$0] }, arc: { lineArc[$0] }) == line[0],
            "RG-179 : point le long du trait, borné")

    // Trait lent et tremblé (0,25 pt entre mesures, tremblement ±0,2 pt et bruit ±0,06 pt) : nettement plus régulier.
    let shaky = (0..<400).map { i -> CGPoint in
        let x = CGFloat(i) * 0.25
        return CGPoint(x: x, y: 0.2 * sin(x * 2.1) + 0.06 * sin(x * 7.3))
    }
    let calm = stabilized(shaky, radius: GPenTMath.stabilizerRadius(smoothing: 0.45, zoom: 1))
    let strong = stabilized(shaky, radius: GPenTMath.stabilizerRadius(smoothing: 1, zoom: 1))
    func wobble(_ pts: [CGPoint]) -> CGFloat {
        let inner = pts[40..<360].map { abs($0.y) }
        return inner.reduce(0, +) / CGFloat(inner.count)
    }
    require(wobble(calm) < wobble(shaky) * 0.6, "RG-179 : tremblement réduit au réglage par défaut (\(wobble(calm)) / \(wobble(shaky)))")
    require(wobble(strong) < wobble(shaky) * 0.25, "RG-179 : tremblement fortement réduit à 100 % (\(wobble(strong)))")
    require(stabilized(shaky, radius: 0) == shaky, "RG-179 : 0 % = tracé brut")
    require(calm.first == shaky.first && calm.last == shaky.last, "RG-179 : début et pointe exacts")
    let moved = zip(strong, shaky).map { GPenTMath.distance($0, $1) }.max() ?? 0
    require(moved <= 3.0 + 1e-9, "RG-179 : jamais plus d'un demi-rayon de déplacement (\(moved))")

    // Angle droit et rebroussement gardés nets ; une petite boucle (lettre « o ») reste ronde.
    let corner = (0...40).map { CGPoint(x: CGFloat($0) * 0.25, y: 0) } + (1...40).map { CGPoint(x: 10, y: CGFloat($0) * 0.25) }
    let cornerOut = stabilized(corner, radius: 6)
    require(GPenTMath.distance(cornerOut[40], corner[40]) < 0.35, "RG-179 : angle droit préservé (\(GPenTMath.distance(cornerOut[40], corner[40])))")
    let cusp = (0...40).map { CGPoint(x: CGFloat($0) * 0.25, y: 0) } + (1...40).map { CGPoint(x: 10 - CGFloat($0) * 0.25, y: 0.4) }
    require(GPenTMath.distance(stabilized(cusp, radius: 6)[40], cusp[40]) < 0.35, "RG-179 : rebroussement préservé")
    let loop = (0..<220).map { i -> CGPoint in
        let t = CGFloat(i) / 200 * 2 * .pi
        return CGPoint(x: 4.25 * cos(t), y: 4.25 * sin(t))
    }
    let loopOut = stabilized(loop, radius: 6)
    let radii = loopOut[30..<190].map { hypot($0.x, $0.y) }
    require((radii.min() ?? 0) > 4.25 * 0.85, "RG-179 : petite boucle encore ronde (\(radii.min() ?? 0))")

    // Un point figé ne bouge plus quand le trait continue (fenêtre complète).
    let partial = Array(shaky.prefix(200)), radius = GPenTMath.stabilizerRadius(smoothing: 1, zoom: 1)
    let partialArc = arcs(partial), fullArc = arcs(shaky)
    let settleLimit = partialArc.last! - GPenTMath.settleArc(radius: radius, zoom: 1)
    for i in partial.indices where i > 0 && partialArc[i] <= settleLimit {
        let early = GPenTMath.stabilize(index: i, count: partial.count, point: { partial[$0] }, arc: { partialArc[$0] }, radius: radius)
        let later = GPenTMath.stabilize(index: i, count: shaky.count, point: { shaky[$0] }, arc: { fullArc[$0] }, radius: radius)
        require(GPenTMath.distance(early, later) < 1e-9, "RG-179 : point figé stable (\(i))")
    }

    // Plume : direction mesurée sur la fenêtre, plus sur deux mesures voisines bruitées.
    let noisy = (0..<200).map { i -> CGPoint in CGPoint(x: CGFloat(i) * 0.2, y: 0.06 * sin(CGFloat(i) * 2.4)) }
    let noisyArc = arcs(noisy)
    var worst: CGFloat = 0, worstRaw: CGFloat = 0
    for i in 20..<180 {
        let (a, b) = GPenTMath.directionChord(index: i, count: noisy.count, point: { noisy[$0] }, arc: { noisyArc[$0] },
                                              half: GPenTMath.directionHalfWindow(radius: 0, zoom: 1))
        worst = max(worst, abs(atan2(b.y - a.y, b.x - a.x)))
        worstRaw = max(worstRaw, abs(atan2(noisy[i + 1].y - noisy[i - 1].y, noisy[i + 1].x - noisy[i - 1].x)))
    }
    require(worst < 0.06 && worst < worstRaw * 0.5, "RG-179 : direction de plume stable (\(worst) rad contre \(worstRaw))")
    let thin = GPenTMath.width(.fountain, nominal: 2, pressure: 0.5, direction: worst, azimuth: nil, altitude: nil, pressureEnabled: false, tiltEnabled: false)
    let thinRaw = GPenTMath.width(.fountain, nominal: 2, pressure: 0.5, direction: worstRaw, azimuth: nil, altitude: nil, pressureEnabled: false, tiltEnabled: false)
    let reference = GPenTMath.width(.fountain, nominal: 2, pressure: 0.5, direction: 0, azimuth: nil, altitude: nil, pressureEnabled: false, tiltEnabled: false)
    require(abs(thin - reference) < abs(thinRaw - reference), "RG-179 : épaisseur de plume plus régulière")
    print("PASS: RG-179 pen prediction, arc-length stabilizer, corner and loop preservation, stable fountain direction")
}
penFluidityChecks()

// RG-180 : sensibilité réglable de la capture automatique, jauge en direct.
func captureSensitivityChecks() {
    // 1. Règle commune des détecteurs : mesure ≥ 1 exactement quand la règle d'origine est satisfaite.
    var seed: UInt64 = 0x9E37_79B9
    func next() -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % 40) }
    for (minRegion, total, dense) in [(5, 20, 24), (4, 28, 32)] {
        for _ in 0..<4000 {
            let regions = (0..<(1 + next() % 12)).map { _ in next() }
            let meaningful = regions.filter { $0 >= minRegion }
            let rule = meaningful.reduce(0, +) >= total && (meaningful.count >= 2 || meaningful.contains { $0 >= dense })
            require((ChangeRegions.score(regions, minRegion: minRegion, total: total, dense: dense) >= 1) == rule,
                    "RG-180 : mesure fidèle à la règle d'origine \(regions)")
        }
    }
    require(ChangeRegions.score([4, 4, 4], minRegion: 5, total: 20, dense: 24) == 0, "RG-180 : bruit isolé = 0")

    // 2. Mesure et décision d'origine identiques sur les empreintes de référence (RG-143).
    for (other, label) in [(noisy, "bruit"), (dimmed, "lumière"), (banded, "bandes"), (cursor, "curseur"), (shifted, "décalage"), (slideB, "nouvelle diapo")] {
        let exact = SlideChange.score(slideA, other)
        require((exact >= 1) == SlideChange.differs(slideA, other) && (SlideChange.score(slideA, other, floor: 1) >= 1) == (exact >= 1),
                "RG-180 : décision d'origine conservée (\(label), \(exact))")
    }
    require(SlideChange.score(slideA, slideA) == 0 && SlideChange.score(slideA, cursor) < CaptureSensitivity.minimumThreshold,
            "RG-180 : un petit curseur isolé ne déclenche jamais, même au plus sensible")

    // 3. Curseur ↔ seuil : 50 = origine, bornes ÷6 et ×6, aller-retour niveau ↔ mesure.
    require(CaptureSensitivity.threshold(level: 50) == 1 && CaptureSensitivity.threshold(level: .nan) == 1, "RG-180 : réglage d'origine = seuil 1")
    require(abs(CaptureSensitivity.minimumThreshold - 1 / 6.034) < 0.01 && abs(CaptureSensitivity.maximumThreshold - 66.29) < 0.05, "RG-180 : bornes (\(CaptureSensitivity.maximumThreshold))")
    require(CaptureSensitivity.threshold(level: 5) == CaptureSensitivity.minimumThreshold && CaptureSensitivity.threshold(level: 99) == CaptureSensitivity.maximumThreshold, "RG-180 : curseur borné")
    for level in stride(from: 20.0, through: 85.0, by: 5) {
        require(abs((CaptureSensitivity.level(score: CaptureSensitivity.threshold(level: level)) ?? -1) - level) < 1e-9, "RG-180 : jauge et curseur sur la même échelle (\(level))")
    }
    require(CaptureSensitivity.level(score: nil) == nil && CaptureSensitivity.level(score: 0) == 0 && CaptureSensitivity.level(score: .infinity) == 100 &&
            CaptureSensitivity.level(score: 1) == 50 && CaptureSensitivity.level(score: 1000) == 100, "RG-180 : jauge 0…100")
    require(CaptureSensitivity.storedLevel(nil) == 50 && CaptureSensitivity.storedLevel(200.0) == 85 && CaptureSensitivity.storedLevel("x") == 50 &&
            CaptureSensitivity.storedLevel(Double.nan) == 50 && CaptureSensitivity.storedLevel(35.0) == 35, "RG-180 : réglage enregistré relu sans risque")
    require(SlideCaptureEngine.validThreshold(.nan) == 1 && SlideCaptureEngine.validThreshold(0) == 1 &&
            SlideCaptureEngine.validThreshold(100) == CaptureSensitivity.maximumThreshold, "RG-180 : seuil du moteur borné")

    // 4. Scènes simulées : mesure ≥ 1 ⇔ décision d'origine, et décision monotone selon le seuil.
    let a = CourseSimSlide.make(id: 1, lines: 5), b = CourseSimSlide.make(id: 2, lines: 6)
    let extended = CourseSimSlide.make(id: 1, lines: 5, extraLine: true)
    let aPlus = CourseSimSlide(id: 11, detail: extended.detail, cb: extended.cb, cr: extended.cr)
    var rng = CourseSimRNG(state: 7)
    var renderer = CourseSimRenderer(seed: 7)
    let base = renderer.render(.init(slide: a), rng: &rng).signature
    let scenes: [(String, CourseSimScene)] = [("même diapo", .init(slide: a)), ("prof devant", .init(slide: a, person: .init(x: 20))),
        ("bandes", .init(slide: a, bandAmplitude: 40)), ("une ligne ajoutée", .init(slide: aPlus)), ("nouvelle diapo", .init(slide: b)),
        ("nouvelle diapo, prof devant", .init(slide: b, person: .init(x: 20)))]
    var levels: [String] = []
    var measured: [String: Double] = [:]
    for (label, scene) in scenes {
        let view = renderer.render(scene, rng: &rng)
        let mask: [UInt8]? = scene.person == nil ? nil : view.mask
        guard let exact = SlideVisibility.score(base, maskA: nil, view.signature, maskB: mask) else {
            require(false, "RG-180 : scène \(label) mesurable"); return
        }
        measured[label] = exact
        levels.append("\(label) \(Int(CaptureSensitivity.level(score: exact) ?? -1)) (mesure \(exact.isFinite ? String(format: "%.2f", exact) : "∞"))")
        require((exact >= 1) == (SlideVisibility.compare(base, maskA: nil, view.signature, maskB: mask) == .different),
                "RG-180 : décision d'origine conservée (\(label))")
        var previous = true
        for level in stride(from: 20.0, through: 85.0, by: 5) {
            let different = SlideVisibility.compare(base, maskA: nil, view.signature, maskB: mask,
                                                    threshold: CaptureSensitivity.threshold(level: level)) == .different
            require(previous || !different, "RG-180 : moins sensible ne déclenche jamais plus (\(label), \(level))")
            previous = different
        }
    }
    require((measured["nouvelle diapo"] ?? 0) > (measured["une ligne ajoutée"] ?? .infinity), "RG-180 : une nouvelle diapo mesure plus qu'une ligne ajoutée")
    let lineLevel = CaptureSensitivity.level(score: measured["une ligne ajoutée"]) ?? 100
    require(lineLevel < CaptureSensitivity.levelRange.upperBound, "RG-180 : « Peu sensible » peut ignorer une ligne ajoutée (niveau \(lineLevel))")
    require((measured["même diapo"] ?? 1) < CaptureSensitivity.minimumThreshold && (measured["prof devant"] ?? 1) < CaptureSensitivity.minimumThreshold &&
            (measured["bandes"] ?? 1) < CaptureSensitivity.minimumThreshold, "RG-180 : même diapo, prof masqué et bandes sous le seuil le plus sensible")

    // 5. Moteur : seuil gardé après remise à zéro, jauge exacte, rien avant la première photo.
    var engine = SlideCaptureEngine()
    engine.threshold = 2
    engine.measuring = true
    engine.reset()
    require(engine.threshold == 2 && engine.measuring, "RG-180 : réglage gardé après une remise à zéro")
    _ = engine.observe(.init(time: 0, signature: base, occlusion: nil, ready: true))
    require(engine.lastScore == nil, "RG-180 : pas de jauge avant la première photo")
    engine.captureBegan(.firstSlide, signature: base, occlusion: nil, time: 0)
    engine.captureEnded(success: true)
    let viewB = renderer.render(.init(slide: b), rng: &rng).signature
    _ = engine.observe(.init(time: 1, signature: viewB, occlusion: nil, ready: true))
    require(engine.lastScore == SlideVisibility.score(base, maskA: nil, viewB, maskB: nil), "RG-180 : jauge = mesure exacte")
    let hidden = renderer.render(.init(slide: b, person: .init(x: 48, width: 80, height: 62)), rng: &rng)
    _ = engine.observe(.init(time: 2, signature: hidden.signature, occlusion: hidden.mask, ready: true))
    require(engine.lastScore == nil && engine.lastScoreHidden, "RG-180 : diapo trop cachée signalée")

    // 6. Cours simulés au plus sensible : ni prof, ni bandes ne déclenchent ; toutes les diapos arrivent.
    let sensitive = CaptureSensitivity.minimumThreshold
    let standing = runCourseSimulation(duration: 50, threshold: sensitive) { t in .init(slide: a, person: t >= 10 && t < 35 ? .init(x: 22) : nil) }
    require(standing.deliveredSlides() == [1], "RG-180 : prof devant, réglage très sensible : pas de photo en trop (\(standing.deliveredSlides()))")
    let bands = runCourseSimulation(duration: 40, threshold: sensitive) { _ in .init(slide: a, bandAmplitude: 40) }
    require(bands.deliveredSlides() == [1], "RG-180 : bandes, réglage très sensible : pas de photo en trop")
    let course = runCourseSimulation(duration: 70, threshold: sensitive) { t in .init(slide: t < 20 ? a : t < 40 ? b : a) }
    require(course.deliveredSlides().count >= 2, "RG-180 : réglage très sensible : les nouvelles diapos arrivent")
    let origin = runCourseSimulation(duration: 70) { t in .init(slide: t < 20 ? a : t < 40 ? b : a) }
    let explicit = runCourseSimulation(duration: 70, threshold: CaptureSensitivity.threshold(level: 50)) { t in .init(slide: t < 20 ? a : t < 40 ? b : a) }
    require(origin.deliveredSlides() == explicit.deliveredSlides() && origin.observations == explicit.observations,
            "RG-180 : réglage d'origine identique au comportement d'avant")
    print("PASS: RG-180 capture sensitivity (rule fidelity, gauge scale, monotonic threshold, engine, simulated courses) · niveaux : " + levels.joined(separator: ", "))
}
captureSensitivityChecks()

// RG-181 : plus de rafales de clichés de la même diapo quand quelqu'un est devant l'écran.
func captureBurstChecks() {
    require(!SlideCaptureEngine.isBurst([1, 2], now: 3) && SlideCaptureEngine.isBurst([1, 2, 3], now: 4) &&
            !SlideCaptureEngine.isBurst([1, 2, 3], now: 130) && !SlideCaptureEngine.isBurst([5, 6, 7], now: 4),
            "RG-181 : rafale = 3 prises dans les 2 dernières minutes")
    let a = CourseSimSlide.make(id: 1, lines: 5), b = CourseSimSlide.make(id: 2, lines: 6), c = CourseSimSlide.make(id: 3, lines: 4)
    // Prof qui marche devant l'écran, s'arrête 4 s à chaque place ; une partie de lui n'est pas
    // couverte par la silhouette détectée (bras, tête mal découpés, ou ombre) et le suit.
    func prof(_ t: Double) -> (CourseSimPerson, CourseSimShadow) {
        let x = [20.0, 48, 70, 34, 58][Int(t / 4) % 5]
        return (.init(x: x), .init(x: x + 10, y: 26, width: 10, height: 14))
    }
    let shadowed = runCourseSimulation(duration: 90) { t in
        let (person, shadow) = prof(t)
        return .init(slide: a, person: t >= 6 ? person : nil, shadow: t >= 6 ? shadow : nil)
    }
    let shots = shadowed.photos[1] ?? 0
    require(shadowed.deliveredSlides() == [1] && shots <= 6,
            "RG-181 : prof mal découpé devant la même diapo : pas de rafale (\(shots) clichés en 90 s, \(shadowed.deliveredSlides()))")
    // Cours de 5 h sans surveillance : le prof bouge SANS ARRÊT devant l'écran (jamais 10 s
    // immobile), en partie mal découpé ; chaque vraie nouvelle diapo doit quand même arriver.
    let course = runCourseSimulation(duration: 120) { t in
        let slide = t < 40 ? a : t < 80 ? b : c
        let (person, shadow) = prof(t)
        return .init(slide: slide, person: person, shadow: shadow)
    }
    require(course.deliveredSlides() == [1, 2, 3], "RG-181 : aucune diapo ratée quand le prof bouge sans arrêt devant (\(course.deliveredSlides()))")
    require(course.totalPhotos <= 9, "RG-181 : prof qui bouge sans arrêt : pas de rafale (\(course.totalPhotos) clichés en 120 s)")
    // Et même pendant une rafale passée (frein actif), une diapo qui reste au moins 12 s arrive.
    let fast = runCourseSimulation(duration: 100) { t in
        let slide = t < 20 ? a : t < 32 ? b : t < 44 ? c : a
        return .init(slide: slide, person: prof(t).0, shadow: prof(t).1)
    }
    require(Set(fast.deliveredSlides()) == [1, 2, 3], "RG-181 : diapos de 12 s prises malgré le frein (\(fast.deliveredSlides()))")
    // Sans personne devant : règle d'origine (2 observations), aucune attente ajoutée.
    let clean = runCourseSimulation(duration: 70) { t in .init(slide: t < 20 ? a : t < 40 ? b : c) }
    require(clean.deliveredSlides() == [1, 2, 3] && clean.totalPhotos == 3, "RG-181 : sans personne, comportement inchangé")
    print("PASS: RG-181 no capture bursts with a partly unmasked person in front, real slides still captured (\(shots) clichés en 90 s)")
}
captureBurstChecks()

// RG-182 : diapo cachée à plus de la moitié (35 à 50 % visible) : la décision n'est plus bloquée.
func halfHiddenChecks() {
    let a = CourseSimSlide.make(id: 1, lines: 5), b = CourseSimSlide.make(id: 2, lines: 6)
    var rng = CourseSimRNG(state: 11)
    var renderer = CourseSimRenderer(seed: 11)
    let clean = renderer.render(.init(slide: a), rng: &rng).signature
    let big = CourseSimPerson(x: 46, width: 56, height: 62)
    let hiddenA = renderer.render(.init(slide: a, person: big), rng: &rng)
    let hiddenB = renderer.render(.init(slide: b, person: big), rng: &rng)
    let visible = 1 - SlideVisibility.occludedFraction(SlideVisibility.normalized(hiddenA.mask))
    require(visible >= SlideVisibility.minimumVisible && visible < 0.5, "RG-182 : scène cachée entre 50 et 65 % (\(visible))")
    require(SlideVisibility.compare(clean, maskA: nil, hiddenA.signature, maskB: hiddenA.mask) == .same,
            "RG-182 : même diapo cachée à plus de la moitié = même diapo (couleur non mesurable ignorée)")
    require(SlideVisibility.compare(clean, maskA: nil, hiddenB.signature, maskB: hiddenB.mask) == .different,
            "RG-182 : nouvelle diapo détectée même cachée à plus de la moitié")
    require(SlideVisibility.compare(hiddenB.signature, maskA: hiddenB.mask, renderer.render(.init(slide: b, person: big), rng: &rng).signature,
                                    maskB: hiddenB.mask) == .same, "RG-182 : deux vues successives concordent (la confirmation peut aboutir)")
    let course = runCourseSimulation(duration: 60) { t in .init(slide: t < 15 ? a : b, person: t >= 10 && t < 45 ? big : nil) }
    require(course.deliveredSlides() == [1, 2] && course.delivered.last?.usable == true,
            "RG-182 : nouvelle diapo cachée à plus de la moitié : secours pris puis vue dégagée (\(course.delivered))")
    print("PASS: RG-182 half-hidden slide no longer blocks capture decisions")
}
halfHiddenChecks()

// MARK: - Autotest du rendu (AUTO-37) : outils de vérification, rapport, référence du trait

enum SelfTestProbe: RenderSelfTestSuite {}

func renderSelfTestChecks() {
    func message(_ body: () throws -> Void) -> String? {
        do { try body(); return nil } catch let failure as RenderSelfTestFailure { return failure.message } catch { return "autre" }
    }
    // Vérifications : succès silencieux, échec lisible.
    require(message { _ = try SelfTestProbe.need(Optional(3), "x") } == nil, "AUTO-37 : need présent")
    require(message { _ = try SelfTestProbe.need(Optional<Int>.none, "texture") } == "absent : texture", "AUTO-37 : need absent")
    require(message { try SelfTestProbe.check(false, "a > b") } == "faux : a > b", "AUTO-37 : check")
    require(message { try SelfTestProbe.checkEqual(3, 4, "n") } == "n : obtenu 3, attendu 4", "AUTO-37 : égalité")
    let pixels = message { try SelfTestProbe.checkEqual([UInt8](repeating: 0, count: 100) + [7], [UInt8](repeating: 0, count: 101), "tuile") }
    require(pixels == "tuile : 1 écart(s) sur 101, premier à l'indice 100 : 7 au lieu de 0", "AUTO-37 : premier écart d'un tableau")
    require(message { try SelfTestProbe.checkEqual([1, 2], [1, 2, 3], "t") } == "t : 2 valeurs au lieu de 3", "AUTO-37 : tailles")
    require(message { try SelfTestProbe.checkNear(0.501, 0.5, accuracy: 0.002, "v") } == nil, "AUTO-37 : tolérance")
    require(message { try SelfTestProbe.checkNear(Double.nan, 0.5, accuracy: 1, "v") } != nil, "AUTO-37 : NaN refusé")

    // Rapport.
    let ok = RenderSelfTestResult(id: "A", title: "a", outcome: .passed, milliseconds: 12, detail: "écart max 1/255")
    let ko = RenderSelfTestResult(id: "B", title: "b", outcome: .failed("faux : x (ligne 42)"), milliseconds: 3)
    let skip = RenderSelfTestResult(id: "C", title: "c", outcome: .skipped("Metal 4 indisponible sur cet appareil"), milliseconds: 0)
    require(RenderSelfTestReport.headline([ok, ok, ko, skip]) == "2 réussis · 1 échec · 1 ignoré", "AUTO-37 : résumé")
    require(RenderSelfTestReport.headline([ok]) == "1 réussi · 0 échec", "AUTO-37 : résumé sans ignoré")
    require(RenderSelfTestReport.verdict([ok, ko]).hasPrefix("1 problème"), "AUTO-37 : verdict échec")
    require(RenderSelfTestReport.verdict([ok]) == "Tout est conforme.", "AUTO-37 : verdict conforme")
    require(RenderSelfTestReport.verdict([skip]) == "Rien n'a pu être vérifié sur cet appareil.", "AUTO-37 : verdict sans vérification")
    let s = RenderSelfTestReport.summarize((1...20).map(Double.init), budget: 15)!
    require(s.count == 20 && s.median == 10 && s.p95 == 19 && s.max == 20 && s.mean == 10.5 && s.overBudget == 0.25, "AUTO-37 : temps")
    require(RenderSelfTestReport.summarize([.nan, -1], budget: nil) == nil, "AUTO-37 : temps invalides")
    let info = RenderSelfTestInfo(start: Date(timeIntervalSince1970: 0), device: "iPad16,3", system: "iPadOS 26.2",
                                  appVersion: "1.0 (370)", engine: "Metal 4 (expérimental)", energyProfile: "Équilibré",
                                  gpu: "Apple M4 GPU", metal4: true, maxFPS: 120, thermalStart: 0, thermalEnd: 1, lowPower: false)
    let text = RenderSelfTestReport.text(info: info, results: [ok, ko, skip],
                                         timings: [RenderSelfTestTiming(name: "Trait", samples: [2, 4, 10], budget: 8.33, note: "n")],
                                         end: Date(timeIntervalSince1970: 31))
    require(text.contains("  OK      A · a (12 ms) · écart max 1/255"), "AUTO-37 : ligne réussie")
    require(text.contains("  ÉCHEC   B · b (3 ms)\n          faux : x (ligne 42)"), "AUTO-37 : ligne en échec avec le message")
    require(text.contains("  IGNORÉ  C · c : Metal 4 indisponible"), "AUTO-37 : ligne ignorée")
    require(text.contains("budget 8,33 dépassé 33 %") && text.contains("durée 31 s"), "AUTO-37 : temps et durée")
    require(text.contains("ni tes notes ni tes images"), "AUTO-37 : aucune donnée personnelle")
    var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
    require(RenderSelfTestReport.fileName(start: Date(timeIntervalSince1970: 0), calendar: utc) == "autotest-rendu-1970-01-01-0000.txt", "AUTO-37 : nom de fichier")

    // Demi-flottants (textures RGBA16F) sans Float16.
    for (value, bits) in [(Float(0), UInt16(0)), (0.25, 0x3400), (0.5, 0x3800), (0.75, 0x3A00), (1, 0x3C00), (-2, 0xC000), (65504, 0x7BFF)] {
        require(RenderSelfTestHalf.bits(value) == bits && RenderSelfTestHalf.value(bits) == value, "AUTO-37 : demi-flottant \(value)")
    }
    require(abs(RenderSelfTestHalf.value(RenderSelfTestHalf.bits(0.3)) - 0.3) < 0.0005, "AUTO-37 : arrondi demi-flottant")
    require(RenderSelfTestHalf.value(0x0001) > 0 && RenderSelfTestHalf.value(0x7C00) == .infinity, "AUTO-37 : sous-normal et infini")

    // Référence processeur du trait en direct (réplique du noyau Metal).
    let line = LiveStrokeReference.Segment(ax: 10, ay: 10, ra: 3, bx: 30, by: 10, rb: 3)
    require(LiveStrokeReference.coverage(20, 10, line) == 1, "AUTO-37 : centre couvert")
    require(LiveStrokeReference.coverage(20, 20, line) == 0, "AUTO-37 : loin, vide")
    require(abs(LiveStrokeReference.coverage(20, 13, line) - 0.5) < 0.01, "AUTO-37 : bord à moitié couvert")
    require(abs(LiveStrokeReference.distance(33, 10, line)) < 1e-5, "AUTO-37 : bout arrondi")
    let dot = LiveStrokeReference.Segment(ax: 5, ay: 5, ra: 2, bx: 5, by: 5, rb: 2)
    require(abs(LiveStrokeReference.distance(8, 5, dot) - 1) < 1e-5, "AUTO-37 : point isolé")
    let cone = LiveStrokeReference.Segment(ax: 0, ay: 0, ra: 1, bx: 1, by: 0, rb: 5)
    require(abs(LiveStrokeReference.distance(1, 6, cone) - 1) < 1e-5, "AUTO-37 : grand disque englobant")
    let chain = LiveStrokeReference.polyline(settled: [(x: 1, y: 1, r: 1), (x: 5, y: 1, r: 2)], tail: [(x: 9, y: 1, r: 1)])
    require(chain.count == 3 && chain[0] == .init(ax: 1, ay: 1, ra: 1, bx: 1, by: 1, rb: 1)
            && chain[2] == .init(ax: 5, ay: 1, ra: 2, bx: 9, by: 1, rb: 1), "AUTO-37 : segments comme LiveStrokePlan sans lissage")
    let tile = LiveStrokeReference.raster(originX: 0, originY: 0, width: 40, height: 20, segments: [line])
    require(tile[10 * 40 + 20] == 255 && tile[0] == 0 && tile[10 * 40 + 20] == tile[9 * 40 + 20], "AUTO-37 : raster")
    require(tile[7 * 40 + 20] == tile[12 * 40 + 20], "AUTO-37 : raster symétrique")
    let shifted = LiveStrokeReference.raster(originX: 20, originY: 0, width: 20, height: 20, segments: [line])
    var sameShift = true
    for y in 0..<20 {
        for x in 0..<20 where shifted[y * 20 + x] != tile[y * 40 + 20 + x] { sameShift = false }
    }
    require(sameShift, "AUTO-37 : tuile décalée identique")
    let comparison: (maxDifference: Int, beyondOne: Int)? = LiveStrokeReference.compare([10, 20, 30], [10, 21, 33])
    require(comparison?.maxDifference == 3 && comparison?.beyondOne == 1, "AUTO-37 : comparaison")
    require(LiveStrokeReference.compare([1], [1, 2]) == nil, "AUTO-37 : tailles différentes")
    print("PASS: AUTO-37 autotest du rendu : vérifications, rapport, demi-flottants, référence du trait")
}
renderSelfTestChecks()

// MARK: - Mesure d'énergie automatique (AUTO-38) : phases, écriture rejouée, rapport comparatif

func energyBenchChecks() {
    // Ordre Normal → Metal → Metal → Normal, moitiés égales.
    let plan = EnergyBenchPlan(minutesPerEngine: 10)
    require(plan.phases.map(\.engine) == [.normal, .metal, .metal, .normal], "AUTO-38 : ordre ABBA")
    require(plan.phases.allSatisfy { $0.seconds == 300 } && plan.totalSeconds == 1200, "AUTO-38 : 2 × 10 min")
    require(EnergyBenchPlan(minutesPerEngine: 7).totalSeconds == 1200, "AUTO-38 : durée inconnue → 10 min")
    require(EnergyBenchPlan(minutesPerEngine: 5, debugSeconds: 1).phases.allSatisfy { $0.seconds == 3 }, "AUTO-38 : phases de test bornées à 3 s")
    require(EnergyBenchPlan(minutesPerEngine: 5, debugSeconds: 500).phases.allSatisfy { $0.seconds == 60 }, "AUTO-38 : phases de test bornées à 60 s")

    // Écriture : reproductible, dans la page, à la vitesse d'une main, pression plausible.
    let page = EnergyBenchScript.page(width: 820, height: 1160)
    require(page == EnergyBenchScript.page(width: 820, height: 1160), "AUTO-38 : même page à chaque fois")
    require(page != EnergyBenchScript.page(width: 820, height: 1160, seed: 7), "AUTO-38 : la graine change l'écriture")
    require(page.count > 150, "AUTO-38 : une page bien remplie (\(page.count) traits)")
    require(EnergyBenchScript.page(width: 100, height: 1000).isEmpty && EnergyBenchScript.page(width: .nan, height: 900).isEmpty,
            "AUTO-38 : page trop petite ou invalide refusée")
    var inside = true, monotonic = true, rate = true, pressure = true, pauses = true
    var length = 0.0, duration = 0.0
    for stroke in page {
        if !(stroke.pause > 0 && stroke.pause < 1) { pauses = false }
        for (i, s) in stroke.samples.enumerated() {
            if !(s.x >= 20 && s.x <= 800 && s.y >= 40 && s.y <= 1120) { inside = false }
            if !(s.pressure > 0 && s.pressure <= 1) { pressure = false }
            if i > 0 {
                let previous = stroke.samples[i - 1]
                if s.t < previous.t { monotonic = false }
                if s.t - previous.t > 1 / 240 + 1e-9 { rate = false }
                length += ((s.x - previous.x) * (s.x - previous.x) + (s.y - previous.y) * (s.y - previous.y)).squareRoot()
            }
        }
        duration += stroke.duration
    }
    require(inside && monotonic && rate && pressure && pauses, "AUTO-38 : échantillons dans la page, 240 par seconde, pression et pauses plausibles")
    let speed = length / duration
    require(speed > 100 && speed < 190, "AUTO-38 : vitesse d'écriture d'une main (\(Int(speed)) pt/s)")
    require(duration > 60, "AUTO-38 : plus d'une minute d'écriture par page (\(Int(duration)) s)")

    // Totaux et rapport.
    func sample(_ t: Double, cpu: Double, battery: Double?, gpu: Int, presents: Int, charging: Bool = false) -> EnergyTraceSample {
        EnergyTraceSample(elapsed: t, battery: battery, charging: charging, cpuSeconds: cpu, memoryMB: 180, thermal: 1, lowPower: false,
                          foreground: true, brightness: 0.5, gpuSubmissions: gpu, presents: presents, residencyCommits: 0)
    }
    let phases = [
        EnergyBenchPhaseResult(engine: .normal, samples: [sample(0, cpu: 10, battery: 0.9, gpu: 0, presents: 0), sample(100, cpu: 30, battery: 0.89, gpu: 0, presents: 0)], strokes: 300, completed: true),
        EnergyBenchPhaseResult(engine: .metal, samples: [sample(0, cpu: 40, battery: 0.89, gpu: 100, presents: 50), sample(100, cpu: 52, battery: 0.88, gpu: 6100, presents: 6050)], strokes: 300, completed: true),
        EnergyBenchPhaseResult(engine: .metal, samples: [sample(0, cpu: 60, battery: 0.88, gpu: 7000, presents: 7000), sample(100, cpu: 72, battery: 0.88, gpu: 13000, presents: 13000)], strokes: 300, completed: true),
        EnergyBenchPhaseResult(engine: .normal, samples: [sample(0, cpu: 80, battery: 0.88, gpu: 13000, presents: 13000), sample(100, cpu: 100, battery: 0.87, gpu: 13000, presents: 13000)], strokes: 300, completed: true)
    ]
    let normal = EnergyBenchReport.totals(phases, engine: .normal)!, metal = EnergyBenchReport.totals(phases, engine: .metal)!
    require(normal.seconds == 200 && normal.cpu == 20 && normal.gpuPerSecond == 0 && normal.strokes == 600, "AUTO-38 : totaux Normal")
    require(metal.cpu == 12 && metal.gpuPerSecond == 60 && metal.presentsPerSecond == 60, "AUTO-38 : totaux Metal")
    require(abs(normal.batteryDrop! - 2) < 1e-9 && abs(metal.batteryDrop! - 1) < 1e-9, "AUTO-38 : batterie perdue par moteur")
    let charging = [EnergyBenchPhaseResult(engine: .normal, samples: [sample(0, cpu: 0, battery: 0.5, gpu: 0, presents: 0, charging: true), sample(60, cpu: 6, battery: 0.6, gpu: 0, presents: 0, charging: true)], strokes: 1, completed: true)]
    require(EnergyBenchReport.totals(charging, engine: .normal)?.batteryDrop == nil, "AUTO-38 : batterie en charge non interprétée")
    require(EnergyBenchReport.totals(phases, engine: .metal) != nil && EnergyBenchReport.totals([], engine: .metal) == nil, "AUTO-38 : rien à totaliser")
    require(EnergyBenchReport.change(normal: 20, metal: 12)! == -0.4 && EnergyBenchReport.change(normal: 0, metal: 3) == nil, "AUTO-38 : écart relatif")
    require(EnergyBenchReport.verdict(normal: normal, metal: metal, metalAvailable: true) == "Metal utilise 40 % de processeur en moins que Normal pour la même écriture.", "AUTO-38 : verdict")
    require(EnergyBenchReport.verdict(normal: normal, metal: metal, metalAvailable: false).hasPrefix("Metal 4 indisponible"), "AUTO-38 : verdict sans Metal")
    require(EnergyBenchReport.verdict(normal: normal, metal: nil, metalAvailable: true).hasPrefix("Mesure incomplète"), "AUTO-38 : verdict incomplet")
    require(EnergyBenchReport.headline(normal: normal, metal: metal, metalAvailable: true) == "Processeur : Normal 20,0 %, Metal 12,0 % (−40 %)", "AUTO-38 : résumé")
    let info = EnergyBenchInfo(start: Date(timeIntervalSince1970: 0), device: "iPad16,3", system: "iPadOS 26.2", appVersion: "1.0 (371)",
                               energyProfile: "Équilibré", pen: "plume 3,0 pt", metalAvailable: true, brightness: 0.5, lowPower: false)
    let text = EnergyBenchReport.text(info: info, phases: phases, interrupted: nil, end: Date(timeIntervalSince1970: 460))
    require(text.contains("Processeur (% d'un cœur)  20,0 %        12,0 %        −40 %"), "AUTO-38 : ligne processeur du tableau")
    require(text.contains("Travaux GPU par seconde   0,0           60,0"), "AUTO-38 : ligne GPU du tableau")
    require(text.contains("Ordre : Normal → Metal → Metal → Normal") && text.contains("stylo : plume 3,0 pt"), "AUTO-38 : en-tête")
    require(text.contains("  2. Metal · 1 min 40 s · 300 traits") && text.contains("phase;moteur;temps_s;"), "AUTO-38 : phases et relevés")
    require(text.contains("4;Normal;100;87;0;100,00"), "AUTO-38 : relevés détaillés par phase")
    require(!text.contains("interrompue") && EnergyBenchReport.text(info: info, phases: phases, interrupted: "arrêtée", end: Date()).contains("Mesure interrompue : arrêtée"), "AUTO-38 : interruption signalée")
    var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
    require(EnergyBenchReport.fileName(start: Date(timeIntervalSince1970: 0), calendar: utc) == "mesure-auto-1970-01-01-0000.txt", "AUTO-38 : nom de fichier")
    print("PASS: AUTO-38 mesure d'énergie automatique : phases ABBA, écriture rejouée, totaux et rapport comparatif")
}
energyBenchChecks()

// MARK: - Icônes de dossier homogènes (AUTO-39) : même encombrement, centrage, formes au même cadre

func folderIconChecks() {
    // Règle commune : un carré occupe `optical` du cadre, un dessin allongé garde la même surface
    // apparente sans dépasser le cadre.
    require(abs(GlyphFit.scale(width: 1, height: 1) - GlyphFit.optical) < 1e-12, "AUTO-39 : carré")
    let wide = GlyphFit.box(aspect: 1.2)
    require(abs(wide.width * wide.height - GlyphFit.optical * GlyphFit.optical) < 1e-9 && wide.width <= GlyphFit.keyline,
            "AUTO-39 : symbole un peu plus large, même surface apparente")
    let veryWide = GlyphFit.box(aspect: 2)
    require(abs(veryWide.width - GlyphFit.keyline) < 1e-12 && veryWide.height < wide.height, "AUTO-39 : jamais plus large que le cadre")
    require(GlyphFit.box(aspect: .nan) == (GlyphFit.optical, GlyphFit.optical) && GlyphFit.scale(width: 0, height: 3) == 1,
            "AUTO-39 : proportions invalides")
    let place = GlyphFit.placement(minX: 4, minY: 2, maxX: 12, maxY: 10, side: 100)
    require(abs(place.scale * 8 - 100 * GlyphFit.optical) < 1e-9 && abs(place.dx + place.scale * 8 - 50) < 1e-9 && abs(place.dy + place.scale * 6 - 50) < 1e-9,
            "AUTO-39 : centre du dessin au centre du cadre")

    // Centrage optique : à mi-chemin vers le centre de masse, décalage borné.
    require(GlyphFit.opticalOffset(massX: 0.5, massY: 0.5) == (0, 0), "AUTO-39 : masse au centre, rien ne bouge")
    let lean = GlyphFit.opticalOffset(massX: 0.6, massY: 0.45)
    require(abs(lean.dx + 0.05) < 1e-12 && abs(lean.dy - 0.025) < 1e-12, "AUTO-39 : masse à droite et en haut, l'icône va à gauche et en bas")
    require(GlyphFit.opticalOffset(massX: 0.9, massY: 0).dx == -GlyphFit.opticalLimit
            && GlyphFit.opticalOffset(massX: 0.9, massY: 0).dy == GlyphFit.opticalLimit, "AUTO-39 : décalage borné")
    require(GlyphFit.opticalOffset(massX: .nan, massY: 0.5) == (0, 0), "AUTO-39 : mesure invalide sans effet")

    // Les 90 pictogrammes maison : emprise réelle, puis même encombrement et centrés.
    var areas: [Double] = []
    for glyph in ScienceGlyphs.all {
        guard let elements = ScienceGlyphs.elements[glyph.id], let b = ScienceGlyphs.visualBounds(elements) else {
            require(false, "AUTO-39 : emprise de \(glyph.id)"); continue
        }
        let prudent = ScienceGlyphs.extent(elements)
        require(b.minX >= prudent.minX - 1e-9 && b.minY >= prudent.minY - 1e-9 && b.maxX <= prudent.maxX + 1e-9 && b.maxY <= prudent.maxY + 1e-9,
                "AUTO-39 : emprise réelle dans l'emprise prudente (\(glyph.id))")
        require(ScienceGlyphs.bounds[glyph.id]?.minX == b.minX, "AUTO-39 : emprise mémorisée (\(glyph.id))")
        let fit = GlyphFit.placement(minX: b.minX, minY: b.minY, maxX: b.maxX, maxY: b.maxY, side: 1)
        let w = (b.maxX - b.minX) * fit.scale, h = (b.maxY - b.minY) * fit.scale
        let left = b.minX * fit.scale + fit.dx, top = b.minY * fit.scale + fit.dy
        require(left >= -1e-9 && top >= -1e-9 && left + w <= 1 + 1e-9 && top + h <= 1 + 1e-9, "AUTO-39 : \(glyph.id) dans son cadre")
        require(abs(left + w / 2 - 0.5) < 1e-9 && abs(top + h / 2 - 0.5) < 1e-9, "AUTO-39 : \(glyph.id) centré sur son dessin")
        // Soit l'encombrement commun, soit (dessin très allongé, comme la pipette) le plus grand côté au cadre.
        let common = abs((w * h).squareRoot() - GlyphFit.optical) < 1e-9
        let capped = abs(max(w, h) - GlyphFit.keyline) < 1e-9 && (w * h).squareRoot() < GlyphFit.optical
        require(common || capped, "AUTO-39 : \(glyph.id) à l'encombrement commun ou limité par le cadre")
        areas.append((w * h).squareRoot())
    }
    require(areas.count == ScienceGlyphs.all.count && areas.filter { abs($0 - GlyphFit.optical) < 1e-9 }.count >= 55,
            "AUTO-39 : la plupart exactement au même encombrement")
    // Éléments « X » sans effet sur l'emprise, ellipse tournée exacte.
    let holes = ScienceGlyphs.parse("C 12 12 4;XC 12 12 9")!
    require(ScienceGlyphs.visualBounds(holes)! == (8, 8, 16, 16), "AUTO-39 : un trou n'agrandit pas l'emprise")
    let tilted = ScienceGlyphs.visualBounds(ScienceGlyphs.parse("L 12 12 6 2 90")!)!
    require(abs(tilted.minX - 10) < 1e-9 && abs(tilted.maxY - 18) < 1e-9, "AUTO-39 : ellipse tournée d'un quart de tour")
    let curve = ScienceGlyphs.visualBounds(ScienceGlyphs.parse("S 2 M0 10 C0 0 20 0 20 10")!)!
    require(abs(curve.minY - 1.5) < 1e-9 && curve.minX == -1, "AUTO-39 : courbe échantillonnée (pas ses points de contrôle)")

    // Formes de dossier (douze) : toutes au même cadre 100 × 80 ; boîte au couvercle à peine plus large.
    require(Collection2026.folderStyles.count == 12 && Set(Collection2026.folderStyles).count == 12, "AUTO-39 : douze formes")
    for style in Collection2026.folderStyles where style != "classic" {
        require(FolderGeometry.extent(style) == .init(x: 0, y: 0, w: 100, h: 80, r: 0), "AUTO-39 : \(style) remplit le cadre 100 × 80")
    }
    let lid = FolderGeometry.boxLid, body = FolderGeometry.boxBody
    require(lid.x == body.x - 3 && lid.maxX == body.maxX + 3, "AUTO-39 : couvercle dépassant de 3 de chaque côté")
    require(lid.w / body.w < 1.07 && lid.y == 0 && body.maxY == 80 && body.y < lid.maxY, "AUTO-39 : couvercle posé sur la boîte")
    let handle = FolderGeometry.boxHandle
    require(handle.x + handle.w / 2 == 50, "AUTO-39 : poignée centrée")
    // Icône : même cadre sur toutes les formes, au milieu horizontalement, dans la partie libre, sans fond.
    for style in Collection2026.folderStyles {
        let g = FolderGeometry.glyph(style)
        require(g.size == FolderGeometry.glyphSize && g.x == 50 && g.y - g.size / 2 >= 0 && g.y + g.size / 2 <= 80,
                "AUTO-39 : icône de \(style) au cadre commun, centrée, dans le cadre")
    }
    require(FolderGeometry.glyphSize == 30, "AUTO-39 : cadre commun = celui du dossier classique")
    let box = FolderGeometry.glyph("box")
    require(box.y - box.size / 2 >= handle.maxY && box.y + box.size / 2 <= 80 - 4, "AUTO-39 : icône de la boîte sous la poignée")
    let pochette = FolderGeometry.glyph("pochette")
    require(pochette.y - pochette.size / 2 >= FolderGeometry.pochetteFlapBottom && pochette.y + pochette.size / 2 <= 80 - 4,
            "AUTO-39 : icône de la pochette sous le rabat")
    let binder = FolderGeometry.glyph("binder")
    require(binder.x - binder.size / 2 >= FolderGeometry.binderSpineWidth + 4, "AUTO-39 : icône du classeur sans toucher le dos")
    let tabs = FolderGeometry.glyph("tabs")
    require(tabs.y - tabs.size / 2 >= FolderGeometry.tabsBody.y + 4, "AUTO-39 : icône des onglets dans le corps")
    let drawers = FolderGeometry.glyph("drawers"), top = FolderGeometry.drawerTop
    require(drawers.y - drawers.size / 2 >= top.y && drawers.y + drawers.size / 2 <= top.maxY, "AUTO-39 : icône sur le tiroir du haut")
    let accordion = FolderGeometry.glyph("accordion"), button = FolderGeometry.accordionButton
    require(accordion.y - accordion.size / 2 >= button.maxY, "AUTO-39 : icône de l'accordéon sous le bouton")
    let briefcase = FolderGeometry.glyph("briefcase"), clasp = FolderGeometry.briefcaseClasp
    require(briefcase.y - briefcase.size / 2 >= clasp.maxY, "AUTO-39 : icône du porte-documents sous le fermoir")
    let hanging = FolderGeometry.glyph("hanging"), front = FolderGeometry.hangingFront
    require(hanging.y - hanging.size / 2 >= front.y && hanging.y + hanging.size / 2 <= front.maxY, "AUTO-39 : icône sur la face du dossier suspendu")
    let journal = FolderGeometry.glyph("journal"), band = FolderGeometry.journalBand
    require(journal.x + journal.size / 2 <= band.x, "AUTO-39 : icône du carnet sans toucher l'élastique")
    let handleHole = FolderGeometry.briefcaseHandleHole, handleRing = FolderGeometry.briefcaseHandle
    require(handleHole.x > handleRing.x && handleHole.maxX < handleRing.maxX && handleHole.y > handleRing.y, "AUTO-39 : poignée du porte-documents en anneau")
    require(FolderGeometry.elasticBands.count == 2 && FolderGeometry.elasticBands.allSatisfy { $0.count == 4 && $0.allSatisfy { (0...100).contains($0.x) && (0...80).contains($0.y) } },
            "AUTO-39 : élastiques dans le cadre")
    require(GlyphFit.optical == 0.74 && GlyphFit.keyline == 0.92, "AUTO-39 : référence = taille moyenne des pictogrammes de sciences")
    print("PASS: AUTO-39 icônes de dossier homogènes : encombrement commun, centrage, formes au même cadre, couvercle")
}
folderIconChecks()

// AUTO-40 / RG-183 : bandeau des couleurs rapides (fenêtre « Couleurs ») — déplacer, retirer, ajouter.
func quickColorStripChecks() {
    let ids = QuickColorMath.ids(["#aa0000", "#AA0000", "#00ff00"])
    require(ids == ["#AA0000·0", "#AA0000·1", "#00FF00·0"], "AUTO-40 : identités stables, doublons distingués")
    require(Set(QuickColorMath.ids(["#111111", "#222222", "#333333", "#111111"])).count == 4, "AUTO-40 : identités uniques")
    // Déplacer une couleur ne change l'identité d'aucune autre (l'animation suit chaque couleur).
    let before = ["#111111", "#222222", "#333333", "#444444"]
    let moved = ReorderMath.moving(before, sources: IndexSet(integer: 0), gap: 3)
    require(moved == ["#222222", "#333333", "#111111", "#444444"], "AUTO-40 : déplacement retirer-puis-insérer")
    require(Set(QuickColorMath.ids(before)) == Set(QuickColorMath.ids(moved)), "AUTO-40 : mêmes identités après déplacement")

    // RG-183 : le glissé du bandeau (cases de 44 pt) pose la couleur à la place visée par le trait.
    let slot: CGFloat = 44
    require(ReorderMath.destination(from: 0, gap: ReorderMath.gap(from: 0, dx: 88, slot: slot, count: 8)) == 2,
            "RG-183 : glisser de deux cases vers la droite")
    require(ReorderMath.destination(from: 3, gap: ReorderMath.gap(from: 3, dx: -10, slot: slot, count: 8)) == nil,
            "RG-183 : un petit glissé ne déplace rien")

    // Voisines qui s'écartent pendant le glissé.
    require(QuickColorMath.shift(index: 2, from: 1, gap: 4, slot: slot) == -slot
            && QuickColorMath.shift(index: 3, from: 1, gap: 4, slot: slot) == -slot
            && QuickColorMath.shift(index: 4, from: 1, gap: 4, slot: slot) == 0
            && QuickColorMath.shift(index: 0, from: 1, gap: 4, slot: slot) == 0, "AUTO-40 : vers la droite, les voisines reculent d'une case")
    require(QuickColorMath.shift(index: 1, from: 4, gap: 1, slot: slot) == slot
            && QuickColorMath.shift(index: 3, from: 4, gap: 1, slot: slot) == slot
            && QuickColorMath.shift(index: 0, from: 4, gap: 1, slot: slot) == 0
            && QuickColorMath.shift(index: 5, from: 4, gap: 1, slot: slot) == 0, "AUTO-40 : vers la gauche, les voisines avancent d'une case")
    require(QuickColorMath.shift(index: 2, from: 1, gap: nil, slot: slot) == 0
            && QuickColorMath.shift(index: 1, from: 1, gap: 4, slot: slot) == 0, "AUTO-40 : sans glissé, rien ne bouge")
    // Zone « retirer » : les suivantes se resserrent déjà (espace visé = fin de liste).
    require(QuickColorMath.shift(index: 5, from: 2, gap: 8, slot: slot) == -slot
            && QuickColorMath.shift(index: 1, from: 2, gap: 8, slot: slot) == 0, "AUTO-40 : aperçu du retrait")

    require(!QuickColorMath.wantsRemoval(dy: 39, threshold: 40, count: 5), "AUTO-40 : retrait seulement au-delà du seuil")
    require(QuickColorMath.wantsRemoval(dy: 40, threshold: 40, count: 5), "AUTO-40 : retrait au seuil")
    require(!QuickColorMath.wantsRemoval(dy: 200, threshold: 40, count: 1), "AUTO-40 : la dernière couleur n'est jamais retirée")
    require(!QuickColorMath.wantsRemoval(dy: -80, threshold: 40, count: 5), "AUTO-40 : glisser vers le haut ne retire pas")

    // La couleur choisie reste la même après un retrait.
    require(QuickColorMath.selection(afterRemoving: 1, selected: 4, count: 8) == 3, "AUTO-40 : retrait avant la couleur choisie")
    require(QuickColorMath.selection(afterRemoving: 6, selected: 4, count: 8) == 4, "AUTO-40 : retrait après la couleur choisie")
    require(QuickColorMath.selection(afterRemoving: 4, selected: 4, count: 8) == 4, "AUTO-40 : la voisine remplace la couleur retirée")
    require(QuickColorMath.selection(afterRemoving: 7, selected: 7, count: 8) == 6, "AUTO-40 : retrait de la dernière choisie")
    require(QuickColorMath.selection(afterRemoving: 0, selected: 12, count: 8) == 6, "AUTO-40 : indice hors limites borné")
    require(QuickColorMath.selection(afterRemoving: 0, selected: 0, count: 1) == 0, "AUTO-40 : liste d'une couleur")

    // Ajout depuis une palette, sans doublon.
    let base = ["#111111", "#2F62C9"]
    let one = QuickColorMath.adding(["#ff0000"], to: base)
    require(one.colors == ["#111111", "#2F62C9", "#ff0000"] && one.first == 2, "AUTO-40 : ajout à la fin, choisi")
    let dup = QuickColorMath.adding(["#2f62c9"], to: base)
    require(dup.colors == base && dup.first == 1, "AUTO-40 : couleur déjà présente (casse ignorée), rien n'est ajouté")
    let many = QuickColorMath.adding(["#2F62C9", "#00FF00", "#00ff00", "#0000FF"], to: base)
    require(many.colors == ["#111111", "#2F62C9", "#00FF00", "#0000FF"] && many.first == 1, "AUTO-40 : tout ajouter sans doublon")
    require(QuickColorMath.adding([], to: base).colors == base && QuickColorMath.adding([], to: base).first == nil, "AUTO-40 : rien à ajouter")
    require(QuickColorMath.contains("2f62c9", in: base) && !QuickColorMath.contains("#2F62CA", in: base), "AUTO-40 : présence")

    // Coche lisible sur toutes les couleurs.
    require(QuickColorMath.isLight("#FFF200") && QuickColorMath.isLight("#FFFFFF") && QuickColorMath.isLight("#B6FF00"), "AUTO-40 : couleurs claires")
    require(!QuickColorMath.isLight("#1C1B22") && !QuickColorMath.isLight("#000000") && !QuickColorMath.isLight("#2F62C9")
            && !QuickColorMath.isLight("#B83256"), "AUTO-40 : couleurs sombres")
    require(QuickColorMath.isLight("pas une couleur"), "AUTO-40 : valeur illisible sans plantage")
    print("PASS: AUTO-40 bandeau des couleurs rapides : identités stables, voisines, retrait, couleur choisie, ajout sans doublon")
}
quickColorStripChecks()
