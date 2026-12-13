#if !targetEnvironment(simulator)
import UIKit
import Metal
import CoreGraphics

/// Réduction de l'encre déjà composée vers un unique buffer partagé.
/// Pas de raster PencilKit, getBytes, blit de retour ou nouvelle texture
/// pleine page. Le reste de la miniature garde PageRenderView.
@available(iOS 26.0, macCatalyst 26.0, *)
@MainActor
final class MetalInkThumbnailReducer {
    static let shared = MetalInkThumbnailReducer()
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
              let fn = device.makeDefaultLibrary()?.makeFunction(name: "sidenotes_ink_thumbnail_reduce"),
              let pipeline = try? device.makeComputePipelineState(function: fn) else { return nil }
        let descriptor = MTL4ArgumentTableDescriptor()
        descriptor.maxBufferBindCount = 2
        descriptor.maxTextureBindCount = 1
        guard let table = try? device.makeArgumentTable(descriptor: descriptor) else { return nil }
        self.device = device; self.queue = queue; self.command = command
        self.allocator = allocator; self.table = table; self.pipeline = pipeline
    }

    func render(_ snapshot: MetalInkPageCache.Snapshot,
                stillCurrent: () -> Bool) async -> (image: UIImage, rect: CGRect)? {
        let tiles = snapshot.tiles
        guard stillCurrent(), let plan = InkThumbnailReductionPlan(keys: Set(tiles.map(\.key)),
                scale: snapshot.scene.scale), tiles.count == Set(tiles.map(\.key)).count,
              snapshot.coverage == nil,
              tiles.allSatisfy({ $0.resource.texture.device === device &&
                $0.resource.persistentMask == nil && $0.resource.coverageColor == nil &&
                $0.resource.texture.usage.contains(.shaderRead) &&
                $0.resource.texture.pixelFormat == .bgra8Unorm &&
                $0.resource.texture.width == plan.tileEdge && $0.resource.texture.height == plan.tileEdge &&
                plan.offset($0.key) != nil }) else { return nil }
        let scheduler = RenderEnergyScheduler.shared
        guard RenderEnergyEnvironment.shared.refreshMemoryHeadroom(device: device),
              let permit = try? await scheduler.acquire(.maintenance) else { return nil }
        defer { scheduler.release(permit) }
        guard !Task.isCancelled, stillCurrent(), scheduler.maySubmit(permit) else { return nil }

        let row = ((plan.width * 4 + 63) / 64) * 64
        let bytes = row * plan.height
        guard let output = MetalBufferPool.shared.acquire(device: device, bytes: bytes),
              let constants = MetalBufferPool.shared.acquire(device: device, bytes: tiles.count * 256),
              let residency = try? device.makeResidencySet(descriptor: MTLResidencySetDescriptor()) else { return nil }
        // Les tuiles absentes restent transparentes, aucune lecture des
        // pixels GPU par le processeur.
        output.buffer.contents().initializeMemory(as: UInt8.self, repeating: 0, count: bytes)
        residency.addAllocation(output.buffer)
        residency.addAllocation(constants.buffer)
        for (i,tile) in tiles.enumerated() {
            guard let p = plan.offset(tile.key) else { return nil }
            var packet = SIMD4<UInt32>(UInt32(p.x),UInt32(p.y),UInt32(row/4),UInt32(plan.divisor))
            withUnsafeBytes(of: &packet) { raw in
                if let address = raw.baseAddress {
                    constants.buffer.contents().advanced(by: i*256).copyMemory(from: address, byteCount: raw.count)
                }
            }
            residency.addAllocation(tile.resource.texture)
            // Les tuiles BGRA adoptées par RTI-03 peuvent être des vues
            // linéaires d'un MTLBuffer. Même contrat que le compositor.
            if let buffer = tile.resource.texture.buffer { residency.addAllocation(buffer) }
        }
        residency.commit()
        defer { allocator.reset() }
        command.beginCommandBuffer(allocator: allocator)
        command.useResidencySet(residency)
        guard let encoder = command.makeComputeCommandEncoder() else { command.endCommandBuffer(); return nil }
        encoder.setComputePipelineState(pipeline)
        let edge = plan.tileEdge / plan.divisor
        let x = max(1,pipeline.threadExecutionWidth)
        let y = max(1,min(8,pipeline.maxTotalThreadsPerThreadgroup/x))
        for (i,tile) in tiles.enumerated() {
            table.setTexture(tile.resource.texture.gpuResourceID,index:0)
            table.setAddress(output.buffer.gpuAddress,index:0)
            table.setAddress(constants.buffer.gpuAddress+UInt64(i*256),index:1)
            encoder.setArgumentTable(table)
            encoder.dispatchThreads(threadsPerGrid: MTLSize(width:edge,height:edge,depth:1),
                threadsPerThreadgroup: MTLSize(width:x,height:y,depth:1))
        }
        encoder.endEncoding()
        command.endCommandBuffer()
        guard !Task.isCancelled, stillCurrent(), scheduler.maySubmit(permit) else { return nil }
        let ok: Bool = await withCheckedContinuation { continuation in
            let options = MTL4CommitOptions()
            options.addFeedbackHandler { continuation.resume(returning: $0.error == nil) }
            RenderActivityCounters.shared.gpuSubmission()   // mesure d'énergie intégrée
            queue.commit([command],options:options)
        }
        withExtendedLifetime((snapshot,constants,residency)) {}
        guard ok, !Task.isCancelled, stillCurrent(), scheduler.maySubmit(permit),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }

        let owner = Unmanaged.passRetained(output)
        guard let provider = CGDataProvider(dataInfo: owner.toOpaque(), data: output.buffer.contents(),
            size: bytes, releaseData: { info,_,_ in
                if let info { Unmanaged<MetalBufferPool.Allocation>.fromOpaque(info).release() }
            }) else { owner.release(); return nil }
        let bitmap = CGBitmapInfo.byteOrder32Little.union(CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue))
        guard let cg = CGImage(width:plan.width,height:plan.height,bitsPerComponent:8,bitsPerPixel:32,
              bytesPerRow:row,space:space,bitmapInfo:bitmap,provider:provider,decode:nil,
              shouldInterpolate:true,intent:.defaultIntent) else { return nil }
        return (UIImage(cgImage:cg,scale:plan.scale/CGFloat(plan.divisor),orientation:.up),plan.rect)
    }
}
#endif
