import Foundation
import Vision
import UIKit

/// On-device OCR for coffee-bag labels. Wraps Vision's text recognizer; no network, no
/// new permission (runs on an already-captured still image).
enum LabelOCR {
    /// Recognizes text in `data` and returns the lines ordered top → bottom.
    /// Returns an empty array if the image can't be decoded or no text is found.
    static func recognizeLines(in data: Data) async -> [String] {
        await Task.detached(priority: .userInitiated) {
            guard let cgImage = UIImage(data: data)?.cgImage else { return [] }

            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up)
            do {
                try handler.perform([request])
            } catch {
                return []
            }

            let observations = request.results ?? []
            // Vision's origin is bottom-left, so a larger midY sits higher on the label.
            return observations
                .sorted { $0.boundingBox.midY > $1.boundingBox.midY }
                .compactMap { $0.topCandidates(1).first?.string }
        }.value
    }
}
