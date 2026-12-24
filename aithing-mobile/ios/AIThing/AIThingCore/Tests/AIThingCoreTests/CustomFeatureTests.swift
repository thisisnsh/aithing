import Foundation
import Testing
@testable import AIThingCore

@Suite struct CustomFeatureTests {
    private let now = Engine.date("2026-12-24")!

    private func decode(_ json: String) throws -> CustomThing { try JSONDecoder().decode(CustomThing.self, from: Data(json.utf8)) }

    @Test func savedSearchesBecomeFeaturesWithoutLoss() async throws {
        let id = UUID(), change = UUID()
        let old = try decode("""
            {"id":"\(id)","version":2,"name":"Trip","symbol":"airplane","purpose":"P","instructions":"I","steps":[
            {"source":"photos","query":"beach","days":30},{"source":"googleDrive","query":"visa"},{"source":"nativeCalendar","query":"flight","days":14},
            {"source":"googleTasks","query":"pack"},{"source":"fridge","query":"milk","days":7}],
            "trigger":"manual","autonomy":"suggest","notifies":true,"isEnabled":false,"environment":"onDevice","usesWebSearch":false,
            "proposals":["addToAlbum","fromTheFuture"],"model":"a/b",
            "lastRun":{"date":0,"text":"x","evidence":[{"source":"photos","account":"","identifier":"1"}],"changes":[{"id":"\(change)","title":"T","draft":\(draft)}]}}
            """)
        #expect(old.version == 3 && old.id == id && old.name == "Trip" && old.purpose == "P" && old.instructions == "I" && old.notifies && !old.isEnabled)
        #expect(old.model?.rawValue == "a/b" && old.proposals == [.addToAlbum, .init(rawValue: "fromTheFuture")])
        #expect(old.lastRun?.changes?.first?.id == change && old.lastRun?.evidence.count == 1)
        #expect(old.summary == [
            #"photos.find beach 30 ["photos"]"#, #"files.find visa 0 ["googleDrive"]"#, #"calendar.upcoming flight 14 ["nativeCalendar"]"#,
            #"calendar.tasks pack 0 ["googleTasks"]"#,
        ])
        // Even a source nobody has heard of stays, with what was asked of it.
        #expect(old.features.last?.words == "milk" && old.features.last?.days == 7 && old.features.count == 5)
        #expect(throws: Never.self) { try old.validate(things: appThings) }
        let library = try Library(url: nil)
        try await library.save(old)
        #expect(try await library.customThings() == [old])
    }

    private var draft: String {
        String(decoding: try! JSONEncoder().encode(ActionDraft.createAlbum(named: "A", photos: [.init(source: .photos, identifier: "1")])), as: UTF8.self)
    }

    @Test func unknownFeaturesAreKept() async throws {
        var thing = CustomThing(name: "A", instructions: "B", features: [
            .search(.files, "lease"), .init(FeatureID(rawValue: "finance.total"), words: "rent", days: 7, choice: "monthly"),
        ])
        let library = try Library(url: nil)
        try await library.save(thing)
        let loaded = try #require(try await library.customThings().first)
        #expect(loaded == thing && loaded.features.count == 2 && loaded.known(in: appThings).count == 1)
        try loaded.validate(things: appThings)
        let run = try await Engine(library: library).run(loaded, scope: fullScope, model: nil, embedder: nil)
        #expect(run.results?.map(\.id) == [thing.features[0].id])
        thing.features.removeFirst()
        #expect(throws: CustomThing.Problem.noFeatures) { try thing.validate(things: appThings) }
    }

    @Test func eachFeatureAsksOnlyForWhatItNeeds() {
        func problem(_ feature: CustomThing.Feature, _ change: (inout CustomThing) -> Void = { _ in }) -> CustomThing.Problem? {
            var thing = CustomThing(name: "A", instructions: "B", features: [feature])
            change(&thing)
            do throws(CustomThing.Problem) { try thing.validate(things: appThings) } catch { return error }
            return nil
        }
        #expect(problem(.init(.findPhotos)) == .needsWords(.findPhotos))
        #expect(problem(.init(.duplicatePhotos)) == nil && problem(.init(.screenshots)) == nil && problem(.init(.birthdays)) == nil)
        #expect(problem(.init(.upcomingEvents, sources: [.nativeCalendar])) == .needsWords(.upcomingEvents))
        #expect(problem(.init(.upcomingEvents, days: 7, sources: [.nativeCalendar])) == nil)
        #expect(problem(.init(.findFiles, words: "x", sources: [])) == .needsSource(.findFiles))
        // Without a choice it uses Google too, and that only works by hand and here.
        #expect(problem(.init(.findFiles, words: "x")) { $0.trigger = .daily } == .needsManualRun(.googleDrive))
        #expect(problem(.init(.checkMail)) { $0.environment = .cloud } == .neverLeaves(.gmail))
        #expect(problem(.init(.birthdays)) { $0.environment = .cloud } == .neverLeaves(.contacts))
        #expect(problem(.init(.findFiles, words: "x", sources: [.files])) { $0.features = Array(repeating: $0.features[0], count: 7) } == .tooManyFeatures)
        #expect(appThings.modules.flatMap(\.features).filter { !$0.isPickable }.map(\.id) == [.umbrella, .whosComing])
    }

    @Test func changesFollowTheFeatures() {
        var thing = CustomThing(name: "A", features: [.init(.duplicatePhotos)])
        #expect(thing.possibleChanges(in: appThings).map(\.id) == [.newAlbum, .addToAlbum, .addEvent])
        thing.features = []
        #expect(thing.possibleChanges(in: appThings).isEmpty)
    }

    @Test func showsWhatEachFeatureFound() async throws {
        let library = try Library(url: nil)
        for index in 0..<4 { try await library.index(item("p\(index)", .photos, title: "Photo"), chunks: [], space: nil) }
        try await library.index(item("lease"), chunks: [IndexedChunk(text: "The rent is 900")], space: nil)
        func copies(_ key: String, _ photos: [String]) -> Suggestion {
            Suggestion(key: key, kind: .duplicatePhotos, title: "Copies \(key)", reason: "Same picture.", confidence: .likely,
                       evidence: photos.map { .init(source: .photos, identifier: $0) }, action: .deletePhotos([.init(source: .photos, identifier: photos[1])]))
        }
        try await library.replacePending([copies("a", ["p0", "p1"]), copies("b", ["p2", "p3"])], of: [.duplicatePhotos])
        let thing = CustomThing(name: "A", instructions: "B", features: [
            .init(.duplicatePhotos), .search(.files, "rent"), .search(.files, "nothing like this"),
        ])
        let run = try await Engine(library: library).run(thing, scope: fullScope, model: nil, embedder: nil, now: now)
        #expect(run.results?.map(\.items.count) == [4, 1, 0] && run.results?.map(\.id) == thing.features.map(\.id))
        // The features take turns, and so do the suggestions of one.
        #expect(Set(run.evidence.prefix(3).map(\.identifier)).contains("lease") && run.evidence.count == 5)
        // It only shows them. Deleting goes through the review in Photos.
        #expect(run.changes == nil)

        // One that can't be read doesn't take the others with it.
        let filesOnly = AccessScope(enabledThings: [.files], authorizations: [.files: .granted])
        let partial = try await Engine(library: library).run(thing, scope: filesOnly, model: nil, embedder: nil, now: now)
        #expect(partial.results?.first?.failure != nil && partial.results?[1].items.count == 1 && partial.failure == nil)
    }

    @Test func whatIsShownGoesWithItsSource() async throws {
        let library = try Library(url: nil), mail = ResourceReference(source: .gmail, account: "a", identifier: "t")
        var thing = CustomThing(name: "A", instructions: "B", features: [.init(.checkMail)])
        thing.lastRun = .init(text: "x", evidence: [], results: [.init(id: thing.features[0].id, items: [mail])])
        try await library.save(thing)
        #expect(!String(decoding: try await library.exportPersonalData(), as: UTF8.self).contains("lastRun"))
        try await library.forgetAnswers(from: [.gmail], account: "a")
        #expect(try await library.customThings().first?.lastRun == nil)
    }

    @Test func aPreviewNeverSearchesGoogle() async throws {
        let library = try Library(url: nil)
        try await library.index(item("lease"), chunks: [IndexedChunk(text: "The rent is 900")], space: nil)
        let engine = Engine(library: library, live: [.googleDrive: Fails()])
        let scope = AccessScope(enabledThings: [.files, .mail], authorizations: [.files: .granted, .googleDrive: .granted, .gmail: .granted])
        #expect(try await engine.preview(.init(.findFiles, words: "rent"), scope: scope, embedder: nil)?.map(\.identifier) == ["lease"])
        #expect(try await engine.preview(.init(.findFiles, words: "rent", sources: [.googleDrive]), scope: scope, embedder: nil) == nil)
        #expect(try await engine.preview(.init(.checkMail), scope: scope, embedder: nil) == nil)
        #expect(try await library.activity().isEmpty)
    }

    private struct Fails: LiveSource {
        func search(_ query: String, after: Date?, before: Date?, limit: Int) async throws -> [SearchHit] {
            Issue.record("Searched Google")
            return []
        }

        func resource(_ reference: ResourceReference) async throws -> Resource? { nil }
    }

    @Test func screenshotsOfOneType() async throws {
        let library = try Library(url: nil)
        func shot(_ id: String, _ text: String) async throws {
            let shot = Resource(reference: .init(source: .photos, identifier: id), revision: "1", kind: .screenshot, title: "Screenshot", created: now - 86_400)
            try await library.index(shot, chunks: [IndexedChunk(text: text)], space: nil)
        }
        try await shot("receipt", "Receipt. Total $12.50. Paid by card.")
        try await shot("code", "Your verification code is 123456")
        func found(_ feature: CustomThing.Feature) async throws -> [String] {
            try await Engine(library: library).run(
                CustomThing(name: "A", instructions: "B", features: [feature]), scope: fullScope, model: nil, embedder: nil, now: now).evidence.map(\.identifier)
        }
        #expect(try await found(.init(.screenshots, choice: "receipt")) == ["receipt"])
        #expect(try await found(.init(.screenshots)).count == 2)
        #expect(try await found(.init(.screenshots, choice: "ticket")).isEmpty)
    }

    @Test(arguments: [
        ("Every day, show me identical photos and blurry ones", [.duplicatePhotos, .blurryPhotos]),
        ("Remind me of birthdays", [.birthdays]), ("Which events overlap this week?", [.overlaps]),
        ("Help me get ready for tomorrow", [.preparation]), ("Find photos of the beach", []), ("Which of my documents have duplicates?", [.duplicateFiles]),
    ] as [(String, Set<FeatureID>)])
    func hearsFeatures(text: String, features: Set<FeatureID>) { #expect(Spoken(text, things: appThings).features == features) }

    @Test func aSearchThatAFeatureCoversIsLeftOut() {
        let spoken = Spoken("Find blurry photos and photos of receipts", things: appThings)
        #expect(!spoken.asksForMore("blurry photos") && spoken.asksForMore("receipts"))
    }

    /// Nobody said which files, so the ones on the iPhone are enough. Whoever asked for Drive
    /// hears that it isn't there.
    @Test func sourcesNobodyChoseAreOptional() async throws {
        let library = try Library(url: nil), engine = Engine(library: library)
        try await library.index(item("lease", .files), chunks: [IndexedChunk(text: "The rent is due")], space: nil)
        let scope = AccessScope(enabledThings: [.files], authorizations: [.files: .granted])
        let open = CustomThing(name: "A", instructions: "B", features: [.init(.findFiles, words: "rent")])
        #expect(try await engine.run(open, scope: scope, model: nil, embedder: nil).evidence.map(\.identifier) == ["lease"])
        #expect(try await library.activity().first?.sources == [.files])
        let chosen = CustomThing(name: "A", instructions: "B", features: [.init(.findFiles, words: "rent", sources: [.files, .googleDrive])])
        await #expect(throws: EngineError.plan(.sourceNotAuthorized(.googleDrive))) { try await engine.run(chosen, scope: scope, model: nil, embedder: nil) }
    }
}
