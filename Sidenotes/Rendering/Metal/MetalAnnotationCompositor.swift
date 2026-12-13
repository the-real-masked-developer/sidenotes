#if !targetEnvironment(simulator)
import Foundation
import CoreGraphics
import Metal
import QuartzCore

/// Un compositor pour les deux plans d'annotations. Le contenu SwiftUI et
/// les objets de premier plan restent entre les plans, dans leur ordre
/// historique. Aucune capture d'écran ni lecture GPU vers CPU.
@available(iOS 26.0, macCatalyst 26.0, *)
@MainActor
final class MetalAnnotationCompositor {
    enum Failure: Error { case unavailable, obsolete, encoding, gpu }
    struct Item {
        let resource: MetalAnnotationResources.Texture
        let rect: CGRect
        var erases: Bool = false
        /// nil = source-over ; false = Multiply ; true = Screen.
        /// La destination doit être opaque (facteur neutre ou fond réel).
        var factorDark: Bool? = nil
    }

    // La sélection du moteur ne doit pas créer les queues, pipelines et
    // allocateurs Metal à l'ouverture d'une page d'encre native.
    static let hardwareSupported: Bool = {
        guard let device = MTLCreateSystemDefaultDevice() else { return false }
        return device.hasUnifiedMemory && device.supportsFamily(.metal4)
    }()
    static let shared: MetalAnnotationCompositor? = MetalAnnotationCompositor()
    let device: any MTLDevice
    private let queue: any MTL4CommandQueue
    private let command: any MTL4CommandBuffer
    private let allocator: any MTL4CommandAllocator
    private let arguments: any MTL4ArgumentTable
    private let over: any MTLRenderPipelineState
    private let erase: any MTLRenderPipelineState
    private var coveragePipeline: (any MTLRenderPipelineState)?
    private var maskClipPipeline: (any MTLRenderPipelineState)?
    private var pathErasePipeline: (any MTLRenderPipelineState)?
    private var factorBlendPipelines: [Int: any MTLRenderPipelineState] = [:]
    /// RTI-10 : sources gardées résidentes d'une présentation à l'autre (au lieu d'un ensemble neuf
    /// par image). Les drawables n'y entrent jamais : ils viennent de l'ensemble du `CAMetalLayer`.
    /// nil si sa création échoue : retour à un ensemble neuf par soumission.
    private let residency: MetalResidencyCache?
    /// Compositeur déjà créé, sans jamais le créer (la sélection du moteur ne doit rien allouer).
    private static weak var loaded: MetalAnnotationCompositor?

    private init?() {
        // Un premier geste opaque n'a pas besoin de compiler les
        // pipelines de facteurs de surlignage.
        guard let device = MTLCreateSystemDefaultDevice(), device.hasUnifiedMemory,
              device.supportsFamily(.metal4),
              let queue = device.makeMTL4CommandQueue(),
              let command = device.makeCommandBuffer(),
              let allocator = device.makeCommandAllocator(),
              let library = device.makeDefaultLibrary(),
              let vertex = library.makeFunction(name: "sidenotes_plane_vertex"),
              let fragment = library.makeFunction(name: "sidenotes_plane_fragment"),
              let maskFragment = library.makeFunction(name: "sidenotes_mask_fragment") else { return nil }
        func pipeline(erasing: Bool) -> (any MTLRenderPipelineState)? {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = vertex
            descriptor.fragmentFunction = erasing ? maskFragment : fragment
            let attachment = descriptor.colorAttachments[0]!
            attachment.pixelFormat = .bgra8Unorm
            attachment.isBlendingEnabled = true
            attachment.rgbBlendOperation = .add
            attachment.alphaBlendOperation = .add
            attachment.sourceRGBBlendFactor = erasing ? .zero : .one
            attachment.sourceAlphaBlendFactor = erasing ? .zero : .one
            attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
            attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            return try? device.makeRenderPipelineState(descriptor: descriptor)
        }
        let table = MTL4ArgumentTableDescriptor()
        table.maxTextureBindCount = 1
        table.maxBufferBindCount = 1
        guard let arguments = try? device.makeArgumentTable(descriptor: table),
              let over = pipeline(erasing: false), let erase = pipeline(erasing: true) else { return nil }
        self.device = device
        self.queue = queue
        self.command = command
        self.allocator = allocator
        self.arguments = arguments
        self.over = over
        self.erase = erase
        self.residency = MetalResidencyCache(device: device, keepIdle: 4, capacity: 512)
        Self.loaded = self
    }

