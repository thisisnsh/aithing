import Foundation
import Testing
@testable import AIThingCore

@Suite struct EventSpanTests {
    private let zone = TimeZone(identifier: "America/New_York")!
    private func date(_ text: String) -> Date { try! Date(text, strategy: .iso8601) }

    @Test func aSeriesKeepsItsTimeAcrossSummerTime() {
        // 9:00 to 10:30 in winter. The first occurrence was in summer, when 9:00 was 13:00 UTC.
        let moved = EventSpan.start(of: date("2026-07-07T13:00:00Z"), moving: date("2026-12-08T14:00:00Z"), to: date("2026-12-08T15:30:00Z"), timeZone: zone)
        #expect(moved == date("2026-07-07T14:30:00Z"))
    }

    @Test func aSeriesCannotChangeItsDay() {
        #expect(EventSpan.start(of: date("2026-07-07T13:00:00Z"), moving: date("2026-12-08T14:00:00Z"), to: date("2026-12-09T14:00:00Z"), timeZone: zone) == nil)
        // The day is the one where the event is, not where the iPhone is.
        #expect(EventSpan.start(of: date("2026-12-01T14:00:00Z"), moving: date("2026-12-08T14:00:00Z"), to: date("2026-12-09T03:00:00Z"), timeZone: zone) != nil)
    }

    @Test func theSpanIsPartOfWhatIsApproved() throws {
        let event = item("e|1", .nativeCalendar).reference
        let one = ActionDraft.moveEvent(event, start: .now, end: .now + 60, span: .this)
        #expect(one.call != ActionDraft.moveEvent(event, start: .now, end: .now + 60, span: .all).call)
        #expect(ActionDraft.moveEvent(event, start: .now, end: .now + 60).call.arguments["span"] == nil)
        #expect(Set(EventSpan.allCases.map(\.effect)).count == 3)
    }
}

@Suite struct PeopleTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func library(_ events: [(String, String, [String: String])]) async throws -> Library {
        let library = try Library(url: nil)
        for (index, event) in events.enumerated() {
            var details = event.2
            details["people"] = event.1
            try await library.index(
                item("e\(index)", .nativeCalendar, title: event.0, created: now + Double(index) * 86_400, details: details), chunks: [], space: nil)
        }
        return library
    }

    @Test func linksPeopleToEventsFilesAndPhotos() async throws {
        let library = try await library([
            ("Team sync", "Maya Ito\nSam", [:]), ("Team sync", "maya ito", [:]), ("Lease review", "Maya Ito", [:]),
            ("Once", "Rare Person", [:]), ("Dinner", "Sam", ["declined": "true"]), ("Lunch", "x@y.z", [:]), ("Lunch", "x@y.z", [:]),
        ])
        try await library.index(item("lease.pdf"), chunks: [IndexedChunk(text: "Signed by Maya Ito, tenant")], space: nil)
        try await library.index(item("other.pdf"), chunks: [IndexedChunk(text: "Maya went to see Ito")], space: nil)
        try await library.inferPeople(scope: fullScope, now: now)
        let found = try await library.memories()
        #expect(found.map(\.text) == ["Maya Ito shares “Team sync” and 1 other event with you, and is named in 1 file or photo."])
        #expect(found[0].kind == .inferred && found[0].confidence == .likely)
        #expect(found[0].evidence.map(\.identifier) == ["e0", "e2", "lease.pdf"])
    }

    @Test func guessesFollowTheirEvidence() async throws {
        let library = try await library([("A", "Maya Ito", [:]), ("B", "Maya Ito", [:]), ("C", "Lee", [:]), ("D", "Lee", [:])])
        try await library.inferPeople(scope: fullScope, now: now)
        let before = try await library.memories()
        try await library.inferPeople(scope: fullScope, now: now)
        #expect(try await library.memories() == before && before.count == 2)
        try await library.remove([item("e0", .nativeCalendar).reference])
        try await library.inferPeople(scope: fullScope, now: now)
        #expect(try await library.memories().map(\.person) == ["Lee"])
        // Someone whose events all went can come back. Only the user's own removal is for good.
        try await library.remove([item("e2", .nativeCalendar).reference, item("e3", .nativeCalendar).reference])
        #expect(try await library.memories().isEmpty)
        for id in ["e2", "e3"] {
            try await library.index(item(id, .nativeCalendar, created: now, details: ["people": "Lee"]), chunks: [], space: nil)
        }
        try await library.inferPeople(scope: fullScope, now: now)
        #expect(try await library.memories().map(\.person) == ["Lee"])
        // Without access to the calendar there is nothing to go by.
        try await library.inferPeople(scope: AccessScope(enabledThings: [.files], authorizations: [.files: .granted]), now: now)
        #expect(try await library.memories().isEmpty)
    }

    @Test func whatTheUserSaysWins() async throws {
        let library = try await library([("A", "Maya Ito", [:]), ("B", "Maya Ito", [:]), ("C", "Lee", [:]), ("D", "Lee", [:])])
        try await library.inferPeople(scope: fullScope, now: now)
        var maya = try #require(try await library.memories().first { $0.person == "Maya Ito" })
        maya.kind = .confirmed
        maya.text = "Maya is my landlord"
        try await library.save(maya)
        let lee = try #require(try await library.memories().first { $0.person == "Lee" })
        try await library.deleteMemory(lee.id)
        try await library.inferPeople(scope: fullScope, now: now)
        #expect(try await library.memories().map(\.text) == ["Maya is my landlord"])
        try await library.deleteAllMemories()
        try await library.inferPeople(scope: fullScope, now: now)
        #expect(try await library.memories().count == 2)
    }

    @Test func aPersonCountsOnlyWhenTheyComeUp() {
        let guess = Memory(kind: .inferred, text: "…", person: "Maya Ito")
        #expect(guess.isRelevant(to: "What did I plan with maya?") && !guess.isRelevant(to: "What is my rent?"))
        #expect(Memory(kind: .confirmed, text: "…", person: "Maya Ito").isRelevant(to: "What is my rent?"))
        #expect(Memory(kind: .inferred, text: "…").isRelevant(to: "What is my rent?"))
    }
}

