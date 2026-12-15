#if !targetEnvironment(simulator)
import Foundation
import CoreGraphics
import Metal
import os

/// Une seule allocation partagée par CGContext, Metal et le fournisseur
/// CGImage. Le buffer n'est JAMAIS réécrit après publication. Le fournisseur
/// retient le propriétaire jusqu'à la libération de l'image par le système.
@MainActor
final class MarkerSharedSurface {
    private typealias Storage = MetalBufferPool.Allocation

    let texture: any MTLTexture
    let rowBytes: Int
    let width: Int
    let height: Int
    private let storage: Storage
    private var published = false
    var byteCost: Int { storage.bytes }
    private static let bitmap = CGBitmapInfo.floatComponents
        .union(.byteOrder16Little)
        .union(CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue))

    init?(device: any MTLDevice, width: Int, height: Int,
          budget: MarkerSurfaceBudget = .shared) {
        guard device.hasUnifiedMemory, (1...1024).contains(width), (1...1024).contains(height) else { return nil }
        let alignment = device.minimumLinearTextureAlignment(for: .rgba16Float)
        guard alignment > 0, alignment <= 65536 else { return nil }
        let rowBytes = ((width * 8 + alignment - 1) / alignment) * alignment
        let size = rowBytes * height
        guard let allocation = MetalBufferPool.shared.acquire(device: device, bytes: size, budget: budget) else { return nil }
        let buffer = allocation.buffer
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float,
                                                                   width: width, height: height, mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = [.shaderRead, .shaderWrite]
        guard let texture = buffer.makeTexture(descriptor: descriptor, offset: 0, bytesPerRow: rowBytes) else { return nil }
        self.texture = texture
        self.rowBytes = rowBytes
        self.width = width
        self.height = height
        self.storage = allocation
    }

    /// CGContext ne peut exister pendant une soumission GPU sur cette surface.
    /// Appelé uniquement sur une nouvelle surface avant l'encodage.
    func rasterize(_ paint: (CGContext) -> Void) -> Bool {
        guard !published, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: storage.buffer.contents(), width: width, height: height,
                                      bitsPerComponent: 16, bytesPerRow: rowBytes, space: space,
                                      bitmapInfo: Self.bitmap.rawValue) else { return false }
        paint(context)
        context.flush()
        return true
    }

    /// Après le reçu GPU uniquement. Pas de getBytes, de lecture bloquante
    /// ni de copie explicite du buffer ; CoreGraphics/SwiftUI peuvent en
    /// interne convertir l'image pour l'affichage.
    func image() -> CGImage? {
        // RG-174 : rappel de libération formé hors acteur (RenderBox libère
        // l'image sur un fil d'arrière-plan).
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = RetainedImageProvider.make(owner: storage, bytes: storage.buffer.contents(),
                                                        size: rowBytes * height) else { return nil }
        guard let image = CGImage(width: width, height: height, bitsPerComponent: 16,
                                  bitsPerPixel: 64, bytesPerRow: rowBytes, space: space,
                                  bitmapInfo: Self.bitmap, provider: provider, decode: nil,
                                  shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        published = true
        return image
    }
}
#endif
