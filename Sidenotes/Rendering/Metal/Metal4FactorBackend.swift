#if !targetEnvironment(simulator)
import Foundation
import Metal

/// Metal 4 : un device, une queue, un pipeline, une table et un allocateur
/// réutilisés pour des lots indépendants. Aucun drawable, timer, lecture GPU
/// synchrone ou compilation de source MSL pendant l'écriture.
@available(iOS 26.0, macCatalyst 26.0, *)
@MainActor
final class Metal4FactorBackend {
    struct Operation {
        let base: any MTLTexture
        let delta: any MTLTexture
        let output: any MTLTexture
        var dark: Bool = false
    }

    struct VectorOperation {
        let base: (any MTLTexture)?
        let output: any MTLTexture
        let packet: MetalBufferPool.Allocation
        let dark: Bool
        var coverage: MetalAnnotationResources.Texture? = nil
    }
    private struct VectorEncoding {
        let base: (any MTLTexture)?
        let output: any MTLTexture
        let packet: any MTLBuffer
        let coverage: (any MTLTexture)?
    }

    enum Failure: Error {
        case busy, invalidTexture, aliasedTexture, encoding, gpu, cancelled
    }

    static let shared: Metal4FactorBackend? = Metal4FactorBackend()
    let device: any MTLDevice
    private let queue: any MTL4CommandQueue
    private let commandBuffer: any MTL4CommandBuffer
    private let allocator: any MTL4CommandAllocator
    private let arguments: any MTL4ArgumentTable
    private let pipeline: any MTLComputePipelineState
    private let screenPipeline: any MTLComputePipelineState
    private var vectorPipeline: (any MTLComputePipelineState)?
    private var vectorAppendPipeline: (any MTLComputePipelineState)?
    private var coveragePipeline: (any MTLComputePipelineState)?
    private var coverageAppendPipeline: (any MTLComputePipelineState)?
    private var busy = false
    /// RTI-10 : ensemble de résidence gardé d'un lot à l'autre (textures de facteurs, paquets,
    /// couvertures) ; toutes appartiennent à l'app, aucun drawable. nil : ensemble neuf par lot.
    private let residency: MetalResidencyCache?

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), device.supportsFamily(.metal4),
              let queue = device.makeMTL4CommandQueue(),
              let commandBuffer = device.makeCommandBuffer(),
              let allocator = device.makeCommandAllocator(),
              let library = device.makeDefaultLibrary(),
              let function = library.makeFunction(name: "sidenotes_combine_marker_factors"),
              let pipeline = try? device.makeComputePipelineState(function: function),
              let screen = library.makeFunction(name: "sidenotes_combine_screen_factors"),
              let screenPipeline = try? device.makeComputePipelineState(function: screen) else { return nil }
        let descriptor = MTL4ArgumentTableDescriptor()
        descriptor.maxTextureBindCount = 3
        descriptor.maxBufferBindCount = 1
        guard let arguments = try? device.makeArgumentTable(descriptor: descriptor) else { return nil }
        self.device = device
        self.queue = queue
        self.commandBuffer = commandBuffer
        self.allocator = allocator
        self.arguments = arguments
        self.pipeline = pipeline
        self.screenPipeline = screenPipeline
        let residency = MetalResidencyCache(device: device, keepIdle: 4, capacity: 256)
        self.residency = residency
        // Chaque lot détient le permis GPU exclusif jusqu'au feedback.
        if let residency { MetalResidencyTrim.register(residency) }
    }

    func makeTexture(width: Int, height: Int, storage: MTLStorageMode = .private) -> (any MTLTexture)? {
        guard (1...1024).contains(width), (1...1024).contains(height) else { return nil }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float,
                                                                   width: width, height: height,
                                                                   mipmapped: false)
        descriptor.storageMode = storage
        descriptor.usage = [.shaderRead, .shaderWrite]
        return device.makeTexture(descriptor: descriptor)
    }

    func isCompatible(_ texture: any MTLTexture) -> Bool {
        texture.device === device && texture.textureType == .type2D &&
            texture.pixelFormat == .rgba16Float &&
            (1...1024).contains(texture.width) && (1...1024).contains(texture.height) &&
            texture.sampleCount == 1
    }

    func compose(_ operations: [Operation], vectors: [VectorOperation] = [],
                 admitted: UUID? = nil) async throws {
        guard !operations.isEmpty || !vectors.isEmpty else { return }
        let permit: UUID
        if let admitted { permit = admitted }
        else { permit = try await RenderEnergyScheduler.shared.acquire(.maintenance) }
        defer { if admitted == nil { RenderEnergyScheduler.shared.release(permit) } }
        guard RenderEnergyScheduler.shared.maySubmit(permit) else { throw Failure.cancelled }
        guard !busy else { throw Failure.busy }
        try Task.checkCancellation()
        func identity(_ texture: any MTLTexture) -> ObjectIdentifier {
            if let buffer = texture.buffer { return ObjectIdentifier(buffer) }
            return ObjectIdentifier(texture)
        }
        var inputs: Set<ObjectIdentifier> = [], outputs: Set<ObjectIdentifier> = []
        for job in operations {
            let textures = [job.base, job.delta, job.output]
            guard textures.allSatisfy({ isCompatible($0) && $0.width == job.output.width &&
                $0.height == job.output.height }), job.base.usage.contains(.shaderRead),
                job.delta.usage.contains(.shaderRead), job.output.usage.contains(.shaderWrite)
                else { throw Failure.invalidTexture }
            inputs.insert(identity(job.base))
            inputs.insert(identity(job.delta))
            guard outputs.insert(identity(job.output)).inserted else { throw Failure.aliasedTexture }
        }
        for job in vectors {
            guard isCompatible(job.output), job.output.usage.contains(.shaderWrite),
                  job.packet.buffer.device === device,
                  outputs.insert(identity(job.output)).inserted else { throw Failure.invalidTexture }
            if let coverage = job.coverage {
                let t = coverage.texture
                guard t.device === device, t.pixelFormat == .r8Unorm, t.usage.contains(.shaderRead),
                      t.width >= job.output.width, t.height >= job.output.height,
                      coverage.coverageColor != nil else { throw Failure.invalidTexture }
                inputs.insert(identity(t))
            }
            if let base = job.base {
                guard isCompatible(base), base.usage.contains(.shaderRead),
                      base.width == job.output.width, base.height == job.output.height else { throw Failure.invalidTexture }
                inputs.insert(identity(base))
            }
        }
        guard inputs.isDisjoint(with: outputs) else { throw Failure.aliasedTexture }
        if vectors.contains(where: { $0.coverage == nil }) {
            guard prepareVectorPipelines() else { throw Failure.encoding }
        }
        if vectors.contains(where: { $0.coverage != nil }) {
            guard prepareCoveragePipelines() else { throw Failure.encoding }
        }

        busy = true
        defer {
            allocator.reset()
            busy = false
        }
        let encoded = try await Self.encode(EncodingJob(device: device, commandBuffer: commandBuffer,
            allocator: allocator, arguments: arguments, pipeline: pipeline, screenPipeline: screenPipeline,
            operations: operations, vectors: vectors.map { .init(base:$0.base,output:$0.output,packet:$0.packet.buffer,coverage:$0.coverage?.texture) },
            vectorPipeline: vectorPipeline,
            vectorAppendPipeline: vectorAppendPipeline, coveragePipeline: coveragePipeline,
            coverageAppendPipeline: coverageAppendPipeline, residency: residency))
        try Task.checkCancellation()
        guard RenderEnergyScheduler.shared.maySubmit(permit) else { throw Failure.cancelled }
        let success: Bool = await withCheckedContinuation { continuation in
            let options = MTL4CommitOptions()
            options.addFeedbackHandler { feedback in continuation.resume(returning: feedback.error == nil) }
            RenderActivityCounters.shared.gpuSubmission()   // mesure d'énergie intégrée
            queue.commit([commandBuffer], options: options)
        }
        withExtendedLifetime((operations, vectors, encoded)) {}
        guard success else { throw Failure.gpu }
        guard !Task.isCancelled else { throw Failure.cancelled }
    }
    func prepareVectorPipelines() -> Bool {
        if vectorPipeline != nil, vectorAppendPipeline != nil { return true }
        guard let library = device.makeDefaultLibrary(),
              let replace = library.makeFunction(name: "sidenotes_vector_factor"),
              let append = library.makeFunction(name: "sidenotes_vector_factor_append"),
              let a = try? device.makeComputePipelineState(function: replace),
              let b = try? device.makeComputePipelineState(function: append) else { return false }
        vectorPipeline = a
        vectorAppendPipeline = b
        return true
    }

    func prepareCoveragePipelines() -> Bool {
        if coveragePipeline != nil, coverageAppendPipeline != nil { return true }
        guard let library = device.makeDefaultLibrary(),
              let replace = library.makeFunction(name: "sidenotes_r8_factor"),
              let append = library.makeFunction(name: "sidenotes_r8_factor_append"),
              let a = try? device.makeComputePipelineState(function: replace),
              let b = try? device.makeComputePipelineState(function: append) else { return false }
        coveragePipeline = a
        coverageAppendPipeline = b
        return true
    }

    // Exclusivité assurée par le permis GPU et busy jusqu'au feedback.
    // Les opérations ne contiennent que des textures Metal, pas d'objet UI.
    private struct EncodingJob: @unchecked Sendable {
        let device: any MTLDevice
        let commandBuffer: any MTL4CommandBuffer
        let allocator: any MTL4CommandAllocator
        let arguments: any MTL4ArgumentTable
        let pipeline: any MTLComputePipelineState
        let screenPipeline: any MTLComputePipelineState
        let operations: [Operation]
        let vectors: [VectorEncoding]
        let vectorPipeline: (any MTLComputePipelineState)?
        let vectorAppendPipeline: (any MTLComputePipelineState)?
        let coveragePipeline: (any MTLComputePipelineState)?
        let coverageAppendPipeline: (any MTLComputePipelineState)?
        let residency: MetalResidencyCache?
    }
    private struct Encoded: @unchecked Sendable {
        let residency: any MTLResidencySet
    }

    @concurrent nonisolated private static func encode(_ job: EncodingJob) async throws -> Encoded {
        try Task.checkCancellation()
        // Les ressources restent détenues jusqu'à la confirmation GPU.
        var allocations: [any MTLAllocation] = []
        for operation in job.operations {
            for texture in [operation.base, operation.delta, operation.output] {
                allocations.append(texture)
                if let buffer = texture.buffer { allocations.append(buffer) }
            }
        }
        for operation in job.vectors {
            allocations.append(operation.output)
            if let buffer = operation.output.buffer { allocations.append(buffer) }
            if let base = operation.base {
                allocations.append(base)
                if let buffer = base.buffer { allocations.append(buffer) }
            }
            allocations.append(operation.packet)
            if let coverage = operation.coverage { allocations.append(coverage) }
        }
        // RTI-10 : retrait sûr, chaque lot détient le permis GPU exclusif jusqu'au feedback.
        let residency: any MTLResidencySet
        if let cache = job.residency {
            residency = cache.prepare(allocations)
        } else {
            let fresh = try job.device.makeResidencySet(descriptor: MTLResidencySetDescriptor())
            for allocation in allocations { fresh.addAllocation(allocation) }
            fresh.commit()
            residency = fresh
        }
        job.commandBuffer.beginCommandBuffer(allocator: job.allocator)
        job.commandBuffer.useResidencySet(residency)
        guard let encoder = job.commandBuffer.makeComputeCommandEncoder() else {
            job.commandBuffer.endCommandBuffer()
            throw Failure.encoding
        }
        for operation in job.operations {
            let state = operation.dark ? job.screenPipeline : job.pipeline
            encoder.setComputePipelineState(state)
            let width = max(1, state.threadExecutionWidth)
            let height = max(1, min(8, state.maxTotalThreadsPerThreadgroup / width))
            let group = MTLSize(width: width, height: height, depth: 1)
            job.arguments.setTexture(operation.base.gpuResourceID, index: 0)
            job.arguments.setTexture(operation.delta.gpuResourceID, index: 1)
            job.arguments.setTexture(operation.output.gpuResourceID, index: 2)
            encoder.setArgumentTable(job.arguments)
            encoder.dispatchThreads(threadsPerGrid: MTLSize(width: operation.output.width, height: operation.output.height, depth: 1),
                                    threadsPerThreadgroup: group)
        }
        for operation in job.vectors {
            let selected = operation.coverage == nil
                ? (operation.base == nil ? job.vectorPipeline : job.vectorAppendPipeline)
                : (operation.base == nil ? job.coveragePipeline : job.coverageAppendPipeline)
            guard let state = selected else {
                encoder.endEncoding()
                job.commandBuffer.endCommandBuffer()
                throw Failure.encoding
            }
            encoder.setComputePipelineState(state)
            let width = max(1,state.threadExecutionWidth)
            let height = max(1,min(8,state.maxTotalThreadsPerThreadgroup/width))
            if let base = operation.base { job.arguments.setTexture(base.gpuResourceID,index:0) }
            if let coverage = operation.coverage { job.arguments.setTexture(coverage.gpuResourceID,index:1) }
            job.arguments.setTexture(operation.output.gpuResourceID,index:2)
            job.arguments.setAddress(operation.packet.gpuAddress,index:0)
            encoder.setArgumentTable(job.arguments)
            encoder.dispatchThreads(threadsPerGrid: MTLSize(width:operation.output.width,height:operation.output.height,depth:1),
                threadsPerThreadgroup: MTLSize(width:width,height:height,depth:1))
        }
        encoder.endEncoding()
        job.commandBuffer.endCommandBuffer()
        return Encoded(residency: residency)
    }

}
#endif
