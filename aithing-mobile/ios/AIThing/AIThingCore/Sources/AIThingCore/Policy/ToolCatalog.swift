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
    public static let deletePhotos = ToolID(rawValue: "photos.delete")
    public static let renameFile = ToolID(rawValue: "files.rename")
    public static let moveFile = ToolID(rawValue: "files.move")
    public static let moveFiles = ToolID(rawValue: "files.moveTogether")
    public static let createEvent = ToolID(rawValue: "calendar.createEvent")
    public static let updateEvent = ToolID(rawValue: "calendar.updateEvent")
}

extension CapabilityRegistry {
    private static let searchParameters: [String: ToolDefinition.Parameter] = [
        "query": .init(.string),
        "after": .init(.date, required: false),
        "before": .init(.date, required: false),
    ]

    /// Every tool in the app. Google sources can only be searched, and there is no tool
    /// that deletes files.
    public static let standard = CapabilityRegistry([
        ToolDefinition(id: .searchPhotos, thing: .photos, source: .photos, effect: .read,
                       parameters: searchParameters),
        ToolDefinition(id: .searchFiles, thing: .files, source: .files, effect: .read,
                       parameters: searchParameters),
        ToolDefinition(id: .searchEvents, thing: .calendar, source: .nativeCalendar, effect: .read,
                       parameters: searchParameters),
        ToolDefinition(id: .searchMail, thing: .mail, source: .gmail, effect: .read,
                       parameters: searchParameters),
        ToolDefinition(id: .searchGoogleEvents, thing: .calendar, source: .googleCalendar, effect: .read,
                       parameters: searchParameters),
        ToolDefinition(id: .searchDrive, thing: .google, source: .googleDrive, effect: .read,
                       parameters: searchParameters),
        ToolDefinition(id: .searchTasks, thing: .google, source: .googleTasks, effect: .read,
                       parameters: searchParameters),
        ToolDefinition(id: .searchContacts, thing: .google, source: .googleContacts, effect: .read,
                       parameters: searchParameters),
        ToolDefinition(id: .createAlbum, thing: .photos, source: .photos, effect: .modify,
                       parameters: ["name": .init(.string), "photos": .init(.strings)]),
        ToolDefinition(id: .addToAlbum, thing: .photos, source: .photos, effect: .modify,
                       parameters: ["album": .init(.string), "photos": .init(.strings)]),
        ToolDefinition(id: .deletePhotos, thing: .photos, source: .photos, effect: .modify,
                       parameters: ["photos": .init(.strings)]),
        ToolDefinition(id: .renameFile, thing: .files, source: .files, effect: .modify,
                       parameters: ["folder": .init(.string), "file": .init(.string), "name": .init(.string)]),
        ToolDefinition(id: .moveFile, thing: .files, source: .files, effect: .modify,
                       parameters: ["folder": .init(.string), "file": .init(.string), "directory": .init(.string)]),
        ToolDefinition(id: .moveFiles, thing: .files, source: .files, effect: .modify,
                       parameters: ["folder": .init(.string), "files": .init(.strings), "directory": .init(.string)]),
        ToolDefinition(id: .createEvent, thing: .calendar, source: .nativeCalendar, effect: .modify,
                       parameters: ["title": .init(.string), "start": .init(.date), "end": .init(.date),
                                    "allDay": .init(.boolean), "notes": .init(.string, required: false)]),
        ToolDefinition(id: .updateEvent, thing: .calendar, source: .nativeCalendar, effect: .modify,
                       parameters: ["event": .init(.string), "start": .init(.date), "end": .init(.date),
                                    "span": .init(.string, required: false)]),
    ])

    public static func searchTool(for source: SourceKind) -> ToolID {
        switch source {
        case .photos: .searchPhotos
        case .files: .searchFiles
        case .nativeCalendar: .searchEvents
        case .gmail: .searchMail
        case .googleCalendar: .searchGoogleEvents
        case .googleDrive: .searchDrive
        case .googleTasks: .searchTasks
        case .googleContacts: .searchContacts
        }
    }
}

/// A change someone could approve, before it has been checked against the source.
public struct ActionDraft: Hashable, Codable, Sendable {
    public let call: ToolCall
    public let targets: [ResourceReference]

    public init(call: ToolCall, targets: [ResourceReference]) {
        self.call = call
        self.targets = targets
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
