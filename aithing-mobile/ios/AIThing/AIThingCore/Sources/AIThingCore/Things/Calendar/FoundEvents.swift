import Foundation

extension Organizer {
    /// Proposes events for future dates that appear next to words like "flight".
    public static func events(
        in resource: Resource, text: String, existing: [Resource], now: Date = .now
    ) -> [Suggestion] {
        let text = String(text.prefix(8_000))
        let cues = [
            "flight": "Flight", "departure": "Departure", "check-in": "Check-in", "reservation": "Reservation",
            "appointment": "Appointment", "concert": "Concert", "boarding": "Flight", "due date": "Payment due",
            "payment due": "Payment due", "renewal": "Renewal", "deadline": "Deadline",
        ]
        for written in WrittenDate.all(in: text) {
            let date = written.date, position = written.range, hasTime = written.hasTime
            guard date > now, date < now.addingTimeInterval(366 * 86_400) else { continue }
            let start = text.index(position.lowerBound, offsetBy: -80, limitedBy: text.startIndex) ?? text.startIndex
            let context = text[start..<position.upperBound].lowercased()
            guard let cue = cues.keys.sorted().first(where: context.contains) else { continue }
            let matched = String(text[position])
            let day = Calendar.current.startOfDay(for: date)
            // Something that day already mentions it, so don't offer a second event.
            if existing.contains(where: {
                guard let created = $0.created else { return false }
                return Calendar.current.isDate(created, inSameDayAs: date)
                    && $0.title.lowercased().contains(cues[cue]!.lowercased().split(separator: " ")[0])
            }) { continue }
            let from = hasTime ? date : day
            let title = "\(cues[cue]!): \(URL(filePath: resource.title).deletingPathExtension().lastPathComponent)"
            return [Suggestion(
                key: "event|\(cue)|\(Int(day.timeIntervalSince1970 / 86_400))", kind: .newEvent,
                title: "Add “\(cues[cue]!)” to your calendar",
                reason: "“\(matched)” appears near “\(cue)” in “\(resource.title)”.",
                confidence: .possible, evidence: [resource.reference],
                action: .createEvent(
                    title: title, start: from, end: hasTime ? from.addingTimeInterval(3_600) : from, allDay: !hasTime))]
        }
        return []
    }
}
