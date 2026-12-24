import Foundation

extension Library {
    /// The stored text of each chunk, in order, to embed or embed again without
    /// reading the original.
    public func chunkTexts(of reference: ResourceReference) throws -> [String] {
        try db.query(
            """
            SELECT c.text FROM chunks c JOIN resources r ON r.id = c.resource_id
            WHERE r.source = ? AND r.account = ? AND r.identifier = ? ORDER BY c.id
            """,
            [.text(reference.source.rawValue), .text(reference.account), .text(reference.identifier)]
        ) { $0.string(0) }
    }

    /// Adds vectors to an indexed resource, one per chunk. Skipped if the resource
    /// was indexed again in the meantime.
    public func setVectors(
        _ vectors: [[Float]], for reference: ResourceReference, revision: String, space: EmbeddingSpace
    ) throws {
        let chunks = try db.query(
            """
            SELECT c.id, r.id FROM chunks c JOIN resources r ON r.id = c.resource_id
            WHERE r.source = ? AND r.account = ? AND r.identifier = ? AND r.revision = ? ORDER BY c.id
            """,
            [.text(reference.source.rawValue), .text(reference.account), .text(reference.identifier), .text(revision)]
        ) { ($0.int(0), $0.int(1)) }
        guard chunks.count == vectors.count, let resource = chunks.first?.1,
              vectors.allSatisfy({ $0.count == space.dimensions }) else { return }
        try db.transaction {
            for (chunk, vector) in zip(chunks, vectors) {
                try db.execute(
                    "UPDATE chunks SET vector = ? WHERE id = ?",
                    [.blob(vector.withUnsafeBytes { Data($0) }), .integer(chunk.0)])
            }
            try db.execute("UPDATE resources SET space = ? WHERE id = ?", [.text(space.key), .integer(resource)])
        }
        forgetVectorCache()
    }

    /// Resources without a vector in this space, newest first, so recent items become
    /// searchable soonest.
    public func pendingEmbedding(source: SourceKind, space: EmbeddingSpace, limit: Int) throws -> [Resource] {
        try db.query(
            """
            SELECT \(Self.columns) FROM resources r
            WHERE source = ? AND (space IS NULL OR space != ?) AND blocked = 0 ORDER BY created DESC LIMIT ?
            """, [.text(source.rawValue), .text(space.key), .integer(Int64(limit))], Self.resource)
    }

    public func pendingEmbeddingCount(source: SourceKind, space: EmbeddingSpace) throws -> Int {
        try db.query(
            "SELECT COUNT(*) FROM resources WHERE source = ? AND (space IS NULL OR space != ?) AND blocked = 0",
            [.text(source.rawValue), .text(space.key)]) { Int($0.int(0)) }.first ?? 0
    }

    /// Stops retrying an item whose image can't be read. Indexing it again clears this.
    public func setBlocked(_ reference: ResourceReference) throws {
        try db.execute(
            "UPDATE resources SET blocked = 1 WHERE source = ? AND account = ? AND identifier = ?",
            [.text(reference.source.rawValue), .text(reference.account), .text(reference.identifier)])
    }

    /// `bytes` is how large the original turned out to be.
    public func setContentHash(_ hash: String, bytes: Int64, for reference: ResourceReference) throws {
        try db.execute(
            "UPDATE resources SET content_hash = ?, details = json_set(details, '$.bytes', ?) WHERE source = ? AND account = ? AND identifier = ?",
            [.text(hash), .text(String(bytes)), .text(reference.source.rawValue), .text(reference.account), .text(reference.identifier)])
    }
}
