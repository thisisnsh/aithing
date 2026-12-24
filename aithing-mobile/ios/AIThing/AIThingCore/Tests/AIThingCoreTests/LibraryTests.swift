import Foundation
import Testing
@testable import AIThingCore

let space = EmbeddingSpace(model: ModelID(rawValue: "test"), dimensions: 3)

func item(
    _ id: String, _ source: SourceKind = .files, account: String = "", title: String? = nil,
    kind: ResourceKind? = nil, created: Date? = nil, ends: Date? = nil, hash: String? = nil,
    at place: (Double, Double)? = nil, details: [String: String] = [:]
) -> Resource {
    Resource(
        reference: ResourceReference(source: source, account: account, identifier: id), revision: "1",
        kind: kind ?? (source == .photos ? .photo : source == .nativeCalendar ? .event : .document),
        title: title ?? id, created: created, ends: ends, latitude: place?.0, longitude: place?.1,
        contentHash: hash, details: details)
}

let fullScope = AccessScope(
    enabledThings: [.photos, .files, .calendar],
    authorizations: [.photos: .granted, .files: .granted, .nativeCalendar: .granted])

@Suite struct LibraryTests {
    private func filled() async throws -> Library {
        let library = try Library(url: nil)
        try await library.index(item("lease"), chunks: [
            IndexedChunk(text: "The rent is due monthly", vector: [1, 0, 0]),
            IndexedChunk(text: "Pets are not allowed", offset: 30, vector: [0, 1, 0]),
        ], space: space)
        try await library.index(item("peak", .photos), chunks: [IndexedChunk(text: "", vector: [0.9, 0.1, 0])], space: space)
        return library
    }

    private func search(
        _ library: Library, _ text: String, vector: [Float]? = nil,
        sources: Set<SourceKind> = [.files, .photos], scope: AccessScope = fullScope,
        floor: [SourceKind: Double] = [:]
    ) async throws -> [SearchHit] {
        try await library.search(
            text: text, vector: vector, space: space, filter: SearchFilter(sources: sources),
            scope: scope, minimumSimilarity: floor)
    }

    @Test func aHashKeepsWhatWasKnown() async throws {
        let library = try Library(url: nil)
        let photo = Resource(
            reference: .init(source: .photos, identifier: "p"), revision: "1", kind: .photo, title: "Photo", details: ["width": "10"])
        try await library.index(photo, chunks: [], space: nil)
        try await library.setContentHash("abc", bytes: 1_234, for: photo.reference)
        let saved = try #require(try await library.resources([photo.reference]).first)
        #expect(saved.contentHash == "abc" && saved.details == ["width": "10", "bytes": "1234"])
    }

    @Test func findsByKeywordAndByMeaning() async throws {
        let library = try await filled()
        #expect(try await search(library, "rent").map(\.resource.title) == ["lease"])
        let hits = try await search(library, "nothing here", vector: [1, 0, 0], floor: [.files: 0.5, .photos: 0.5])
        #expect(Set(hits.map(\.resource.title)) == ["lease", "peak"])
        #expect(hits.first { $0.resource.title == "lease" }?.excerpt == "The rent is due monthly")
    }

    @Test func weakSimilarityIsLeftOut() async throws {
        let library = try await filled()
        #expect(try await search(library, "xyz", vector: [0, 0, 1], floor: [.files: 0.5, .photos: 0.5]).isEmpty)
    }

    @Test func scopeLimitsResultsWhateverTheFilterAsksFor() async throws {
        let library = try await filled()
        let filesOnly = AccessScope(
            enabledThings: [.files, .photos], authorizations: [.files: .granted, .photos: .denied])
        #expect(try await search(library, "x", vector: [1, 0, 0], scope: filesOnly).map(\.resource.title) == ["lease"])
        let off = AccessScope(enabledThings: [], authorizations: [.files: .granted, .photos: .granted])
        #expect(try await search(library, "rent", scope: off).isEmpty)
    }

    @Test func searchSyntaxInAQuestionIsHarmless() async throws {
        let library = try await filled()
        #expect(try await search(library, #"rent" OR title:* NEAR( -"#).count == 1)
        #expect(try await search(library, "'; DROP TABLE resources; --").isEmpty)
        #expect(try await search(library, "???").isEmpty)
        #expect(try await library.counts()[.files]?.items == 1)
    }

    @Test func reindexingReplacesOldContent() async throws {
        let library = try await filled()
        try await library.index(item("lease"), chunks: [IndexedChunk(text: "Signed copy")], space: nil)
        #expect(try await search(library, "rent").isEmpty)
        #expect(try await search(library, "signed").count == 1)
        #expect(try await library.pendingEmbedding(source: .files, space: space, limit: 9).map(\.title) == ["lease"])
        #expect(try await library.pendingEmbedding(source: .photos, space: space, limit: 9).isEmpty)
    }

