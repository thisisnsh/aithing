import AIThingCore

/// Every Thing in the app, in the order they are shown. A new one needs its folder in
/// AIThingCore, its folder here, and a line in this list.
enum Things {
    static let registry = ThingRegistry([PhotosThing(), FilesThing(), CalendarThing(), MailThing(), PeopleThing()])
}
