import Foundation

/// What a clue is about, such as an event or a booking. Open, so a new Thing can bring its
/// own. Saved, so it is never renamed.
public struct ClueKind: RawRepresentable, Hashable, Codable, Sendable {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
}

/// Something the user still has to do about it. Open for the same reason.
public struct ClueNeed: RawRepresentable, Hashable, Codable, Sendable {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }

    public static let pay = ClueNeed(rawValue: "pay")
    public static let renew = ClueNeed(rawValue: "renew")
    public static let sendBack = ClueNeed(rawValue: "sendBack")
    public static let answer = ClueNeed(rawValue: "answer")
}

/// A small fact that a Thing noticed in one of its items, in a form that every other Thing
/// understands. Things never look into each other. They leave clues, and the `Linker` compares
/// them. Only what the item says is filled in, and everything else stays empty.
public struct Clue: Identifiable, Hashable, Codable, Sendable {
    /// When something takes place. Not when a file was saved or a message arrived.
    public struct Period: Hashable, Codable, Sendable {
        public let start: Date
        public let end: Date
        public let isAllDay: Bool

        public init(_ start: Date, _ end: Date? = nil, isAllDay: Bool = false) {
            self.start = start
            self.end = max(start, end ?? start)
            self.isAllDay = isAllDay
        }

        /// A moment on the last day. Something that goes on all day ends at the midnight after it,
        /// or a second before.
        public var last: Date { isAllDay && end > start ? max(start, end.addingTimeInterval(-1)) : end }
    }

    public struct Place: Hashable, Codable, Sendable {
        public var name: String?
        public var latitude: Double?
        public var longitude: Double?

        public init(name: String? = nil, latitude: Double? = nil, longitude: Double? = nil) {
            self.name = name
            self.latitude = latitude
            self.longitude = longitude
        }
    }

    public struct Party: Hashable, Codable, Sendable {
        public let name: String
        /// The only thing that says two entries are the same person.
        public let email: String?

        public init(name: String, email: String? = nil) {
            self.name = name
            self.email = email
        }
    }

    public struct Money: Hashable, Codable, Sendable {
        public let value: Decimal
        /// ISO code, such as "EUR".
        public let currency: String

        public init(_ value: Decimal, _ currency: String) {
            self.value = value
            self.currency = currency
        }

        public var formatted: String { value.formatted(.currency(code: currency)) }
    }

    /// The same clue has the same ID every time it's found.
    public let id: String
    public let thing: ThingID
    public let kind: ClueKind
    public var title: String
    /// The originals. Several for photos of one outing.
    public var items: [ResourceReference]

    // When
    public var period: Period?
    public var due: Date?
    /// When the item itself was made or received.
    public var made: Date?
    /// One of a series, such as a weekly meeting. Its time says little.
    public var repeats = false

    // Where
    public var place: Place?
    /// Far from where the user usually is, or about traveling there.
    public var isAway = false

    // Who
    public var people: [Party] = []
    /// A company, shop or airline.
    public var organization: String?

    // Which
    /// Booking, order and invoice numbers.
    public var codes: [String] = []
    public var links: [String] = []

    // How much
    public var amount: Money?

    // What
    /// Names and other words that stand out.
    public var words: [String] = []
    public var needs: ClueNeed?

    /// How sure the Thing is that it read this right.
    public var confidence = Confidence.likely
    /// When it was first noticed. Kept when it's found again.
    public var found: Date
    /// When it has to go, unless the item is read again. For Google.
    public var expires: Date?
    /// Whatever only its own kind needs. Nothing here is compared.
    public var more: [String: String] = [:]

    public init(id: String, thing: ThingID, kind: ClueKind, title: String, items: [ResourceReference], found: Date = .now) {
        self.id = id
        self.thing = thing
        self.kind = kind
        self.title = title
        self.items = items
        self.found = found
    }

    /// One from an older version may lack fields, and one from a newer version may have more.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func optional<T: Decodable>(_ key: CodingKeys) -> T? { (try? values.decodeIfPresent(T.self, forKey: key)) ?? nil }
        id = try values.decode(String.self, forKey: .id)
        thing = try values.decode(ThingID.self, forKey: .thing)
        kind = try values.decode(ClueKind.self, forKey: .kind)
        title = try values.decode(String.self, forKey: .title)
        items = try values.decode([ResourceReference].self, forKey: .items)
        period = optional(.period)
        due = optional(.due)
        made = optional(.made)
        repeats = optional(.repeats) ?? false
        place = optional(.place)
        isAway = optional(.isAway) ?? false
        people = optional(.people) ?? []
        organization = optional(.organization)
        codes = optional(.codes) ?? []
        links = optional(.links) ?? []
        amount = optional(.amount)
        words = optional(.words) ?? []
        needs = optional(.needs)
        confidence = optional(.confidence) ?? .possible
        found = optional(.found) ?? .now
        expires = optional(.expires)
        more = optional(.more) ?? [:]
    }

    /// How far back Things look for clues.
    static let daysBack = 90.0
}

extension Clue {
    /// Fills in what a text says, without replacing what the Thing already knows better.
    public mutating func add(_ details: ClueDetails) {
        period = period ?? details.period
        due = due ?? details.due
        needs = needs ?? details.needs
        amount = amount ?? details.amount
        organization = organization ?? details.organizations.first
        if place?.name == nil, let name = details.places.first {
            var known = place ?? Place()
            known.name = name
            place = known
        }
        isAway = isAway || details.isTravel
        codes = Array(Set(codes + details.codes)).sorted()
        links = Array(Set(links + details.links)).sorted()
        words = Array(Set(words + details.names)).sorted()
        if let every = details.every, needs == .renew || kind == .receipt { more["every"] = more["every"] ?? every }
    }
}
