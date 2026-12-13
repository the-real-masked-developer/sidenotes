#if !targetEnvironment(simulator)
import Foundation
import Metal
import CoreGraphics

/// RTI-02 : couverture R8 dérivée d'un geste. Une seule soumission en
/// vol, stockage GPU privé, aucune lecture CPU en production. L'aperçu
/// expérimental conserve le modèle PencilKit comme référence finale.
@available(iOS 26.0, macCatalyst 26.0, *)
@MainActor
final class LiveStrokeRenderer {
    enum Failure: Error { case unavailable, invalidGeometry, budget, busy, obsolete, encoding, gpu }

    /// Format d'une texture R8 réutilisable (taille exacte et mode de stockage).
    fileprivate struct SurfaceKey: Hashable, Sendable {
        let width: Int
        let height: Int
        let storage: UInt
    }
    /// Texture et lease restent ensemble, y compris au repos dans la réserve.
    fileprivate struct Recycled {
        let texture: any MTLTexture
        let lease: MarkerSurfaceBudget.Lease
    }
    fileprivate typealias SurfaceHandle = RenderPooled<SurfaceKey, Recycled>
    /// RTI-08 : la texture revient à la réserve quand plus aucune tuile, couverture publiée ni
    /// commande en vol ne retient son propriétaire. Elle est entièrement réécrite avant d'être publiée.
    private struct Surface {
        let handle: SurfaceHandle
        var texture: any MTLTexture { handle.item.texture }
    }
    /// RTI-08 : réserve partagée entre gestes. Bornée par le profil d'énergie (vidée en arrière-plan
    /// et sous pression mémoire) ; les textures au repos gardent leur lease dans le budget global.
    private static let surfacePool = RenderResourcePool<SurfaceKey, Recycled>(
        byteLimit: 2 * 1024 * 1024, countLimit: 64)

    /// Appelé par `RenderEnergyEnvironment` à chaque changement de profil.
    static func setIdleSurfaceLimit(_ bytes: Int) {
        let evicted = surfacePool.setByteLimit(min(bytes, 2 * 1024 * 1024))
        withExtendedLifetime(evicted) {}
    }
    private struct Tile {
        var stable: Surface?
        var preview: Surface?
        var displayed: Surface? { preview ?? stable }
    }
    private struct Header {
        let geometry: SIMD4<UInt32>
        let flags: SIMD4<UInt32>
    }
    private struct Dispatch {
        let previous: any MTLTexture
        let stable: any MTLTexture
        let preview: any MTLTexture
        /// Début du bloc en-tête + segments de cette tuile dans le tampon de segments partagé.
        let offset: Int
        let width: Int
        let height: Int
    }
    private struct EncodingJob: @unchecked Sendable {
        let device: any MTLDevice
        let command: any MTL4CommandBuffer
        let allocator: any MTL4CommandAllocator
        let table: any MTL4ArgumentTable
        let pipeline: any MTLComputePipelineState
        let buffer: any MTLBuffer
        let residency: MetalResidencyCache?
        let dispatches: [Dispatch]
    }
    private struct Encoded: @unchecked Sendable { let residency: any MTLResidencySet }

    private struct Backend {
        let device: any MTLDevice
        let queue: any MTL4CommandQueue
        let pipeline: any MTLComputePipelineState
    }
    // Lazy : ni le mode Normal ni la navigation ne compilent ce pipeline.
    // Les gestes suivants réutilisent le pipeline et la queue.
    private static let backend: Backend? = {
        guard let device = MTLCreateSystemDefaultDevice(), device.hasUnifiedMemory,
              device.supportsFamily(.metal4), let queue = device.makeMTL4CommandQueue(),
              let library = device.makeDefaultLibrary(),
              let function = library.makeFunction(name: "sidenotes_live_stroke"),
              let pipeline = try? device.makeComputePipelineState(function: function) else { return nil }
        return Backend(device: device, queue: queue, pipeline: pipeline)
    }()

    let device: any MTLDevice
    let grid: RenderTileGrid
    private let budget: MarkerSurfaceBudget
    private let storageMode: MTLStorageMode
    private let queue: any MTL4CommandQueue
    private let command: any MTL4CommandBuffer
    private let allocator: any MTL4CommandAllocator
    private let table: any MTL4ArgumentTable
    private let pipeline: any MTLComputePipelineState
    private let dummies: [Surface]
    private var plan: LiveStrokePlan
    private var tiles: [RenderTile: Tile] = [:]
    /// RTI-08 : un seul tampon de segments par geste, réutilisé à chaque image. Sûr : une seule
    /// mise à jour à la fois (`busy`) et chacune attend la fin du GPU avant de rendre la main.
    private var staging: MetalBufferPool.Allocation?
    /// RTI-09 : un ensemble de résidence par geste, mis à jour seulement quand ses textures
    /// changent (nil si sa création échoue : retour à un ensemble neuf par soumission).
    private let residency: MetalResidencyCache?
    private var generation = UUID()
    private var busy = false
    private(set) var submissions = 0
    private(set) var encodedTiles = 0
    var settledCount: Int { plan.settledCount }