    /// RTI-10 : arrière-plan ou pression mémoire. Libère les sources retenues par l'ensemble de
    /// résidence persistant. Le permis GPU exclusif garantit qu'aucune commande du compositeur
    /// n'est en vol (toutes attendent leur feedback avant de rendre le permis).
    static func trimResidencyIfLoaded() {
        guard let compositor = loaded, let residency = compositor.residency, residency.residentCount > 0 else { return }
        Task { @MainActor in
            let scheduler = RenderEnergyScheduler.shared
            guard let permit = try? await scheduler.acquire(.interactive) else { return }
            defer { scheduler.release(permit) }
            residency.removeAll()
        }
    }

    /// Le caller détient l'admission drawable jusqu'au reçu. L'attente
    /// Core Animation se fait hors du permis GPU global ; le compute peut
    /// continuer. Réacquérir le permis avant tout accès au command buffer.
    func present(layer: CAMetalLayer, size: CGSize, clear: MTLClearColor,
                 items: [Item], priority: RenderEnergyQueue.Priority = .maintenance,
                 liveColor: SIMD4<Float>? = nil,
                 pathErasure: (MetalBufferPool.Allocation, CGRect)? = nil,
                 stillCurrent: () -> Bool,
                 presented: @escaping @Sendable () -> Void) async throws {
        guard stillCurrent(), size.width > 0, size.height > 0 else { throw Failure.obsolete }
        try Task.checkCancellation()
        let acquisition = MetalDrawableAcquisition(layer: layer)
        guard let receipt = await acquisition.acquire() else { throw Failure.unavailable }
        try Task.checkCancellation()
        guard stillCurrent() else { throw Failure.obsolete }
        let scheduler = RenderEnergyScheduler.shared
        let admitted = try await scheduler.acquire(priority)
        defer { scheduler.release(admitted) }
        try Task.checkCancellation()
        guard stillCurrent(), scheduler.maySubmit(admitted) else { throw Failure.obsolete }
        let drawable = receipt.drawable
        let prepared = try preparePage(target:drawable.texture,size:size,clear:clear,items:items,
                                       liveColor:liveColor,pathErasure:pathErasure)
        defer { allocator.reset() }
        var job = prepared.job
        job.residency = residency
        job.drawableResidency = layer.residencySet
        let encoded = try await Self.encode(job)
        // L'encodage n'a pas soumis de travail. Réévaluer l'UI après
        // le changement d'exécuteur, immédiatement avant commit.
        try Task.checkCancellation()
        guard stillCurrent(), scheduler.maySubmit(admitted) else { throw Failure.obsolete }
        drawable.addPresentedHandler { _ in presented() }
        queue.waitForDrawable(drawable)
        let ok: Bool = await withCheckedContinuation { continuation in
            let options = MTL4CommitOptions()
            options.addFeedbackHandler { feedback in continuation.resume(returning: feedback.error == nil) }
            queue.commit([command], options: options)
            queue.signalDrawable(drawable)
            drawable.present()
        }
        withExtendedLifetime((items, drawable, encoded, prepared, pathErasure)) {}
        guard ok else { throw Failure.gpu }
    }
    private struct PreparedPage {
        let job: EncodingJob
        let colors: MetalBufferPool.Allocation?
    }