/// Stopping at any point, and going on later (EN-10, PR-07).
@Suite struct IndexPassTests {
    private struct Stop: Error {}

    private func pass(
        _ library: Library, _ current: [String: String], stopAfter: Int = .max, read: (String) throws -> Void = { _ in }
    ) async throws -> (didChange: Bool, read: [String]) {
        var seen: [String] = []
        let didChange = try await IndexPass.run(
            library, source: .files, account: "f", current: current, order: { $0.sorted() },
            checkpoint: { if seen.count >= stopAfter { throw Stop() } },
            read: { name in
                try read(name)
                seen.append(name)
                return (Resource(
                    reference: .init(source: .files, account: "f", identifier: name), revision: current[name]!, kind: .document, title: name),
                    [IndexedChunk(text: "text of \(name)")])
            })
        return (didChange, seen)
    }

    @Test func continuesAfterAStopWithoutReadingTwice() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).sqlite")
        defer { for end in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: url.path + end) } }
        let files = Dictionary(uniqueKeysWithValues: (0..<10).map { ("file\($0)", "1") })
        do {
            let library = try Library(url: url)
            // The fourth item was read, but not saved, when the stop came.
            await #expect(throws: Stop.self) { try await pass(library, files, stopAfter: 4) }
            #expect(try await library.revisions(source: .files).keys.sorted() == ["file0", "file1", "file2"])
        }
        // As after iOS ended the app: a new connection to the same file.
        let library = try Library(url: url)
        let rest = try await pass(library, files)
        #expect(rest.didChange && rest.read == (3..<10).map { "file\($0)" })
        #expect(try await library.revisions(source: .files) == files)
        let again = try await pass(library, files)
        #expect(!again.didChange && again.read.isEmpty)
        let hits = try await library.search(text: "file1", vector: nil, space: nil, filter: SearchFilter(sources: [.files]), scope: fullScope)
        #expect(hits.map(\.id.identifier) == ["file1"])
    }

    @Test func cancelingATaskStopsBetweenItems() async throws {
        let library = try Library(url: nil)
        let task = Task {
            try await IndexPass.run(
                library, source: .files, account: "f", current: Dictionary(uniqueKeysWithValues: (0..<1_000).map { ("\($0)", "1") }),
                checkpoint: { try Task.checkCancellation() },
                read: { name in
                    if name.count > 0 { withUnsafeCurrentTask { $0?.cancel() } }
                    return (item(name, account: "f"), [])
                })
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try await library.revisions(source: .files).isEmpty)
    }

    @Test func aFailureKeepsWhatWasDone() async throws {
        let library = try Library(url: nil)
        await #expect(throws: CocoaError.self) {
            try await pass(library, ["a": "1", "b": "1", "c": "1"]) { if $0 == "b" { throw CocoaError(.fileReadCorruptFile) } }
        }
        #expect(try await library.revisions(source: .files) == ["a": "1"])
    }

    @Test func changedAndDeletedItemsAreCaughtUp() async throws {
        let library = try Library(url: nil)
        _ = try await pass(library, ["a": "1", "b": "1"])
        try await library.index(item("other", account: "g"), chunks: [], space: nil)
        let next = try await pass(library, ["b": "2", "c": "1"])
        #expect(next.read == ["b", "c"])
        #expect(try await library.revisions(source: .files) == ["b": "2", "c": "1", "other": "1"])
    }

    @Test func aHalfFinishedVectorPassContinues() async throws {
        let library = try Library(url: nil), space = EmbeddingSpace(model: ModelID(rawValue: "e"), dimensions: 2)
        _ = try await pass(library, ["a": "1", "b": "1", "c": "1"])
        let first = try #require(try await library.pendingEmbedding(source: .files, space: space, limit: 1).first)
        // The app changed the item while its vector was being made: that vector is dropped.
        try await library.setVectors([[1, 0]], for: first.reference, revision: "old", space: space)
        #expect(try await library.pendingEmbeddingCount(source: .files, space: space) == 3)
        try await library.setVectors([[1, 0]], for: first.reference, revision: first.revision, space: space)
        #expect(try await library.pendingEmbeddingCount(source: .files, space: space) == 2)
        #expect(!(try await library.pendingEmbedding(source: .files, space: space, limit: 9)).contains { $0.reference == first.reference })
    }
}
