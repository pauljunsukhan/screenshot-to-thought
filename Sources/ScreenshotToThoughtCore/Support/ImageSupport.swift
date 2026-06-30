import AppKit
import Foundation

extension NSImage {
  func processingCGImage() -> CGImage? {
    var proposedRect = CGRect(origin: .zero, size: size)
    return cgImage(forProposedRect: &proposedRect, context: nil, hints: nil)
  }

  func jpegData(compression: CGFloat = 0.72) -> Data? {
    guard let cgImage = processingCGImage() else { return nil }
    let representation = NSBitmapImageRep(cgImage: cgImage)
    return representation.representation(using: .jpeg, properties: [.compressionFactor: compression])
  }
}
