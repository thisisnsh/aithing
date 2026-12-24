import Foundation

extension CalendarThing {
    public func offers(from suggestions: [Suggestion], in context: OfferContext) -> [Offer] {
        // Two weekly meetings that overlap are one thing to look at, not one for every week.
        var weeks: [Set<String>: [Suggestion]] = [:]
        func pair(_ suggestion: Suggestion) -> Set<String> { Set(context.resources(suggestion.evidence).map(\.title)) }
        for suggestion in suggestions where suggestion.kind == .conflict { weeks[pair(suggestion), default: []].append(suggestion) }
        return suggestions.compactMap { suggestion in
            switch suggestion.kind {
            case .conflict:
                let same = (weeks[pair(suggestion)] ?? []).sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
                // Listed where the best one of them is.
                guard weeks.removeValue(forKey: pair(suggestion)) != nil, let next = same.first else { return nil }
                return overlap(next, and: Array(same.dropFirst()), context) ?? offer(suggestion)
            case .newEvent:
                return offer(
                    suggestion, detail: context.resources(suggestion.evidence).first.map { "found in \($0.title)" },
                    heading: .init("Add to calendar", suggestion.reason))
            default: return offer(suggestion)
            }
        }
    }

    /// Only the overlap that was looked at is settled. The same one next week stays.
    public func settled(_ offer: Offer, by draft: ActionDraft) -> [Suggestion.ID: Suggestion.Status] {
        offer.feature == .overlaps ? offer.suggestions.first.map { [$0.id: .accepted] } ?? [:]
            : Dictionary(uniqueKeysWithValues: offer.suggestions.map { ($0.id, .accepted) })
    }

    private func overlap(_ suggestion: Suggestion, and later: [Suggestion], _ context: OfferContext) -> Offer? {
        let events = context.resources(suggestion.evidence)
        guard events.count == 2, let start = events.compactMap(\.created).max() else { return nil }
        // The one that starts later gives way, unless only the other one can move.
        let moving = [events[1], events[0]].first(where: Schedule.canMove)
        let day = context.day(start)
        let heading = moving.map { moving in
            let other = events[0].reference == moving.reference ? events[1] : events[0]
            let minutes = Schedule.shared(events[0], events[1])
            return Offer.Heading("Move \(moving.title)", "It shares \(Schedule.length(minutes)) with \(other.title)\(Self.on(day)).")
        }
        return Offer(
            id: suggestion.id.uuidString, thing: id, feature: .overlaps, title: "\(events[0].title) overlaps \(events[1].title)",
            detail: "\(contract.name), \(day) at \(start.formatted(date: .omitted, time: .shortened))"
                + (later.isEmpty ? "" : later.count == 1 ? ", and once more" : ", and \(later.count) more times"), reason: "Both are on your calendar\(Self.on(day)) at \(start.formatted(date: .omitted, time: .shortened)).",
            items: suggestion.evidence, suggestions: [suggestion] + later,
            draft: moving.map { .moveEvent($0.reference, start: $0.created!, end: $0.ends!, span: $0.details["recurring"] == "true" ? .this : nil) },
            heading: heading)
    }

    /// "today" stands alone, "Monday" and "January 8" need a word before them.
    static func on(_ day: String) -> String { ["today", "tomorrow", "yesterday"].contains(day) ? " \(day)" : " on \(day)" }

    /// An event worth getting ready for, as a line on Home that opens its own page.
    public func offer(_ preparation: Briefing.Preparation, in context: OfferContext) -> Offer {
        let event = preparation.event, start = event.created ?? context.now, day = context.day(start)
        let when = Schedule.isAllDay(event) ? day : "\(day) at \(start.formatted(date: .omitted, time: .shortened))"
        let count = preparation.related.count
        return Offer(
            id: "\(FeatureID.preparation.rawValue)|\(event.reference.identifier)", thing: id, feature: .preparation, title: "Get ready for \(event.title)",
            detail: "\(contract.name), \(when)", reason: "\(when.prefix(1).uppercased() + when.dropFirst()). \(count == 1 ? "1 item" : "\(count) items") may help.",
            items: [event.reference] + preparation.related.map(\.id), opens: .page, due: start)
    }
}
