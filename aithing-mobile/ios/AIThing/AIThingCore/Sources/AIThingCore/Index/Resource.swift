import Foundation

/// Points at an original item in the app that owns it.
public struct ResourceReference: Hashable, Codable, Sendable {
    public let source: SourceKind
    /// Which folder, calendar account or library the item belongs to.
    public let account: String
    public let identifier: String

    public init(source: SourceKind, account: String = "", identifier: String) {
        self.source = source
        self.account = account
        self.identifier = identifier
    }
}

public enum ResourceKind: String, Codable, Sendable {
    case photo, screenshot, video, document, event, message, task, contact, note, song, playlist
}

/// What the index keeps about an original item: metadata and derived content only.
public struct Resource: Hashable, Codable, Sendable, Identifiable {
    public let reference: ResourceReference
    /// Changes whenever the original does.
    public var revision: String
    public var kind: ResourceKind
    public var title: String
    public var created: Date?
    public var modified: Date?
    /// End of an event. Nil for everything else.
    public var ends: Date?
    public var latitude: Double?
    public var longitude: Double?
    /// SHA-256 of the original bytes. Equal hashes mean identical files.
    public var contentHash: String?
    /// 0 is sharp, 1 is unusable. Nil if it wasn't measured.
    public var blur: Double?
    public var details: [String: String]

    public var id: ResourceReference { reference }

    public init(
        reference: ResourceReference, revision: String, kind: ResourceKind, title: String,
        created: Date? = nil, modified: Date? = nil, ends: Date? = nil,
        latitude: Double? = nil, longitude: Double? = nil,
        contentHash: String? = nil, blur: Double? = nil, details: [String: String] = [:]
    ) {
        self.reference = reference
        self.revision = revision
        self.kind = kind
        self.title = title
        self.created = created
        self.modified = modified
        self.ends = ends
        self.latitude = latitude
        self.longitude = longitude
        self.contentHash = contentHash
        self.blur = blur
        self.details = details
    }
}

/// A searchable part of a resource. For a photo this is its recognized text and
/// the embedding of the image itself.
public struct IndexedChunk: Sendable {
    public let text: String
    /// Character offset of this text in the extracted document.
    public let offset: Int
    public var vector: [Float]?

    public init(text: String, offset: Int = 0, vector: [Float]? = nil) {
        self.text = text
        self.offset = offset
        self.vector = vector
    }
}

public struct SearchFilter: Sendable {
    public var sources: Set<SourceKind>
    public var kinds: Set<ResourceKind>?
    public var after: Date?
    public var before: Date?

    public init(
        sources: Set<SourceKind>, kinds: Set<ResourceKind>? = nil,
        after: Date? = nil, before: Date? = nil
    ) {
        self.sources = sources
        self.kinds = kinds
        self.after = after
        self.before = before
    }
}

public struct SearchHit: Sendable, Identifiable {
    public let resource: Resource
    public let excerpt: String
    public let score: Double
    /// Cosine similarity, when the match came from meaning rather than words.
    public let similarity: Double?
    public let matchedKeywords: Bool

    public var id: ResourceReference { resource.reference }
}

/// Identifies which embeddings can be compared with each other (DR-05, DR-09).
public struct EmbeddingSpace: Hashable, Codable, Sendable {
    public let model: ModelID
    public let dimensions: Int
    public let version: Int

    public init(model: ModelID, dimensions: Int, version: Int = 1) {
        self.model = model
        self.dimensions = dimensions
        self.version = version
    }

    var key: String { "\(model.rawValue)#\(dimensions)#\(version)" }
}
