import Foundation

extension FeatureID {
    public static let upcomingEvents = FeatureID(rawValue: "calendar.upcoming")
    public static let tasks = FeatureID(rawValue: "calendar.tasks")
    public static let overlaps = FeatureID(rawValue: "calendar.overlaps")
    public static let foundEvents = FeatureID(rawValue: "calendar.found")
    public static let preparation = FeatureID(rawValue: "calendar.prepare")
}

extension SuggestionKind {
    public static let conflict = SuggestionKind(rawValue: "conflict")
    public static let newEvent = SuggestionKind(rawValue: "newEvent")
    public static let preparation = SuggestionKind(rawValue: "preparation")
}

public struct CalendarThing: ThingModule {
    public init() {}

    public let contract = ThingContract(
        id: .calendar, name: "Calendar", symbol: "calendar", purpose: "Understand upcoming events and tasks, and help you prepare.",
        summary: "What’s next, and what to bring", sources: [.nativeCalendar, .reminders, .googleCalendar, .googleTasks])

    public let features = [
        ThingFeature(id: .upcomingEvents, name: "Upcoming events", symbol: "calendar", sources: [.nativeCalendar, .googleCalendar], work: .search,
            settings: [.words(isOptional: true), .period]),
        ThingFeature(id: .tasks, name: "Tasks", symbol: "checklist", sources: [.reminders, .googleTasks], work: .search,
            settings: [.words(isOptional: true), .period]),
        ThingFeature(
            id: .overlaps, name: "Overlapping events", symbol: "calendar.badge.exclamationmark", sources: [.nativeCalendar],
            work: .suggestions([.conflict]), importance: 2, phrases: #"\b(overlap\w*|conflict\w*|double[- ]book\w*|clash\w*)\b"#),
        ThingFeature(
            id: .foundEvents, name: "Events found in files", symbol: "calendar.badge.plus", sources: [.nativeCalendar],
            work: .suggestions([.newEvent]), importance: 1.5, subject: "adding events found in documents",
            joinsLinks: .all),
        ThingFeature(
            id: .preparation, name: "Get ready", symbol: "bag", sources: [.nativeCalendar],
            work: .suggestions([.preparation]), importance: 2, joinsLinks: .first, phrases: #"\bget(ting)? ready\b|\bprepar(e|ation)\b"#),
        ThingFeature(id: .umbrella, name: "Umbrella", symbol: "umbrella", sources: [.nativeCalendar], work: .companion),
    ]

    public let tools = [
        ToolDefinition(id: .searchEvents, thing: .calendar, source: .nativeCalendar, effect: .read, parameters: ToolDefinition.search),
        ToolDefinition(id: .searchGoogleEvents, thing: .calendar, source: .googleCalendar, effect: .read, parameters: ToolDefinition.search),
        ToolDefinition(id: .searchTasks, thing: .calendar, source: .googleTasks, effect: .read, parameters: ToolDefinition.search),
        ToolDefinition(id: .searchReminders, thing: .calendar, source: .reminders, effect: .read, parameters: ToolDefinition.search),
        ToolDefinition(id: .checkReminder, thing: .calendar, source: .reminders, effect: .modify,
                       parameters: ["reminder": .init(.string), "done": .init(.boolean)], approval: "Check Off"),
        ToolDefinition(id: .createEvent, thing: .calendar, source: .nativeCalendar, effect: .modify,
                       parameters: ["title": .init(.string), "start": .init(.date), "end": .init(.date),
                                    "allDay": .init(.boolean), "notes": .init(.string, required: false)],
                       approval: "Add to Calendar"),
        ToolDefinition(id: .updateEvent, thing: .calendar, source: .nativeCalendar, effect: .modify,
                       parameters: ["event": .init(.string), "start": .init(.date), "end": .init(.date),
                                    "span": .init(.string, required: false)], approval: "Move Event"),
        ToolDefinition(id: .removeEvent, thing: .calendar, source: .nativeCalendar, effect: .modify, deletes: true,
                       parameters: ["event": .init(.string), "title": .init(.string)], approval: "Remove Event"),
    ]

    /// Dates in files, notes and screenshots count too, if the user lets those Things read them.
    public func suggestions(from context: SuggestionContext) async throws -> [Suggestion] {
        guard await context.canRead(.nativeCalendar) else { return [] }
        let now = context.now
        let events = try await context.resources(.nativeCalendar)
        let items = try await context.resources(.files) + context.resources(.notes) + context.resources(.photos).filter { $0.kind == .screenshot }
        // Dates in old items are mostly in the past, so only recent ones are read.
        let recent = items.filter { ($0.modified ?? $0.created ?? .distantPast) > now.addingTimeInterval(-120 * 86_400) }
        var found: [Suggestion] = []
        for item in recent.prefix(400) {
            try Task.checkCancellation()
            found += Organizer.events(in: item, text: try await context.text(of: item, limit: 8_000), existing: events, now: now)
        }
        return found + (try await urgentSuggestions(from: context))
    }

    /// A date in something the answer cites, if it is ahead and not on the calendar yet.
    public func followUps(to cited: [SearchHit], in context: SuggestionContext) async throws -> [CustomThing.Change] {
        guard await context.canRead(.nativeCalendar) else { return [] }
        let events = try await context.resources(.nativeCalendar)
        for hit in cited where [.document, .screenshot, .message, .note].contains(hit.resource.kind) {
            let stored = try await context.text(of: hit.resource, limit: 8_000)
            let found = Organizer.events(in: hit.resource, text: stored.isEmpty ? hit.excerpt : stored, existing: events, now: context.now)
            if let draft = found.first?.action, let start = draft.date("start") {
                let isAllDay = draft.call.arguments["allDay"] == .boolean(true)
                let day = start.formatted(.dateTime.weekday(.wide).month(.wide).day()) + (isAllDay ? "" : " at \(start.formatted(date: .omitted, time: .shortened))")
                return [.init(title: "Add “\(draft.text("title"))”", detail: day, draft: draft)]
            }
        }
        return []
    }

    public let urgentKinds: Set<SuggestionKind> = [.conflict]

    public func urgentSuggestions(from context: SuggestionContext) async throws -> [Suggestion] {
        let now = context.now
        return Schedule.conflictSuggestions(try await context.resources(.nativeCalendar).filter { ($0.ends ?? .distantPast) > now })
    }

    public let changes = [
        ThingChange(
            id: .addEvent, name: "Add calendar events", tool: .createEvent, source: nil,
            rule: { _ in
                "Add events to the calendar for appointments and due dates that aren't on it yet, one change for each. \"name\" is a short title, "
                    + "\"date\" its day as YYYY-MM-DD, \"time\" its start as HH:MM if there is one, and \"items\" the number of the result. "
                    + CustomThing.Proposal.addEvent.example(#""name":"Dentist","items":[2],"date":"2030-05-04","time":"09:30""#)
            },
            draft: event,
            isAskedFor: {
                ThingChange.matches(#"\b(add|put|enter|save) .*\bcalendar\b|\b(create|make|add) .*\bevents?\b"#, $0)
            }),
    ]

    @Sendable private static func event(_ idea: ThingChange.Idea, _ material: ThingChange.Material) -> CustomThing.Change? {
        let calendar = Calendar.current, name = idea.name
        guard let day = idea.date.flatMap(Engine.date), material.days.contains(calendar.startOfDay(for: day)),
              day >= calendar.startOfDay(for: material.now),
              !material.hits.contains(where: {
                  $0.resource.kind == .event && $0.resource.created.map { calendar.isDate($0, inSameDayAs: day) } == true
                      && $0.resource.title.localizedCaseInsensitiveCompare(name) == .orderedSame
              }) else { return nil }
        let clock = idea.time?.split(separator: ":").compactMap { Int($0) } ?? []
        let start = clock.count == 2 ? calendar.date(bySettingHour: clock[0], minute: clock[1], second: 0, of: day) : nil
        let picked = material.items(idea).map(\.reference)
        // What came from Google counts as evidence even if the model didn't say so.
        let evidence = picked + material.hits.map(\.id).filter { $0.source.isLive && !picked.contains($0) }
        return .init(
            title: "Add “\(name)” on \(day.formatted(date: .abbreviated, time: .omitted))",
            draft: .createEvent(
                title: name, start: start ?? day, end: start?.addingTimeInterval(3_600) ?? day, allDay: start == nil, evidence: evidence))
    }
}
