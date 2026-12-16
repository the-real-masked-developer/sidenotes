import Foundation
import CoreGraphics

func require(_ value: @autoclosure () -> Bool, _ label: String) {
    guard value() else { fatalError(label) }
}
let grid = RenderTileGrid(width: 600, height: 600)!
require(grid.tiles(intersecting: CGRect(x: 0, y: 0, width: 256, height: 256)) == [.init(x: 0, y: 0)], "half-open edges")
require(grid.rect(for: .init(x: 2, y: 2)) == CGRect(x: 512, y: 512, width: 88, height: 88), "partial tile")
require(grid.tiles(intersecting: CGRect(x: -10, y: -10, width: 5, height: 5)).isEmpty, "outside")
require(grid.changed(from: CGRect(x: 1, y: 1, width: 2, height: 2),
                     to: CGRect(x: 555, y: 555, width: 2, height: 2), padding: 1).count == 2, "sparse move")
require(grid.changed(from: .infinite, to: nil, padding: 1).count == 9, "invalid geometry conservative fallback")
let page = UUID(), scene = UUID()
let a = RenderTileAddress(page: page, scene: scene, tile: .init(x: 0, y: 0))
let b = RenderTileAddress(page: page, scene: scene, tile: .init(x: 2, y: 2))
var demand = RenderDemand()
require(!demand.hasWork && demand.begin(maxTiles: 2) == nil, "idle")
demand.setVisible([a,b])
let first = demand.begin(maxTiles: 2)!
require(demand.begin(maxTiles: 2) == nil, "single flight")
demand.invalidate([a])
require(demand.complete(first, succeeded: [a,b]) == [b], "stale completion")
let next = demand.begin(maxTiles: 2)!
require(Set(next.versions.keys) == [a], "only changed")
demand.setActive(false)
require(demand.complete(next, succeeded: [a]).isEmpty && !demand.hasWork, "background")
demand.setActive(true)
let resumed = demand.begin(maxTiles: 2)!
require(demand.complete(resumed, succeeded: [a,b]) == [a,b], "resume")
require(!demand.hasWork, "restored idle")
demand.setVisible([b])
demand.invalidate([a])
require(!demand.hasWork, "no offscreen work")
demand.setVisible([a,b])
let returned = demand.begin(maxTiles: 2)!
require(Set(returned.versions.keys) == [a], "rebuild returning tile")
require(demand.complete(returned, succeeded: []).isEmpty && demand.hasWork, "failed work retained")
print("PASS: M02 tile planning, sparse invalidation, visibility and generation barriers")

var index = MarkerTileIndex()
let left = CGRect(x: 10, y: 10, width: 10, height: 10)
let right = CGRect(x: 550, y: 550, width: 10, height: 10)
require(index.append([left], grid: grid, scale: 1) == [a.tile], "first marker")
require(index.append([right], grid: grid, scale: 1) == [b.tile], "sparse appended marker")
require(index.byTile[a.tile] == [0] && index.byTile[b.tile] == [1], "ordered index")
require(index.append([CGRect(x: 255, y: 10, width: 2, height: 1)], grid: grid, scale: 1) == [.init(x: 0, y: 0), .init(x: 1, y: 0)], "edge AA")
print("PASS: M04 sparse marker indexing")

let surfaceBudget = MarkerSurfaceBudget(limit: 100)
var lease: MarkerSurfaceBudget.Lease? = surfaceBudget.acquire(60)
require(lease?.bytes == 60 && surfaceBudget.bytes == 60, "resource lease")
require(surfaceBudget.acquire(41) == nil, "global byte cap")
lease = nil
require(surfaceBudget.bytes == 0, "resource lifetime")
print("PASS: M04 global surface budget")

var energy = RenderEnergyQueue()
let background = RenderEnergyQueue.Ticket(id: UUID(), priority: .maintenance)
let nextBackground = RenderEnergyQueue.Ticket(id: UUID(), priority: .maintenance)
let interactive = RenderEnergyQueue.Ticket(id: UUID(), priority: .interactive)
let cancelled = RenderEnergyQueue.Ticket(id: UUID(), priority: .interactive)
require(energy.enqueue(background) == background, "first permit")
require(energy.enqueue(nextBackground) == nil, "one flight")
require(energy.enqueue(interactive) == nil, "interactive waits until GPU receipt")
require(energy.enqueue(cancelled) == nil && energy.cancelWaiting(cancelled.id), "cancel waiting")
require(energy.finish(UUID()) == nil && energy.current == background, "invalid receipt")
require(energy.finish(background.id) == interactive, "interactive priority")
require(energy.finish(interactive.id) == nextBackground, "resume maintenance")
require(energy.finish(nextBackground.id) == nil && energy.current == nil, "zero idle work")
print("PASS: M05 global energy admission")

