import Foundation
@testable import AIThingCore

/// The app's own list is in the app. This one has the same Things in the same order.
let appThings = ThingRegistry([PhotosThing(), FilesThing(), CalendarThing(), MailThing(), PeopleThing(), FinanceThing(), NotesThing(), MusicThing()])

extension AccessScope {
    init(enabledThings: Set<ThingID>, authorizations: [SourceKind: SourceAuthorization]) {
        self.init(things: appThings, enabledThings: enabledThings, authorizations: authorizations)
    }
}

extension Engine {
    init(library: Library, live: [SourceKind: any LiveSource] = [:]) {
        self.init(library: library, things: appThings, live: FixedLive(live.map { ($0.key, "", $0.value) }))
    }

    init(library: Library, things: ThingRegistry) {
        self.init(library: library, things: things, live: FixedLive([]))
    }
}

/// Live sources that never change.
struct FixedLive: LiveSources {
    let all: [(source: SourceKind, account: LiveAccount)]

    init(_ all: [(SourceKind, String, any LiveSource)]) {
        self.all = all.map { ($0.0, LiveAccount(account: $0.1, source: $0.2)) }
    }

    func accounts(for source: SourceKind) -> [LiveAccount] { all.filter { $0.source == source }.map(\.account) }
}
