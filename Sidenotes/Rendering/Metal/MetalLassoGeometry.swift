#if !targetEnvironment(simulator)
import Foundation
import CoreGraphics
import Metal
import PencilKit

/// Calcul de contact par segment sur GPU. Seul un résultat UInt32 par
/// segment revient en mémoire unifiée (pas de lecture de texture).
/// Incertitude numérique près du contour : référence CGFloat par trait.
/// Les petites demandes restent CPU pour ne pas réveiller le GPU inutilement.
@available(iOS 26.0, macCatalyst 26.0, *)
@MainActor
final class MetalLassoGeometry {
    static let shared = MetalLassoGeometry()
    private let device: any MTLDevice
    private let queue: any MTL4CommandQueue
    private let command: any MTL4CommandBuffer
    private let allocator: any MTL4CommandAllocator
    private let table: any MTL4ArgumentTable
    private let pipeline: any MTLComputePipelineState

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(), device.hasUnifiedMemory,
              device.supportsFamily(.metal4), let queue = device.makeMTL4CommandQueue(),
              let command = device.makeCommandBuffer(), let allocator = device.makeCommandAllocator(),
              let fn = device.makeDefaultLibrary()?.makeFunction(name: "sidenotes_lasso_contact"),
              let pipeline = try? device.makeComputePipelineState(function: fn) else { return nil }
        let descriptor = MTL4ArgumentTableDescriptor()
        descriptor.maxBufferBindCount = 4
        guard let table = try? device.makeArgumentTable(descriptor: descriptor) else { return nil }
        self.device = device; self.queue = queue; self.command = command
        self.allocator = allocator; self.table = table; self.pipeline = pipeline
    }

    struct Segment: Sendable {
        let a: SIMD4<Float>
        let b: SIMD4<Float>
    }

    struct Hits {
        let strokes: Set<Int>
        let objects: Set<UUID>
    }

    func hits(strokes: [PKStroke], polygon: [CGPoint]) async -> Set<Int>? {
        let result = await hits(strokes: strokes, objects: [:], polygon: polygon)
        return result?.strokes
    }

    func hits(strokes: [PKStroke], objects: [UUID: [CGPoint]], polygon: [CGPoint]) async -> Hits? {
        guard (3...2048).contains(polygon.count), strokes.count <= 8192, objects.count <= 8192,
              let origin = polygon.first else { return nil }
        let bounds = GPenTMath.bounds(polygon)
        func local(_ p: CGPoint, radius: CGFloat = 0) -> SIMD4<Float>? {
            let x = p.x-origin.x, y = p.y-origin.y
            guard x.isFinite, y.isFinite, radius.isFinite, radius >= 0,
                  abs(x) <= 8192, abs(y) <= 8192, radius <= 8192 else { return nil }
            return SIMD4(Float(x),Float(y),Float(radius),0)
        }
        let poly = polygon.compactMap { local($0) }
        guard poly.count == polygon.count else { return nil }
        var segments: [Segment] = []
        var ranges: [Int: Range<Int>] = [:]
        for (index, stroke) in strokes.enumerated() where stroke.renderBounds.intersects(bounds) {
            let t = stroke.transform
            let scale = max(hypot(t.a,t.b),hypot(t.c,t.d))
            let points = stroke.path.compactMap { local($0.location.applying(t),
                radius: max($0.size.width,$0.size.height)*scale/2) }
            guard points.count == stroke.path.count, segments.count + points.count <= 65536 else { return nil }
            let first = segments.count
            for i in points.indices { segments.append(.init(a: points[i],b: points[min(i+1,points.count-1)])) }
            ranges[index] = first..<segments.count
        }
        var objectRanges: [UUID: Range<Int>] = [:]
        for (id, corners) in objects {
            guard corners.count == 4 else { return nil }
            let points = corners.compactMap { local($0) }
            guard points.count == corners.count else { return nil }
            // Ne pas réveiller le GPU pour les objets hors région. Le
            // rectangle orienté est conservé pour le contact précis.
            // Le test CPU accepte aussi le contact tangent et les
            // distances <= 0,0001 ; ne jamais les écarter par une bbox
            // ouverte. Une marge conservatrice inclut les objets dégénérés.
            guard GPenTMath.bounds(corners).insetBy(dx: -0.001, dy: -0.001)
                .intersects(bounds.insetBy(dx: -0.001, dy: -0.001)) else { continue }
            guard segments.count + points.count <= 65536 else { return nil }
            let first = segments.count
            for i in points.indices {
                segments.append(.init(a: points[i], b: points[(i + 1) % points.count]))
            }
            objectRanges[id] = first..<segments.count
        }
        guard segments.count >= 64, segments.count * poly.count >= 4096,
              segments.count * poly.count <= 16_000_000 else { return nil }
        let scheduler = RenderEnergyScheduler.shared
        guard RenderEnergyEnvironment.shared.refreshMemoryHeadroom(device: device),
              let permit = try? await scheduler.acquire(.interactive) else { return nil }
        defer { scheduler.release(permit) }
        guard !Task.isCancelled, scheduler.maySubmit(permit) else { return nil }
        let pool = MetalBufferPool.shared
        guard let p = pool.acquire(device: device, bytes: poly.count * 16),
              let s = pool.acquire(device: device, bytes: segments.count * MemoryLayout<Segment>.stride),
              let n = pool.acquire(device: device, bytes: 16),
              let out = pool.acquire(device: device, bytes: segments.count * 4) else { return nil }
        poly.withUnsafeBytes { if let a = $0.baseAddress { p.buffer.contents().copyMemory(from: a, byteCount: $0.count) } }
        segments.withUnsafeBytes { if let a = $0.baseAddress { s.buffer.contents().copyMemory(from: a, byteCount: $0.count) } }
        var count = SIMD4<UInt32>(UInt32(poly.count),UInt32(segments.count),0,0)
        withUnsafeBytes(of: &count) { if let a = $0.baseAddress { n.buffer.contents().copyMemory(from: a, byteCount: $0.count) } }
        defer { allocator.reset() }
        guard let residency = try? device.makeResidencySet(descriptor: MTLResidencySetDescriptor()) else { return nil }
        let buffers = [p.buffer,s.buffer,n.buffer,out.buffer]
        for b in buffers { residency.addAllocation(b) }
        residency.commit()
        command.beginCommandBuffer(allocator: allocator)
        command.useResidencySet(residency)
        guard let encoder = command.makeComputeCommandEncoder() else { command.endCommandBuffer(); return nil }
        encoder.setComputePipelineState(pipeline)
        for (i,b) in buffers.enumerated() { table.setAddress(b.gpuAddress,index:i) }
        encoder.setArgumentTable(table)
        encoder.dispatchThreads(threadsPerGrid: MTLSize(width: segments.count,height:1,depth:1),
            threadsPerThreadgroup: MTLSize(width: max(1,pipeline.threadExecutionWidth),height:1,depth:1))
        encoder.endEncoding()
        command.endCommandBuffer()
        guard !Task.isCancelled, scheduler.maySubmit(permit) else { return nil }
        let success: Bool = await withCheckedContinuation { continuation in
            let options = MTL4CommitOptions()
            options.addFeedbackHandler { continuation.resume(returning: $0.error == nil) }
            RenderActivityCounters.shared.gpuSubmission()   // mesure d'énergie intégrée
            queue.commit([command],options:options)
        }
        defer { withExtendedLifetime((p,s,n,out,residency)) {} }
        guard success, !Task.isCancelled else { return nil }
        let result = out.buffer.contents().assumingMemoryBound(to: UInt32.self)
        var picked: Set<Int> = []
        for (i, range) in ranges {
            if range.contains(where: { result[$0] == 1 }) { picked.insert(i) }
            else if range.contains(where: { result[$0] != 0 }) {
                let stroke = strokes[i], t = stroke.transform
                let scale = max(hypot(t.a,t.b),hypot(t.c,t.d))
                let points = stroke.path.map { $0.location.applying(t) }
                let radii = stroke.path.map { max($0.size.width,$0.size.height)*scale/2 }
                if InkHitGeometry.touches(points,radii:radii,polygon:polygon) { picked.insert(i) }
            }
        }
        var pickedObjects: Set<UUID> = []
        for (id, range) in objectRanges {
            guard let corners = objects[id] else { return nil }
            if range.contains(where: { result[$0] == 1 }) {
                pickedObjects.insert(id)
            } else if range.contains(where: { result[$0] != 0 }) {
                if InkHitGeometry.polygonsOverlap(corners, polygon) { pickedObjects.insert(id) }
            } else if let first = polygon.first, InkHitGeometry.contains(first, polygon: corners) {
                // Sans contact des arêtes ni sommet de l'objet dans le
                // lasso, celui-ci peut être entièrement dans l'objet.
                pickedObjects.insert(id)
            }
        }
        return Hits(strokes: picked, objects: pickedObjects)
    }
}
#endif
