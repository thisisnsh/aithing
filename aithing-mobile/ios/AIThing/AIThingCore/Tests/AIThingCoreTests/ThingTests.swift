import Foundation
import Testing
@testable import AIThingCore

private final class Writer: LanguageModel, @unchecked Sendable {
    let descriptor: ModelDescriptor
    let answer: String
    let data: String
    let fails: Bool
    private(set) var prompts: [[PromptMessage]] = []
    private(set) var usedWebSearch = false

    init(_ answer: String = "ok", json: String = "{}", _ environment: ExecutionEnvironment = .onDevice, fails: Bool = false) {
        self.answer = answer
        data = json
        self.fails = fails
        descriptor = ModelDescriptor(
            id: ModelID(rawValue: "p/m"), name: "Model", environment: environment, capabilities: [.textGeneration, .webSearch], isAvailable: true)
    }

    func stream(_ messages: [PromptMessage], options: GenerationOptions) -> AsyncThrowingStream<String, any Error> {
        prompts.append(messages)
        usedWebSearch = options.usesWebSearch
        return AsyncThrowingStream { [answer, fails] in
            if fails { return $0.finish(throwing: ProviderError.rateLimited) }
            $0.yield(answer)
            $0.finish()
        }
    }

    func json(_ messages: [PromptMessage], schema: String, maxTokens: Int) async throws -> Data {
        prompts.append(messages)
        if fails { throw ProviderError.invalidResponse }
        #expect((try? JSONSerialization.jsonObject(with: Data(schema.utf8))) != nil)
        return Data(data.utf8)
    }
}

private let now = Engine.date("2026-12-24")!
private let cloud = ModelDestination(providerID: "p", environment: .cloud)

private func thing(_ steps: [CustomThing.Step] = [.init(source: .files, query: "lease")], _ change: (inout CustomThing) -> Void = { _ in }) -> CustomThing {
    var thing = CustomThing(name: "Home", instructions: "Summarize", steps: steps)
    change(&thing)
    return thing
}

private func filled() async throws -> Library {
    let library = try Library(url: nil)
    try await library.index(item("In/scan.pdf", account: "f", title: "scan.pdf"), chunks: [IndexedChunk(text: "Lease agreement. Signing on March 3, 2027 at the office.")], space: nil)
    for index in 0..<15 {
        try await library.index(item("p\(index)", .photos, title: "Photo"), chunks: [IndexedChunk(text: "lease")], space: nil)
    }
    return library
}

@Suite struct ThingRuleTests {
    @Test func aModelElsewhereNeedsAPersonAndNoGoogle() throws {
        try thing([]) { $0.environment = .cloud }.validate(things: appThings)
        #expect(throws: CustomThing.Problem.noSteps) { try thing([]).validate(things: appThings) }
        for trigger in [CustomThing.Trigger.daily, .sourceChange] {
            #expect(throws: CustomThing.Problem.needsPerson) { try thing { $0.environment = .selfHosted; $0.trigger = trigger }.validate(things: appThings) }
        }
        for source in SourceKind.google {
            #expect(throws: CustomThing.Problem.neverLeaves(source)) {
                try thing([.init(source: source, query: "x")]) { $0.environment = .cloud }.validate(things: appThings)
            }
        }
        #expect(throws: CustomThing.Problem.needsSearch(.newAlbum, .photos)) { try thing { $0.proposals = [.newAlbum] }.validate(things: appThings) }
        try thing { $0.proposals = [.addEvent, .renameFile, .moveFile] }.validate(things: appThings)
        #expect(throws: CustomThing.Problem.unsupportedVersion) { try thing { $0.version = 3 }.validate(things: appThings) }
    }

    @Test func olderThingsStillOpen() async throws {
        let old = """
            {"id":"\(UUID())","version":1,"name":"A","symbol":"car","purpose":"","instructions":"B","steps":[{"source":"files","query":"c"}],\
            "trigger":"daily","autonomy":"suggest","notifies":false,"isEnabled":true,"lastRun":{"date":0,"text":"x","evidence":[]}}
            """
        let saved = try JSONDecoder().decode(CustomThing.self, from: Data(old.utf8))
        try saved.validate(things: appThings)
        #expect(saved.environment == .onDevice && saved.proposals.isEmpty && saved.lastRun?.changes == nil)
        let library = try Library(url: nil)
        try await library.save(saved)
        #expect(try await library.customThings().first?.version == CustomThing.currentVersion)
    }

    @Test func noProposalDeletes() {
        #expect(appThings.changes.map(\.id) == [.newAlbum, .addToAlbum, .renameFile, .moveFile, .addEvent])
        #expect(appThings.tools.definition(.deletePhotos)?.deletes == true)
        for change in appThings.changes {
            let tool = appThings.tools.definition(change.tool)
            #expect(tool?.effect == .modify && tool?.deletes == false)
            #expect(!Engine.changeSchema(change.id).lowercased().contains("delete"))
        }
    }
}

