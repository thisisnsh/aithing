import Foundation

/// The numbers in an answer that point at its sources, such as [2] or [1, 3].
public enum Citation {
    private static var pattern: Regex<(Substring, Substring)> { /[ \u{00A0}]?\[(\d{1,2}(?:\s?,\s?\d{1,2})*)\]/ }

    /// Each number once, in the order in which they come up.
    public static func numbers(in text: String) -> [Int] {
        var seen: Set<Int> = []
        return text.matches(of: pattern).flatMap { parse($0.output.1) }.filter { $0 > 0 && seen.insert($0).inserted }
    }

    private static func parse(_ list: Substring) -> [Int] { list.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) } }

    /// Replaces them by what `mark` makes of the numbers. Those without a source go.
    public static func replacing(in text: AttributedString, sources: Int, mark: ([Int]) -> AttributedString) -> AttributedString {
        var result = text
        // From the end, so that what comes before stays where it is.
        for match in String(text.characters).matches(of: pattern).reversed() {
            let plain = String(text.characters)
            let start = plain.distance(from: plain.startIndex, to: match.range.lowerBound), length = plain.distance(from: match.range.lowerBound, to: match.range.upperBound)
            let from = result.index(result.startIndex, offsetByCharacters: start), to = result.index(from, offsetByCharacters: length)
            let known = parse(match.output.1).filter { (1...max(1, sources)).contains($0) && sources > 0 }
            result.replaceSubrange(from..<to, with: known.isEmpty ? AttributedString() : mark(known))
        }
        return result
    }
}