var presentation = RenderPresentationGate()
let obsolete = presentation.token
presentation.completedGPU(obsolete)
require(!presentation.isReady, "GPU alone not visible")
presentation.invalidate()
presentation.completedDrawable(obsolete)
require(!presentation.isReady, "old drawable rejected")
let latest = presentation.token
presentation.completedDrawable(latest)
require(!presentation.isReady, "drawable alone not visible")
presentation.completedGPU(latest)
require(presentation.isReady, "matching receipts")
presentation.invalidate()
require(!presentation.isReady, "revoked presentation")
print("PASS: M05 revision-safe direct presentation")

var inkRegions = InkRegionIndex(scale: 2)!
require(inkRegions.append([CGRect(x: 10, y: 10, width: 20, height: 20)]) == [.init(x: 0, y: 0)], "first ink")
require(inkRegions.append([CGRect(x: 320, y: 10, width: 20, height: 20)]) == [.init(x: 1, y: 0)], "regional ink append")
require(inkRegions.members[.init(x: 0, y: 0)] == [0], "prefix preserved")
require(inkRegions.append([CGRect(x: -20, y: 10, width: 5, height: 5)]) == [.init(x: -1, y: 0)], "signed coordinates")
let beforeOversize = inkRegions.members
require(inkRegions.append([CGRect(x: 0, y: 0, width: 100000, height: 100000)]) == nil, "bounded regional cache")
require(inkRegions.members == beforeOversize, "failed index update atomic")
print("PASS: M06 ink regions")

let adaptive = MarkerSurfaceBudget(limit: 100)
var liveLease = adaptive.acquire(80)
require(liveLease?.bytes == 80, "live lease")
adaptive.setLimit(40)
require(adaptive.bytes == 80 && adaptive.acquire(1) == nil, "shrink refuses admissions, keeps live storage")
liveLease = nil
require(adaptive.bytes == 0 && adaptive.acquire(40) != nil, "capacity recovers after release")
let regular = RenderEnergyProfile.make(memoryBytes: 8 * 1024 * 1024 * 1024, lowPower: false, thermal: .nominal, active: true, pressure: false)
let saving = RenderEnergyProfile.make(memoryBytes: 8 * 1024 * 1024 * 1024, lowPower: true, thermal: .nominal, active: true, pressure: false)
let hot = RenderEnergyProfile.make(memoryBytes: 8 * 1024 * 1024 * 1024, lowPower: false, thermal: .serious, active: true, pressure: false)
require(saving.surfaceBytes < regular.surfaceBytes && saving.tileBatch < regular.tileBatch, "adaptive low power")
require(!hot.allowed && hot.surfaceBytes == 0 && hot.idlePoolBytes == 0, "thermal suspension")
print("PASS: M06 adaptive budgets")

var interactionQueue = RenderEnergyQueue()
require(interactionQueue.setMaintenanceAllowed(false) == nil, "no wakeup at gesture start")
let deferred = RenderEnergyQueue.Ticket(id: UUID(), priority: .maintenance)
let urgent = RenderEnergyQueue.Ticket(id: UUID(), priority: .interactive)
require(interactionQueue.enqueue(deferred) == nil, "maintenance suspended during interaction")
require(interactionQueue.enqueue(urgent) == urgent, "interactive admission")
require(interactionQueue.finish(urgent.id) == nil, "still suspended")
require(interactionQueue.setMaintenanceAllowed(true) == deferred, "resume on event")
require(interactionQueue.finish(deferred.id) == nil, "idle after resume")
print("PASS: M06 gesture-wide admission")

// M07 : la file de présentation ne possède pas le permis global
// pendant l'attente d'un drawable. Le GPU peut exécuter un compute.
var gpuLane = RenderEnergyQueue()
var drawableLane = RenderEnergyQueue()
let surfaceTicket = RenderEnergyQueue.Ticket(id: UUID(), priority: .maintenance)
let prepTicket = RenderEnergyQueue.Ticket(id: UUID(), priority: .maintenance)
let computeTicket = RenderEnergyQueue.Ticket(id: UUID(), priority: .maintenance)
let presentationTicket = RenderEnergyQueue.Ticket(id: UUID(), priority: .maintenance)
require(drawableLane.enqueue(surfaceTicket) == surfaceTicket, "M07 one drawable admission")
require(gpuLane.enqueue(prepTicket) == prepTicket, "M07 preparation")
require(gpuLane.finish(prepTicket.id) == nil, "M07 release before drawable wait")
require(gpuLane.enqueue(computeTicket) == computeTicket, "M07 compute during drawable wait")
require(drawableLane.current == surfaceTicket, "M07 drawable lane retained")
require(gpuLane.enqueue(presentationTicket) == nil, "M07 no concurrent GPU submission")
require(gpuLane.finish(computeTicket.id) == presentationTicket, "M07 reacquire before present")
require(gpuLane.finish(presentationTicket.id) == nil, "M07 GPU idle")
require(drawableLane.finish(surfaceTicket.id) == nil, "M07 drawable idle")
print("PASS: M07 independent drawable and GPU admission")

