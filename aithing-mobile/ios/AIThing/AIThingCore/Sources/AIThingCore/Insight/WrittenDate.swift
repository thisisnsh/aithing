import Foundation

/// A calendar date written out in a text.
struct WrittenDate {
    let date: Date
    let hasTime: Bool
    let range: Range<String.Index>

    /// "Tomorrow" doesn't count, because it depends on when the text was written.
    static func all(in text: String) -> [WrittenDate] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else { return [] }
        // After these words the detector sees a span that starts today and reports today,
        // or nothing. Blanks of the same length keep every position valid.
        let masked = NSMutableString(string: text)
        for match in spanWords.matches(in: text, range: NSRange(location: 0, length: masked.length)) {
            masked.replaceCharacters(in: match.range, with: String(repeating: " ", count: match.range.length))
        }
        return detector.matches(in: masked as String, range: NSRange(location: 0, length: masked.length)).compactMap { match in
            guard let date = match.date, let range = Range(match.range, in: text) else { return nil }
            let words = text[range]
            guard words.contains(where: \.isNumber),
                  words.range(
                    of: #"jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec|\d[/.\-]\d"#,
                    options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
            let hasTime = words.range(of: #"\d{1,2}:\d{2}|\d\s?(am|pm)"#, options: [.regularExpression, .caseInsensitive]) != nil
            return WrittenDate(date: hasTime ? date : Calendar.current.startOfDay(for: date), hasTime: hasTime, range: range)
        }
    }

    private static let spanWords = try! NSRegularExpression(
        pattern: #"\b(due|before|until|till|through|thru|ends?|ending|by)\b"#, options: .caseInsensitive)
}
