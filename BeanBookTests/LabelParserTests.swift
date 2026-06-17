import Testing
@testable import BeanBook

@Suite("Label parser")
struct LabelParserTests {

    @Test("empty / garbage input suggests nothing")
    func emptyInput() {
        let blank = LabelParser.parse([])
        #expect(blank == ScannedLabel())

        let garbage = LabelParser.parse(["   ", "%%%", "x"])
        #expect(garbage.suggestedOrigin == nil)
        #expect(garbage.suggestedRoast == nil)
        #expect(garbage.suggestedProcess == nil)
        #expect(garbage.suggestedNotes.isEmpty)
        #expect(garbage.lines == ["%%%", "x"]) // blank-only line dropped
    }

    @Test("process keywords and synonyms")
    func process() {
        #expect(LabelParser.parse(["Washed"]).suggestedProcess == .washed)
        #expect(LabelParser.parse(["Process: Natural"]).suggestedProcess == .natural)
        #expect(LabelParser.parse(["Anaerobic Natural"]).suggestedProcess == .anaerobic)
        #expect(LabelParser.parse(["Decaffeinated"]).suggestedProcess == .decaf)
        #expect(LabelParser.parse(["Honey Process"]).suggestedProcess == .honey)
    }

    @Test("standalone honey is treated as a note, not a process")
    func honeyAmbiguity() {
        let label = LabelParser.parse(["Honey, caramel, chocolate"])
        #expect(label.suggestedProcess == nil)
        #expect(label.suggestedNotes.contains("Honey"))
    }

    @Test("roast bucketing keeps compound levels distinct")
    func roast() {
        #expect(LabelParser.parse(["Light Roast"]).suggestedRoast == .light)
        #expect(LabelParser.parse(["Medium-Light Roast"]).suggestedRoast == .mediumLight)
        #expect(LabelParser.parse(["Medium Dark Roast"]).suggestedRoast == .mediumDark)
        #expect(LabelParser.parse(["Dark Roast"]).suggestedRoast == .dark)
        // "delightful" must not register as light
        #expect(LabelParser.parse(["A delightful cup"]).suggestedRoast == nil)
    }

    @Test("origin matches countries and keeps short region detail")
    func origin() {
        #expect(LabelParser.parse(["Ethiopia · Guji"]).suggestedOrigin == "Ethiopia · Guji")
        #expect(LabelParser.parse(["Colombia"]).suggestedOrigin == "Colombia")
        #expect(LabelParser.parse(["Single Origin", "Kenya"]).suggestedOrigin == "Kenya")
        #expect(LabelParser.parse(["Blend"]).suggestedOrigin == nil)
    }

    @Test("tasting notes from delimited lists")
    func notes() {
        let comma = LabelParser.parse(["Blueberry, dark chocolate, orange"]).suggestedNotes
        #expect(comma == ["Blueberry", "Dark Chocolate", "Orange"])

        let labeled = LabelParser.parse(["Tasting notes: jasmine and peach"]).suggestedNotes
        #expect(labeled == ["Jasmine", "Peach"])

        // capped at 4
        let many = LabelParser.parse(["Cherry, lemon, honey, caramel, almond, fig"]).suggestedNotes
        #expect(many.count == 4)
    }

    @Test("realistic multi-line label")
    func realisticLabel() {
        let label = LabelParser.parse([
            "ONYX COFFEE LAB",
            "Geometry",
            "Ethiopia, Guji",
            "Washed",
            "Light Roast",
            "Blueberry, florals, honey"
        ])
        #expect(label.suggestedOrigin == "Ethiopia, Guji")
        #expect(label.suggestedProcess == .washed)
        #expect(label.suggestedRoast == .light)
        #expect(label.suggestedNotes == ["Blueberry", "Florals", "Honey"])
        #expect(label.lines.count == 6)
    }
}
