import Testing
import UIKit
@testable import BeanBook

/// Round-trips real Vision OCR: render a label into an image, recognize it, and parse the result.
/// Proves the on-device pipeline (LabelOCR → LabelParser) actually works in the Simulator.
@Suite("Label OCR round-trip")
struct LabelOCRTests {

    private func renderLabel(_ lines: [String]) -> Data {
        let size = CGSize(width: 800, height: 1000)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 56),
                .foregroundColor: UIColor.black,
                .paragraphStyle: paragraph
            ]
            var y: CGFloat = 120
            for line in lines {
                (line as NSString).draw(
                    in: CGRect(x: 0, y: y, width: size.width, height: 90),
                    withAttributes: attrs
                )
                y += 130
            }
        }
        return image.jpegData(compressionQuality: 0.95)!
    }

    @Test("recognizes and parses a rendered label")
    func roundTrip() async {
        let data = renderLabel(["Ethiopia", "Washed", "Light Roast", "Blueberry, Chocolate, Orange"])
        let lines = await LabelOCR.recognizeLines(in: data)

        #expect(!lines.isEmpty)

        let label = LabelParser.parse(lines)
        #expect(label.suggestedOrigin == "Ethiopia")
        #expect(label.suggestedProcess == .washed)
        #expect(label.suggestedRoast == .light)
        #expect(label.suggestedNotes.contains("Chocolate"))
    }

    @Test("blank image yields no text")
    func blankImage() async {
        let data = renderLabel([])
        let lines = await LabelOCR.recognizeLines(in: data)
        #expect(lines.isEmpty)
    }
}