let scarce = RenderEnergyProfile.make(memoryBytes: 8 * 1024 * 1024 * 1024, lowPower: false, thermal: .nominal, active: true, pressure: false, availableBytes: 192 * 1024 * 1024)
let exhausted = RenderEnergyProfile.make(memoryBytes: 8 * 1024 * 1024 * 1024, lowPower: false, thermal: .nominal, active: true, pressure: false, availableBytes: 64 * 1024 * 1024)
require(scarce.maxDrawableLayers < regular.maxDrawableLayers && scarce.inkRasterBytes < regular.inkRasterBytes, "M08 measured headroom reduces caches")
require(exhausted.surfaceBytes == 0 && exhausted.maxDrawableLayers == 0 && exhausted.inkRasterBytes == 0, "M08 critical headroom fallback")
let layerBudget = MarkerSurfaceBudget(limit: 2)
var layerOne = layerBudget.acquire(1)
let layerTwo = layerBudget.acquire(1)
require(layerOne != nil && layerTwo != nil && !layerBudget.canAcquire(1), "M08 bounded layer count")
layerOne = nil
require(layerBudget.canAcquire(1), "M08 release layer slot")
withExtendedLifetime(layerTwo) {}
print("PASS: M08 headroom and surface count")

let liveGrid = RenderTileGrid(width: 512, height: 128, edge: 128)!
var live = LiveStrokePlan(grid: liveGrid)
let p0 = LiveStrokePoint(x: 20, y: 30, radius: 3)!
let p1 = LiveStrokePoint(x: 35, y: 30, radius: 3)!
let p2 = LiveStrokePoint(x: 160, y: 30, radius: 3)!
let p3 = LiveStrokePoint(x: 170, y: 35, radius: 4)!
let p4 = LiveStrokePoint(x: 170, y: 60, radius: 4)!
require(MemoryLayout<LiveStrokeSegment>.stride == 32, "live shader ABI")
let l0 = live.update(appending: [], tail: [p0])!
require(l0.count == 1 && l0[0].append.isEmpty && l0[0].tail.count == 1, "initial dot")
require(live.update(appending: [], tail: [p0])!.isEmpty, "no stationary work")
let l1 = live.update(appending: [p0, p1], tail: [p2])!
require(l1.count == 2 && l1[0].append.count == 2 && l1[1].append.isEmpty, "prefix once across tile boundary")
let l2 = live.update(appending: [p2], tail: [p3])!
require(l2.count == 2 && l2.allSatisfy { $0.append.count == 1 }, "only newly settled segment")
let l3 = live.update(appending: [], tail: [p4])!
require(l3.count == 1 && l3[0].tile == RenderTile(x: 1, y: 0) && l3[0].append.isEmpty, "tail only")
let l4 = live.update(appending: [], tail: [])!
require(l4.count == 1 && l4[0].tail.isEmpty && l4[0].append.isEmpty, "remove obsolete tail")
require(live.settledCount == 3 && live.lastStable == p2, "prefix retained")
require(live.update(appending: [], tail: Array(repeating: p0, count: 65)) == nil && live.settledCount == 3, "refusal atomic")
require(LiveStrokePoint(x: .infinity, y: 0, radius: 1) == nil, "invalid geometry")
print("PASS: RTI-02 sparse live-stroke prefix and replaceable tail")

var feed = LiveStrokeFeed()
require(feed.offer(appending: [p0], tail: [p1]), "initial feed")
let batch = feed.begin()!
require(feed.offer(appending: [p1], tail: [p2]), "in-flight append")
require(feed.offer(appending: [p2], tail: [p3]), "in-flight coalescence")
require(feed.begin() == nil, "one flight")
require(feed.complete(batch, succeeded: true), "accepted receipt")
let latestLiveBatch = feed.begin()!
require(latestLiveBatch.settled == [p1,p2] && latestLiveBatch.tail == [p3], "retain all stable samples, latest tail")
require(!feed.complete(batch, succeeded: true), "obsolete receipt ignored")
require(feed.complete(latestLiveBatch, succeeded: true) && feed.confirmedCount == 3 && !feed.hasWork, "idle after receipt")
require(feed.offer(appending: [], tail: []), "remove tail")
let last = feed.begin()!
feed.reset()
require(!feed.complete(last, succeeded: true), "reset rejects late GPU")
require(feed.offer(appending: [p0], tail: []), "new gesture")
let failed = feed.begin()!
require(!feed.complete(failed, succeeded: false) && feed.failed && !feed.hasWork, "failure requires fallback")
print("PASS: RTI-02 asynchronous stroke feed")

let inkLayerA = UUID(), inkLayerB = UUID(), inkLayerC = UUID()
let inkTileA = RenderTile(x: -1, y: 0), inkTileB = RenderTile(x: 0, y: 0)
let inkPrior = [inkTileA: [inkLayerA], inkTileB: [inkLayerB]]
let inkAppended = InkTileCachePlan.diff(previous: inkPrior,
    next: [inkTileA: [inkLayerA, inkLayerC], inkTileB: [inkLayerB]], sameScene: true)!
require(inkAppended.changes == [.init(tile: inkTileA, action: .append(from: 1)),
                                .init(tile: inkTileB, action: .keep)], "RTI03 append only changed tile")
