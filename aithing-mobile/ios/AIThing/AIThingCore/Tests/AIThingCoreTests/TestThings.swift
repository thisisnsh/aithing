import Foundation
@testable import AIThingCore

/// The app's own list is in the app. This one has the same Things in the same order.
let appThings = ThingRegistry([PhotosThing(), FilesThing(), CalendarThing(), MailThing(), PeopleThing()])

extension AccessScope {
    init(enabledThings: Set<ThingID>, authorizations: [SourceKind: SourceAuthorization]) {
        self.init(things: appThings, enabledThings: enabledThings, authorizations: authorizations)
    }
}

extension Engine {
    init(library: Library, live: [SourceKind: any LiveSource] = [:]) {
        self.init(library: library, things: appThings, live: live)
    }
}
