/// Identifies something a Thing can do, such as "photos.albums". Custom Things save it,
/// so it is never renamed.
public struct FeatureID: RawRepresentable, Hashable, Codable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

/// One thing that a Thing can do, and the sources it can do it with. Sources differ: finding
/// files works in Google Drive too, while renaming them needs a folder on the iPhone.
public struct ThingFeature: Identifiable, Sendable {
    public enum Work: Hashable, Sendable {
        /// Looks something up when asked to.
        case search
        /// Shows what the Thing has already worked out.
        case suggestions(Set<SuggestionKind>)
        /// Shows only in the app itself, or adds to something that another Thing shows, such as
        /// the guests to an event.
        case companion
    }

    /// What a custom Thing has to know to use it.
    public enum Setting: Hashable, Sendable {
        /// What to look for. Without them, some features need a period.
        case words(isOptional: Bool)
        case period
        /// One of a few, or all of them.
        case choice(name: String, [Choice])
    }

    public struct Choice: Identifiable, Hashable, Sendable {
        /// Saved, so it is never renamed.
        public let id: String
        public let name: String

        public init(id: String, name: String) {
            self.id = id
            self.name = name
        }
    }

    public let id: FeatureID
    public let name: String
    /// The name of an SF Symbol, for wherever the feature has no design of its own.
    public let symbol: String
    public let sources: Set<SourceKind>
    public let work: Work
    /// How early its suggestions come among those of all Things. 1 is ordinary.
    public let importance: Double
    /// What the user keeps accepting or turning down, as in "suggestions for photo albums".
    public let subject: String?
    public let settings: [Setting]
    /// When an offer is shown with a linked group instead of on a line of its own.
    public enum Join: Sendable {
        /// Everything it is about is in the group.
        case all
        /// The first of its items is. The others only go with it.
        case first
    }

    /// Nil if its offers always stand alone.
    public let joinsLinks: Join?
    /// How a description of a new Thing asks for this in plain English, as a regular expression.
    let phrases: String?

    public init(
        id: FeatureID, name: String, symbol: String, sources: Set<SourceKind>, work: Work, importance: Double = 1, subject: String? = nil,
        settings: [Setting]? = nil, joinsLinks: Join? = nil, phrases: String? = nil
    ) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.sources = sources
        self.work = work
        self.importance = importance
        self.subject = subject
        self.settings = settings ?? (work == .search ? [.words(isOptional: false), .period] : [])
        self.joinsLinks = joinsLinks
        self.phrases = phrases
    }

    /// Whether a custom Thing can have it. A companion has nothing to show there.
    public var isPickable: Bool { work != .companion }

    public func needsWords(_ picked: CustomThing.Feature) -> Bool {
        settings.contains(.words(isOptional: false)) || (settings.contains(.words(isOptional: true)) && picked.days == nil)
    }

    public var kinds: Set<SuggestionKind> {
        if case .suggestions(let kinds) = work { kinds } else { [] }
    }
}