let inkReordered = InkTileCachePlan.diff(previous: [inkTileA: [inkLayerA, inkLayerC], inkTileB: [inkLayerB]],
    next: [inkTileA: [inkLayerC, inkLayerA]], sameScene: true)!
require(inkReordered.changes == [.init(tile: inkTileA, action: .rebuild)] &&
        inkReordered.removed == [inkTileB], "RTI03 reorder and eviction")
require(InkTileCachePlan.diff(previous: inkPrior, next: inkPrior, sameScene: false)!.changes
    .allSatisfy { $0.action == .rebuild }, "RTI03 new zoom scene")
require(InkTileCachePlan.diff(previous: inkPrior, next: [inkTileA: []], sameScene: true) == nil,
        "RTI03 invalid empty layer list")
require(InkTileCachePlan.diff(previous: inkPrior, next: [inkTileA: Array(repeating: inkLayerA, count: 1025)],
    sameScene: true) == nil, "RTI03 bounded tile layers")
print("PASS: RTI-03 exact tile append, replacement, scene invalidation and eviction")

let cropGrid = RenderTileGrid(width: 2048, height: 2048, edge: 256)!
let crop0 = LiveStrokePresentationCrop.rect(for: [.init(x: 2, y: 3)], grid: cropGrid, previous: nil)!
require(crop0 == CGRect(x: 256, y: 512, width: 768, height: 768), "RTI02 crop only nearby tiles")
require(LiveStrokePresentationCrop.rect(for: [.init(x: 3, y: 3)], grid: cropGrid, previous: crop0) == crop0,
        "RTI02 no drawable resize within margin")
let crop1 = LiveStrokePresentationCrop.rect(for: [.init(x: 2, y: 3), .init(x: 7, y: 3)], grid: cropGrid, previous: crop0)!
require(crop1.maxX == 2048 && crop1.contains(crop0), "RTI02 crop expands without shrinking")
require(LiveStrokePresentationCrop.rect(for: [], grid: cropGrid, previous: crop1) == crop1, "RTI02 clear existing layer")
require(LiveStrokePresentationCrop.rect(for: [.init(x: -1, y: 0)], grid: cropGrid, previous: crop1) == nil,
        "RTI02 reject invalid crop")
print("PASS: RTI-02 viewport presentation crop")

// RG-140 : une courbe stable ne dépend pas du découpage des lots.
let splinePoints = [(20, 20, 2), (60, 75, 4), (100, 25, 3), (150, 90, 6), (210, 40, 2)].map {
    LiveStrokePoint(x: Float($0.0), y: Float($0.1), radius: Float($0.2))!
}
let curvedGrid = RenderTileGrid(width: 512, height: 256, edge: 256)!
var curved = LiveStrokePlan(grid: curvedGrid, smoothCurves: true)
let curveInitial = curved.update(appending: [splinePoints[0]], tail: Array(splinePoints[1...2]))!
require(curveInitial.allSatisfy { $0.append.isEmpty }, "no premature spline commitment")
let curveA = curved.update(appending: Array(splinePoints[1...2]), tail: [splinePoints[3]])!
let curveB = curved.update(appending: [splinePoints[3]], tail: [splinePoints[4]])!
var curvedReference = LiveStrokePlan(grid: curvedGrid, smoothCurves: true)
let curveAll = curvedReference.update(appending: Array(splinePoints.prefix(4)), tail: [splinePoints[4]])!
require(curveA.flatMap(\.append) + curveB.flatMap(\.append) == curveAll.flatMap(\.append), "cubic prefix batch invariance")
require(curveB.flatMap(\.tail) == curveAll.flatMap(\.tail), "cubic tail batch invariance")
require(curveAll.flatMap(\.append).count > 2, "adaptive subdivision of a curve")
require(curveAll.flatMap(\.append).first?.start == splinePoints[0].value, "exact starting point")
require(curveAll.flatMap(\.tail).last?.end == splinePoints[4].value, "exact ending point")
let splineSegments = curveAll.flatMap(\.append) + curveAll.flatMap(\.tail)
require(zip(splineSegments, splineSegments.dropFirst()).allSatisfy { $0.0.end == $0.1.start }, "no gap at span or subdivision junction")
require(curved.update(appending: [], tail: [splinePoints[4]]) == [], "stationary curve needs no work")
let straightSpline = LiveStrokeSpline.segments(before: nil, from: LiveStrokePoint(x: 0, y: 0, radius: 2)!,
    to: LiveStrokePoint(x: 60, y: 0, radius: 2)!, after: nil)!
