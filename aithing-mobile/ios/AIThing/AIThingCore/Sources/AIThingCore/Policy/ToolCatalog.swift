import Foundation

extension ToolID {
    public static let searchPhotos = ToolID(rawValue: "photos.search")
    public static let searchFiles = ToolID(rawValue: "files.search")
    public static let searchEvents = ToolID(rawValue: "calendar.search")
    public static let searchMail = ToolID(rawValue: "mail.search")
    public static let searchGoogleEvents = ToolID(rawValue: "googleCalendar.search")
    public static let searchDrive = ToolID(rawValue: "googleDrive.search")
    public static let searchTasks = ToolID(rawValue: "googleTasks.search")
    public static let searchContacts = ToolID(rawValue: "googleContacts.search")

    public static let createAlbum = ToolID(rawValue: "photos.createAlbum")
    public static let addToAlbum = ToolID(rawValue: "photos.addToAlbum")
    /// These three only take back what the app did before.
    public static let removeAlbum = ToolID(rawValue: "photos.removeAlbum")
    public static let removeFromAlbum = ToolID(rawValue: "photos.removeFromAlbum")
    public static let removeEvent = ToolID(rawValue: "calendar.removeEvent")
    public static let deletePhotos = ToolID(rawValue: "photos.delete")
    public static let renameFile = ToolID(rawValue: "files.rename")
    public static let moveFile = ToolID(rawValue: "files.move")
    public static let moveFiles = ToolID(rawValue: "files.moveTogether")
    public static let createEvent = ToolID(rawValue: "calendar.createEvent")
    public static let updateEvent = ToolID(rawValue: "calendar.updateEvent")
}

extension ToolDefinition {
    /// What every search takes.
    public static let search: [String: Parameter] = [
        "query": .init(.string),
        "after": .init(.date, required: false),
        "before": .init(.date, required: false),
    ]
}

/// A change someone could approve, before it has been checked against the source.
public struct ActionDraft: Hashable, Codable, Sendable {
    public let call: ToolCall
    public let targets: [ResourceReference]

    public init(call: ToolCall, targets: [ResourceReference]) {
        self.call = call
        self.targets = targets
    }

    /// Whether everything is filled in that the change can't do without: a name, and at
    /// least one item where it is about several.
    public var isComplete: Bool {
        call.arguments.allSatisfy { name, value in
            switch value {
            case .string(let text): !["name", "title"].contains(name) || !text.allSatisfy(\.isWhitespace)
            case .strings(let items): !items.isEmpty
            default: true
            }
        }
    }

    /// The same change with one argument replaced.
    public func setting(_ name: String, to value: ArgumentValue) -> ActionDraft {
        var arguments = call.arguments
        arguments[name] = value
        return ActionDraft(call: ToolCall(tool: call.tool, arguments: arguments), targets: targets)
    }

    /// The same change for other items. `list` is the argument that names them.
    public func setting(targets: [ResourceReference], in list: String) -> ActionDraft {
        var arguments = call.arguments
        arguments[list] = .strings(targets.map(\.identifier))
        return ActionDraft(call: ToolCall(tool: call.tool, arguments: arguments), targets: targets)
    }

    public func text(_ name: String) -> String {
        if case .string(let text)? = call.arguments[name] { text } else { "" }
    }

    public func date(_ name: String) -> Date? {
        if case .date(let date)? = call.arguments[name] { date } else { nil }
    }

    public static func createAlbum(named name: String, photos: [ResourceReference]) -> ActionDraft {
        ActionDraft(
            call: ToolCall(tool: .createAlbum, arguments: [
                "name": .string(name), "photos": .strings(photos.map(\.identifier))]),
            targets: photos)
    }

    public static func addToAlbum(_ album: String, photos: [ResourceReference]) -> ActionDraft {
        ActionDraft(
            call: ToolCall(tool: .addToAlbum, arguments: [
                "album": .string(album), "photos": .strings(photos.map(\.identifier))]),
            targets: photos)
    }

    /// Takes back an album the app made, while it still holds exactly these photos. They stay.
    public static func removeAlbum(_ album: String, photos: [ResourceReference]) -> ActionDraft {
        ActionDraft(
            call: ToolCall(tool: .removeAlbum, arguments: ["album": .string(album), "photos": .strings(photos.map(\.identifier))]), targets: photos)
    }

    public static func removeFromAlbum(_ album: String, photos: [ResourceReference]) -> ActionDraft {
        ActionDraft(
            call: ToolCall(tool: .removeFromAlbum, arguments: ["album": .string(album), "photos": .strings(photos.map(\.identifier))]), targets: photos)
    }

    /// Takes back an event the app added, while it still has the same name and time.
    public static func removeEvent(_ event: ResourceReference, title: String) -> ActionDraft {
        ActionDraft(call: ToolCall(tool: .removeEvent, arguments: ["event": .string(event.identifier), "title": .string(title)]), targets: [event])
    }

    public static func deletePhotos(_ photos: [ResourceReference]) -> ActionDraft {
        ActionDraft(
            call: ToolCall(tool: .deletePhotos, arguments: ["photos": .strings(photos.map(\.identifier))]),
            targets: photos)
    }

    public static func rename(_ file: ResourceReference, to name: String) -> ActionDraft {
        ActionDraft(
            call: ToolCall(tool: .renameFile, arguments: [
                "folder": .string(file.account), "file": .string(file.identifier), "name": .string(name)]),
            targets: [file])
    }

    public static func move(_ file: ResourceReference, to directory: String) -> ActionDraft {
        ActionDraft(
            call: ToolCall(tool: .moveFile, arguments: [
                "folder": .string(file.account), "file": .string(file.identifier),
                "directory": .string(directory)]),
            targets: [file])
    }

    /// Files that are in the same folder now and go to the same one. They are approved
    /// together, with every move listed.
    public static func move(_ files: [ResourceReference], together directory: String) -> ActionDraft {
        ActionDraft(
            call: ToolCall(tool: .moveFiles, arguments: [
                "folder": .string(files.first?.account ?? ""), "files": .strings(files.map(\.identifier)),
                "directory": .string(directory)]),
            targets: files)
    }

    /// `evidence` is what the event was found in, such as an email.
    public static func createEvent(
        title: String, start: Date, end: Date, allDay: Bool, notes: String? = nil, evidence: [ResourceReference] = []
    ) -> ActionDraft {
        var arguments: [String: ArgumentValue] = [
            "title": .string(title), "start": .date(start), "end": .date(end), "allDay": .boolean(allDay)]
        arguments["notes"] = notes.map(ArgumentValue.string)
        return ActionDraft(call: ToolCall(tool: .createEvent, arguments: arguments), targets: evidence)
    }

    /// `span` is set for a repeating event.
    public static func moveEvent(_ event: ResourceReference, start: Date, end: Date, span: EventSpan? = nil) -> ActionDraft {
        var arguments: [String: ArgumentValue] = [
            "event": .string(event.identifier), "start": .date(start), "end": .date(end)]
        arguments["span"] = span.map { .string($0.rawValue) }
        return ActionDraft(call: ToolCall(tool: .updateEvent, arguments: arguments), targets: [event])
    }
}