    /// Une seule préparation de passe pour le drawable et les vérifications
    /// de pixels hors écran. Aucun second moteur d'assemblage.
    private func preparePage(target: any MTLTexture, size: CGSize, clear: MTLClearColor,
                             items: [Item], liveColor: SIMD4<Float>?,
                             pathErasure: (MetalBufferPool.Allocation, CGRect)?) throws -> PreparedPage {
        var liveStorage: MetalBufferPool.Allocation?
        var livePipeline: (any MTLRenderPipelineState)?
        // Un même passage accepte des sources BGRA8 et plusieurs
        // couvertures R8 colorisées, sans texture de conversion.
        var colors: [SIMD4<Float>] = []
        var encodedItems: [EncodingItem] = []
        for item in items {
            let resource = item.resource
            guard resource.texture.device === device else { throw Failure.unavailable }
            let color = item.erases ? nil : resource.coverageColor
            if let liveColor, color != liveColor { throw Failure.encoding }
            if !item.erases && resource.texture.pixelFormat == .r8Unorm && color == nil { throw Failure.encoding }
            var offset: Int?
            if let color {
                if let index = colors.firstIndex(of:color) { offset = index*256 }
                else { offset = colors.count*256; colors.append(color) }
            }
            encodedItems.append(.init(texture:resource.texture,rect:item.rect,erases:item.erases,
                                      colorOffset:offset,mask:resource.persistentMask?.buffer,
                                      factorDark:item.factorDark))
        }
        if !colors.isEmpty {
            guard colors.count <= 256, let pipeline = makeCoveragePipeline(),
                  let allocation = MetalBufferPool.shared.acquire(device:device,bytes:colors.count*256) else {
                throw Failure.unavailable
            }
            for (index,color) in colors.enumerated() {
                var value = color
                withUnsafeBytes(of:&value) { raw in
                    if let p = raw.baseAddress { allocation.buffer.contents().advanced(by:index*256).copyMemory(from:p,byteCount:raw.count) }
                }
            }
            liveStorage = allocation
            livePipeline = pipeline
        }
        let clipState = encodedItems.contains { $0.mask != nil && !$0.erases } ? makeMaskClipPipeline() : nil
        if encodedItems.contains(where: { $0.mask != nil && !$0.erases }), clipState == nil { throw Failure.unavailable }
        var pathState: (any MTLRenderPipelineState)?
        if let (geometry, rect) = pathErasure {
            guard let pipeline = makePathErasePipeline() else { throw Failure.unavailable }
            pathState = pipeline
            encodedItems.append(.init(texture: nil, rect: rect, erases: true, mask: geometry.buffer))
        }
        var factorStates: [Int: any MTLRenderPipelineState] = [:]
        for item in encodedItems {
            guard let dark = item.factorDark else { continue }
            guard !item.erases, item.mask == nil, clear.alpha == 1,
                  let pipeline = makeFactorBlendPipeline(dark:dark,coverage:item.colorOffset != nil) else {
                throw Failure.encoding
            }
            factorStates[Self.factorPipelineKey(dark:dark,coverage:item.colorOffset != nil)] = pipeline
        }
        let pass = EncodingPass(target: target, size: size, clear: clear, items: encodedItems)
        let job = EncodingJob(device: device, command: command, allocator: allocator, arguments: arguments,
                              over: over, erase: erase, coverage: livePipeline, colors: liveStorage?.buffer,
                              maskClip: clipState, pathErase: pathState, factorBlends: factorStates, passes: [pass])
        return PreparedPage(job: job, colors: liveStorage)
    }