require(straightSpline.count == 1, "straight line does not over-tessellate")
require(LiveStrokeCadence.preferredFPS(metal: true, profileFPS: 60, displayFPS: 120) == 120, "Metal not limited by profile")
require(LiveStrokeCadence.preferredFPS(metal: true, profileFPS: 120, displayFPS: 60) == 60, "display cap")
require(LiveStrokeCadence.preferredFPS(metal: false, profileFPS: 60, displayFPS: 120) == 60, "Normal unchanged")
require(LiveStrokeCadence.preferredFPS(metal: true, profileFPS: 60, displayFPS: 120, endurance: true) == 60, "RG-151 endurance respected by Metal")
require(LiveStrokeCadence.preferredFPS(metal: true, profileFPS: 60, displayFPS: 120, endurance: false) == 120, "RG-151 balanced keeps 120 Hz Metal")
print("PASS: RG-140 incremental cubic geometry and Metal cadence")


// RTI-05 : contours orientés, fermeture implicite, coordonnées signées.
let persistentPath = CGMutablePath()
persistentPath.move(to: CGPoint(x: -10, y: -10))
persistentPath.addLine(to: CGPoint(x: 20, y: -10))
persistentPath.addLine(to: CGPoint(x: 20, y: 20))
persistentPath.addLine(to: CGPoint(x: -10, y: 20))
let persistentEdges = PersistentMaskEdges.make(persistentPath, rect: CGRect(x: -10,y: -10,width: 40,height: 40), scale: 2)!
require(persistentEdges.count == 4, "persistent mask implicit closure")
require(persistentEdges.last == SIMD4<Float>(0,60,0,0), "persistent mask local pixel coordinates")
let persistentCurve = CGMutablePath()
persistentCurve.addEllipse(in: CGRect(x: 0,y: 0,width: 30,height: 30))
let curveMask = PersistentMaskEdges.make(persistentCurve, rect: CGRect(x: 0,y: 0,width: 40,height: 40),scale: 2)!
require(curveMask.count > 8, "persistent mask curve subdivision")
require(PersistentMaskEdges.make(persistentPath,rect: CGRect(x: 0,y: 0,width: 40,height: 40),scale: 0) == nil,"invalid mask scale")
print("PASS: RTI-05 persistent mask geometry")


// RTI-02/03 : alignement physique et placement exact sans rééchantillonnage.
let transferAligned = LiveStrokeCacheTransfer.aligned(CGRect(x: 33,y: 260,width: 500,height: 300),scale: 2)!
require(transferAligned == CGRect(x: 0,y: 512,width: 1280,height: 768), "transfer physical alignment")
let transferNegative = LiveStrokeCacheTransfer.placement(origin: CGPoint(x: -256,y: -256),local: .init(x: 0,y: 0))!
require(transferNegative.tile == RenderTile(x: -1,y: -1) && transferNegative.rect == CGRect(x: 256,y: 256,width: 256,height: 256), "signed transfer tile")
let transferPositive = LiveStrokeCacheTransfer.placement(origin: CGPoint(x: 256,y: 0),local: .init(x: 1,y: 1))!
require(transferPositive.tile == RenderTile(x: 1,y: 0) && transferPositive.rect == CGRect(x: 0,y: 256,width: 256,height: 256), "transfer boundary")
require(LiveStrokeCacheTransfer.placement(origin: CGPoint(x: 3,y: 0),local: .init(x: 0,y: 0)) == nil, "unaligned transfer rejected")
let transferGrid = RenderTileGrid(width: 512,height: 512)!
require(LiveStrokeCacheTransfer.containsAll([LiveStrokePoint(x: 128,y: 128,radius: 3)!],in: transferGrid), "complete stroke")
require(!LiveStrokeCacheTransfer.containsAll([LiveStrokePoint(x: 1,y: 128,radius: 3)!],in: transferGrid), "clipped stroke rejected")
require(LiveStrokeCacheTransfer.validPlacement(transferPositive.rect,width:256,height:256,edge:512), "subtile accepted")
require(!LiveStrokeCacheTransfer.validPlacement(CGRect(x: 400,y: 0,width: 256,height: 256),width:256,height:256,edge:512), "subtile outside cache rejected")
print("PASS: RTI-02/03 physical transfer geometry")


// RG-141 : la révision visible survit aux ajouts exacts, jamais aux mutations.
var handoffState = InkAppendPresentationState()
require(!handoffState.begin(revision: 10, empty: false), "no retention without a displayed base")
require(handoffState.acknowledge(10,current:10), "initial displayed receipt")
require(handoffState.begin(revision:10,empty:false), "admit first append")
require(handoffState.retainsPrevious(revision:11), "retain old image during append")
require(!handoffState.isExact(revision:11), "computed revision is not displayed")
require(handoffState.begin(revision:11,empty:false), "second contact before receipt")
require(handoffState.retainsPrevious(revision:12), "retain original base for chained append")
require(!handoffState.acknowledge(11,current:12), "obsolete receipt rejected")
require(handoffState.begin(revision:12,empty:false), "third append")
require(handoffState.begin(revision:13,empty:false), "fourth append")
require(!handoffState.begin(revision:14,empty:false), "bounded outstanding overlays")
require(handoffState.acknowledge(14,current:14), "atomic new revision receipt")
require(handoffState.isExact(revision:14) && handoffState.pendingCount == 0, "clear all outstanding overlays")
handoffState.invalidate()
require(!handoffState.isExact(revision:14) && !handoffState.retainsPrevious(revision:14), "mutation invalidates old frame")
require(handoffState.begin(revision:20,empty:true), "first stroke on blank page")
require(!handoffState.retainsPrevious(revision:21), "blank page has no previous drawable")
require(handoffState.acknowledge(21,current:21), "first stroke receipt")
print("PASS: RG-141 deferred ink presentation")


