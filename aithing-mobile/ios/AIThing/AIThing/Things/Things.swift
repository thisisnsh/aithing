import AIThingCore

/// Every Thing in the app, in the order they are shown. A new one needs its folder in
/// AIThingCore, its folder here, and a line in this list.
@MainActor
enum Things {
    static let interfaces: [any ThingInterface] = [
        PhotosInterface(), FilesInterface(), CalendarInterface(), MailInterface(), PeopleInterface(), FinanceInterface(),
        NotesInterface(),
        MusicInterface(),
    ]

    static let registry = ThingRegistry(interfaces.map(\.module))

    static func interface(_ id: ThingID?) -> (any ThingInterface)? { interfaces.first { $0.module.id == id } }
}
