import Foundation

/// What a Thing may work with to find suggestions: the parts of the index the user allowed,
/// and nothing from sources that are searched live. Everything is read once and shared.
public actor SuggestionContext {
    public nonisolated let now: Date
    private let library: Library
    private let scope: AccessScope
    private let readable: Set<SourceKind>
    private let space: EmbeddingSpace?
    private let readAlbums: @Sendable () async -> [PhotoAlbum]
    private let embed: @Sendable ([String: String]) async -> [String: [Float]]

    private var items: [SourceKind: [Resource]] = [:]
    private var knownVectors: [SourceKind: [ResourceReference: [Float]]] = [:]
    private var knownAlbums: [PhotoAlbum]?

    /// `albums` reads the photo library. `embed` turns named phrases into vectors, and
    /// returns nothing while the search model can't run.
    public init(
        library: Library, scope: AccessScope, space: EmbeddingSpace? = nil, now: Date = .now,
        albums: @escaping @Sendable () async -> [PhotoAlbum] = { [] },
        embed: @escaping @Sendable ([String: String]) async -> [String: [Float]] = { _ in [:] }
    ) {
        self.library = library
        self.space = space
        self.now = now
        self.scope = scope
        readable = scope.readableSources
        readAlbums = albums
        self.embed = embed
    }

    public func canRead(_ source: SourceKind) -> Bool { readable.contains(source) && !source.isLive }

    /// Everything indexed from a source. Empty if it may not be read.
    public func resources(_ source: SourceKind) async throws -> [Resource] {
        guard canRead(source) else { return [] }
        if let known = items[source] { return known }
        let found = try await library.resources(SearchFilter(sources: [source]))
        items[source] = found
        return found
    }

    /// Vectors of a source, if the search model has made any.
    public func vectors(_ source: SourceKind) async throws -> [ResourceReference: [Float]] {
        guard let space, canRead(source) else { return [:] }
        if let known = knownVectors[source] { return known }
        let found = try await library.vectors(source: source, space: space)
        knownVectors[source] = found
        return found
    }

    public func text(of item: Resource, limit: Int) async throws -> String {
        guard canRead(item.reference.source) else { return "" }
        return try await library.text(of: item.reference, limit: limit)
    }

    /// Dates, numbers, amounts and names in the text of an item.
    public func details(of item: Resource) async throws -> ClueDetails {
        guard canRead(item.reference.source) else { return ClueDetails("") }
        if let known = await library.knownDetails(of: item) { return known }
        // Worked out here, so that searches don't wait for it.
        let details = ClueDetails(try await library.text(of: item.reference, limit: 8_000))
        await library.keep(details, of: item)
        return details
    }

    /// What every Thing that is on has noticed so far.
    public func clues() async throws -> [Clue] { try await library.clues(scope: scope, now: now) }

    /// Clues that the user is done with.
    public func putAwayClues() async throws -> Set<Clue.ID> { try await library.putAwayClues() }

    public func albums() async -> [PhotoAlbum] {
        guard canRead(.photos) else { return [] }
        if let knownAlbums { return knownAlbums }
        let found = await readAlbums()
        knownAlbums = found
        return found
    }

    /// Vectors for phrases by name, to compare items with.
    public func vectors(for phrases: [String: String]) async -> [String: [Float]] {
        space == nil ? [:] : await embed(phrases)
    }
}