    /// Même passe que present(), sans acquisition de drawable. Utilisé
    /// par les tests physiques de parité du plan complet.
    func composePage(output: MetalAnnotationResources.Texture, size: CGSize, clear: MTLClearColor,
                     items: [Item], stillCurrent: () -> Bool) async throws {
        let target = output.texture
        guard target.device === device, target.pixelFormat == .bgra8Unorm,
              target.textureType == .type2D, target.sampleCount == 1,
              target.usage.contains(.renderTarget), size.width.isFinite, size.height.isFinite,
              size.width > 0, size.height > 0, !items.isEmpty,
              items.allSatisfy({ $0.resource.texture !== target }), stillCurrent() else {
            throw Failure.encoding
        }
        let scheduler = RenderEnergyScheduler.shared
        let permit = try await scheduler.acquire(.maintenance)
        defer { scheduler.release(permit) }
        try Task.checkCancellation()
        guard stillCurrent(), scheduler.maySubmit(permit) else { throw Failure.obsolete }
        let prepared = try preparePage(target:target,size:size,clear:clear,items:items,
                                       liveColor:nil,pathErasure:nil)
        defer { allocator.reset() }
        var job = prepared.job
        job.residency = residency
        let encoded = try await Self.encode(job)
        try Task.checkCancellation()
        guard stillCurrent(), scheduler.maySubmit(permit) else { throw Failure.obsolete }
        let ok: Bool = await withCheckedContinuation { continuation in
            let options = MTL4CommitOptions()
            options.addFeedbackHandler { feedback in continuation.resume(returning: feedback.error == nil) }
            queue.commit([command], options: options)
        }
        withExtendedLifetime((output,items,prepared,encoded)) {}
        guard ok else { throw Failure.gpu }
        try Task.checkCancellation()
        guard stillCurrent() else { throw Failure.obsolete }
    }

    /// RTI-03 : composition hors écran, sans acquisition de drawable et
    /// sans nouvelle queue/pipeline. Le même blend prémultiplié est utilisé.
    struct InkTilePass {
        let output: MetalAnnotationResources.Texture
        let inputs: [MetalAnnotationResources.Texture]
        var pathErasure: (MetalBufferPool.Allocation, CGRect)? = nil
    }

    func composeInkTiles(_ passes: [InkTilePass], admitted: UUID? = nil,
                         stillCurrent: () -> Bool) async throws {
        guard !passes.isEmpty, passes.count <= 4, stillCurrent() else { throw Failure.obsolete }
        let targets = Set(passes.map { ObjectIdentifier($0.output.texture) })
        guard targets.count == passes.count else { throw Failure.encoding }
        var encodedPasses: [EncodingPass] = []
        var coverageColors: [SIMD4<Float>] = []
        // 256 octets par constante : alignement conservateur des adresses
        // Metal, un seul buffer en vol, uniquement si une source R8 existe.
        let colorStride = 256
        for pass in passes {
            let target = pass.output.texture
            guard target.device === device, target.pixelFormat == .bgra8Unorm,
                  target.textureType == .type2D, target.sampleCount == 1,
                  target.usage.contains(.renderTarget), target.width == target.height,
                  pass.inputs.allSatisfy({ input in
                      let t = input.texture
                      return t.device === device && input.isInkLayer &&
                          LiveStrokeCacheTransfer.validPlacement(input.tilePlacement ?? CGRect(x: 0,y: 0,width: target.width,height: target.height),
                            width: t.width, height: t.height, edge: target.width) &&
                          t.textureType == .type2D && t.sampleCount == 1 &&
                          t.usage.contains(.shaderRead) && !targets.contains(ObjectIdentifier(t))
                  }) else { throw Failure.encoding }
            let size = CGSize(width: target.width, height: target.height)
            let rect = CGRect(origin: .zero, size: size)
            var items: [EncodingItem] = []
            for input in pass.inputs {
                let offset = input.coverageColor.map { color -> Int in
                    let value = coverageColors.count * colorStride
                    coverageColors.append(color)
                    return value
                }
                items.append(.init(texture: input.texture, rect: input.tilePlacement ?? rect, erases: false, colorOffset: offset,
                                   mask: input.persistentMask?.buffer))
            }
            if let (geometry, region) = pass.pathErasure {
                guard geometry.buffer.device === device else { throw Failure.encoding }
                items.append(.init(texture: nil, rect: region, erases: true, mask: geometry.buffer))
            }
            encodedPasses.append(EncodingPass(target: target, size: size,
                clear: MTLClearColorMake(0, 0, 0, 0), items: items))
        }
        let scheduler = RenderEnergyScheduler.shared
        let permit: UUID
        if let admitted { permit = admitted }
        else { permit = try await scheduler.acquire(.maintenance) }
        defer { if admitted == nil { scheduler.release(permit) } }
        try Task.checkCancellation()
        guard stillCurrent(), scheduler.maySubmit(permit) else { throw Failure.obsolete }
        var colorStorage: MetalBufferPool.Allocation?
        var coverageState: (any MTLRenderPipelineState)?
        if !coverageColors.isEmpty {
            guard let state = makeCoveragePipeline(),
                  let allocation = MetalBufferPool.shared.acquire(device: device,
                      bytes: coverageColors.count * colorStride) else { throw Failure.unavailable }
            for (index, color) in coverageColors.enumerated() {
                var value = color
                withUnsafeBytes(of: &value) { raw in
                    if let address = raw.baseAddress {
                        allocation.buffer.contents().advanced(by: index * colorStride)
                            .copyMemory(from: address, byteCount: raw.count)
                    }
                }
            }
            colorStorage = allocation
            coverageState = state
        }
        var maskState: (any MTLRenderPipelineState)?
        if encodedPasses.contains(where: { $0.items.contains { $0.mask != nil && !$0.erases } }) {
            guard let state = makeMaskClipPipeline() else { throw Failure.unavailable }
            maskState = state
        }
        var pathState: (any MTLRenderPipelineState)?
        if encodedPasses.contains(where: { $0.items.contains { $0.mask != nil && $0.erases } }) {
            guard let state = makePathErasePipeline() else { throw Failure.unavailable }
            pathState = state
        }
        var job = EncodingJob(device: device, command: command, allocator: allocator, arguments: arguments,
                              over: over, erase: erase, coverage: coverageState, colors: colorStorage?.buffer,
                              maskClip: maskState, pathErase: pathState, passes: encodedPasses)
        job.residency = residency
        defer { allocator.reset() }
        let encoded = try await Self.encode(job)
        try Task.checkCancellation()
        guard stillCurrent(), scheduler.maySubmit(permit) else { throw Failure.obsolete }
        let ok: Bool = await withCheckedContinuation { continuation in
            let options = MTL4CommitOptions()
            options.addFeedbackHandler { feedback in continuation.resume(returning: feedback.error == nil) }
            queue.commit([command], options: options)
        }
        withExtendedLifetime((passes, encoded, colorStorage)) {}
        guard ok else { throw Failure.gpu }
        try Task.checkCancellation()
        guard stillCurrent() else { throw Failure.obsolete }
    }

