import Foundation
import UIKit
import Vision
import CoreVideo
import CoreGraphics
import ImageIO

/// Aucun traitement continu lourd : analyse de la photo originale seulement.
struct CoursePhotoAssessment: Sendable {
    let quad: Quad?
    let signature: [UInt8]
    let mask: [UInt8]?
    let metrics: CoursePhotoMetrics
    let text: [CourseTextEvidence.Line]
    let exposureSeconds: Double?

    func same(as other: Self) -> Bool {
        guard quad != nil, other.quad != nil, let mask, let otherMask = other.mask else { return false }
        guard !CourseTextEvidence.conflicts(text, other.text),
              CourseTextEvidence.corroborates(text, other.text) ||
                CoursePhotoIdentity.hasSharedStructure(signature, maskA: mask, other.signature, maskB: otherMask) else { return false }
        return CoursePhotoIdentity.same(signature, maskA: mask, other.signature, maskB: otherMask) &&
            !CourseDetailEvidence.differs(signature, other.signature, maskA: mask, maskB: otherMask)
    }

    /// Déduplication longue durée plus stricte que le rapprochement temporel.
    /// Une diapo incomplète peut cacher précisément le mot qui a changé.
    func provenDuplicate(of previous: Self) -> Bool {
        guard metrics.usable, previous.metrics.usable, !text.isEmpty, !previous.text.isEmpty,
              SlideChange.hasDetail(signature), SlideChange.hasDetail(previous.signature), same(as: previous) else { return false }
        return CourseTextEvidence.preserves(text, previous.text) && CourseTextEvidence.preserves(previous.text, text)
    }
}

enum CoursePhotoEvaluator {
    static func assess(_ data: Data, fixedQuad: Quad? = nil, liveReference: [UInt8]? = nil, liveAnchor: Quad? = nil) -> CoursePhotoAssessment? {
        guard !data.isEmpty, data.count <= DirectCapturePhoto.maximumBytes,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
              let height = properties[kCGImagePropertyPixelHeight] as? NSNumber,
              width.doubleValue > 0, height.doubleValue > 0,
              width.doubleValue <= 12000, height.doubleValue <= 12000,
              width.doubleValue * height.doubleValue <= 64_000_000,
              fixedQuad.map({ CropHandleGeometry.valid($0.points) }) ?? true,
              let original = ImageProcessor.uprightImage(from: data) else { return nil }
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let exposure = (exif?[kCGImagePropertyExifExposureTime] as? NSNumber)?.doubleValue
        // La recherche approfondie refuse les contours ambigus ; conserver le plein cadre.
        let quad = fixedQuad ?? QuadDetector.detect(in: original, thorough: true, liveReference: liveReference, liveAnchor: liveAnchor)
        let selected = quad ?? .full
        guard let cropped = ImageProcessor.crop(original, quad: selected, enhance: false, maxDimension: 1600)?.cgImage,
              let preview = ImageProcessor.crop(cropped, quad: .full, enhance: false, maxDimension: 640)?.cgImage,
              let gray = raster(preview, width: preview.width, height: preview.height),
              let color = colorSignature(preview),
              let detail = raster(cropped, width: SlideChange.width*2, height: SlideChange.height*2) else { return nil }
        var signature = color + detail
        // La luma fine et grossière partagent exactement le même transfert.
        let gw = SlideChange.width, gh = SlideChange.height, dw = gw*2
        for y in 0..<gh { for x in 0..<gw {
            let i = y*2*dw+x*2
            signature[y*gw+x] = UInt8((Int(detail[i])+Int(detail[i+1])+Int(detail[i+dw])+Int(detail[i+dw+1]))/4)
        } }
        let mask = personMask(preview)
        let top = hypot((selected.topRight.x - selected.topLeft.x) * CGFloat(original.width),
                        (selected.topRight.y - selected.topLeft.y) * CGFloat(original.height))
        let bottom = hypot((selected.bottomRight.x - selected.bottomLeft.x) * CGFloat(original.width),
                           (selected.bottomRight.y - selected.bottomLeft.y) * CGFloat(original.height))
        let metrics = CoursePhotoMetrics.measure(gray, width: preview.width, height: preview.height,
                                                  mask: mask, sourceWidth: Int(min(top, bottom)), hasCrop: quad != nil)
        return .init(quad: quad, signature: signature, mask: mask, metrics: metrics,
                     text: textEvidence(cropped, mask: mask), exposureSeconds: exposure)
    }

