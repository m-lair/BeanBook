import Foundation

/// Best-effort structured fields extracted from a coffee-bag label's recognized text.
/// `lines` keeps every recognized line so the review UI can offer tap-to-assign for the
/// fields we deliberately don't guess (roaster, bean name).
struct ScannedLabel: Equatable {
    var lines: [String] = []
    var suggestedOrigin: String? = nil
    var suggestedRoast: RoastLevel? = nil
    var suggestedProcess: ProcessMethod? = nil
    var suggestedNotes: [String] = []
}

/// Pure, deterministic mapping from OCR lines → bag fields. No Vision/UIKit — fully unit-testable.
/// Conservative by design: it emits a suggestion only on a clear match, leaving ambiguous fields
/// (roaster, bean) for the user to assign in the review step.
enum LabelParser {
    static func parse(_ rawLines: [String]) -> ScannedLabel {
        let lines = rawLines
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        return ScannedLabel(
            lines: lines,
            suggestedOrigin: detectOrigin(lines),
            suggestedRoast: detectRoast(lines),
            suggestedProcess: detectProcess(lines),
            suggestedNotes: detectNotes(lines)
        )
    }

    // MARK: - Process

    /// `honey` is intentionally absent from the standalone pass — it collides with the common
    /// "honey" tasting note. We only accept honey when a line explicitly mentions processing.
    private static let processKeywords: [(needle: String, method: ProcessMethod)] = [
        ("anaerobic", .anaerobic),
        ("decaffeinated", .decaf),
        ("decaf", .decaf),
        ("washed", .washed),
        ("fully washed", .washed),
        ("wet process", .washed),
        ("natural", .natural),
        ("dry process", .natural)
    ]

    private static func detectProcess(_ lines: [String]) -> ProcessMethod? {
        // Pass 1: a line that explicitly talks about processing resolves any keyword, incl. honey.
        for line in lines {
            let lower = line.lowercased()
            guard lower.contains("process") || lower.contains("processed") else { continue }
            if lower.contains("anaerobic") { return .anaerobic }
            if lower.contains("decaf") { return .decaf }
            if lower.contains("honey") { return .honey }
            if lower.contains("washed") || lower.contains("wet") { return .washed }
            if lower.contains("natural") || lower.contains("dry") { return .natural }
        }
        // Pass 2: standalone unambiguous keywords anywhere on the label.
        for line in lines {
            let lower = line.lowercased()
            for entry in processKeywords where containsWord(lower, entry.needle) {
                return entry.method
            }
        }
        return nil
    }

    // MARK: - Roast

    private static func detectRoast(_ lines: [String]) -> RoastLevel? {
        for line in lines {
            let lower = line.lowercased()
            // Compound levels first so "medium-light" isn't swallowed by "light"/"medium".
            if lower.contains("medium-light") || lower.contains("medium light") { return .mediumLight }
            if lower.contains("medium-dark") || lower.contains("medium dark") { return .mediumDark }
        }
        for line in lines {
            let lower = line.lowercased()
            // Prefer lines that actually say "roast" to avoid matching descriptive copy.
            guard lower.contains("roast") || lower.contains("blonde") else { continue }
            if lower.contains("light") || lower.contains("blonde") { return .light }
            if lower.contains("dark") || lower.contains("french") || lower.contains("italian") { return .dark }
            if lower.contains("medium") { return .medium }
        }
        return nil
    }

    // MARK: - Origin

    /// Coffee-producing countries plus a handful of regions commonly printed as the origin.
    private static let origins: [String] = [
        "Ethiopia", "Colombia", "Kenya", "Guatemala", "Brazil", "Costa Rica", "Honduras",
        "Panama", "Peru", "Mexico", "Nicaragua", "El Salvador", "Ecuador", "Bolivia",
        "Rwanda", "Burundi", "Tanzania", "Uganda", "Yemen", "Indonesia", "Sumatra",
        "Java", "Sulawesi", "India", "Vietnam", "Jamaica", "Hawaii", "Congo", "Zambia",
        "Malawi", "Myanmar", "Thailand", "Papua New Guinea", "Timor", "Laos", "Mexico"
    ]

    private static let originSentinels: Set<String> = ["blend", "single origin", "single-origin"]

    private static func detectOrigin(_ lines: [String]) -> String? {
        for line in lines {
            let lower = line.lowercased()
            if originSentinels.contains(lower) { continue }
            for country in origins where containsWord(lower, country.lowercased()) {
                // Keep the whole line when short (captures "Ethiopia · Guji"); else just the country.
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                return trimmed.count <= 40 ? trimmed : country
            }
        }
        return nil
    }

    // MARK: - Tasting notes

    private static let noteVocabulary: Set<String> = [
        "chocolate", "dark chocolate", "milk chocolate", "cocoa", "caramel", "honey",
        "brown sugar", "molasses", "toffee", "butterscotch", "maple", "vanilla", "graham",
        "graham cracker", "fudge", "praline", "citrus", "lemon", "orange", "grapefruit",
        "lime", "berry", "red berry", "red fruit", "blueberry", "blackberry", "strawberry",
        "raspberry", "cherry", "dark cherry", "stone fruit", "peach", "apricot", "plum",
        "pluot", "apple", "red apple", "grape", "wine", "fig", "date", "raisin", "dried fruit",
        "floral", "florals", "jasmine", "rose", "hibiscus", "black tea", "almond", "hazelnut",
        "walnut", "peanut", "nutty", "toasted nuts", "tropical", "tropical fruit", "mango",
        "pineapple", "passion fruit", "papaya", "melon", "cinnamon", "spice", "creamy", "juicy"
    ]

    private static let noteDelimiters = CharacterSet(charactersIn: ",·•|/\n")

    private static func detectNotes(_ lines: [String]) -> [String] {
        var best: [String] = []
        for line in lines {
            let lower = line.lowercased()
            let labeled = lower.contains("notes") || lower.contains("tasting") || lower.contains("flavor")
            // Strip a leading "Tasting notes:" style label before splitting.
            let payload = line.components(separatedBy: ":").count > 1 && labeled
                ? line.components(separatedBy: ":").dropFirst().joined(separator: ":")
                : line

            let tokens = payload
                .components(separatedBy: noteDelimiters)
                .flatMap { $0.components(separatedBy: " and ") }
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && $0.split(separator: " ").count <= 3 }

            guard tokens.count >= 2 else { continue }
            let vocabHits = tokens.filter { noteVocabulary.contains($0.lowercased()) }.count
            // Accept when the line is explicitly labeled, or most tokens are known descriptors.
            guard labeled || vocabHits * 2 >= tokens.count else { continue }

            let cleaned = tokens.map { capitalizeNote($0) }
            if cleaned.count > best.count { best = cleaned }
        }
        return Array(best.prefix(4))
    }

    private static func capitalizeNote(_ token: String) -> String {
        token.split(separator: " ")
            .map { $0.prefix(1).uppercased() + $0.dropFirst().lowercased() }
            .joined(separator: " ")
    }

    // MARK: - Helpers

    /// Whole-word containment so "light" doesn't match "delightful", etc.
    private static func containsWord(_ haystack: String, _ word: String) -> Bool {
        guard let range = haystack.range(of: word) else { return false }
        let before = range.lowerBound == haystack.startIndex
            ? nil : haystack[haystack.index(before: range.lowerBound)]
        let after = range.upperBound == haystack.endIndex
            ? nil : haystack[range.upperBound]
        let isBoundary: (Character?) -> Bool = { ch in
            guard let ch else { return true }
            return !(ch.isLetter || ch.isNumber)
        }
        return isBoundary(before) && isBoundary(after)
    }
}