    private func makeCoveragePipeline() -> (any MTLRenderPipelineState)? {
        if let coveragePipeline { return coveragePipeline }
        guard let library = device.makeDefaultLibrary(),
              let vertex = library.makeFunction(name: "sidenotes_plane_vertex"),
              let fragment = library.makeFunction(name: "sidenotes_coverage_fragment") else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = .bgra8Unorm
        attachment.isBlendingEnabled = true
        attachment.rgbBlendOperation = .add
        attachment.alphaBlendOperation = .add
        attachment.sourceRGBBlendFactor = .one
        attachment.sourceAlphaBlendFactor = .one
        attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
        attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        let state = try? device.makeRenderPipelineState(descriptor: descriptor)
        coveragePipeline = state
        return state
    }

    nonisolated private static func factorPipelineKey(dark: Bool, coverage: Bool) -> Int {
        (dark ? 2 : 0) + (coverage ? 1 : 0)
    }

    /// Sur fond opaque, une couleur prémultipliée S = C*a :
    /// Multiply = D*S + D*(1-a), Screen = S*(1-D)+D.
    /// Les facteurs opaques RGBA16F empruntent la même équation (a=1).
    private func makeFactorBlendPipeline(dark: Bool, coverage: Bool) -> (any MTLRenderPipelineState)? {
        let key = Self.factorPipelineKey(dark:dark,coverage:coverage)
        if let state = factorBlendPipelines[key] { return state }
        guard let library = device.makeDefaultLibrary(),
              let vertex = library.makeFunction(name:"sidenotes_plane_vertex"),
              let fragment = library.makeFunction(name:coverage ? "sidenotes_coverage_fragment" : "sidenotes_plane_fragment")
              else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = .bgra8Unorm
        attachment.isBlendingEnabled = true
        attachment.rgbBlendOperation = .add
        attachment.alphaBlendOperation = .add
        attachment.sourceRGBBlendFactor = dark ? .oneMinusDestinationColor : .destinationColor
        attachment.destinationRGBBlendFactor = dark ? .one : .oneMinusSourceAlpha
        attachment.sourceAlphaBlendFactor = .zero
        attachment.destinationAlphaBlendFactor = .one
        guard let state = try? device.makeRenderPipelineState(descriptor:descriptor) else { return nil }
        factorBlendPipelines[key] = state
        return state
    }