    private static func colorSignature(_ cg: CGImage) -> [UInt8]? {
        let w = SlideChange.width, h = SlideChange.height, n = SlideChange.count
        var rgba = [UInt8](repeating: 0, count: n * 4)
        let ok = rgba.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                          bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h)); return true
        }
        guard ok else { return nil }
        var result = [UInt8](repeating: 0, count: n * 3)
        for i in 0..<n {
            let red = Double(rgba[i*4]), green = Double(rgba[i*4+1]), blue = Double(rgba[i*4+2])
            let y = 0.299 * red + 0.587 * green + 0.114 * blue
            func byte(_ value: Double) -> UInt8 { UInt8(max(0, min(255, Int(value.rounded())))) }
            result[i] = byte(y); result[n+i] = byte(128 + (blue-y)*0.564); result[2*n+i] = byte(128 + (red-y)*0.713)
        }
        return result
    }

    // OCR local uniquement sur un vrai cliché ; une divergence de lignes lisibles
    // protège les diapos au thème identique. Ne jamais utiliser un résultat OCR
    // absent ou incertain comme preuve d'identité.
    static func textEvidence(_ cg: CGImage, mask: [UInt8]?) -> [CourseTextEvidence.Line] {
        guard let mask else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: cg, orientation: .up, options: [:])
        do { try handler.perform([request]) } catch { return [] }
        return (request.results ?? []).prefix(100).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first, candidate.confidence >= 0.75 else { return nil }
            let b = observation.boundingBox
            let box = CGRect(x: b.minX, y: 1-b.maxY, width: b.width, height: b.height)
            guard CourseTextEvidence.visible(box, mask: mask) else { return nil }
            return CourseTextEvidence.Line(text: candidate.string, box: box)
        }
    }

    private static func raster(_ cg: CGImage, width: Int, height: Int) -> [UInt8]? {
        guard width > 0, height > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: width * height)
        let ok = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return ok ? bytes : nil
    }

    private static func personMask(_ cg: CGImage) -> [UInt8]? {
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .fast
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        let handler = VNImageRequestHandler(cgImage: cg, orientation: .up, options: [:])
        do { try handler.perform([request]) } catch { return nil }
        guard let buffer = request.results?.first?.pixelBuffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer), row = CVPixelBufferGetBytesPerRow(buffer)
        guard w > 0, h > 0 else { return nil }
        let p = base.assumingMemoryBound(to: UInt8.self)
        let gw = SlideChange.width, gh = SlideChange.height
        var raw = [UInt8](repeating: 0, count: SlideChange.count)
        for y in 0..<gh {
            for x in 0..<gw {
                let sx = min(w - 1, (2 * x + 1) * w / (2 * gw))
                let sy = min(h - 1, (2 * y + 1) * h / (2 * gh))
                raw[y * gw + x] = p[sy * row + sx] >= 100 ? 1 : 0
            }
        }
        // Dilatation bornée : les bords incertains d'une silhouette ne deviennent
        // pas des changements de lettres.
        var mask = raw
        for y in 0..<gh {
            for x in 0..<gw where raw[y * gw + x] != 0 {
                for yy in max(0, y - 1)...min(gh - 1, y + 1) {
                    for xx in max(0, x - 1)...min(gw - 1, x + 1) { mask[yy * gw + xx] = 1 }
                }
            }
        }
        return mask
    }
}

/// Brouillon durable, séparé par carnet ET appareil. L'original n'est jamais
/// modifié par l'évaluateur. Un UUID reste identique lors de l'envoi/reprise.
struct CourseCaptureDraft: Codable, Sendable {
    var id = UUID()
    var created = Date()
    let data: Data
    let autoCrop: Bool
    var chosen: Quad? = nil
    var revision: CourseCaptureRevision? = nil
    var warning: String? = "Qualité non vérifiée : cliché de secours."
}

