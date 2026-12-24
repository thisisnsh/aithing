@testable import AIThingCore

/// The same Things as in the app.
private let appThings = ThingRegistry([PhotosThing(), FilesThing(), CalendarThing(), MailThing(), PeopleThing(), FinanceThing(), NotesThing(), MusicThing()])

extension AccessScope {
    init(enabledThings: Set<ThingID>, authorizations: [SourceKind: SourceAuthorization]) {
        self.init(things: appThings, enabledThings: enabledThings, authorizations: authorizations)
    }
}

extension Engine {
    init(library: Library, live: [SourceKind: any LiveSource] = [:]) {
        self.init(library: library, things: appThings, live: FixedLive(all: live))
    }
}

/// One account for each live source.
private struct FixedLive: LiveSources {
    let all: [SourceKind: any LiveSource]

    func accounts(for source: SourceKind) -> [LiveAccount] { all[source].map { [LiveAccount(account: "", source: $0)] } ?? [] }
}