    /// .shared n'est employé que par les tests physiques qui comparent les
    /// octets après confirmation GPU ; en fonctionnement normal .private.
    init?(grid: RenderTileGrid, budget: MarkerSurfaceBudget = .shared,
          storageMode: MTLStorageMode = .private, smoothCurves: Bool = false) {
        guard let backend = Self.backend,
              let command = backend.device.makeCommandBuffer(),
              let allocator = backend.device.makeCommandAllocator() else { return nil }
        let device = backend.device
        let queue = backend.queue
        let pipeline = backend.pipeline
        let descriptor = MTL4ArgumentTableDescriptor()
        descriptor.maxTextureBindCount = 3
        descriptor.maxBufferBindCount = 2
        guard let table = try? device.makeArgumentTable(descriptor: descriptor) else { return nil }
        var dummies: [Surface] = []
        for _ in 0..<3 {
            guard let surface = Self.makeSurface(device: device, width: 1, height: 1,
                                                storage: storageMode, budget: budget) else { return nil }
            dummies.append(surface)
        }
        self.device = device
        self.grid = grid
        self.budget = budget
        self.storageMode = storageMode
        self.queue = queue
        self.command = command
        self.allocator = allocator
        self.table = table
        self.pipeline = pipeline
        self.dummies = dummies
        let residency = MetalResidencyCache(device: device)
        self.residency = residency
        // Chaque mise à jour détient le permis GPU exclusif jusqu'au feedback.
        if let residency { MetalResidencyTrim.register(residency) }
        self.plan = LiveStrokePlan(grid: grid, smoothCurves: smoothCurves)
    }

