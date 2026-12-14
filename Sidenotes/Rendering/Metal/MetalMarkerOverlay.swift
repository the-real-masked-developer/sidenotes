#if !targetEnvironment(simulator)
import SwiftUI
import Metal
import Combine

@available(iOS 26.0, macCatalyst 26.0, *)
@MainActor
struct MetalMarkerOverlay: View {
    let source: PageMarkerSource
    let pageID: UUID
    let dark: Bool
    var solidPaper: PaperTone? = nil
    var staticContent: PageContent? = nil
    var staticBoxes: [TextBox] = []
    @State private var cache = MarkerMetalPageCache()
    @State private var staticCache = MetalPageStaticCache()
    @State private var unifiedDisplayed: MetalPlaneRequest.Key?
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.layoutDirection) private var direction
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var phase
    private let energy = RenderEnergyEnvironment.shared

    private struct Demand: Equatable {
        let scene: MarkerMetalScene
        let eligible: Bool
        let allowsWork: Bool
    }

    var body: some View {
        GeometryReader { geometry in
            let scene = MarkerMetalScene(page: pageID, size: geometry.size, scale: source.markerScale,
                                         dark: dark, revision: source.markerRevision, epoch: source.markerEpoch)
            let eligible = phase == .active && energy.profile.allowed && source.markerVisible
            let demand = Demand(scene: scene, eligible: eligible, allowsWork: source.markerWorkAllowed)
            let erasure = source.erasure
            let hasActive = !source.active.isEmpty
            let snapshot = cache.visibleSnapshot(scene:scene,viewport:source.markerViewport,total:source.paints.count)
            // Même contenu, même page et même tone : l'ancien niveau
            // est exact géométriquement même si sa résolution est moindre.
            let showTiles = eligible && !(hasActive && erasure != nil) && (snapshot.map {
                $0.scene.isPresentablePrefix(of: scene, count: $0.paintCount, total: source.paints.count) &&
                (erasure == nil || $0.scene.revision == scene.revision)
            } ?? false)
            // Fond uni réel : le facteur peut être appliqué dans le même
            // drawable sans image du papier ni nouveau passage de fusion.
            let backdrop: SIMD4<Double>? = if let solidPaper, source.markerWorkAllowed,
                erasure == nil, !hasActive, source.liveMetalMarker == nil,
                source.liveMetalPreviews.isEmpty, source.previewRaster == nil,
                source.committedWriting.strokes.isEmpty,
                snapshot?.scene.revision == scene.revision,
                snapshot?.paintCount == source.paints.count {
                Self.solidColor(solidPaper)
            } else { nil }
            let combinedLive = source.liveMetalMarkerReady && source.liveMetalCombinedRevision == scene.revision &&
                erasure == nil && eligible
            let writingRevision = source.writingRevision
            let hasInk = !source.committedWriting.strokes.isEmpty
            // Un surligneur agit au-dessus de tous les plans. Conserver
            // le drawable opaque déjà confirmé, puis fusionner uniquement
            // sa nouvelle couverture. Ne jamais le reconstruire au contact.
            // Le stylo opaque, sous les objets et marqueurs, reste séparé.
            let retainedMarkerBase = source.liveGestureIsMarker &&
                unifiedDisplayed != nil && source.liveMetalCombinedRevision == nil
            let staticAllowed = eligible && (source.markerWorkAllowed || retainedMarkerBase) &&
                erasure == nil && !source.metalAppendPending &&
                (!hasActive && source.liveMetalMarker == nil || retainedMarkerBase) &&
                source.liveMetalPreviews.isEmpty && source.previewRaster == nil &&
                (solidPaper == nil || hasInk) && (hasInk || !source.paints.isEmpty)
            // Ne pas reconstruire la clé (texte/médias) à chaque point.
            let staticPage = staticAllowed ? staticContent.map {
                MetalPageStaticContent(content: $0, boxes: staticBoxes, size: geometry.size)
            } : nil
            let env = MetalPageStaticCache.EnvironmentKey(dynamicType: dynamicType, direction: direction,
                                                           locale: locale, colorScheme: colorScheme)
            let proposed = staticPage.flatMap {
                staticCache.demand(for: $0, viewport: source.markerViewport,
                                   scale: source.metalInkScale, environment: env)
            }
            // Les deux caches doivent couvrir tout le crop. Les snapshots
            // régionaux exacts conviennent : pas besoin d'attendre le reste.
            let inkCache = source.metalInkPageCache
            let inkSnapshot = proposed.flatMap { demand in
                [inkCache.snapshot,inkCache.regionalSnapshot].compactMap { $0 }.first {
                    $0.scene.revision == writingRevision && $0.scene.scale == source.metalInkScale &&
                    $0.scene.size == demand.page.size &&
                    UnifiedPageCompositionPlan.covers($0.coverage,region:demand.region,page:demand.page.size)
                }
            }
            let markerSnapshot = proposed.flatMap { demand in
                [cache.snapshot,cache.regionalSnapshot].compactMap { $0 }.first {
                    $0.scene == scene && $0.paintCount == source.paints.count &&
                    UnifiedPageCompositionPlan.covers($0.coverage,region:demand.region,page:demand.page.size)
                }
            }
            // Priorité aux annotations visibles avant de préparer un
            // nouveau fond ; le rendu précédent fait foi entre-temps.
            let staticDemand = (!hasInk || inkSnapshot != nil) &&
                (source.paints.isEmpty || markerSnapshot != nil) ? proposed : nil
            let candidate: MetalPlaneRequest? = if let staticDemand {
                staticCache.request(demand: staticDemand, ink: inkSnapshot, markers: markerSnapshot,
                    needsInk: hasInk, writingRevision: writingRevision,
                    writingScale: source.metalInkScale, markerScene: scene,
                    markerCount: source.paints.count)
            } else { nil }
            // Toute mutation de contenu, échelle, marque ou encre rend la
            // clé différente : retour immédiat au chemin de référence.
            let unified = source.markerWorkAllowed || candidate?.key == unifiedDisplayed ? candidate : nil
            let isUnified = unified != nil && unifiedDisplayed == unified?.key
            ZStack(alignment: .topLeading) {
                if unified != nil {
                    // En attendant le double reçu, laisser l'ensemble
                    // de la page historique visible ; aucun second
                    // drawable de facteur pour la même région.
                    if !isUnified {
                        PageMarkerOverlay(paints: source.paints, dark: dark)
                    }
                } else if let snapshot, showTiles, !combinedLive {
                    let bounds = snapshot.tiles.reduce(CGRect.null) { $0.union($1.rect) }
                    let w = ceil(bounds.width * snapshot.scene.scale)
                    let h = ceil(bounds.height * snapshot.scene.scale)
                    let request: MetalPlaneRequest? = if !bounds.isNull && !bounds.isEmpty &&
                        w <= 4096 && h <= 4096 && w * h <= 8_000_000 {
                        MetalPlaneRequest(kind: dark ? .screen : .multiply,
                            size: bounds.size, scale: snapshot.scene.scale,
                            inputs: snapshot.tiles.map { tile in
                                backdrop == nil ? .tile(tile) : .blendedFactor(tile, dark: dark)
                            }, erasure: erasure, origin: bounds.origin, interactive: erasure != nil,
                            opaqueBackdrop: backdrop)
                    } else { nil }

                    // Un seul facteur commis recadré, pas un drawable par
                    // tuile. Le facteur actif est fusionné séparément avec
                    // la même opération associative sur le vrai fond.
                    if let request {
                        MetalPlanePresentation(request: request,
                            visible: true, allowsNewWork: source.markerWorkAllowed || erasure != nil) {
                            if let solidPaper, backdrop != nil {
                                ZStack {
                                    Color(hex: solidPaper.hex)
                                    factorFallback(snapshot, geometry: geometry.size, bounds: bounds, erasure: erasure)
                                        .blendMode(dark ? .screen : .multiply)
                                }
                                .compositingGroup()
                            } else {
                                factorFallback(snapshot, geometry: geometry.size, bounds: bounds, erasure: erasure)
                            }
                        }
                        .frame(width: bounds.width, height: bounds.height)
                        .position(x: bounds.midX, y: bounds.midY)
                        .blendMode(backdrop != nil ? .normal : (dark ? .screen : .multiply))
                    } else if !snapshot.tiles.isEmpty {
                        // Au-delà du budget drawable : surfaces partagées
                        // existantes, aucun nouveau CAMetalLayer par tuile.
                        factorFallback(snapshot, geometry: geometry.size,
                                       bounds: CGRect(origin: .zero,size: geometry.size), erasure: erasure)
                            .blendMode(dark ? .screen : .multiply)
                    }
                    let suffix = Array(source.paints.dropFirst(snapshot.paintCount))
                    if hasActive || !suffix.isEmpty {
                        // Le facteur précédent reste exact. Ne redessiner
                        // que les ajouts jusqu'au nouveau reçu GPU.
                        PageMarkerOverlay(paints: suffix, dark: dark, erasure: erasure,
                                          activePaints: source.active)
                    }
                }
                // Pendant le geste ou une reconstruction, la composition
                // native exacte (y compris les bords du masque) fait foi.
                if unified == nil && !showTiles && !combinedLive {
                    PageMarkerOverlay(paints: source.paints, dark: dark,
                                      erasure: source.erasure, activePaints: source.active)
                }
                // Une couverture R8 = un geste. Le drawable transparent
                // colorisé est fusionné une fois, après tous les objets.
                if let request = unified {
                    MetalPlanePresentation(request: request, visible: true,
                        allowsNewWork: source.markerWorkAllowed,
                        onDisplayed: { displayed in
                            if displayed {
                                unifiedDisplayed = request.key
                                source.unifiedMarkerBaseReady = true
                            } else if unifiedDisplayed == request.key {
                                unifiedDisplayed = nil
                                source.unifiedMarkerBaseReady = false
                            }
                        }) { Color.clear }
                        .frame(width: request.size.width, height: request.size.height)
                        .position(x: request.origin.x + request.size.width/2,
                                  y: request.origin.y + request.size.height/2)
                        .blendMode(.normal)
                }
                // La couverture de secours du geste reste au-dessus du
                // fond opaque, avant le double reçu de la couverture R8.
                if unified != nil && hasActive {
                    PageMarkerOverlay(paints: [], dark: dark, activePaints: source.active)
                }
                if let live = source.liveMetalMarker {
                    MetalLiveStrokeHost(view:live.view,shown:source.liveMetalMarkerReady &&
                        (source.liveMetalCombinedRevision == nil || combinedLive))
                        .frame(width: live.rect.width, height: live.rect.height)
                        .position(x: live.rect.midX, y: live.rect.midY)
                        .blendMode(dark ? .screen : .multiply)
                        .allowsHitTesting(false)
                }
            }
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
                .clipped()
                .task(id: staticDemand) {
                    guard source.markerWorkAllowed, let staticDemand, let staticPage else { return }
                    await staticCache.prepare(staticDemand, source: staticPage) {
                        source.markerVisible && source.markerWorkAllowed &&
                        source.erasure == nil && source.metalInkScale == staticDemand.scale &&
                        RenderViewportRegion.covers(staticDemand.region, viewport: source.markerViewport)
                    }
                }
                .onAppear { source.markerCacheStorage = cache }
                .onChange(of: demand, initial: true) { _, next in
                    cache.tileBatch = energy.profile.tileBatch
                    cache.coverageLimit = min(24 * 1024 * 1024, energy.profile.surfaceBytes / 2)
                    cache.schedule(scene: next.scene, paints: source.paints, appendedFrom: source.appendedFrom,
                                   eligible: next.eligible, allowsWork: next.allowsWork, viewport: source.markerViewport,
                                   transfers: source.markerTransfersByPaint())
                }
                .onChange(of:source.markerViewport) { _, viewport in
                    if cache.updateViewport(viewport), eligible, source.markerWorkAllowed {
                        cache.schedule(scene:scene,paints:source.paints,appendedFrom:source.appendedFrom,
                            eligible:true,allowsWork:true,viewport:viewport,transfers:source.markerTransfersByPaint())
                    }
                }
                .onChange(of: unified?.key) { _, key in
                    if key != unifiedDisplayed { source.unifiedMarkerBaseReady = false }
                }
                .onChange(of: eligible) { _, visible in
                    if !visible {
                        staticCache.suspend()
                        unifiedDisplayed = nil
                        source.unifiedMarkerBaseReady = false
                    }
                }
                .onChange(of: energy.pressureEpoch) { _, _ in
                    cache.suspend()
                    staticCache.suspend()
                    unifiedDisplayed = nil
                    source.unifiedMarkerBaseReady = false
                }
                .onDisappear {
                    if source.markerCacheStorage === cache { source.markerCacheStorage = nil }
                    cache.suspend()
                    staticCache.suspend()
                    unifiedDisplayed = nil
                    source.unifiedMarkerBaseReady = false
                }
        }
        .allowsHitTesting(false)
    }

    private static func solidColor(_ tone: PaperTone) -> SIMD4<Double>? {
        // Les valeurs proviennent de PaperTone.hex, espace sRGB de la page.
        guard tone != .grain, let rgb = UInt32(tone.hex.dropFirst(), radix: 16) else { return nil }
        return SIMD4(Double((rgb >> 16) & 255) / 255, Double((rgb >> 8) & 255) / 255,
                     Double(rgb & 255) / 255, 1)
    }

    @ViewBuilder
    private func factorFallback(_ snapshot: MarkerMetalPageCache.Snapshot,
                                geometry: CGSize, bounds: CGRect, erasure: CGPath?) -> some View {
        let images = snapshot.tiles.compactMap { cache.image(for: $0, scale: snapshot.scene.scale) }
        // RG-160 : le repli garde sa fusion propre (multiply/screen). Le
        // `.blendMode` du parent ne s'applique pas toujours à un Canvas qui
        // fixe le sien ; un repli « normal » montrait un rectangle blanc.
        PageMarkerFactorCrop(paints: Array(source.paints.prefix(snapshot.paintCount)), dark: dark, erasure: erasure,
                             committedTiles: images.count == snapshot.tiles.count ? images : nil,
                             page: geometry, bounds: bounds)
    }
}

/// Disponible uniquement pour la validation A/B ; ne modifie aucun carnet.
/// L'utilisateur peut revenir au rendu de référence instantanément.
@available(iOS 26.0, macCatalyst 26.0, *)
struct ExperimentalMetalSettingsSection: View {
    @AppStorage("render.metal4.experimental") private var enabled = false
    @State private var supported = false
    var body: some View {
        Section {
            Picker("Moteur graphique", selection: $enabled) {
                Text("Normal").tag(false)
                Text("Metal 4 (expérimental)").tag(true)
            }
            .pickerStyle(.segmented)
            .disabled(!supported)
        } header: {
            Text("Rendu graphique")
        } footer: {
            Text(supported
                 ? "Cache d’encre GPU régional, fusion des surlignages et masques Metal, zoom à résolution adaptative, avec repli de référence si nécessaire. Désactivé par défaut. Ferme puis rouvre le carnet pour changer de moteur ; retour au rendu natif en cas d'indisponibilité."
                 : "Metal 4 n’est pas disponible sur cet appareil. Le rendu natif reste actif.")
        }
        .task {
            if let device = MTLCreateSystemDefaultDevice() {
                supported = device.supportsFamily(.metal4) && device.hasUnifiedMemory
            }
        }
    }
}
#endif