    private func makeMaskClipPipeline() -> (any MTLRenderPipelineState)? {
        if let maskClipPipeline { return maskClipPipeline }
        guard let library = device.makeDefaultLibrary(),
              let vertex = library.makeFunction(name: "sidenotes_plane_vertex"),
              let fragment = library.makeFunction(name: "sidenotes_persistent_mask_fragment") else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = .bgra8Unorm
        attachment.isBlendingEnabled = true
        attachment.sourceRGBBlendFactor = .one
        attachment.sourceAlphaBlendFactor = .one
        attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
        attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        let state = try? device.makeRenderPipelineState(descriptor: descriptor)
        maskClipPipeline = state
        return state
    }

    private func makePathErasePipeline() -> (any MTLRenderPipelineState)? {
        if let pathErasePipeline { return pathErasePipeline }
        guard let library = device.makeDefaultLibrary(),
              let vertex = library.makeFunction(name: "sidenotes_plane_vertex"),
              let fragment = library.makeFunction(name: "sidenotes_path_erase_fragment") else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = .bgra8Unorm
        attachment.isBlendingEnabled = true
        attachment.sourceRGBBlendFactor = .zero
        attachment.sourceAlphaBlendFactor = .zero
        attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
        attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        let state = try? device.makeRenderPipelineState(descriptor: descriptor)
        pathErasePipeline = state
        return state
    }

    // Pont étroit pour l'emprunt EXCLUSIF des objets Metal d'encodage.
    // Le permis global est détenu jusqu'au reçu GPU. Aucun UIKit, aucun
    // propriétaire de cache, aucune mutation concurrente des textures.
    private struct EncodingItem {
        let texture: (any MTLTexture)?
        let rect: CGRect
        let erases: Bool
        var colorOffset: Int? = nil
        var mask: (any MTLBuffer)? = nil
        var factorDark: Bool? = nil
    }
    private struct EncodingPass {
        let target: any MTLTexture
        let size: CGSize
        let clear: MTLClearColor
        let items: [EncodingItem]
    }
    private struct EncodingJob: @unchecked Sendable {
        let device: any MTLDevice
        let command: any MTL4CommandBuffer
        let allocator: any MTL4CommandAllocator
        let arguments: any MTL4ArgumentTable
        let over: any MTLRenderPipelineState
        let erase: any MTLRenderPipelineState
        let coverage: (any MTLRenderPipelineState)?
        let colors: (any MTLBuffer)?
        var maskClip: (any MTLRenderPipelineState)? = nil
        var pathErase: (any MTLRenderPipelineState)? = nil
        var factorBlends: [Int: any MTLRenderPipelineState] = [:]
        let passes: [EncodingPass]
        /// RTI-10 : ensemble persistant des sources (nil : ensemble neuf, chemin historique).
        var residency: MetalResidencyCache? = nil
        /// RTI-10 : drawables du `CAMetalLayer` cible ; les cibles ne passent alors pas par l'ensemble persistant.
        var drawableResidency: (any MTLResidencySet)? = nil
    }
    private struct Encoded: @unchecked Sendable {
        let residency: any MTLResidencySet
    }

