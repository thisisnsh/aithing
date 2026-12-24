import Foundation
import Testing
@testable import AIThingCore

/// A Thing that exists only here. Everything below has to work from this and its place in the list.
private struct PlantsThing: ThingModule {
    static let water = SuggestionKind(rawValue: "waterPlants")

    let contract = ThingContract(id: ThingID(rawValue: "test.plants"), name: "Plants", purpose: "Keeps plants alive.", sources: [.photos])
    let features = [
        ThingFeature(
            id: FeatureID(rawValue: "plants.water"), name: "Water", symbol: "drop", sources: [.photos], work: .suggestions([water]),
            importance: 3, subject: "watering plants")
    ]
    let tools = [
        ToolDefinition(id: ToolID(rawValue: "plants.label"), thing: ThingID(rawValue: "test.plants"), source: .photos, effect: .modify,
                       parameters: ["name": .init(.string)])
    ]
    let changes = [
        ThingChange(
            id: .init(rawValue: "labelPlant"), name: "Label a plant", tool: ToolID(rawValue: "plants.label"), source: nil,
            rule: { _ in "Name the plant." },
            draft: { idea, material in
                .init(title: "Label \(idea.name)", draft: ActionDraft(
                    call: ToolCall(tool: ToolID(rawValue: "plants.label"), arguments: ["name": .string(idea.name)]),
                    targets: material.hits.map(\.id)))
            },
            isAskedFor: { $0.contains("label") }),
        // A Thing that tries to delete through a custom Thing.
        ThingChange(
            id: .init(rawValue: "weed"), name: "Weed", tool: .deletePhotos, source: nil, rule: { _ in "Pick weeds." },
            draft: { _, material in .init(title: "Weed", draft: .deletePhotos(material.hits.map(\.id))) }),
    ]

    func suggestions(from context: SuggestionContext) async throws -> [Suggestion] {
        try await context.resources(.photos).map {
            Suggestion(key: "water|\($0.reference.identifier)", kind: Self.water, title: "Water it", reason: "It looks dry.",
                       confidence: .likely, evidence: [$0.reference])
        }
    }
}

private struct Says: LanguageModel {
    let text: String
    var descriptor: ModelDescriptor {
        ModelDescriptor(
            id: ModelID(rawValue: "says"), name: "Says", environment: .onDevice, capabilities: [.textGeneration], isAvailable: true)
    }

    func stream(_ messages: [PromptMessage], options: GenerationOptions) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { $0.yield(text); $0.finish() }
    }

    func json(_ messages: [PromptMessage], schema: String, maxTokens: Int) async throws -> Data { Data(text.utf8) }
}

@Suite struct ModuleTests {
    private let plants = PlantsThing()
    private let things = ThingRegistry([PhotosThing(), PlantsThing(), FilesThing(), CalendarThing(), MailThing(), PeopleThing()])

    private func scope(_ enabled: Set<ThingID>) -> AccessScope {
        AccessScope(things: things, enabledThings: enabled, authorizations: [.photos: .granted, .files: .granted])
    }

    private func library() async throws -> Library {
        let library = try Library(url: nil)
        try await library.index(item("fern", .photos), chunks: [IndexedChunk(text: "a fern")], space: nil)
        return library
    }

    @Test func aNewThingNeedsOnlyItsModule() async throws {
        let library = try await library(), on = scope([plants.id])
        #expect(things.contracts.map(\.name).prefix(2) == ["Photos", "Plants"])
        #expect(on.readableSources == [.photos])

        // Its suggestions are found, listed, ranked, announced and learned from.
        let found = try await plants.suggestions(from: SuggestionContext(library: library, scope: on))
        try await library.replacePending(found, of: plants.kinds)
        let album = Suggestion(key: "a", kind: .album, title: "", reason: "", confidence: .likely, evidence: [])
        try await library.replacePending([album], of: [.album])
        #expect(try await library.pendingSuggestions(scope: scope([plants.id, .photos])).map(\.kind) == [PlantsThing.water, .album])
        #expect(things.thing(for: PlantsThing.water)?.name == "Plants")
        let notice = Notices.digest(found, things: things, last: nil, now: Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now)!)
        #expect(notice?.body == "A new suggestion for Plants.")
        for index in 0..<3 {
            let new = Suggestion(key: "w\(index)", kind: PlantsThing.water, title: "", reason: "", confidence: .likely, evidence: [])
            try await library.replacePending([new], of: plants.kinds)
            try await library.decide(new.id, .accepted)
        }
        try await library.inferPreferences(things: things)
        #expect(try await library.memories().map(\.text) == ["Usually accepts suggestions for watering plants."])