@Suite struct RemoteThingTests {
    private func prepared(_ thing: CustomThing, _ library: Library) async throws -> RemoteThingRun {
        try await Engine(library: library).prepareRemote(thing, scope: fullScope, embedder: nil, now: now)
    }

    @Test func neverRunsWithoutTheReview() async throws {
        let library = try await filled(), engine = Engine(library: library), model = Writer("hi", .cloud)
        let thing = thing { $0.environment = .cloud }
        await #expect(throws: EngineError.needsReview) { try await engine.run(thing, scope: fullScope, model: model, embedder: nil) }
        await #expect(throws: EngineError.needsReview) { try await engine.run(thing, scope: fullScope, model: nil, embedder: nil) }
        let run = try await prepared(thing, library)
        #expect(try await library.activity().isEmpty && model.prompts.isEmpty)
        // Agreed to something else, to nothing, or for another server.
        let other = ContextItem(content: .excerpt, derivedFrom: [.files], text: "Other")
        for (items, consent) in [
            (run.context, DisclosureConsent(items: [], destination: cloud)),
            (run.context, DisclosureConsent(items: Set(run.context), destination: .init(providerID: "q", environment: .cloud))),
            ([other], DisclosureConsent(items: [other], destination: cloud)),
        ] {
            await #expect(throws: EngineError.self) {
                try await engine.runRemote(thing, run, sending: items, consent: consent, model: model, destination: cloud, localModel: nil)
            }
        }
        #expect(model.prompts.isEmpty)
    }

    @Test func sendsWhatWasShownAndRecordsIt() async throws {
        let library = try await filled(), model = Writer("Plan", .cloud)
        let thing = thing { $0.environment = .cloud; $0.usesWebSearch = true }
        let run = try await prepared(thing, library)
        #expect(run.context.count == 1 && run.context[0].derivedFrom == [.files] && run.context[0].text.contains("March 3, 2027"))
        let result = try await Engine(library: library).runRemote(
            thing, run, sending: run.context, consent: .init(items: Set(run.context), destination: cloud),
            model: model, destination: cloud, localModel: nil, now: now)
        #expect(result.text == "Plan" && result.evidence.count == 1 && model.usedWebSearch)
        #expect(model.prompts == [[PromptMessage(.user, Engine.sharedText(run.question, run.context))]])
        #expect(try await library.activity().map(\.kind).sorted { $0.rawValue < $1.rawValue } == [.disclosure, .workflow])
    }

    @Test func leftOutItemsAreNotSent() async throws {
        let library = try await filled(), model = Writer("Plan", .cloud), thing = thing { $0.environment = .cloud }
        let run = try await prepared(thing, library)
        let result = try await Engine(library: library).runRemote(
            thing, run, sending: [], consent: .init(items: [], destination: cloud), model: model, destination: cloud, localModel: nil, now: now)
        #expect(result.evidence.isEmpty && model.prompts[0][0].text == run.question)
    }

    @Test func worksWithoutSearches() async throws {
        let library = try Library(url: nil), thing = thing([]) { $0.environment = .cloud; $0.instructions = "Plan a trip to Lisbon" }
        let run = try await prepared(thing, library)
        #expect(run.context.isEmpty && run.question.contains("Plan a trip to Lisbon") && run.question.contains("2026"))
    }

    @Test func aFailureIsReportedAndNoOtherModelAnswers() async throws {
        let library = try await filled(), local = Writer(), thing = thing { $0.environment = .cloud; $0.proposals = [.addEvent] }
        let run = try await prepared(thing, library)
        await #expect(throws: ProviderError.rateLimited) {
            try await Engine(library: library).runRemote(
                thing, run, sending: run.context, consent: .init(items: Set(run.context), destination: cloud),
                model: Writer(.init(), .cloud, fails: true), destination: cloud, localModel: local, now: now)
        }
        #expect(local.prompts.isEmpty)
    }

    @Test func changesFromARemoteAnswerAreWorkedOutHere() async throws {
        let library = try await filled(), remote = Writer("Meet Ana on January 9, 2027.", .cloud)
        let local = Writer(json: #"{"changes":[{"kind":"addEvent","name":"Meet Ana","items":[],"date":"2027-01-09","time":"14:30"}]}"#)
        let thing = thing([]) { $0.environment = .cloud; $0.proposals = [.addEvent] }
        let run = try await prepared(thing, library)
        let result = try await Engine(library: library).runRemote(
            thing, run, sending: [], consent: .init(items: [], destination: cloud), model: remote, destination: cloud, localModel: local, now: now)
        #expect(result.changes?.map(\.draft.call.tool) == [.createEvent] && remote.prompts.count == 1)
        // A server can't be used for this step.
        let none = try await Engine(library: library).runRemote(
            thing, run, sending: [], consent: .init(items: [], destination: cloud), model: remote, destination: cloud,
            localModel: Writer(json: local.data, .cloud), now: now)
        #expect(none.changes == nil)
    }
}