    @Test func changingTheEmbeddingModelAsksForNewVectorsButKeepsMemories() async throws {
        let library = try await filled()
        try await library.save(Memory(kind: .confirmed, text: "Vegetarian"))
        let next = EmbeddingSpace(model: ModelID(rawValue: "next"), dimensions: 3)
        #expect(try await library.pendingEmbedding(source: .files, space: next, limit: 9).map(\.title) == ["lease"])
        let hits = try await library.search(
            text: "xyz", vector: [1, 0, 0], space: next, filter: SearchFilter(sources: [.files]), scope: fullScope)
        #expect(hits.isEmpty)
        #expect(try await library.memories().count == 1)
    }

    @Test func vectorsForAnOlderRevisionAreIgnored() async throws {
        let library = try Library(url: nil)
        let file = item("a")
        try await library.index(file, chunks: [IndexedChunk(text: "x")], space: nil)
        try await library.setVectors([[1, 0, 0]], for: file.reference, revision: "0", space: space)
        #expect(try await library.pendingEmbeddingCount(source: .files, space: space) == 1)
        try await library.setVectors([[1, 0, 0]], for: file.reference, revision: "1", space: space)
        #expect(try await library.pendingEmbeddingCount(source: .files, space: space) == 0)
        #expect(try await search(library, "zzz", vector: [1, 0, 0]).count == 1)
    }

    @Test func removingAnAccountRemovesItsDerivedData() async throws {
        let library = try Library(url: nil)
        let a = item("a", account: "one"), b = item("b", account: "two")
        for resource in [a, b] {
            try await library.index(resource, chunks: [IndexedChunk(text: "budget")], space: nil)
        }
        try await library.save(Memory(kind: .inferred, text: "Tracks a budget", evidence: [a.reference]))
        try await library.save(Memory(kind: .confirmed, text: "Likes tea", evidence: [a.reference]))
        try await library.replacePending(
            [Suggestion(key: "k", kind: .fileName, title: "", reason: "", confidence: .likely, evidence: [a.reference])],
            of: [.fileName])
        try await library.remove(source: .files, account: "one")
        #expect(try await search(library, "budget").map(\.resource.title) == ["b"])
        #expect(try await library.memories().map(\.text) == ["Likes tea"])
        #expect(try await library.pendingSuggestions(scope: fullScope).isEmpty)
    }

    @Test func dateFilterKeepsEventsThatAreStillRunning() async throws {
        let library = try Library(url: nil)
        let now = Date(timeIntervalSince1970: 1_000_000)
        for (id, start, end) in [("past", -7_200.0, -3_600.0), ("running", -1_800, 1_800), ("later", 90_000, 93_600)] {
            try await library.index(
                item(id, .nativeCalendar, created: now + start, ends: now + end), chunks: [], space: nil)
        }
        let found = try await library.resources(
            SearchFilter(sources: [.nativeCalendar], after: now, before: now + 86_400))
        #expect(found.map(\.title) == ["running"])
    }

    @Test func eraseRemovesEverything() async throws {
        let library = try await filled()
        let conversation = Conversation(title: "Hi")
        try await library.save(conversation)
        try await library.save(ChatMessage(role: .user, text: "secret"), in: conversation.id)
        try await library.save(Memory(kind: .confirmed, text: "x"))
        try await library.setState("cursor", for: "cursor.photos")
        try await library.eraseAll()
        #expect(try await library.counts().isEmpty)
        #expect(try await library.memories().isEmpty)
        #expect(try await library.conversations().isEmpty)
        #expect(try await library.state(String.self, for: "cursor.photos") == nil)
        #expect(try await search(library, "rent").isEmpty)
    }

    @Test func erasedTextLeavesNoTraceOnDisk() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = try Library(url: folder.appending(path: "library.sqlite"))
        try await library.index(item("a"), chunks: [IndexedChunk(text: "zebrafinch")], space: nil)
        try await library.index(item("b"), chunks: [IndexedChunk(text: "zebrafinch too")], space: nil)
        try await library.remove([item("b").reference])
        try await library.eraseAll()
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
            #expect(try Data(contentsOf: file).range(of: Data("zebrafinch".utf8)) == nil, "\(file.lastPathComponent)")
        }
    }

    @Test func exportLeavesOutGoogleContent() async throws {
        let library = try Library(url: nil)
        try await library.save(Memory(kind: .confirmed, text: "Likes trains"))
        try await library.save(Memory(
            kind: .inferred, text: "From mail", evidence: [ResourceReference(source: .gmail, identifier: "1")]))
        let text = String(decoding: try await library.exportPersonalData(), as: UTF8.self)
        #expect(text.contains("Likes trains"))
        #expect(!text.contains("From mail"))
    }

    @Test func historyRetention() async throws {
        let library = try Library(url: nil)
        try await library.save(Conversation(title: "old", updated: .now.addingTimeInterval(-40 * 86_400)))
        try await library.save(Conversation(title: "new"))
        try await library.pruneHistory(olderThan: nil)
        #expect(try await library.conversations().count == 2)
        try await library.pruneHistory(olderThan: 30)
        #expect(try await library.conversations().map(\.title) == ["new"])
    }
}

