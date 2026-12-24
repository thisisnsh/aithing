/// A place user data comes from. Each source is authorized separately, even when
/// two of them belong to the same Thing or the same account (CA-02, PS-02).
public enum SourceKind: String, CaseIterable, Codable, Sendable {
    case photos
    case files
    case nativeCalendar
    /// The open reminders on this iPhone.
    case reminders
    /// The contacts on this iPhone.
    case contacts
    /// Copies of notes that the user handed over.
    case notes
    /// The music library on this iPhone.
    case music
    case gmail
    case googleCalendar
    case googleDrive
    case googleTasks
    case googleContacts

    /// Google-derived content carries its own transport, retention, training and
    /// sharing rules (MA-12, CA-13).
    public var isGoogleDerived: Bool {
        switch self {
        case .gmail, .googleCalendar, .googleDrive, .googleTasks, .googleContacts: true
        case .photos, .files, .nativeCalendar, .reminders, .contacts, .notes, .music: false
        }
    }

    public var isCalendar: Bool { self == .nativeCalendar || self == .googleCalendar }

    /// Every service of a Google account that the app can read.
    public static let google = allCases.filter(\.isGoogleDerived)

    /// Words that ask for this source by name, in English.
    var words: Set<String> {
        switch self {
        case .photos: ["photo", "photos", "picture", "pictures", "screenshot", "screenshots", "video", "videos"]
        case .files: ["file", "files", "pdf", "folder", "folders"]
        case .nativeCalendar, .googleCalendar:
            ["calendar", "calendars", "meeting", "meetings", "event", "events", "appointment", "appointments", "schedule"]
        case .notes: ["note", "notes", "memo", "memos"]
        case .music: ["music", "song", "songs", "playlist", "playlists", "artist", "artists", "band", "bands"]
        case .gmail: ["email", "emails", "emailed", "mail", "mails", "gmail", "inbox"]
        case .googleDrive: ["file", "files", "pdf", "folder", "folders", "drive", "gdrive", "spreadsheet", "spreadsheets"]
        case .reminders: ["reminder", "reminders", "task", "tasks", "todo", "todos"]
        case .googleTasks: ["task", "tasks", "todo", "todos"]
        case .contacts, .googleContacts: ["contact", "contacts"]
        }
    }

    /// What a model calls it when it picks a source.
    var modelName: String {
        switch self {
        case .photos: "photos"
        case .files: "files"
        case .nativeCalendar: "calendar"
        case .reminders: "reminders"
        case .gmail: "email"
        case .googleCalendar: "googleCalendar"
        case .googleDrive: "drive"
        case .googleTasks: "tasks"
        case .contacts: "contacts"
        case .notes: "notes"
        case .music: "music"
        case .googleContacts: "googleContacts"
        }
    }

    /// A contact is a name and an address, and a song can be called anything, so they're looked
    /// up only when asked for.
    var isSearchedOnlyByName: Bool { self == .contacts || self == .googleContacts || self == .music }

    /// Whether what a search finds may go to a model elsewhere, once the user has seen and
    /// approved it. Google's terms rule that out. Contacts are about other people, so they
    /// stay here unless the user picks one to attach.
    public var isSearchableForOthers: Bool { !isGoogleDerived && self != .contacts }

    /// Whether its dates say when something was saved, which is rarely what was meant.
    var isDatedBySaving: Bool { self == .files || self == .googleDrive || self == .notes }

    /// Searched for what is in the picture or what happens, so a reworded question works better.
    var prefersRewording: Bool { self == .photos || self == .googleCalendar }

    /// Searched where it lives when the user asks. Nothing from it is indexed.
    public var isLive: Bool { isGoogleDerived }
}

/// What the app may currently do with a source, normalized across platform APIs.
public enum SourceAuthorization: Equatable, Sendable {
    case notRequested
    /// Everything the user can share through this source is readable.
    case granted
    /// Only part of the source is readable, such as selected photos.
    case limited
    /// Access exists but does not allow reading, such as add-only calendar access.
    case insufficient
    case denied
    /// Blocked by device policy or Screen Time. The user may be unable to change it.
    case restricted
    /// Previously authorized, but it can't be reached now, such as a moved folder.
    case unavailable

    public var canRead: Bool {
        self == .granted || self == .limited
    }

    /// The one step that could improve this state (UX-24).
    public var recovery: Recovery? {
        switch self {
        case .granted, .restricted: nil
        case .notRequested: .request
        case .limited, .insufficient, .denied: .openSettings
        case .unavailable: .reselect
        }
    }

    public enum Recovery: Sendable {
        case request
        case openSettings
        case reselect
    }

    /// Files has no single system permission: its state follows from whether each
    /// folder the user picked can still be opened.
    public static func folders(reachable: Int, total: Int) -> SourceAuthorization {
        if total == 0 { return .notRequested }
        if reachable == 0 { return .unavailable }
        return reachable == total ? .granted : .limited
    }
}
