import Foundation
import Testing
@testable import AIThingCore

@Suite struct ReminderTests {
    private let scope = AccessScope(enabledThings: [.calendar], authorizations: [.reminders: .granted])
    private let now = Date.now

    private func library() async throws -> Library {
        let library = try Library(url: nil)
        let reminders = [
            Reminder(id: "milk", title: "Buy milk", list: "Groceries", modified: now),
            Reminder(id: "dentist", title: "Call the dentist", list: "Health", notes: "Ask about Tuesday", due: now + 86_400, hasTime: true, modified: now),
            Reminder(id: "books", title: "Return library books", due: now + 20 * 86_400, isReadOnly: true, modified: now),
        ]
        for reminder in reminders { try await library.index(reminder.item.0, chunks: reminder.item.1, space: nil) }
        return library
    }

    private func found(_ query: String, before: Date? = nil) async throws -> Set<String> {
        var arguments: [String: ArgumentValue] = ["query": .string(query)]
        if let before { arguments["before"] = .date(before) }
        let results = try await Engine(library: library()).run([ToolCall(tool: .searchReminders, arguments: arguments)], scope: scope, embedder: nil, limit: 10)
        return Set(results.hits.map(\.id.identifier))
    }

    @Test func areFoundByWordsByDateOrAllAtOnce() async throws {
        #expect(try await found("dentist") == ["dentist"])
        #expect(try await found("Tuesday") == ["dentist"])
        #expect(try await found("open tasks") == ["milk", "dentist", "books"])
        #expect(try await found("tasks", before: now + 7 * 86_400) == ["dentist"])
        #expect(try await found("passport").isEmpty)
    }

    @Test func belongToCalendarAndNeedAccess() {
        #expect(scope.readableSources == [.reminders])
        #expect(!AccessScope(enabledThings: [.calendar], authorizations: [.nativeCalendar: .granted]).readableSources.contains(.reminders))
        #expect(!SourceKind.reminders.isGoogleDerived && SourceKind.reminders.isSearchableForOthers)
    }

    @Test func aChangeIsSeenAsOne() {
        let old = Reminder(id: "a", title: "A", list: "Home", due: now, modified: now)
        var moved = old
        moved.list = "Work"
        #expect(old.item.0.revision == old.item.0.revision && old.item.0.revision != moved.item.0.revision)
    }

    @Test func lateOnesComeFirstAndUndatedLast() {
        let tasks = [Reminder(id: "none", title: "a"), Reminder(id: "soon", title: "b", due: now + 60), Reminder(id: "late", title: "c", due: now - 60)].map(\.item.0)
        #expect(Reminder.sorted(tasks).map(\.reference.identifier) == ["late", "soon", "none"])
    }

    @Test func checkingOffNeedsApprovalAndCanBeTakenBack() {
        let tool = appThings.tools.definition(.checkReminder), item = ResourceReference(source: .reminders, identifier: "milk")
        #expect(tool?.effect == .modify && tool?.deletes == false && tool?.approval(1) == "Check Off")
        #expect(ActionDraft.check(item).call.arguments == ["reminder": .string("milk"), "done": .boolean(true)])
        #expect(ActionDraft.check(item, isDone: false).call.arguments["done"] == .boolean(false))
        #expect(!appThings.changes.contains { $0.tool == .checkReminder })
        #expect(!Reminder(id: "x", title: "x", isReadOnly: true).item.0.canCheckOff)
    }
}