struct CourseDraftStore: Equatable, Sendable {
    let folder: URL

    static func local(_ notebook: UUID) -> Self {
        .init(folder: root.appendingPathComponent("local-" + notebook.uuidString, isDirectory: true))
    }
    static func remote(_ target: DirectCaptureTarget) -> Self {
        .init(folder: root.appendingPathComponent(target.device.uuidString + "-" + target.notebook.uuidString, isDirectory: true))
    }
    private static var root: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CourseCaptureDrafts", isDirectory: true)
    }
    /// RG-169 : destinations distantes (appareil, carnet) qui ont encore des
    /// clichés de secours sur cet appareil.
    static func remoteTargets() -> [(device: UUID, notebook: UUID)] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { return [] }
        return names.sorted().compactMap { name in
            guard name.count == 73, name.dropFirst(36).first == "-",
                  let device = UUID(uuidString: String(name.prefix(36))),
                  let notebook = UUID(uuidString: String(name.suffix(36))) else { return nil }
            return (device, notebook)
        }
    }
    private func url(_ id: UUID) -> URL { folder.appendingPathComponent(id.uuidString + ".draft") }
    func save(_ draft: CourseCaptureDraft) throws {
        guard !draft.data.isEmpty, draft.data.count <= DirectCapturePhoto.maximumBytes,
              draft.revision.map({ $0.valid(packetID: draft.id) }) ?? true else { throw DirectCaptureError.invalid }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: url(draft.id).path) {
            let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])
                .filter { $0.pathExtension == "draft" }
            let bytes = try files.reduce(0) { total, file in
                total + (try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
            }
            guard files.count < 500, bytes + draft.data.count + 4096 <= 512 * 1024 * 1024 else { throw DirectCaptureError.full }
        }
        let encoder = PropertyListEncoder(); encoder.outputFormat = .binary
        try encoder.encode(draft).write(to: url(draft.id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    func pendingIDs() throws -> [UUID] {
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])
            .filter { $0.pathExtension == "draft" }
            .map { file -> (UUID, Date) in
                guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) else { throw DirectCaptureError.invalid }
                let date = try file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate ?? .distantPast
                return (id, date)
            }.sorted { $0.1 < $1.1 }.map { $0.0 }
    }
    func read(_ id: UUID) throws -> CourseCaptureDraft {
        let file = url(id)
        let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size > 0, size <= DirectCapturePhoto.maximumBytes + 65536 else { throw DirectCaptureError.invalid }
        let draft = try PropertyListDecoder().decode(CourseCaptureDraft.self, from: Data(contentsOf: file))
        guard draft.id == id, !draft.data.isEmpty, draft.data.count <= DirectCapturePhoto.maximumBytes,
              draft.revision.map({ $0.valid(packetID: draft.id) }) ?? true else { throw DirectCaptureError.invalid }
        return draft
    }
    func remove(_ id: UUID) throws {
        let file = url(id)
        if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
    }

    /// RG-169 : carnet supprimé définitivement avec des clichés de secours jamais
    /// livrés : ils sont copiés tels quels dans `destination` (Fichiers), puis
    /// retirés du journal ; rien n'est perdu en silence.
    @discardableResult
    func export(to destination: URL) throws -> Int {
        let ids = try pendingIDs()
        guard !ids.isEmpty else {
            try? FileManager.default.removeItem(at: folder)
            return 0
        }
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        var exported = 0
        for id in ids {
            let draft = try read(id)
            let micros = Int64(max(0, draft.created.timeIntervalSince1970) * 1_000_000)
            let name = DirectCaptureQueuePolicy.exportName(queueFile: String(format: "%020lld", micros),
                                                           id: draft.id, data: draft.data)
            let file = destination.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: file.path) {
                guard let existing = try? Data(contentsOf: file), existing == draft.data else { throw DirectCaptureError.storage }
            } else {
                try draft.data.write(to: file, options: .atomic)
            }
            try remove(id)
            exported += 1
        }
        try? FileManager.default.removeItem(at: folder)
        return exported
    }
}
