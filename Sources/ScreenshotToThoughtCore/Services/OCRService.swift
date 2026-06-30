import CoreGraphics
import Foundation
@preconcurrency import Vision

public enum OCRService {
  public static func recognizeText(in image: CGImage) throws -> String {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = true
    request.recognitionLanguages = ["en-US"]

    let handler = VNImageRequestHandler(cgImage: image, options: [:])
    try handler.perform([request])

    let observations = request.results ?? []
    return observations
      .sorted(by: readingOrder)
      .compactMap { $0.topCandidates(1).first?.string }
      .joined(separator: "\n")
  }

  private static func readingOrder(_ lhs: VNRecognizedTextObservation, _ rhs: VNRecognizedTextObservation) -> Bool {
    let rowDelta = abs(lhs.boundingBox.midY - rhs.boundingBox.midY)
    if rowDelta > 0.025 {
      return lhs.boundingBox.midY > rhs.boundingBox.midY
    }
    return lhs.boundingBox.minX < rhs.boundingBox.minX
  }
}