// RTI-07 : priorité de travail et réduction sans jointure de tuiles signées.
let viewportKeys: Set<RenderTile> = [.init(x:-2,y:0),.init(x:0,y:0),.init(x:1,y:0),.init(x:5,y:1)]
let viewportRect = CGRect(x:512,y:0,width:512,height:512)
let viewportOrder = RenderViewportPriority.ordered(viewportKeys,viewport:viewportRect) {
    CGRect(x:$0.x*512,y:$0.y*512,width:512,height:512)
}
require(viewportOrder.first == RenderTile(x:1,y:0), "visible tile scheduled first")
require(viewportOrder[1] == RenderTile(x:0,y:0), "overscan scheduled next")
require(Set(viewportOrder) == viewportKeys, "priority does not drop offscreen content")
var viewportDemand = RenderDemand()
viewportDemand.setVisible([a,b])
let visibleFirst = viewportDemand.begin(maxTiles:1,priority:[b])!
require(Set(visibleFirst.versions.keys) == [b], "marker viewport admission")
require(viewportDemand.complete(visibleFirst,succeeded:[b]) == [b], "priority receipt")
require(Set(viewportDemand.begin(maxTiles:1)!.versions.keys) == [a], "remaining work retained")
let thumbPlan = InkThumbnailReductionPlan(keys:[.init(x:-1,y:0),.init(x:1,y:1)],scale:4)!
require(thumbPlan.divisor == 8 && thumbPlan.width == 192 && thumbPlan.height == 128, "thumbnail integer reduction")
require(thumbPlan.rect == CGRect(x:-128,y:0,width:384,height:256), "thumbnail signed logical crop")
require(thumbPlan.offset(.init(x:1,y:1))?.x == 128 && thumbPlan.offset(.init(x:1,y:1))?.y == 64, "thumbnail non-overlapping offsets")
require(thumbPlan.offset(.init(x:2,y:1)) == nil, "thumbnail out-of-region rejected")
require(InkThumbnailReductionPlan(keys:[.init(x:0,y:0)],scale:0.5) == nil,"no unnecessary upsampling")
require(InkThumbnailReductionPlan(keys:[.init(x:-100000,y:0),.init(x:100000,y:0)],scale:4) == nil,"sparse giant crop refused")
print("PASS: RTI-07 viewport scheduling and thumbnail geometry")


// RTI-07 : publication indépendante de région et repli au scroll.
let visibleRegion = CGRect(x:450,y:650,width:300,height:250)
let pageRegion = RenderViewportRegion.coverage(viewport:visibleRegion,page:CGSize(width:1200,height:1800),scale:2,tileEdge:512)!
require(RenderViewportRegion.covers(pageRegion,viewport:visibleRegion),"region contains viewport")
require(pageRegion.minX*2/512 == (pageRegion.minX*2/512).rounded(),"region aligned")
require(!RenderViewportRegion.covers(pageRegion,viewport:CGRect(x:1000,y:1400,width:100,height:100)),"scroll invalidates")
let requiredRegionKeys: Set<RenderTile> = [.init(x:0,y:0),.init(x:1,y:0),.init(x:8,y:8)]
let firstRegion = CGRect(x:0,y:0,width:512,height:256)
let keyRect: (RenderTile)->CGRect? = { CGRect(x:$0.x*256,y:$0.y*256,width:256,height:256) }
require(RenderViewportRegion.completeKeys(required:requiredRegionKeys,ready:[.init(x:0,y:0)],region:firstRegion,rect:keyRect) == nil,"never publish holes")
require(RenderViewportRegion.completeKeys(required:requiredRegionKeys,ready:[.init(x:0,y:0),.init(x:1,y:0)],region:firstRegion,rect:keyRect) == Set([RenderTile(x:0,y:0),RenderTile(x:1,y:0)]),"visible region independent of distant tile")
require(RenderViewportRegion.coverage(viewport:CGRect(x:0,y:0,width:1000,height:1000),page:CGSize(width:2000,height:2000),scale:8,tileEdge:512) == nil,"oversized viewport fallback")
print("PASS: RTI-07 complete regional publication and viewport coverage")


// RTI-06 : ne pas couvrir un crop entier avec une preuve partielle.
let unifiedRegion = CGRect(x:256,y:256,width:512,height:512)
let unifiedPage = CGSize(width:700,height:700)
require(UnifiedPageCompositionPlan.covers(nil,region:unifiedRegion,page:unifiedPage),"complete scene covers crop")
require(!UnifiedPageCompositionPlan.covers(CGRect(x:300,y:300,width:400,height:400),region:unifiedRegion,page:unifiedPage),"visible center is insufficient")
require(UnifiedPageCompositionPlan.covers(CGRect(x:256,y:256,width:444,height:444),region:unifiedRegion,page:unifiedPage),"outside page needs no annotation")
require(!UnifiedPageCompositionPlan.covers(nil,region:CGRect(x:900,y:900,width:10,height:10),page:unifiedPage),"off page refused")
print("PASS: RTI-06 unified composition coverage")

