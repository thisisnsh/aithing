import Foundation

extension Engine {
    /// Today's events, and related items for what's coming up. Uses no language model.
    /// Live events are only listed: nothing is looked up or worked out from them.
    public func briefing(
        scope: AccessScope, embedder: (any Embedder)?, liveEvents: [Resource] = [], now: Date = .now
    ) async throws -> Briefing {
        let unavailable = scope.unreadableSources
        let online = liveEvents.filter {
            scope.readableSources.contains($0.reference.source) && ($0.ends ?? .distantFuture) > now && $0.details["declined"] != "true"
        }
        guard scope.readableSources.contains(.nativeCalendar) else {
            return Briefing(today: online, preparations: [], conflicts: 0, unavailable: unavailable)
        }
        let tomorrow = Calendar.current.startOfDay(for: now).addingTimeInterval(86_400 * 1.5)
        let endOfToday = Calendar.current.startOfDay(for: tomorrow)
        let week = Schedule.deduplicated(try await library.resources(
            SearchFilter(sources: [.nativeCalendar], after: now, before: now.addingTimeInterval(14 * 86_400)),
            newestFirst: false)).filter { $0.details["canceled"] != "true" && $0.details["declined"] != "true" }

        let others = scope.readableSources.filter { $0 != .nativeCalendar && !$0.isLive }
        var preparations: [Briefing.Preparation] = []
        let candidates = week.filter { !Schedule.isAllDay($0) || Schedule.isTrip($0) }
            .sorted { Schedule.isTrip($0) && !Schedule.isTrip($1) }
        for event in candidates.prefix(6) where !others.isEmpty && preparations.count < 3 {
            let query = [event.title, event.details["location"]].compactMap(\.self).joined(separator: " ")
            let vector = try? await embedder?.embed(query: query)
            let hits = try await library.search(
                text: query, vector: vector, space: embedder?.space, filter: SearchFilter(sources: others),
                scope: scope, limit: 4, minimumSimilarity: embedder?.minimumSimilarity.mapValues { $0 + 0.05 } ?? [:])
            if !hits.isEmpty { preparations.append(Briefing.Preparation(event: event, related: hits)) }
        }
        return Briefing(
            today: Schedule.deduplicated(week.filter { ($0.created ?? .distantFuture) < endOfToday } + online)
                .sorted { ($0.created ?? .distantPast) < ($1.created ?? .distantPast) },
            preparations: preparations, conflicts: Schedule.conflicts(week).count, unavailable: unavailable)
    }

    // MARK: Preparing

    /// A short summary of an event and what was found for it, written on the iPhone.
    public func prepare(
        _ event: Resource, related: [SearchHit], model: any LanguageModel, now: Date = .now
    ) async throws -> AsyncThrowingStream<String, any Error> {
        guard model.descriptor.environment == .onDevice else { throw EngineError.conversationBelongsElsewhere }
        let notes = try await library.text(of: event.reference, limit: 1_500)
        let first = SearchHit(resource: event, excerpt: notes, score: 1, similarity: nil, matchedKeywords: true)
        return model.stream(Self.answerPrompt(
            """
            Help me prepare for the event in [1]. In at most five short lines, say when and where it is, and what in the \
            other results I should know or bring. Leave out results that have nothing to do with it.
            """, history: [], hits: [first] + related, didSearch: true, memories: [], now: now), options: GenerationOptions(maxTokens: 350))
    }
}