        // Its tools and features are known, and only while it's on.
        let call = ToolCall(tool: ToolID(rawValue: "plants.label"), arguments: ["name": .string("Fern")])
        #expect(throws: Never.self) { try things.tools.validate(call, in: on) }
        #expect(throws: PlanViolation.thingDisabled(plants.id)) { try things.tools.validate(call, in: scope([.files])) }
        #expect(things.feature(FeatureID(rawValue: "plants.water"))?.thing.id == plants.id)
    }

    @Test func aCustomThingCanUseItButNeverDelete() async throws {
        let engine = Engine(library: try await library(), things: things)
        var thing = CustomThing(name: "A", instructions: "B", features: [.search(.photos, "fern")])
        thing.proposals = [.init(rawValue: "labelPlant"), .init(rawValue: "weed"), .init(rawValue: "fromTheFuture")]
        let label = Says(text: #"{"changes":[{"kind":"labelPlant","name":"Fern","items":[1]}]}"#)
        #expect(try await engine.run(thing, scope: scope([plants.id, .photos]), model: label, embedder: nil).changes?.map(\.title) == ["Label Fern"])
        let weed = Says(text: #"{"changes":[{"kind":"weed","name":"Fern","items":[1]}]}"#)
        #expect(try await engine.run(thing, scope: scope([plants.id, .photos]), model: weed, embedder: nil).changes == nil)
        #expect(Spoken("label my plants", things: things).proposals == [.init(rawValue: "labelPlant")])
    }

    @Test func suggestionsWaitWhileTheirThingIsOff() async throws {
        let library = try await library()
        let found = try await plants.suggestions(from: SuggestionContext(library: library, scope: scope([plants.id])))
        try await library.replacePending(found, of: plants.kinds)
        // Photos is on and may read the same photo, but the idea isn't its own.
        #expect(try await library.pendingSuggestions(scope: scope([.photos])).isEmpty)
        #expect(try await library.pendingSuggestions(scope: scope([plants.id])).count == 1)
    }

    @Test func aThingSeesOnlyWhatIsAllowed() async throws {
        let library = try await library()
        let context = SuggestionContext(library: library, scope: scope([.files]), space: space, albums: {
            [PhotoAlbum(id: "1", name: "Secret", photos: [])]
        })
        #expect(try await context.resources(.photos).isEmpty)
        #expect(try await context.vectors(.photos).isEmpty)
        #expect(await context.albums().isEmpty)
        #expect(try await context.text(of: item("fern", .photos), limit: 10) == "")
        #expect(await !context.canRead(.gmail))
    }

    @Test func idsAreUniqueAndSaved() {
        let features = appThings.modules.flatMap(\.features)
        #expect(Set(features.map(\.id)).count == features.count)
        for module in appThings.modules {
            #expect(module.features.allSatisfy { !$0.sources.isEmpty })
            // One that reads nothing itself says only where its features get their material.
            if !module.contract.sources.isEmpty { #expect(module.features.allSatisfy { $0.sources.isSubset(of: module.contract.sources) }) }
        }
        // These are in people's databases.
        #expect(Set(appThings.modules.flatMap(\.kinds).map(\.rawValue)) == [
            "duplicatePhotos", "similarPhotos", "blurryPhotos", "album", "screenshots", "duplicateFiles", "fileName", "fileGroup",
            "conflict", "newEvent", "preparation", "birthday", "bill", "renewal", "sendBack", "noteToDos", "forgottenFavorites", "concert"])
        #expect(appThings.contracts.map(\.id.rawValue) == [
            "builtin.photos", "builtin.files", "builtin.calendar", "builtin.mail", "builtin.people", "builtin.finance", "builtin.notes", "builtin.music"])
    }
}

@Suite struct FormerGoogleThingTests {
    private func settings(_ things: [String]) throws -> AppSettings {
        let list = things.map { "\"\($0)\"" }.joined(separator: ",")
        return try JSONDecoder().decode(AppSettings.self, from: Data("{\"enabledThings\":[\(list)]}".utf8))
    }

    @Test func keepsEveryConnectedService() throws {
        var settings = try settings(["builtin.photos", "builtin.google"])
        let connected: Set<SourceKind> = [.gmail, .googleDrive, .googleContacts, .googleTasks]
        settings.moveGoogleServices(connected: connected, things: appThings)
        #expect(settings.enabledThings == [.photos, .mail, .files, .people, .calendar])
        let scope = AccessScope(
            enabledThings: settings.enabledThings, authorizations: Dictionary(uniqueKeysWithValues: connected.map { ($0, .granted) }))
        #expect(scope.readableSources == connected)
        // Files, Calendar and People were off, so what they read on the iPhone waits for the user.
        #expect(settings.pausedSources == [.files, .nativeCalendar, .reminders, .contacts])
        #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)) == settings)
    }

    @Test func leavesOtherThingsAlone() throws {
        var on = try settings(["builtin.google", "builtin.files"])
        on.moveGoogleServices(connected: [.googleDrive], things: appThings)
        #expect(on.enabledThings == [.files] && on.pausedSources.isEmpty)
        // With the accounts out of reach, it's too early to decide.
        var unknown = try settings(["builtin.google"])
        unknown.moveGoogleServices(connected: [], things: appThings)
        #expect(unknown.enabledThings == [ThingID(rawValue: "builtin.google")])
        var never = try settings(["builtin.files"])
        never.moveGoogleServices(connected: [.gmail], things: appThings)
        #expect(never.enabledThings == [.files])
    }
}