@Suite struct ExtractionTests {
    @Test func chunksCoverTheTextAndKeepOffsets() {
        let text = (0..<200).map { "Sentence number \($0) is here." }.joined(separator: " ")
        let chunks = Chunker.split(text, size: 300, overlap: 40)
        #expect(chunks.count > 5)
        let characters = Array(text)
        for chunk in chunks {
            #expect(chunk.text.count <= 300)
            #expect(String(characters[chunk.offset...].drop { $0 == " " }.prefix(20)) == String(chunk.text.prefix(20)))
        }
        #expect(chunks.last!.text.hasSuffix("199 is here."))
        #expect(Chunker.split("").isEmpty)
        #expect(Chunker.split(" \n ").isEmpty)
        #expect(Chunker.split(String(repeating: "a", count: 2_500)).count == 3)
    }

    /// Builds a real .docx with the system zip tool.
    @Test func readsWordDocuments() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder.appending(path: "word"), withIntermediateDirectories: true)
        let body = (0..<100).map { "<w:p><w:r><w:t>Line \($0) &amp; more</w:t></w:r></w:p>" }.joined()
        try Data("<w:document xmlns:w=\"w\"><w:body>\(body)</w:body></w:document>".utf8)
            .write(to: folder.appending(path: "word/document.xml"))
        #if os(macOS)
        let zip = Process()
        zip.executableURL = URL(filePath: "/usr/bin/zip")
        zip.currentDirectoryURL = folder
        zip.arguments = ["-q", "-r", "test.docx", "word"]
        try zip.run()
        zip.waitUntilExit()
        let data = try Data(contentsOf: folder.appending(path: "test.docx"))
        let text = try WordDocument.text(from: data)
        #expect(text.hasPrefix("Line 0 & more\nLine 1 & more"))
        #expect(text.hasSuffix("Line 99 & more"))
        // A damaged file fails cleanly wherever it is cut or changed.
        for length in stride(from: 0, to: data.count, by: 37) {
            #expect(throws: (any Error).self) { try WordDocument.text(from: data.prefix(length)) }
        }
        for index in stride(from: 0, to: data.count, by: 11) {
            var changed = data
            changed[index] ^= 0xFF
            _ = try? WordDocument.text(from: changed)
        }
        #endif
    }

    @Test func importRefusesCodeAndUnknownModels() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func write(_ name: String, _ text: String = "{}") throws { try Data(text.utf8).write(to: folder.appending(path: name)) }
        #expect(throws: ModelFiles.Problem.missingFile("config.json")) { try ModelFiles.validateImport(folder) }
        try write("config.json", #"{"model_type": "qwen3_5"}"#)
        try write("tokenizer.json")
        #expect(throws: ModelFiles.Problem.missingFile("model.safetensors")) { try ModelFiles.validateImport(folder) }
        try write("model.safetensors")
        #expect(try ModelFiles.validateImport(folder) == "qwen3_5")
        try write("modeling.py")
        #expect(throws: ModelFiles.Problem.unsafeFile("modeling.py")) { try ModelFiles.validateImport(folder) }
        try FileManager.default.removeItem(at: folder.appending(path: "modeling.py"))
        try write("config.json", #"{"model_type": "mystery"}"#)
        #expect(throws: ModelFiles.Problem.unsupportedArchitecture("mystery")) { try ModelFiles.validateImport(folder) }
    }

    @Test func catalogIsPinnedAndComplete() {
        for model in CatalogModel.all {
            #expect(model.revision.count == 40)
            #expect(model.files.allSatisfy { $0.sha256.count == 64 && $0.size > 0 })
            #expect(model.files.contains { $0.path == "config.json" })
            #expect(model.url(for: model.files[0]).host == "huggingface.co")
        }
        #expect(CatalogModel.recommended(available: 1_000_000_000) == nil)
        #expect(CatalogModel.recommended(available: 1_500_000_000)?.parameters == "0.8B")
        #expect(CatalogModel.recommended(available: 12_000_000_000)?.parameters == "2B")
    }
}