@Suite struct ProposalTests {
    private func changes(
        _ json: String, _ proposals: Set<CustomThing.Proposal>, albums: [PhotoAlbum] = [], sources: [SourceKind] = [.files]
    ) async throws -> [CustomThing.Change] {
        let thing = thing(sources.map { .init(source: $0, query: "lease") }) { $0.proposals = proposals }
        return try await Engine(library: try await filled()).run(
            thing, scope: fullScope, model: Writer(json: json), embedder: nil, albums: albums, now: now).changes ?? []
    }

    @Test func buildsChangesFromWhatWasFound() async throws {
        let found = try await changes("""
            {"changes":[{"kind":"renameFile","name":"Lease 2027.pdf","items":[1]},{"kind":"moveFile","name":"Home/../Lease","items":[1,1]},
            {"kind":"addEvent","name":"Sign the lease","items":[1],"date":"2027-03-03"}]}
            """, [.renameFile, .moveFile, .addEvent])
        #expect(found.map(\.draft.call.tool) == [.renameFile, .moveFiles, .createEvent])
        #expect(found[0].draft.call.arguments["name"] == .string("Lease 2027.pdf"))
        #expect(found[1].draft.call.arguments["directory"].map { "\($0)".contains("..") } == false)
        #expect(found[2].draft.call.arguments["allDay"] == .boolean(true) && found[2].draft.targets.count == 1)
    }

