import Foundation
import Testing
@testable import AIThingCore

@Suite struct UndoTests {
    @Test func aChangeCanBeTakenBackOnce() async throws {
        let library = try Library(url: nil)
        let event = ResourceReference(source: .nativeCalendar, identifier: "e|1")
        let undo = ActionDraft.removeEvent(event, title: "Dentist"), other = ActionDraft.removeEvent(event, title: "Lunch")
        for (summary, draft) in [("a", undo), ("b", other), ("c", nil)] as [(String, ActionDraft?)] {
            try await library.record(ActivityEntry(kind: .action, outcome: .succeeded, summary: summary, undo: draft))
        }
        #expect(try await library.activity().filter { $0.undo != nil }.count == 2)
        try await library.settleUndo(undo)
        let entries = try await library.activity()
        #expect(entries.first { $0.summary == "a" }?.isUndone == true && entries.first { $0.summary == "a" }?.undo == nil)
        #expect(entries.first { $0.summary == "b" }?.undo == other && entries.first { $0.summary == "c" }?.isUndone == nil)
    }

    @Test func olderEntriesStillLoad() throws {
        let old = #"{"id":"\#(UUID())","kind":"action","outcome":"succeeded","summary":"x","tools":[],"sources":[],"created":0}"#
        #expect(try JSONDecoder().decode(ActivityEntry.self, from: Data(old.utf8)).undo == nil)
    }

    /// Whatever only takes something back is out of reach for custom Things and for plans.
    @Test func nothingElseCanUseWhatTakesThingsBack() {
        for tool in [ToolID.removeAlbum, .removeFromAlbum, .removeEvent] {
            let definition = appThings.tools.definition(tool)
            #expect(definition?.effect == .modify && definition?.deletes == true)
            #expect(!appThings.changes.contains { $0.tool == tool })
            #expect(throws: PlanViolation.self) { try appThings.tools.validateReadPlan([ToolCall(tool: tool, arguments: [:])], in: fullScope) }
        }
    }
}