    private static func makeSurface(device: any MTLDevice, width: Int, height: Int,
                                    storage: MTLStorageMode, budget: MarkerSurfaceBudget) -> Surface? {
        let key = SurfaceKey(width: width, height: height, storage: storage.rawValue)
        // Seul le budget global partage la réserve (les tests physiques gardent leur propre budget).
        let pool: RenderResourcePool<SurfaceKey, Recycled>? = budget === MarkerSurfaceBudget.shared ? surfacePool : nil
        if let pool, let recycled = pool.take(key) {
            if recycled.texture.device === device, recycled.texture.width == width, recycled.texture.height == height {
                return Surface(handle: SurfaceHandle(item: recycled, key: key, bytes: recycled.lease.bytes, pool: pool))
            }
            // Autre device (jamais en pratique) : la texture est simplement libérée.
        }
        guard budget.canAcquire(width * height) else { return nil }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm,
                                                                  width: width, height: height, mipmapped: false)
        descriptor.storageMode = storage
        descriptor.usage = [.shaderRead, .shaderWrite]
        guard let texture = device.makeTexture(descriptor: descriptor),
              let lease = budget.acquire(max(width * height, texture.allocatedSize)) else { return nil }
        return Surface(handle: SurfaceHandle(item: Recycled(texture: texture, lease: lease), key: key,
                                             bytes: lease.bytes, pool: pool))
    }

    /// Tampon de segments d'au moins `bytes` octets, réutilisé tant qu'il suffit. Capacité arrondie à
    /// une puissance de deux (≥ 4 Kio) pour que la réserve de tampons le resserve d'un geste à l'autre.
    private func stagingBuffer(bytes: Int) -> (any MTLBuffer)? {
        if let staging, staging.buffer.length >= bytes { return staging.buffer }
        guard bytes > 0, bytes <= 64 * 1024 * 1024 else { return nil }
        var capacity = 4096
        while capacity < bytes { capacity *= 2 }
        staging = nil                      // l'ancien tampon retourne à la réserve avant d'en demander un autre
        guard let allocation = MetalBufferPool.shared.acquire(device: device, bytes: capacity, budget: budget) else { return nil }
        staging = allocation
        return allocation.buffer
    }

    /// Une texture exposée est immuable ; le lease accompagne la texture
    /// jusqu'au consommateur. Pas de propriété sur la texture seule.
    struct Coverage {
        let texture: any MTLTexture
        /// Propriétaire de la texture (réserve RTI-08) : tant qu'il vit, la texture n'est jamais réutilisée.
        fileprivate let owner: AnyObject

        /// Transfert de propriété dérivée vers RTI-03 : la même texture R8
        /// et le même lease, sans colorisation CPU ni copie intermédiaire.
        @MainActor
        func inkLayer(color: SIMD4<Float>, tilePlacement: CGRect? = nil) -> MetalAnnotationResources.Texture? {
            guard texture.pixelFormat == .r8Unorm,
                  [color.x, color.y, color.z, color.w].allSatisfy({ $0.isFinite && (0...1).contains($0) }) else { return nil }
            return MetalAnnotationResources.Texture(texture: texture, owner: owner, coverageColor: color,
                                                    tilePlacement: tilePlacement)
        }
    }

    /// Ne jamais enregistrer la queue provisoire dans le cache de page.
    /// Le caller doit avoir promu tous les échantillons réels avant handoff.
    func settledCoverage(for key: RenderTile) -> Coverage? {
        tiles[key]?.stable.map { Coverage(texture: $0.texture, owner: $0.handle) }
    }

    var visibleTiles: [RenderTile] {
        tiles.keys.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
    }

    func coverage(for key: RenderTile) -> Coverage? {
        tiles[key]?.displayed.map { Coverage(texture: $0.texture, owner: $0.handle) }
    }

    func reset() {
        generation = UUID()
        plan = LiveStrokePlan(grid: grid, smoothCurves: plan.smoothCurves)
        tiles.removeAll()
    }

    /// Le caller doit conserver les points non confirmés, et réessayer
    /// sur l'événement suivant, jamais avec un timer. En cas d'échec,
    /// ni le plan ni la texture publiée n'avancent.
    @discardableResult
    func update(appending points: [LiveStrokePoint], tail: [LiveStrokePoint]) async throws -> Set<RenderTile> {
        guard !busy else { throw Failure.busy }
        var next = plan
        guard let updates = next.update(appending: points, tail: tail) else { throw Failure.invalidGeometry }
        guard !updates.isEmpty else {
            // Les nouveaux points peuvent être entièrement hors viewport.
            plan = next
            return []
        }
        busy = true
        defer { busy = false }
        let token = generation
        let scheduler = RenderEnergyScheduler.shared
        let permit = try await scheduler.acquire(.interactive)
        defer { scheduler.release(permit) }
        try Task.checkCancellation()
        guard token == generation, scheduler.maySubmit(permit) else { throw Failure.obsolete }

        var proposed: [RenderTile: Tile] = [:]
        var dispatches: [Dispatch] = []
        var retained: [Surface] = []
        // RTI-08 : tous les blocs (en-tête + segments) dans un seul tampon réutilisé. Chaque bloc
        // commence à un multiple de 256 octets : au-delà de l'alignement float4, la règle la plus
        // stricte d'un tampon constant, pour un surcoût de quelques octets par tuile.
        let headerSize = MemoryLayout<Header>.stride
        let segmentSize = MemoryLayout<LiveStrokeSegment>.stride
        func aligned(_ bytes: Int) -> Int { (bytes + 255) / 256 * 256 }
        var totalBytes = 0
        for change in updates where !change.append.isEmpty || !change.tail.isEmpty {
            totalBytes += aligned(headerSize + (change.append.count + change.tail.count) * segmentSize)
        }
        let buffer: (any MTLBuffer)? = totalBytes > 0 ? stagingBuffer(bytes: totalBytes) : nil
        if totalBytes > 0, buffer == nil { throw Failure.budget }
        var offset = 0
        for change in updates {
            guard let rect = grid.rect(for: change.tile) else { throw Failure.invalidGeometry }
            let width = Int(rect.width), height = Int(rect.height)
            let previous = tiles[change.tile]?.stable
            var tile = Tile(stable: previous, preview: nil)
            if let previous { retained.append(previous) }
            let writeStable = !change.append.isEmpty
            let writePreview = !change.tail.isEmpty
            if writeStable {
                guard let surface = Self.makeSurface(device: device, width: width, height: height,
                                                      storage: storageMode, budget: budget) else { throw Failure.budget }
                tile.stable = surface
            }
            if writePreview {
                guard let surface = Self.makeSurface(device: device, width: width, height: height,
                                                      storage: storageMode, budget: budget) else { throw Failure.budget }
                tile.preview = surface
            }
            proposed[change.tile] = tile
            // Une queue retirée sans nouveau segment ne demande aucune
            // commande : réafficher le préfixe déjà validé, ou rien.
            guard writeStable || writePreview else { continue }
            let segments = change.append + change.tail
            let byteCount = headerSize + segments.count * segmentSize
            guard let buffer, offset >= 0, offset + byteCount <= buffer.length else { throw Failure.encoding }
            var header = Header(geometry: SIMD4(UInt32(rect.minX), UInt32(rect.minY),
                                                UInt32(change.append.count), UInt32(change.tail.count)),
                                flags: SIMD4(previous == nil ? 0 : 1, writeStable ? 1 : 0, writePreview ? 1 : 0, 0))
            let block = buffer.contents().advanced(by: offset)
            withUnsafeBytes(of: &header) { raw in
                if let address = raw.baseAddress { block.copyMemory(from: address, byteCount: raw.count) }
            }
            segments.withUnsafeBufferPointer { ptr in
                if let address = ptr.baseAddress {
                    block.advanced(by: headerSize)
                        .copyMemory(from: UnsafeRawPointer(address), byteCount: byteCount - headerSize)
                }
            }
            let stableTarget: any MTLTexture
            if writeStable {
                guard let surface = tile.stable else { throw Failure.encoding }
                stableTarget = surface.texture
            } else {
                stableTarget = dummies[1].texture
            }
            dispatches.append(Dispatch(previous: previous?.texture ?? dummies[0].texture,
                                        stable: stableTarget,
                                        preview: tile.preview?.texture ?? dummies[2].texture,
                                        offset: offset, width: width, height: height))
            offset += aligned(byteCount)
        }

        // Les surfaces anciennes et nouvelles restent vivantes pendant le
        // feedback, même si reset/fermeture survient entre deux await.
        defer { withExtendedLifetime((retained, proposed, dispatches)) {} }
        if !dispatches.isEmpty, let buffer {
            defer { allocator.reset() }
            let encoded = try await Self.encode(EncodingJob(device: device, command: command,
                allocator: allocator, table: table, pipeline: pipeline, buffer: buffer,
                residency: residency, dispatches: dispatches))
            try Task.checkCancellation()
            guard token == generation, scheduler.maySubmit(permit) else { throw Failure.obsolete }
            submissions += 1
            encodedTiles += dispatches.count
            let success: Bool = await withCheckedContinuation { continuation in
                let options = MTL4CommitOptions()
                options.addFeedbackHandler { feedback in continuation.resume(returning: feedback.error == nil) }
                RenderActivityCounters.shared.gpuSubmission()   // mesure d'énergie intégrée
                queue.commit([command], options: options)
            }
            withExtendedLifetime(encoded) {}
            guard success else { throw Failure.gpu }
        }
        try Task.checkCancellation()
        guard token == generation, scheduler.maySubmit(permit) else { throw Failure.obsolete }
        for (key, tile) in proposed {
            if tile.displayed == nil { tiles.removeValue(forKey: key) }
            else { tiles[key] = tile }
        }
        plan = next
        return Set(proposed.keys)
    }

    @concurrent nonisolated private static func encode(_ job: EncodingJob) async throws -> Encoded {
        try Task.checkCancellation()
        var allocations: [any MTLAllocation] = [job.buffer]
        for item in job.dispatches {
            allocations.append(item.previous)
            allocations.append(item.stable)
            allocations.append(item.preview)
        }
        // RTI-09 : sûr de retirer d'anciennes textures ici, car la soumission précédente de ce
        // geste est terminée côté GPU (mises à jour sérialisées, feedback attendu).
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
        guard let encoder = job.command.makeComputeCommandEncoder() else {
            job.command.endCommandBuffer()
            throw Failure.encoding
        }
        encoder.setComputePipelineState(job.pipeline)
        let x = max(1, job.pipeline.threadExecutionWidth)
        let y = max(1, min(8, job.pipeline.maxTotalThreadsPerThreadgroup / x))
        for item in job.dispatches {
            job.table.setTexture(item.previous.gpuResourceID, index: 0)
            job.table.setTexture(item.stable.gpuResourceID, index: 1)
            job.table.setTexture(item.preview.gpuResourceID, index: 2)
            let base = job.buffer.gpuAddress + UInt64(item.offset)
            job.table.setAddress(base, index: 0)
            job.table.setAddress(base + UInt64(MemoryLayout<Header>.stride), index: 1)
            encoder.setArgumentTable(job.table)
            encoder.dispatchThreads(threadsPerGrid: MTLSize(width: item.width, height: item.height, depth: 1),
                                    threadsPerThreadgroup: MTLSize(width: x, height: y, depth: 1))
        }
        encoder.endEncoding()
        job.command.endCommandBuffer()
        return Encoded(residency: residency)
    }
}
#endif
