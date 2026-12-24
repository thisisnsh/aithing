import AIThingCore
import SwiftUI

extension ResourceKind {
    var symbol: String {
        switch self {
        case .photo: "photo"
        case .screenshot: "camera.viewfinder"
        case .video: "video"
        case .document: "doc.text"
        case .event: "calendar"
        case .message: "envelope"
        case .task: "checklist"
        case .contact: "person.crop.circle"
        case .note: "note.text"
        case .song: "music.note"
        case .playlist: "music.note.list"
        }
    }

    var name: String {
        switch self {
        case .photo: "Photo"
        case .screenshot: "Screenshot"
        case .video: "Video"
        case .document: "Document"
        case .event: "Event"
        case .message: "Message"
        case .task: "Task"
        case .contact: "Contact"
        case .note: "Note"
        case .song: "Song"
        case .playlist: "Playlist"
        }
    }
}

extension Resource {
    /// When an event happens or an item was made, in the user's own format.
    var when: String {
        guard let created else { return kind.name }
        guard kind == .event || details["timed"] == "true" else { return created.formatted(date: .abbreviated, time: .omitted) }
        if Schedule.isAllDay(self) { return created.formatted(date: .abbreviated, time: .omitted) + ", all day" }
        return created.formatted(date: .abbreviated, time: .shortened)
    }
}

extension ExecutionEnvironment {
    var label: String {
        switch self {
        case .onDevice: "On this iPhone"
        case .selfHosted: "Your server"
        case .cloud: "Cloud"
        }
    }

    var symbol: String {
        switch self {
        case .onDevice: "iphone"
        case .selfHosted: "server.rack"
        case .cloud: "cloud"
        }
    }
}

// The presentation of sources, used wherever one is named.
extension SourceKind {
    var name: String {
        switch self {
        case .photos: "Photos"
        case .files: "Files"
        case .nativeCalendar: "iPhone calendars"
        case .reminders: "Reminders"
        case .contacts: "iPhone contacts"
        case .notes: "Notes"
        case .music: "Music library"
        case .gmail: "Gmail"
        case .googleCalendar: "Google Calendar"
        case .googleDrive: "Google Drive"
        case .googleTasks: "Google Tasks"
        case .googleContacts: "Google Contacts"
        }
    }
}

extension SourceKind {
    var symbol: String {
        switch self {
        case .photos: "photo.on.rectangle"
        case .files: "folder"
        case .notes: "note.text"
        case .music: "music.note"
        case .nativeCalendar, .googleCalendar: "calendar"
        case .gmail: "envelope"
        case .googleDrive: "externaldrive"
        case .reminders, .googleTasks: "checklist"
        case .contacts, .googleContacts: "person.crop.circle"
        }
    }
}