require(UnifiedPageCompositionPlan.pixelCeiling(1536.0000000000002) == 1536,"no phantom pixel from floating point")
require(UnifiedPageCompositionPlan.pixelCeiling(1536.01) == 1537,"fractional physical extent preserved")
require(UnifiedPageCompositionPlan.pixelCeiling(0.5) == 1,"fractional minimum")


// RTI-07 : une demande d'écran ne doit pas déclencher de travail distant.
let demandKeys: Set<RenderTile> = [.init(x:-1,y:0),.init(x:0,y:0),.init(x:1,y:0),.init(x:9,y:9)]
let demandRect: (RenderTile) -> CGRect? = { CGRect(x:$0.x*256,y:$0.y*256,width:256,height:256) }
require(RenderViewportRegion.requestedKeys(demandKeys,region:CGRect(x:0,y:0,width:256,height:256),rect:demandRect) == Set([RenderTile(x:0,y:0)]),"strict region excludes touching and distant tiles")
require(RenderViewportRegion.requestedKeys(demandKeys,region:nil,rect:demandRect) == demandKeys,"explicit full demand")
require(RenderViewportRegion.requestedKeys(demandKeys,region:CGRect(x:1024,y:0,width:256,height:256),rect:demandRect).isEmpty,"empty region does not force work")
print("PASS: strict visible tile demand")


// L'index spatial peut couvrir une page dense sans créer ses textures.
var regionalIndex = InkRegionIndex(scale:2,tileLimit:1024,referenceLimit:256)!
let remoteBounds = (0..<80).map { CGRect(x:CGFloat($0)*256+20,y:20,width:8,height:8) }
require(regionalIndex.append(remoteBounds) != nil,"regional index can address more than 40 tiles")
require(regionalIndex.members.count == 80,"80 metadata tiles, no texture allocation")
let beforeLimit = regionalIndex.members
require(regionalIndex.append(Array(repeating:remoteBounds[0],count:177)) == nil,"reference budget")
require(regionalIndex.members == beforeLimit && regionalIndex.count == 80,"atomic index refusal")


require(LiveStrokeCadence.shouldOfferImmediately(now:1,last:nil,displayFPS:120),"first active offer")
require(!LiveStrokeCadence.shouldOfferImmediately(now:1.004,last:1,displayFPS:120),"coalesce closely spaced events")
require(LiveStrokeCadence.shouldOfferImmediately(now:1.009,last:1,displayFPS:120),"no extra VSync at 120 Hz")
require(!LiveStrokeCadence.shouldOfferImmediately(now:1.009,last:1,displayFPS:60),"respect 60 Hz event cadence")
require(LiveStrokeCadence.shouldOfferImmediately(now:1.017,last:1,displayFPS:60),"offer at 60 Hz")
require(!LiveStrokeCadence.shouldOfferImmediately(now:0.9,last:1,displayFPS:120),"reject nonmonotonic clock")


// RTI-08 : réserve bornée des textures du trait en direct (aucune allocation par image).
final class PoolToken { let id: Int; init(_ id: Int) { self.id = id } }
let resourcePool = RenderResourcePool<Int, PoolToken>(byteLimit: 100, countLimit: 3)
require(resourcePool.take(1) == nil, "empty pool gives nothing")
let tokenA = PoolToken(1)
require(resourcePool.put(tokenA, key: 1, bytes: 40).isEmpty, "first deposit kept")
require(resourcePool.take(2) == nil, "other format never reused")
require(resourcePool.take(1) === tokenA && resourcePool.idleBytes == 0 && resourcePool.reuseCount == 1, "same object reused once")
require(resourcePool.take(1) == nil, "an object leaves the pool only once")
let oldest = PoolToken(2), middle = PoolToken(3), newest = PoolToken(4)
resourcePool.put(oldest, key: 1, bytes: 40); resourcePool.put(middle, key: 1, bytes: 40)
let byteEvicted = resourcePool.put(newest, key: 1, bytes: 40)
require(byteEvicted.count == 1 && byteEvicted[0] === oldest && resourcePool.idleBytes == 80, "byte limit evicts the oldest")
require(resourcePool.take(1) === newest, "most recent object first")
let oversize = PoolToken(5)
let refused = resourcePool.put(oversize, key: 1, bytes: 101)
require(refused.count == 1 && refused[0] === oversize && resourcePool.idleCount == 1, "oversize object refused")
require(resourcePool.put(PoolToken(6), key: 2, bytes: 0).count == 1, "zero-cost object refused")
let countPool = RenderResourcePool<Int, PoolToken>(byteLimit: 1_000, countLimit: 2)
countPool.put(PoolToken(7), key: 1, bytes: 1); countPool.put(PoolToken(8), key: 1, bytes: 1)
require(countPool.put(PoolToken(9), key: 1, bytes: 1).count == 1 && countPool.idleCount == 2, "count limit")
require(countPool.setByteLimit(0).count == 2 && countPool.idleCount == 0 && countPool.idleBytes == 0, "background drains the pool")
require(countPool.put(PoolToken(10), key: 1, bytes: 1).count == 1, "nothing kept while the limit is zero")
let disabledPool = RenderResourcePool<Int, PoolToken>(byteLimit: 1_000, countLimit: 0)
require(disabledPool.put(PoolToken(11), key: 1, bytes: 1).count == 1, "zero count limit keeps nothing")
let handlePool = RenderResourcePool<Int, PoolToken>(byteLimit: 100, countLimit: 4)
let handled = PoolToken(12)
do { _ = RenderPooled(item: handled, key: 3, bytes: 10, pool: handlePool) }
require(handlePool.idleCount == 1 && handlePool.take(3) === handled, "last owner returns the object to the pool")
do { _ = RenderPooled(item: PoolToken(13), key: 3, bytes: 10, pool: nil) }
require(handlePool.idleCount == 0, "an object without a pool is simply released")
weak var released: PoolToken?
do {
    let drained = RenderResourcePool<Int, PoolToken>(byteLimit: 0, countLimit: 4)
    let token = PoolToken(14); released = token
    _ = RenderPooled(item: token, key: 1, bytes: 10, pool: drained)
}
require(released == nil, "a refused object is freed, never leaked")
print("PASS: bounded live stroke resource pool")


