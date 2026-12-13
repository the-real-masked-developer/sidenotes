#if !targetEnvironment(simulator)
import UIKit
import Combine
import Observation
import Metal
import os
import Darwin

/// Un seul observateur des événements système pour tout le moteur
/// expérimental. Aucune surveillance périodique ni capteur supplémentaire.
@available(iOS 26.0, macCatalyst 26.0, *)
@MainActor @Observable
final class RenderEnergyEnvironment {
    static let shared = RenderEnergyEnvironment()
    private(set) var profile: RenderEnergyProfile
    private(set) var pressureEpoch: UInt64 = 0
    @ObservationIgnored private var pressure = false
    @ObservationIgnored private var active: Bool
    @ObservationIgnored private var observers: [AnyCancellable] = []
    @ObservationIgnored private var availableBytes: UInt64?
    @ObservationIgnored private var applied = false
    @ObservationIgnored private var loggedInitialMemory = false
    @ObservationIgnored private weak var lastDevice: (any MTLDevice)?
    private static let logger = Logger(subsystem: "com.monnom.sidenotes", category: "RenderingMemory")


    private init() {
        active = UIApplication.shared.applicationState == .active
        let headroom = Self.headroom()
        availableBytes = headroom
        profile = Self.makeProfile(active: active, pressure: false, availableBytes: headroom)
        apply()
        observe(UIApplication.didReceiveMemoryWarningNotification) { owner in
            owner.pressure = true
            owner.pressureEpoch &+= 1
            owner.availableBytes = Self.headroom()
            owner.apply()
            owner.logMemory(device: owner.lastDevice)
        }
        observe(UIApplication.willResignActiveNotification) { owner in
            owner.availableBytes = Self.headroom()
            if owner.loggedInitialMemory { owner.logMemory(device: owner.lastDevice) }
            owner.active = false
            owner.apply()
        }
        observe(UIApplication.didBecomeActiveNotification) { owner in
            owner.active = true
            owner.loggedInitialMemory = false
            owner.pressure = false
            owner.availableBytes = Self.headroom()
            owner.apply()
        }
        observe(ProcessInfo.thermalStateDidChangeNotification) { $0.apply() }
        observe(Notification.Name.NSProcessInfoPowerStateDidChange) { $0.apply() }
    }

    private func observe(_ name: Notification.Name, action: @escaping @MainActor (RenderEnergyEnvironment) -> Void) {
        let observer = NotificationCenter.default.publisher(for: name)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    if let self { action(self) }
                }
            }
        observers.append(observer)
    }

    private static func headroom() -> UInt64? {
        let bytes = UInt64(os_proc_available_memory())
        #if targetEnvironment(macCatalyst)
        return bytes == 0 ? nil : bytes
        #else
        return bytes
        #endif
    }

    @discardableResult
    func refreshMemoryHeadroom(device: any MTLDevice) -> Bool {
        availableBytes = Self.headroom()
        lastDevice = device
        let previous = profile
        apply()
        if !loggedInitialMemory || previous != profile {
            loggedInitialMemory = true
            logMemory(device: device)
        }
        return profile.allowed && profile.surfaceBytes > 0 && profile.drawableBytes > 0
    }

    private func logMemory(device: (any MTLDevice)?) {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let capacity = Int(count)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        let footprint = result == KERN_SUCCESS ? String(info.phys_footprint) : "unavailable"
        let available = availableBytes.map { String($0) } ?? "unavailable"
        let gpu = device.map { String($0.currentAllocatedSize) } ?? "unavailable"
        // Ces métriques se recouvrent en mémoire unifiée.
        Self.logger.info("footprint=\(footprint, privacy: .public) headroom=\(available, privacy: .public) metal=\(gpu, privacy: .public) ink=\(MarkerSurfaceBudget.inkRasters.bytes, privacy: .public) surfaces=\(MarkerSurfaceBudget.shared.bytes, privacy: .public) drawableEstimate=\(MarkerSurfaceBudget.drawables.bytes, privacy: .public) layers=\(MarkerSurfaceBudget.drawableCount.bytes, privacy: .public)")
    }

    private static func makeProfile(active: Bool, pressure: Bool, availableBytes: UInt64?) -> RenderEnergyProfile {
        let process = ProcessInfo.processInfo
        let thermal = RenderEnergyProfile.Thermal(rawValue: process.thermalState.rawValue) ?? .serious
        return .make(memoryBytes: process.physicalMemory, lowPower: process.isLowPowerModeEnabled,
                     thermal: thermal, active: active, pressure: pressure, availableBytes: availableBytes)
    }

    private func apply() {
        let next = Self.makeProfile(active: active, pressure: pressure, availableBytes: availableBytes)
        guard !applied || next != profile else { return }
        applied = true
        MarkerSurfaceBudget.shared.setLimit(next.surfaceBytes)
        MarkerSurfaceBudget.drawables.setLimit(next.drawableBytes)
        MarkerSurfaceBudget.inkRasters.setLimit(next.inkRasterBytes)
        MarkerSurfaceBudget.drawableCount.setLimit(next.maxDrawableLayers)
        MetalBufferPool.shared.setIdleLimit(next.idlePoolBytes)
        // RTI-08 : textures R8 du trait en direct au repos, vidées en arrière-plan et sous pression mémoire.
        LiveStrokeRenderer.setIdleSurfaceLimit(next.idlePoolBytes)
        // RTI-10 : arrière-plan, pression mémoire ou marge critique : rendre les sources retenues
        // par l'ensemble de résidence du compositeur (sans jamais le créer).
        if next.idlePoolBytes == 0 { MetalAnnotationCompositor.trimResidencyIfLoaded() }
        RenderEnergyScheduler.shared.setEnvironmentAllowed(next.allowed)
        RenderEnergyScheduler.drawableAdmission.setEnvironmentAllowed(next.allowed)
        if profile != next {
            if MarkerSurfaceBudget.shared.bytes > next.surfaceBytes ||
                MarkerSurfaceBudget.drawables.bytes > next.drawableBytes ||
                MarkerSurfaceBudget.drawableCount.bytes > next.maxDrawableLayers ||
                MarkerSurfaceBudget.inkRasters.bytes > next.inkRasterBytes {
                pressureEpoch &+= 1
            }
            profile = next
        }
    }
}
#endif
