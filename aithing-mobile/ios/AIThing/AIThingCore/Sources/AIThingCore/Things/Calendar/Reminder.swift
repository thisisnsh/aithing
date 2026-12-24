import Foundation

/// A reminder on this iPhone, without EventKit, so it can be tested.
public struct Reminder: Hashable, Sendable {
    public var id: String
    public var title: String
    public var list: String
    public var notes: String
    public var due: Date?
    public var hasTime: Bool
    public var repeats: Bool
    public var isReadOnly: Bool
    public var created: Date?
    public var modified: Date?

    public init(
        id: String, title: String, list: String = "", notes: String = "", due: Date? = nil, hasTime: Bool = false, repeats: Bool = false, isReadOnly: Bool = false,
        created: Date? = nil, modified: Date? = nil
    ) {
        (self.id, self.title, self.list, self.notes, self.due) = (id, title, list, notes, due)
        (self.hasTime, self.repeats, self.isReadOnly, self.created, self.modified) = (hasTime, repeats, isReadOnly, created, modified)
    }

    /// The date of a task is when it's due, as with Google Tasks. It has no other, or one without
    /// a date would count as due on the day it was changed.
    public var item: (Resource, [IndexedChunk]) {
        var details = ["list": list]
        if !notes.isEmpty { details["notes"] = String(notes.prefix(4_000)) }
        if hasTime { details["timed"] = "true" }
        if repeats { details["recurring"] = "true" }
        if isReadOnly { details["fixed"] = "true" }
        let text = [title, list, notes].filter { !$0.isEmpty }.joined(separator: "\n")
        return (
            Resource(
                reference: ResourceReference(source: .reminders, identifier: id),
                revision: "1-\(Int(modified?.timeIntervalSince1970 ?? 0))-\(Int(due?.timeIntervalSince1970 ?? 0))-\(list)", kind: .task,
                title: title.isEmpty ? "Reminder" : title, created: due, details: details),
            [IndexedChunk(text: String(text.prefix(4_000)))])
    }

    /// Late ones first, and those without a date last.
    public static func sorted(_ tasks: [Resource]) -> [Resource] {
        tasks.enumerated().sorted { ($0.element.created ?? .distantFuture, $0.offset) < ($1.element.created ?? .distantFuture, $1.offset) }.map(\.element)
    }

    /// "What do I still have to do?" has no words to look for, and asks for all of them.
    static func words(in query: String) -> Set<String> { Set(Library.keywords(query)).subtracting(fillers) }

    private static let fillers: Set<String> = [
        "google", "apple", "task", "tasks", "todo", "todos", "list", "lists", "do", "due", "still", "need", "open", "left", "done",
        "completed", "finished", "today", "tomorrow", "yesterday", "week", "month", "next", "last", "there", "remind", "reminder", "reminders",
    ]
}

extension Resource {
    /// Whether AI Thing can check it off.
    public var canCheckOff: Bool { reference.source == .reminders && details["fixed"] != "true" }
}

extension ToolID {
    public static let searchReminders = ToolID(rawValue: "reminders.search")
    public static let checkReminder = ToolID(rawValue: "reminders.check")
}

extension ActionDraft {
    /// Checks a reminder off, or opens it again.
    public static func check(_ reminder: ResourceReference, isDone: Bool = true) -> ActionDraft {
        ActionDraft(call: ToolCall(tool: .checkReminder, arguments: ["reminder": .string(reminder.identifier), "done": .boolean(isDone)]), targets: [reminder])
    }
}
