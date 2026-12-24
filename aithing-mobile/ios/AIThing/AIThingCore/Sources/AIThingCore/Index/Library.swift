import Accelerate
import Foundation

/// The local store for everything AI Thing derives: the index, suggestions,
/// memories, conversations and history. One SQLite file, app-private.
public actor Library {
    let db: Database
    private let url: URL?
    /// Vectors by space and source, kept in memory for fast scanning.
    private var vectorCache: [String: VectorBlock] = [:]
    /// What texts say, by item and revision, so an unchanged one is read once per launch.
    var clueDetails: [ResourceReference: (revision: String, details: ClueDetails)] = [:]

    private struct VectorBlock {
        var chunkIDs: [Int64] = []
        var values: [Float] = []
    }

    /// Pass nil for a store that lives in memory, such as in tests.
    public init(url: URL?) throws {
        self.url = url
        if let url {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        db = try Database(path: url?.path(percentEncoded: false) ?? ":memory:")
        try Self.migrate(db)
        if let url { try Self.protect(url) }
    }

    /// Background work usually runs while the iPhone is locked, so the index is
    /// readable after the first unlock. Settings and folder access stay under
    /// complete protection. Nothing here is backed up.
    private static func protect(_ url: URL) throws {
        for suffix in ["", "-wal", "-shm"] {
            var file = URL(filePath: url.path(percentEncoded: false) + suffix)
            guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else { continue }
            #if os(iOS)
            try FileManager.default.setAttributes(
                [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                ofItemAtPath: file.path(percentEncoded: false))
            #endif
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try file.setResourceValues(values)
        }
    }

    private static func migrate(_ db: Database) throws {
        let version = try db.query("PRAGMA user_version") { $0.int(0) }.first ?? 0
        if version < 1 { try db.script(firstSchema) }
        if version < 2 { try db.script(clueSchema) }
    }

    private static let firstSchema = """
        CREATE TABLE resources (
            id INTEGER PRIMARY KEY, source TEXT NOT NULL, account TEXT NOT NULL,
            identifier TEXT NOT NULL, revision TEXT NOT NULL, kind TEXT NOT NULL,
            title TEXT NOT NULL, created REAL, modified REAL, ends REAL,
            latitude REAL, longitude REAL, content_hash TEXT, blur REAL,
            details TEXT NOT NULL, space TEXT,
            blocked INTEGER NOT NULL DEFAULT 0, indexed_at REAL NOT NULL,
            UNIQUE (source, account, identifier));
        CREATE INDEX resources_hash ON resources (content_hash) WHERE content_hash IS NOT NULL;
        CREATE INDEX resources_created ON resources (source, created);
        CREATE TABLE chunks (
            id INTEGER PRIMARY KEY,
            resource_id INTEGER NOT NULL REFERENCES resources (id) ON DELETE CASCADE,
            offset INTEGER NOT NULL, text TEXT NOT NULL, vector BLOB);
        CREATE INDEX chunks_resource ON chunks (resource_id);
        CREATE VIRTUAL TABLE words USING fts5 (
            title, text, tokenize = 'unicode61 remove_diacritics 2');
        INSERT INTO words (words, rank) VALUES ('secure-delete', 1);
        CREATE TRIGGER chunks_deleted AFTER DELETE ON chunks BEGIN
            DELETE FROM words WHERE rowid = old.id;
        END;
        CREATE TABLE state (key TEXT PRIMARY KEY, value BLOB NOT NULL);
        CREATE TABLE suggestions (
            id TEXT PRIMARY KEY, key TEXT NOT NULL UNIQUE, kind TEXT NOT NULL,
            status TEXT NOT NULL, created REAL NOT NULL, decided REAL, body BLOB NOT NULL);
        CREATE TABLE memories (
            id TEXT PRIMARY KEY, updated REAL NOT NULL, body BLOB NOT NULL);
        CREATE TABLE conversations (
            id TEXT PRIMARY KEY, title TEXT NOT NULL, updated REAL NOT NULL, model TEXT);
        CREATE TABLE messages (
            id TEXT PRIMARY KEY,
            conversation TEXT NOT NULL REFERENCES conversations (id) ON DELETE CASCADE,
            created REAL NOT NULL, body BLOB NOT NULL);
        CREATE INDEX messages_conversation ON messages (conversation, created);
        CREATE TABLE activity (
            id INTEGER PRIMARY KEY, created REAL NOT NULL, body BLOB NOT NULL);
        CREATE TABLE custom_things (id TEXT PRIMARY KEY, body BLOB NOT NULL);
        PRAGMA user_version = 1;
        """

    func forgetVectorCache() { vectorCache.removeAll() }

    // MARK: Indexing

    /// Revisions already indexed, so unchanged items can be skipped (PF-08).
    public func revisions(source: SourceKind, account: String? = nil) throws -> [String: String] {
        let rows = try db.query(
            "SELECT identifier, revision FROM resources WHERE source = ? AND (? IS NULL OR account = ?)",
            [.text(source.rawValue), SQLValue(account), SQLValue(account)]
        ) { ($0.string(0), $0.string(1)) }
        return Dictionary(rows, uniquingKeysWith: { first, _ in first })
    }

    public func references(source: SourceKind, account: String? = nil) throws -> [ResourceReference] {
        try db.query(
            "SELECT account, identifier FROM resources WHERE source = ? AND (? IS NULL OR account = ?)",
            [.text(source.rawValue), SQLValue(account), SQLValue(account)]
        ) { ResourceReference(source: source, account: $0.string(0), identifier: $0.string(1)) }
    }

    /// Replaces everything known about one resource.
    public func index(_ resource: Resource, chunks: [IndexedChunk], space: EmbeddingSpace?) throws {
        let details = try JSONEncoder().encode(resource.details)
        try db.transaction {
            try db.execute(
                "DELETE FROM resources WHERE source = ? AND account = ? AND identifier = ?",
                Self.key(resource.reference))
            try db.execute(
                """
                INSERT INTO resources (source, account, identifier, revision, kind, title, created,
                    modified, ends, latitude, longitude, content_hash, blur, details, space, indexed_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                Self.key(resource.reference) + [
                    .text(resource.revision), .text(resource.kind.rawValue), .text(resource.title),
                    SQLValue(resource.created), SQLValue(resource.modified), SQLValue(resource.ends),
                    SQLValue(resource.latitude), SQLValue(resource.longitude),
                    SQLValue(resource.contentHash), SQLValue(resource.blur),
                    .text(String(decoding: details, as: UTF8.self)), SQLValue(space?.key),
                    .real(Date.now.timeIntervalSince1970),
                ])
            let resourceID = db.lastInsertID
            // A resource without text is still findable by its title.
            for chunk in chunks.isEmpty ? [IndexedChunk(text: "")] : chunks {
                let vector = chunk.vector.map { $0.withUnsafeBytes { Data($0) } }
                try db.execute(
                    "INSERT INTO chunks (resource_id, offset, text, vector) VALUES (?, ?, ?, ?)",
                    [.integer(resourceID), .integer(Int64(chunk.offset)), .text(chunk.text),
                     vector.map(SQLValue.blob) ?? .null])
                try db.execute(
                    "INSERT INTO words (rowid, title, text) VALUES (?, ?, ?)",
                    [.integer(db.lastInsertID), .text(resource.title), .text(chunk.text)])
            }
        }
        vectorCache.removeAll()
    }

    public func remove(_ references: [ResourceReference]) throws {
        guard !references.isEmpty else { return }
        try db.transaction {
            for reference in references {
                try db.execute(
                    "DELETE FROM resources WHERE source = ? AND account = ? AND identifier = ?",
                    Self.key(reference))
            }
        }
        vectorCache.removeAll()
        try forgetClues { references.contains($0) }
        try forgetEvidence { references.contains($0) }
    }

    /// Removes a source, or one account in it, from every derived place: the index,
    /// suggestions and learned memories (PI-10, PS-08).
    public func remove(source: SourceKind, account: String? = nil) throws {
        try db.execute(
            "DELETE FROM resources WHERE source = ? AND (? IS NULL OR account = ?)",
            [.text(source.rawValue), SQLValue(account), SQLValue(account)])
        vectorCache.removeAll()
        try forgetClues { $0.source == source && (account == nil || $0.account == account) }
        try forgetEvidence { $0.source == source && (account == nil || $0.account == account) }
    }

    public struct Counts: Sendable, Equatable {
        public var items = 0
        public var embedded = 0
    }

    public func counts() throws -> [SourceKind: Counts] {
        let rows = try db.query(
            "SELECT source, COUNT(*), COUNT(space) FROM resources GROUP BY source"
        ) { ($0.string(0), Counts(items: Int($0.int(1)), embedded: Int($0.int(2)))) }
        return Dictionary(uniqueKeysWithValues: rows.compactMap { row in
            SourceKind(rawValue: row.0).map { ($0, row.1) }
        })
    }

    /// Items from one account of a source, such as a single folder.
    public func count(source: SourceKind, account: String) throws -> Int {
        try db.query("SELECT COUNT(*) FROM resources WHERE source = ? AND account = ?", [.text(source.rawValue), .text(account)]) { Int($0.int(0)) }.first ?? 0
    }

    public func storageBytes() -> Int {
        guard let url else { return 0 }
        return ["", "-wal", "-shm"].reduce(0) { total, suffix in
            let path = url.path(percentEncoded: false) + suffix
            let size = try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int
            return total + (size ?? 0)
        }
    }

    // MARK: Reading

    static let columns = """
        r.source, r.account, r.identifier, r.revision, r.kind, r.title, r.created, r.modified,
        r.ends, r.latitude, r.longitude, r.content_hash, r.blur, r.details
        """

    static func resource(_ row: Database.Row) -> Resource {
        Resource(
            reference: ResourceReference(
                source: SourceKind(rawValue: row.string(0)) ?? .files,
                account: row.string(1), identifier: row.string(2)),
            revision: row.string(3), kind: ResourceKind(rawValue: row.string(4)) ?? .document,
            title: row.string(5), created: row.date(6), modified: row.date(7), ends: row.date(8),
            latitude: row.optionalDouble(9), longitude: row.optionalDouble(10),
            contentHash: row.optionalString(11), blur: row.optionalDouble(12),
            details: (try? JSONDecoder().decode(
                [String: String].self, from: Data(row.string(13).utf8))) ?? [:])
    }

    private static func key(_ reference: ResourceReference) -> [SQLValue] {
        [.text(reference.source.rawValue), .text(reference.account), .text(reference.identifier)]
    }

    public func resource(_ reference: ResourceReference) throws -> Resource? {
        try db.query(
            "SELECT \(Self.columns) FROM resources r WHERE source = ? AND account = ? AND identifier = ?",
            Self.key(reference), Self.resource).first
    }

    /// Items matching a filter, by date. Only sources in the filter are ever read.
    public func resources(_ filter: SearchFilter, newestFirst: Bool = true, limit: Int = .max) throws -> [Resource] {
        let (clause, values) = Self.clause(filter)
        return try db.query(
            """
            SELECT \(Self.columns) FROM resources r WHERE \(clause)
            ORDER BY r.created \(newestFirst ? "DESC" : "ASC") LIMIT ?
            """,
            values + [.integer(Int64(clamping: limit))], Self.resource)
    }

    /// The given items that are still indexed, in the same order.
    public func resources(_ references: [ResourceReference]) throws -> [Resource] {
        try references.compactMap { reference in
            try db.query(
                "SELECT \(Self.columns) FROM resources r WHERE source = ? AND account = ? AND identifier = ?",
                [.text(reference.source.rawValue), .text(reference.account), .text(reference.identifier)],
                Self.resource).first
        }
    }

    public func text(of reference: ResourceReference, limit: Int = 20_000) throws -> String {
        try db.query(
            """
            SELECT c.text FROM chunks c JOIN resources r ON r.id = c.resource_id
            WHERE r.source = ? AND r.account = ? AND r.identifier = ? ORDER BY c.offset
            """, Self.key(reference)) { $0.string(0) }
            .joined(separator: "\n").prefix(limit).description
    }

    /// Items of one kind with their text, newest first.
    public func texts(of kind: ResourceKind, limit: Int = 4_000) throws -> [(resource: Resource, text: String)] {
        try db.query(
            """
            SELECT \(Self.columns), (SELECT group_concat(text, char(10)) FROM chunks WHERE resource_id = r.id)
            FROM resources r WHERE r.kind = ? ORDER BY r.created DESC LIMIT ?
            """, [.text(kind.rawValue), .integer(Int64(limit))]
        ) { (Self.resource($0), $0.optionalString(14) ?? "") }
    }

    public func vectors(source: SourceKind, space: EmbeddingSpace) throws -> [ResourceReference: [Float]] {
        let rows = try db.query(
            """
            SELECT r.account, r.identifier, c.vector FROM chunks c
            JOIN resources r ON r.id = c.resource_id
            WHERE r.source = ? AND r.space = ? AND c.vector IS NOT NULL
            """, [.text(source.rawValue), .text(space.key)]
        ) {
            (ResourceReference(source: source, account: $0.string(0), identifier: $0.string(1)),
             Self.floats($0.data(2)))
        }
        return Dictionary(rows, uniquingKeysWith: { first, _ in first })
    }

    private static func floats(_ data: Data) -> [Float] {
        [Float](unsafeUninitializedCapacity: data.count / 4) { buffer, count in
            count = data.copyBytes(to: buffer) / 4
        }
    }

    private static func clause(_ filter: SearchFilter) -> (String, [SQLValue]) {
        var parts: [String] = []
        var values: [SQLValue] = []
        func list(_ column: String, _ items: [String]) {
            parts.append("\(column) IN (\(items.map { _ in "?" }.joined(separator: ", ")))")
            values += items.map(SQLValue.text)
        }
        list("r.source", filter.sources.map(\.rawValue).sorted())
        if let kinds = filter.kinds { list("r.kind", kinds.map(\.rawValue).sorted()) }
        if let after = filter.after {
            // An event that started earlier but is still running counts.
            parts.append("COALESCE(r.ends, r.created, r.modified) >= ?")
            values.append(SQLValue(after))
        }
        if let before = filter.before {
            parts.append("COALESCE(r.created, r.modified) < ?")
            values.append(SQLValue(before))
        }
        return (parts.joined(separator: " AND "), values)
    }

    // MARK: Search

    /// Combines keyword and semantic matches (DR-03). The scope decides which sources
    /// can be read at all, whatever the filter asks for (DR-08, XT-08).
    public func search(
        text: String, vector: [Float]?, space: EmbeddingSpace?,
        filter: SearchFilter, scope: AccessScope, limit: Int = 20,
        minimumSimilarity: [SourceKind: Double] = [:]
    ) throws -> [SearchHit] {
        var filter = filter
        filter.sources.formIntersection(scope.readableSources)
        guard !filter.sources.isEmpty else { return [] }

        struct Candidate {
            var score = 0.0
            var similarity: Double?
            var keywords = false
        }
        var candidates: [Int64: Candidate] = [:]
        let (clause, values) = Self.clause(filter)

        if let match = Self.matchExpression(text) {
            let rows = try db.query(
                """
                SELECT c.id FROM words w JOIN chunks c ON c.id = w.rowid
                JOIN resources r ON r.id = c.resource_id
                WHERE words MATCH ? AND \(clause) ORDER BY bm25(words, 4.0, 1.0) LIMIT 100
                """, [.text(match)] + values) { $0.int(0) }
            for (rank, id) in rows.enumerated() {
                candidates[id, default: Candidate()].score += 1 / Double(60 + rank)
                candidates[id]?.keywords = true
            }
        }
        if let vector, let space {
            let allowed = Set(try db.query(
                "SELECT c.id FROM chunks c JOIN resources r ON r.id = c.resource_id WHERE \(clause)",
                values) { $0.int(0) })
            var ranked: [(id: Int64, similarity: Float)] = []
            for source in filter.sources {
                let floor = Float(minimumSimilarity[source] ?? 0)
                ranked += try nearest(to: vector, source: source, space: space, allowed: allowed, floor: floor)
            }
            ranked.sort { $0.similarity > $1.similarity }
            // Anything far behind the best match is noise, not a weaker answer.
            if let best = ranked.first?.similarity { ranked.removeAll { $0.similarity < best - 0.1 } }
            for (rank, item) in ranked.prefix(100).enumerated() {
                candidates[item.id, default: Candidate()].score += 1 / Double(60 + rank)
                candidates[item.id]?.similarity = Double(item.similarity)
            }
        }

        var hits: [ResourceReference: SearchHit] = [:]
        for (id, candidate) in candidates.sorted(by: { $0.value.score > $1.value.score }).prefix(limit * 4) {
            guard let (resource, excerpt) = try db.query(
                """
                SELECT \(Self.columns), c.text FROM chunks c
                JOIN resources r ON r.id = c.resource_id WHERE c.id = ?
                """, [.integer(id)], { (Self.resource($0), $0.string(14)) }).first
            else { continue }
            // The best chunk speaks for its resource.
            if hits[resource.reference] == nil {
                hits[resource.reference] = SearchHit(
                    resource: resource, excerpt: excerpt, score: candidate.score,
                    similarity: candidate.similarity, matchedKeywords: candidate.keywords)
            }
        }
        return Array(hits.values.sorted { $0.score > $1.score }.prefix(limit))
    }

    private func nearest(
        to query: [Float], source: SourceKind, space: EmbeddingSpace, allowed: Set<Int64>, floor: Float
    ) throws -> [(id: Int64, similarity: Float)] {
        guard query.count == space.dimensions else { return [] }
        let key = "\(space.key)|\(source.rawValue)"
        if vectorCache[key] == nil {
            var block = VectorBlock()
            _ = try db.query(
                """
                SELECT c.id, c.vector FROM chunks c JOIN resources r ON r.id = c.resource_id
                WHERE r.source = ? AND r.space = ? AND c.vector IS NOT NULL
                """, [.text(source.rawValue), .text(space.key)]
            ) { row in
                let vector = Self.floats(row.data(1))
                guard vector.count == space.dimensions else { return }
                block.chunkIDs.append(row.int(0))
                block.values += vector
            }
            vectorCache[key] = block
        }
        guard let block = vectorCache[key], !block.chunkIDs.isEmpty else { return [] }
        // Vectors are unit length, so the dot product is the cosine similarity.
        var scores = [Float](repeating: 0, count: block.chunkIDs.count)
        vDSP_mmul(
            block.values, 1, query, 1, &scores, 1,
            vDSP_Length(block.chunkIDs.count), 1, vDSP_Length(space.dimensions))
        // Unrelated items still score well above zero, by an amount that varies with the
        // query. With enough items, a real match is one that stands out from the rest.
        var floor = floor
        if scores.count >= 100 {
            let mean = vDSP.mean(scores)
            let deviation = sqrt(max(0, vDSP.meanSquare(scores) - mean * mean))
            floor = max(floor, mean + 2 * deviation)
        }
        return zip(block.chunkIDs, scores).compactMap { $1 >= floor && allowed.contains($0) ? ($0, $1) : nil }
    }

    /// Quotes every word, so punctuation in a question can't act as search syntax.
    static func matchExpression(_ text: String) -> String? {
        let words = keywords(text)
        return words.isEmpty ? nil : words.map { "\"\($0)\"" }.joined(separator: " OR ")
    }

    static func keywords(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count > 1 && !stopWords.contains($0) }
    }

    private static let stopWords: Set<String> = [
        "the", "and", "for", "from", "with", "that", "this", "what", "when", "where", "which",
        "who", "how", "are", "was", "were", "did", "does", "have", "has", "had", "can", "could",
        "you", "your", "my", "me", "mine", "our", "any", "all", "about", "into", "show", "find",
        "get", "give", "tell", "is", "it", "in", "on", "of", "to", "do", "an", "at", "be", "or",
        "photo", "photos", "picture", "pictures", "file", "files", "document", "documents",
    ]

    // MARK: Small values

    /// Checkpoints and other single values.
    public func setState<T: Encodable>(_ value: T?, for key: String) throws {
        guard let value else {
            try db.execute("DELETE FROM state WHERE key = ?", [.text(key)])
            return
        }
        try db.execute(
            "INSERT OR REPLACE INTO state (key, value) VALUES (?, ?)",
            [.text(key), .blob(try JSONEncoder().encode(value))])
    }

    public func state<T: Decodable>(_ type: T.Type, for key: String) throws -> T? {
        try db.query("SELECT value FROM state WHERE key = ?", [.text(key)]) { $0.data(0) }
            .first.flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    public func eraseAll() throws {
        try db.transaction {
            for table in [
                "resources", "state", "suggestions", "memories", "messages",
                "conversations", "activity", "custom_things", "clues", "clue_choices", "clue_reads",
            ] {
                try db.execute("DELETE FROM \(table)")
            }
            try db.execute("DELETE FROM words")
        }
        try db.execute("INSERT INTO words (words) VALUES ('optimize')")
        vectorCache.removeAll()
        try db.execute("VACUUM")
        _ = try db.query("PRAGMA wal_checkpoint(TRUNCATE)") { _ in }
    }
}