    @concurrent nonisolated private static func encode(_ job: EncodingJob) async throws -> Encoded {
        try Task.checkCancellation()
        var allocations: [any MTLAllocation] = []
        for pass in job.passes {
            if job.drawableResidency == nil {
                allocations.append(pass.target)
                if let buffer = pass.target.buffer { allocations.append(buffer) }
            }
            for item in pass.items {
                if let texture = item.texture {
                    allocations.append(texture)
                    if let buffer = texture.buffer { allocations.append(buffer) }
                }
                if let mask = item.mask { allocations.append(mask) }
            }
        }
        if let colors = job.colors { allocations.append(colors) }
        // RTI-10 : retirer d'anciennes sources est sûr ici, car toute soumission du compositeur
        // détient le permis GPU exclusif et attend son feedback avant de le rendre.
        let residency: any MTLResidencySet
        if let cache = job.residency {
            residency = cache.prepare(allocations)
        } else {
            let fresh = try job.device.makeResidencySet(descriptor: MTLResidencySetDescriptor())
            for allocation in allocations { fresh.addAllocation(allocation) }
            fresh.commit()
            residency = fresh
        }
        job.command.beginCommandBuffer(allocator: job.allocator)
        job.command.useResidencySet(residency)
        if let drawables = job.drawableResidency { job.command.useResidencySet(drawables) }
        for work in job.passes {
            let pass = MTL4RenderPassDescriptor()
            pass.colorAttachments[0].texture = work.target
            pass.colorAttachments[0].loadAction = .clear
            pass.colorAttachments[0].storeAction = .store
            pass.colorAttachments[0].clearColor = work.clear
            guard let encoder = job.command.makeRenderCommandEncoder(descriptor: pass, options: []) else {
                job.command.endCommandBuffer()
                throw Failure.encoding
            }
            let sx = CGFloat(work.target.width) / work.size.width
            let sy = CGFloat(work.target.height) / work.size.height
            for item in work.items {
                let rect = item.rect
                guard !rect.isEmpty, rect.minX.isFinite, rect.minY.isFinite,
                      rect.maxX.isFinite, rect.maxY.isFinite else { continue }
                if let dark = item.factorDark {
                    let key = factorPipelineKey(dark:dark,coverage:item.colorOffset != nil)
                    guard let pipeline = job.factorBlends[key] else {
                        encoder.endEncoding()
                        job.command.endCommandBuffer()
                        throw Failure.encoding
                    }
                    encoder.setRenderPipelineState(pipeline)
                    if let offset = item.colorOffset, let colors = job.colors {
                        job.arguments.setAddress(colors.gpuAddress+UInt64(offset),index:0)
                    }
                } else if let mask = item.mask {
                    guard let pipeline = item.erases ? job.pathErase : job.maskClip else {
                        encoder.endEncoding()
                        job.command.endCommandBuffer()
                        throw Failure.encoding
                    }
                    encoder.setRenderPipelineState(pipeline)
                    job.arguments.setAddress(mask.gpuAddress, index: 0)
                } else if let offset = item.colorOffset {
                    guard let pipeline = job.coverage, let colors = job.colors else {
                        encoder.endEncoding()
                        job.command.endCommandBuffer()
                        throw Failure.encoding
                    }
                    encoder.setRenderPipelineState(pipeline)
                    job.arguments.setAddress(colors.gpuAddress + UInt64(offset), index: 0)
                } else {
                    encoder.setRenderPipelineState(item.erases ? job.erase : job.over)
                }
                encoder.setViewport(MTLViewport(originX: Double(rect.minX * sx), originY: Double(rect.minY * sy),
                                                width: Double(rect.width * sx), height: Double(rect.height * sy),
                                                znear: 0, zfar: 1))
                if let texture = item.texture { job.arguments.setTexture(texture.gpuResourceID, index: 0) }
                encoder.setArgumentTable(job.arguments, stages: .fragment)
                encoder.drawPrimitives(primitiveType: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: 1)
            }
            encoder.endEncoding()
        }
        job.command.endCommandBuffer()
        return Encoded(residency: residency)
    }

}
#endif