    @Test func leavesOutWhatDoesNotHoldUp() async throws {
        #expect(try await changes("""
            {"changes":[{"kind":"newAlbum","name":"X","items":[1]},{"kind":"deleteFile","name":"X","items":[1]},
            {"kind":"renameFile","name":"Y","items":[7]},{"kind":"renameFile","name":"scan.pdf","items":[1]},
            {"kind":"addEvent","name":"Made up","items":[1],"date":"2027-05-05"}]}
            """, [.renameFile, .addEvent]).isEmpty)
        #expect(try await changes(#"{"changes":[{"kind":"renameFile","name":"  ","items":[1]}]}"#, [.renameFile]).isEmpty)
        #expect(try await changes("nonsense", [.renameFile]).isEmpty)
        // Not asked for, so the model isn't even asked.
        #expect(try await changes(#"{"changes":[{"kind":"renameFile","name":"Y","items":[1]}]}"#, []).isEmpty)
    }

    @Test func albumsTakeEveryPhotoThatWasFound() async throws {
        let new = try await changes(#"{"changes":[{"kind":"newAlbum","name":"Lease","items":[1]}]}"#, [.newAlbum], sources: [.photos])
        #expect(new.first?.draft.targets.count == 15)
        let album = PhotoAlbum(id: "a", name: "Home", photos: ["p0", "p1"])
        let more = try await changes(
            #"{"changes":[{"kind":"addToAlbum","name":"home","items":[]},{"kind":"addToAlbum","name":"Other","items":[]}]}"#,
            [.addToAlbum], albums: [album], sources: [.photos])
        #expect(more.map(\.draft.targets.count) == [13])
    }
}

@Suite struct DraftTests {
    private func draft(_ json: String, scope: AccessScope = fullScope) async throws -> CustomThing? {
        try await Engine(library: try Library(url: nil)).draftThing(from: "Each morning, my week", scope: scope, model: Writer(json: json))
    }

    @Test func fillsInAThing() async throws {
        let thing = try #require(try await draft("""
            {"name":"Week Ahead","icon":"briefcase","searches":[{"source":"calendar","query":"events","days":5},{"source":"calendar","query":"events"},
            {"source":"files","query":" "},{"source":"moon","query":"x"}],"instructions":"List my week","runs":"daily","changes":["addEvent","newAlbum","erase"]}
            """))
        try thing.validate(things: appThings)
        #expect(thing.steps == [.init(source: .nativeCalendar, query: "events", days: 7)])
        #expect(thing.trigger == .daily && thing.symbol == "briefcase" && thing.proposals == [.addEvent] && thing.purpose == "Each morning, my week")
        #expect(thing.environment == .onDevice)
    }

    /// As a small model really answered: everything in files, the wrong schedule, no changes.
    @Test func plainWordsOverruleASmallModel() async throws {
        let thing = try #require(try await Engine(library: try Library(url: nil)).draftThing(
            from: "Find receipts in my screenshots from the last month, add up what I spent and put them in an album", scope: fullScope,
            model: Writer(json: """
                {"name":"Budget","icon":"cart","searches":[{"source":"files","query":"receipts"},{"source":"files","query":"spending"}],\
                "instructions":"Add up","runs":"daily","changes":[]}
                """)))
        try thing.validate(things: appThings)
        #expect(thing.steps == [.init(source: .files, query: "receipts"), .init(source: .photos, query: "receipts", days: 30)])
        #expect(thing.trigger == .manual && thing.proposals == [.newAlbum])
    }

    @Test(arguments: [
        ("Whenever I add new files, suggest clearer names for scans", .sourceChange, [.renameFile]),
        ("Look through my email for bills and add their due dates to my calendar", nil, [.addEvent]),
        ("Every morning, tell me about my day", .daily, []), ("Put new beach photos in my summer album", nil, [.addToAlbum]),
        ("Move invoices to a folder", nil, [.moveFile]), ("When is my next flight?", nil, []),
    ] as [(String, CustomThing.Trigger?, Set<CustomThing.Proposal>)])
    func hearsSchedulesAndChanges(text: String, trigger: CustomThing.Trigger?, proposals: Set<CustomThing.Proposal>) {
        let spoken = Spoken(text, things: appThings)
        #expect(spoken.trigger == trigger && spoken.proposals == proposals && !spoken.sources.contains(.nativeCalendar))
    }

    @Test func mailMakesItManual() async throws {
        let thing = try #require(try await draft(
            #"{"name":"Bills","icon":"nope","searches":[{"source":"email","query":"invoice"}],"instructions":"Sum","runs":"daily"}"#))
        try thing.validate(things: appThings)
        #expect(thing.trigger == .manual && thing.symbol == Engine.thingSymbols[0])
    }

    @Test func refusesNonsenseAndServers() async throws {
        #expect(try await draft("no") == nil)
        #expect(try await draft(#"{"name":"","icon":"car","searches":[],"instructions":"","runs":"manual"}"#) == nil)
        await #expect(throws: EngineError.conversationBelongsElsewhere) {
            try await Engine(library: try Library(url: nil)).draftThing(from: "x", scope: fullScope, model: Writer(.init(), .cloud))
        }
    }
}

@Suite struct ThingCommandTests {
    private let things = [CustomThing(name: "Travel"), CustomThing(name: "Café bills"), CustomThing(name: "The Thing")]

    @Test(arguments: [("run my travel Thing", 0), ("Run Travel", 0), ("Please run the café bills thing.", 1), ("can you start cafe bills?", 1), ("run the thing", 2)])
    func findsTheThing(text: String, index: Int) {
        #expect(ThingCommand(text, things: things) == .run(things[index].id))
    }

    @Test func otherQuestionsAreLeftAlone() {
        #expect(ThingCommand("run my garden thing", things: things) == .unknown("garden"))
        for text in ["When does my run start?", "run", "use photos from Lisbon", "What is travel?", "travel", ""] {
            #expect(ThingCommand(text, things: things) == nil)
        }
    }
}