// RTI-09 : ensemble de résidence persistant, validé seulement quand son contenu change.
var residencyPlan = ResidencyAging<Int>(keepIdle: 2, capacity: 4)
let firstFrame = residencyPlan.update(needed: [1, 2, 3])
require(firstFrame.added == [1, 2, 3] && firstFrame.removed.isEmpty, "first submission adds what it needs")
require(residencyPlan.update(needed: [1, 2, 3]).isEmpty, "steady stroke: nothing to commit")
let pingPong = residencyPlan.update(needed: [1, 3, 4])
require(pingPong.added == [4] && pingPong.removed.isEmpty, "recycled texture added, idle one kept")
require(residencyPlan.update(needed: [1, 3, 4]).isEmpty && residencyPlan.contains(2), "idle object kept for keepIdle submissions")
let aged = residencyPlan.update(needed: [1, 3, 4])
require(aged.removed == [2] && aged.added.isEmpty && !residencyPlan.contains(2), "idle object removed after keepIdle")
require(residencyPlan.update(needed: [1, 2, 3, 4]).added == [2], "removed object can come back")
let crowded = residencyPlan.update(needed: [5])
require(crowded.added == [5] && residencyPlan.count <= 4 && residencyPlan.contains(5), "capacity respected, needed object kept")
var largeFrame = ResidencyAging<Int>(keepIdle: 2, capacity: 2)
let oversized = largeFrame.update(needed: [1, 2, 3])
require(oversized.removed.isEmpty && largeFrame.count == 3, "needed objects are never removed, even above capacity")
let shrink = largeFrame.update(needed: [9])
require(shrink.removed.count == 2 && largeFrame.count == 2 && largeFrame.contains(9), "capacity evicts idle objects first")
var noIdle = ResidencyAging<Int>(keepIdle: 0, capacity: 8)
_ = noIdle.update(needed: [1])
require(noIdle.update(needed: [2]).removed == [1], "keepIdle 0 releases at the next submission")
require(noIdle.removeAll() == [2] && noIdle.count == 0, "removeAll empties the set")
var churn = ResidencyAging<Int>(keepIdle: 2, capacity: 16)
var peak = 0
for frame in 0..<500 { _ = churn.update(needed: [frame, frame + 1_000]); peak = max(peak, churn.count) }
require(peak <= 6, "new textures every frame (no pool) stay bounded")
print("PASS: persistent residency set plan")


// RG-179 : aperçu natif du stylo à la cadence de l'écran, sauf Autonomie maximale et pages composées.
require(LiveStrokeCadence.referenceFPS(profileFPS: 60, displayFPS: 120, endurance: false, composite: false) == 120, "RG-179 balanced native preview at 120 Hz")
require(LiveStrokeCadence.referenceFPS(profileFPS: 60, displayFPS: 60, endurance: false, composite: false) == 60, "RG-179 60 Hz screen cap")
require(LiveStrokeCadence.referenceFPS(profileFPS: 60, displayFPS: 120, endurance: true, composite: false) == 60, "RG-179 endurance keeps 60")
require(LiveStrokeCadence.referenceFPS(profileFPS: 60, displayFPS: 120, endurance: false, composite: true) == 60, "RG-179 composed page keeps profile cadence")
require(LiveStrokeCadence.referenceFPS(profileFPS: 120, displayFPS: 120, endurance: false, composite: true) == 120, "RG-179 performance composed")
print("PASS: RG-179 native pen preview cadence")
