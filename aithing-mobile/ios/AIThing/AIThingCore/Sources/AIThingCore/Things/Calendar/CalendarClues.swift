import Foundation

extension ClueKind {
    public static let event = ClueKind(rawValue: "event")
}

extension CalendarThing {
    /// Events of the last months and the year ahead. Google Calendar is read only when the
    /// user looks at it, so it leaves none.
    public func clues(from context: SuggestionContext) async throws -> [Clue]? {
        let start = context.now.addingTimeInterval(-Clue.daysBack * 86_400), month = 28 * 86_400.0
        var clues: [Clue] = []
        for event in Schedule.deduplicated(try await context.resources(.nativeCalendar)) {
            guard let from = event.created, (event.ends ?? from) > start,
                  !["declined", "canceled", "birthday"].contains(where: { event.details[$0] == "true" }) else { continue }
            let repeats = event.details["recurring"] == "true"
            // Holidays and the like, from a calendar that someone else keeps. A trip from a travel
            // app has a place.
            if event.details["subscribed"] == "true", Schedule.isAllDay(event), event.details["location"]?.isEmpty != false { continue }
            // Enough of a series to tell that it's nothing special.
            if repeats, abs(from.timeIntervalSince(context.now)) > month { continue }
            try Task.checkCancellation()
            var clue = Clue(
                id: "event|\(event.reference.identifier)", thing: id, kind: .event, title: event.title, items: [event.reference], found: context.now)
            clue.period = .init(from, event.ends, isAllDay: Schedule.isAllDay(event))
            clue.repeats = repeats
            clue.confidence = .certain
            let place = Clue.Place(name: event.details["location"].flatMap { $0.isEmpty ? nil : $0 }, latitude: event.latitude, longitude: event.longitude)
            if place != Clue.Place() { clue.place = place }
            clue.people = event.guests.filter { !$0.hasDeclined && !$0.email.isEmpty }.prefix(20).map { .init(name: $0.name, email: $0.email) }
            var details = try await context.details(of: event)
            // An event says itself when it is. A date in its notes is about something else.
            details.period = nil
            clue.add(details)
            clue.isAway = clue.isAway || Schedule.isTrip(event)
            clues.append(clue)
        }
        return clues
    }

    /// An event, if something is ahead and nothing of it is on the calendar.
    public func additions(to group: LinkedGroup, in context: SuggestionContext) async throws -> [CustomThing.Change] {
        guard await context.canRead(.nativeCalendar), let period = group.period, period.end > context.now,
              !group.clues.contains(where: { $0.kind == .event }) else { return [] }
        let name = group.name ?? group.plainName
        let isAllDay = period.isAllDay || !Calendar.current.isDate(period.start, inSameDayAs: period.last)
        let start = isAllDay ? Calendar.current.startOfDay(for: period.start) : period.start
        let end = isAllDay ? Calendar.current.startOfDay(for: period.last) : max(period.end, start.addingTimeInterval(3_600))
        return [.init(
            title: "Add “\(name)” to your calendar", detail: period.days(now: context.now),
            draft: .createEvent(title: name, start: start, end: end, allDay: isAllDay, evidence: group.items))]
    }
}
