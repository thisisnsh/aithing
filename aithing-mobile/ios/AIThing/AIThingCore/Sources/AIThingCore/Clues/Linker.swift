import Foundation

/// Two clues in either order.
public struct CluePair: Hashable, Codable, Sendable {
    public let first: Clue.ID
    public let second: Clue.ID

    public init(_ a: Clue.ID, _ b: Clue.ID) { (first, second) = a < b ? (a, b) : (b, a) }
}

/// What was decided about a pair that the facts leave open. The user's word is final.
public struct ClueChoice: Hashable, Codable, Sendable {
    public let belongsTogether: Bool
    public let isByUser: Bool

    public init(belongsTogether: Bool, isByUser: Bool) {
        self.belongsTogether = belongsTogether
        self.isByUser = isByUser
    }
}

/// Why two clues seem to be about the same thing.
public struct ClueLink: Hashable, Sendable {
    public enum Reason: Hashable, Sendable {
        case code(String), page, dates, place(String), nearby, away, person(String), organization(String), amount(Clue.Money), words([String])
        /// The user said so.
        case user

        /// How much it explains to someone who reads it. That two things are on the same day
        /// explains the least.
        public var tells: Int {
            switch self {
            case .user: 10
            case .code: 9
            case .page: 8
            case .place: 7
            case .person: 6
            case .words: 5
            case .organization: 4
            case .amount: 3
            case .nearby: 2
            case .away: 1
            case .dates: 0
            }
        }

        /// Only what both of them say.
        public var text: String {
            switch self {
            case .code(let code): "The same number, \(code)"
            case .page: "The same web page"
            case .dates: "The same days"
            case .place(let name): "Both are about \(name)"
            case .nearby: "Close to each other"
            case .away: "Away from home at the same time"
            case .person(let name): "Both are with \(name)"
            case .organization(let name): "Both are from \(name)"
            case .amount(let money): "The same amount, \(money.formatted)"
            case .words(let words): "Both mention \(words.formatted(.list(type: .and)))"
            case .user: "You put them together"
            }
        }
    }

    public let pair: CluePair
    /// The best one first.
    public let reasons: [Reason]
    public let score: Double
    public let isStrong: Bool
}

/// Clues that are about the same thing, such as a trip. Nothing here knows what a trip is.
public struct LinkedGroup: Identifiable, Hashable, Sendable {
    /// Something that may belong here.
    public struct Guess: Identifiable, Hashable, Sendable {
        public let clue: Clue
        public let link: ClueLink
        public var id: Clue.ID { clue.id }
    }

    /// Stays the same while the group grows.
    public let id: String
    /// In the order in which they happen.
    public let clues: [Clue]
    public let links: [ClueLink]
    public let guesses: [Guess]
    /// Whether the facts are enough. The others are shown only to those who ask for all.
    public let isSure: Bool
    /// From the model on this iPhone, checked against the clues.
    public var name: String?

    public var items: [ResourceReference] {
        var seen: Set<ResourceReference> = []
        return clues.flatMap(\.items).filter { seen.insert($0).inserted }
    }

    public var things: Set<ThingID> { Set(clues.map(\.thing)) }

    /// From the first day to the last. Ones that only repeat don't count.
    public var period: Clue.Period? {
        let periods = clues.filter { !$0.repeats }.compactMap(\.period)
        guard let start = periods.map(\.start).min(), let end = periods.map(\.end).max() else { return nil }
        return Clue.Period(start, end, isAllDay: periods.count > 1 || periods[0].isAllDay)
    }

    /// The best reason that a clue is in here.
    public func reason(for clue: Clue) -> ClueLink.Reason? {
        links.filter { $0.pair.first == clue.id || $0.pair.second == clue.id }.flatMap(\.reasons).max { $0.tells < $1.tells }
    }

    /// Every pair that has to come apart to take a clue out.
    public func pairs(with clue: Clue) -> [CluePair] { clues.filter { $0.id != clue.id }.map { CluePair($0.id, clue.id) } }

    /// Without a model: the place they share, or the best title. One that the user wrote, such
    /// as that of an event, goes before the subject of an email.
    public var plainName: String {
        var places: [String: Int] = [:]
        for case .place(let name) in links.flatMap(\.reasons) { places[name, default: 0] += 1 }
        if let place = places.max(by: { ($0.value, $1.key) < ($1.value, $0.key) })?.key { return place }
        let whole = period.map { max($0.last.timeIntervalSince($0.start), 3_600) } ?? 3_600
        func weight(_ clue: Clue) -> Double {
            let links = links.filter { $0.pair.first == clue.id || $0.pair.second == clue.id }.reduce(0) { $0 + $1.score }
            // The trip says more than the taxi to the airport: it lasts as long as all of it, and
            // the others mention it.
            let lasts = clue.period.map { 0.5 + 2 * min(1, $0.last.timeIntervalSince($0.start) / whole) } ?? 0
            let title = Set(Linker.tokens(clue.title))
            let mentions = clues.count { other in
                other.id != clue.id && !title.isDisjoint(with: ([other.title, other.place?.name ?? ""] + other.words).flatMap(Linker.tokens))
            }
            return links / Double(max(1, clues.count - 1)) + lasts + Double(mentions)
        }
        // "42 photos" and "Boarding pass" say nothing about which one it is.
        let telling = clues.filter { !Linker.tokens($0.title).isEmpty }
        return (telling.isEmpty ? clues : telling)
            .max { ($0.confidence.rawValue, weight($0), $1.id) < ($1.confidence.rawValue, weight($1), $0.id) }?.title ?? ""
    }

    public func title(now: Date = .now, calendar: Calendar = .current) -> String {
        let name = name ?? plainName
        guard let period else { return name }
        return "\(name), \(period.days(now: now, calendar: calendar))"
    }

    /// Something from more than one Thing that is ahead, going on or fresh. The rest is still
    /// in the list of all links.
    public func isWorthShowing(now: Date = .now) -> Bool {
        guard isSure, things.count > 1 else { return false }
        if let period { return period.end > now.addingTimeInterval(-21 * 86_400) }
        if let due = clues.compactMap(\.due).max() { return due > now }
        return (clues.map { $0.made ?? $0.found }.max() ?? .distantPast) > now.addingTimeInterval(-14 * 86_400)
    }
}

extension Clue.Period {
    /// "March 3", "March 3 to 7" or "March 30 to April 2".
    public func days(now: Date = .now, calendar: Calendar = .current) -> String {
        // The year matters only where the month alone could mean another one.
        let isNear = [start, last].allSatisfy { abs($0.timeIntervalSince(now)) < 300 * 86_400 }
        func day(_ date: Date) -> String {
            var style = Date.FormatStyle.dateTime.month(.wide).day()
            if !isNear { style = style.year() }
            style.timeZone = calendar.timeZone
            return date.formatted(style)
        }
        if calendar.isDate(start, inSameDayAs: last) { return day(start) }
        if isNear, calendar.isDate(start, equalTo: last, toGranularity: .month) { return "\(day(start)) to \(calendar.component(.day, from: last))" }
        return "\(day(start)) to \(day(last))"
    }
}

/// Finds clues that are about the same thing by what they have in common. Ordinary computation,
/// with no language model and no list of what there is to find.
///
/// A match counts less the more often it comes up. What turns up week after week, such as the
/// office or a colleague, says nothing. A booking number is enough alone, and a day never is.
public struct Linker: Sendable {
    static let strong = 0.6, possible = 0.4
    /// More than this isn't one thing anymore.
    static let mostClues = 40
    private static let day = 86_400.0

    public let clues: [Clue]
    private let byID: [Clue.ID: Int]
    private let choices: [CluePair: ClueChoice]
    private let facts: [Facts]
    private let rarity: [String: Double]
    private let calendar: Calendar

    /// What is compared, in one spelling.
    private struct Facts: Sendable {
        var words: Set<String>
        var places: Set<String>
        var emails: Set<String>
        var organization: String?
        var cell: Cell?
    }

    private struct Cell: Hashable, Sendable {
        let x, y: Int
        var key: String { "cell|\(x)|\(y)" }
        var near: [Cell] { (-1...1).flatMap { dx in (-1...1).map { Cell(x: x + dx, y: y + $0) } } }
    }

    public init(_ clues: [Clue], choices: [CluePair: ClueChoice] = [:], calendar: Calendar = .current) {
        self.clues = clues
        self.choices = choices
        self.calendar = calendar
        byID = Dictionary(clues.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        facts = clues.map(Self.facts)

        // In how many different weeks something comes up. Ten clues about one trip are still rare.
        var weeks: [String: Set<Int>] = [:], undated: [String: Int] = [:]
        for (clue, facts) in zip(clues, facts) {
            let week = (clue.period?.start ?? clue.due ?? clue.made).map { Int($0.timeIntervalSince1970 / (7 * Self.day)) }
            for key in Self.keys(clue, facts) {
                if let week { weeks[key, default: []].insert(week) } else { undated[key, default: 0] += 1 }
            }
        }
        rarity = Set(weeks.keys).union(undated.keys).reduce(into: [:]) { result, key in
            let spread = (weeks[key]?.count ?? 0) + max(0, (undated[key] ?? 0) - 3)
            result[key] = spread <= 3 ? 1 : max(0, 1 - Double(spread - 3) * 0.2)
        }
    }

    private static func facts(_ clue: Clue) -> Facts {
        let places = Set(tokens(clue.place?.name ?? ""))
        var cell: Cell?
        if let latitude = clue.place?.latitude, let longitude = clue.place?.longitude {
            cell = Cell(x: Int((latitude * 4).rounded(.down)), y: Int((longitude * 4).rounded(.down)))
        }
        let organization = clue.organization.map { tokens($0).joined(separator: " ") }.flatMap { $0.isEmpty ? nil : $0 }
        return Facts(
            words: Set(tokens(clue.title) + clue.words.flatMap(tokens)), places: places,
            emails: Set(clue.people.compactMap { $0.email.map(Person.key) }.filter { !$0.isEmpty }), organization: organization, cell: cell)
    }

    /// Everything about a clue that could be the same in another one.
    private static func keys(_ clue: Clue, _ facts: Facts) -> Set<String> {
        var keys = Set(facts.words.union(facts.places).map { "word|\($0)" })
        keys.formUnion(facts.emails.map { "email|\($0)" })
        keys.formUnion(clue.codes.map { "code|\($0.uppercased())" })
        keys.formUnion(clue.links.map { "link|\($0)" })
        if let organization = facts.organization { keys.insert("organization|\(organization)") }
        if let cell = facts.cell { keys.insert(cell.key) }
        return keys
    }

    static func tokens(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 3 && $0.contains(where: \.isLetter) && !vague.contains($0) }
    }

    // MARK: Comparing

    /// Every pair that has something in common worth a look, best first.
    public func links() -> [ClueLink] {
        var together: [String: [Int]] = [:]
        for (index, clue) in clues.enumerated() {
            for key in Self.keys(clue, facts[index]) where rarity[key] ?? 0 > 0 && !key.hasPrefix("cell|") { together[key, default: []].append(index) }
            if let cell = facts[index].cell { for cell in cell.near { together[cell.key, default: []].append(index) } }
            if let period = clue.period, !clue.repeats {
                // A day on either side, because trips start with a flight and end with one.
                let from = Int((period.start.timeIntervalSince1970 / Self.day).rounded(.down)) - 1
                let to = min(Int((period.end.timeIntervalSince1970 / Self.day).rounded(.down)) + 1, from + 24)
                for day in from...max(from, to) { together["day|\(day)", default: []].append(index) }
            }
        }
        var pairs: Set<CluePair> = Set(choices.filter { $0.value.belongsTogether }.keys)
        for members in together.values where members.count > 1 && members.count <= 80 {
            for (offset, a) in members.enumerated() {
                for b in members[(offset + 1)...] where a != b { pairs.insert(CluePair(clues[a].id, clues[b].id)) }
            }
        }
        return pairs.compactMap(link).sorted { ($1.score, $0.pair.first, $0.pair.second) < ($0.score, $1.pair.first, $1.pair.second) }
    }

    /// Nil if they have too little in common, or the user said they don't belong together.
    func link(_ pair: CluePair) -> ClueLink? {
        guard let i = byID[pair.first], let j = byID[pair.second], i != j else { return nil }
        let choice = choices[pair]
        if choice?.isByUser == true {
            return choice!.belongsTogether ? ClueLink(pair: pair, reasons: [.user], score: 2, isStrong: true) : nil
        }
        let a = clues[i], b = clues[j], x = facts[i], y = facts[j]
        // The same item twice is no news.
        guard Set(a.items).isDisjoint(with: b.items) else { return nil }
        var found: [(reason: ClueLink.Reason, score: Double)] = []
        func add(_ reason: ClueLink.Reason, _ score: Double) { if score >= 0.1 { found.append((reason, score)) } }

        var isExact = false
        if let code = Set(a.codes.map { $0.uppercased() }).intersection(b.codes.map { $0.uppercased() }).sorted().first(where: { rarity["code|\($0)"] ?? 0 > 0 }) {
            add(.code(code), 1)
            isExact = true
        }
        if let best = Set(a.links).intersection(b.links).map({ rarity["link|\($0)"] ?? 0 }).max() { add(.page, 0.5 * best) }

        let gap = gap(a, b)
        if let gap, !a.repeats, !b.repeats {
            let longest = [a, b].compactMap { $0.period.map { $0.end.timeIntervalSince($0.start) } }.max() ?? 0
            if gap <= 0 { add(.dates, longest > 21 * Self.day ? 0.15 : 0.35) } else if gap <= Self.day { add(.dates, 0.2) }
            if gap <= Self.day, a.isAway, b.isAway { add(.away, 0.3) }
        } else if let first = a.due, let second = b.due, calendar.isDate(first, inSameDayAs: second) { add(.dates, 0.3) }

        // A place can be in the title of one and in the address of the other.
        let places = x.places.intersection(y.places.union(y.words)).union(y.places.intersection(x.words))
        let place = places.map { ($0, rarity["word|\($0)"] ?? 0) }.max { ($0.1, $1.0) < ($1.1, $0.0) }
        if let place, place.1 > 0 { add(.place(spelled(place.0, a, b)), 0.4 * place.1) } else if let p = x.cell, let q = y.cell, p.near.contains(q),
            let c = a.place, let d = b.place, Organizer.kilometers((c.latitude!, c.longitude!), (d.latitude!, d.longitude!)) <= 30 {
            add((c.name ?? d.name).map { .place($0) } ?? .nearby, 0.4 * min(rarity[p.key] ?? 0, rarity[q.key] ?? 0))
        }

        if let email = x.emails.intersection(y.emails).max(by: { rarity["email|\($0)"] ?? 0 < rarity["email|\($1)"] ?? 0 }) {
            let name = (a.people + b.people).first { $0.email.map(Person.key) == email && !$0.name.isEmpty }?.name ?? email
            add(.person(name), 0.35 * (rarity["email|\(email)"] ?? 0))
        }
        if let organization = x.organization, organization == y.organization,
           // A place that was taken for a company is still only one thing in common.
           !Set(organization.split(separator: " ").map(String.init)).isSubset(of: places) {
            add(.organization(a.organization ?? ""), 0.3 * (rarity["organization|\(organization)"] ?? 0))
        }
        if let amount = a.amount, amount == b.amount { add(.amount(amount), 0.3) }
        // Two orders from one shop, or two bills from one company.
        let isAnother = !isExact && x.organization != nil && x.organization == y.organization && !a.codes.isEmpty && !b.codes.isEmpty

        // Words that already counted as something else don't count twice.
        let used = places.union(Set((x.organization ?? "").split(separator: " ").map(String.init)).intersection((y.organization ?? "").split(separator: " ").map(String.init)))
        let words = x.words.intersection(y.words).subtracting(used).map { ($0, rarity["word|\($0)"] ?? 0) }.filter { $0.1 > 0 }.sorted { ($1.1, $0.0) < ($0.1, $1.0) }
        let weight = words.reduce(0) { $0 + $1.1 }
        add(.words(words.prefix(3).map { spelled($0.0, a, b) }), weight <= 1 ? 0.25 * weight : min(0.5, 0.25 + 0.15 * (weight - 1)))

        var score = found.reduce(0) { $0 + $1.score }
        // The same place months apart is another visit.
        if !isExact, let gap, gap > 3 * Self.day { score -= gap > 14 * Self.day ? 0.4 : 0.2 }
        if isAnother { score -= 0.4 }
        let kinds = Set(found.map { kind($0.reason) })
        let isStrong = isExact || score >= Self.strong - 0.001 && kinds.count > 1
        let isSettled = choice?.belongsTogether
        guard isStrong || score >= Self.possible - 0.001 else { return nil }
        return ClueLink(
            pair: pair, reasons: found.sorted { $0.score > $1.score }.map(\.reason), score: score,
            // The model decides only what the facts leave open, and only if two of them agree.
            isStrong: isStrong || isSettled == true && kinds.count > 1)
    }

    private func kind(_ reason: ClueLink.Reason) -> Int {
        switch reason {
        case .code: 0
        case .page: 1
        case .dates: 2
        case .place, .nearby: 3
        case .away: 4
        case .person: 5
        case .organization: 6
        case .amount: 7
        case .words: 8
        case .user: 9
        }
    }

    /// Time between them, 0 or less if they overlap. Nil if one of them has none.
    private func gap(_ a: Clue, _ b: Clue) -> TimeInterval? {
        guard let p = a.period, let q = b.period else { return nil }
        func end(_ period: Clue.Period) -> Date { period.isAllDay ? calendar.startOfDay(for: period.last).addingTimeInterval(Self.day - 1) : period.end }
        return max(p.start, q.start).timeIntervalSince(min(end(p), end(q)))
    }

    /// A word as one of the clues writes it.
    private func spelled(_ token: String, _ clues: Clue...) -> String {
        for text in clues.flatMap({ [$0.place?.name ?? "", $0.title] + $0.words }) {
            for word in text.components(separatedBy: CharacterSet.alphanumerics.inverted) where Self.tokens(word) == [token] {
                return word == word.uppercased() || word == word.lowercased() ? word.capitalized : word
            }
        }
        return token.capitalized
    }

    // MARK: Groups

    /// `known` holds the group that a clue was in before.
    public func groups(known: [Clue.ID: String] = [:]) -> [LinkedGroup] {
        let links = links()
        var cluster = Array(clues.indices), members = clues.indices.map { [$0] }
        let apart = Set(choices.filter { !$0.value.belongsTogether && $0.value.isByUser }.keys)
        for link in links where link.isStrong {
            let a = cluster[byID[link.pair.first]!], b = cluster[byID[link.pair.second]!]
            guard a != b, members[a].count + members[b].count <= Self.mostClues else { continue }
            let isSaid = link.reasons.contains { reason in if case .code = reason { true } else { reason == .user } }
            guard isSaid || fits(members[a], members[b]),
                  !members[a].contains(where: { m in members[b].contains { apart.contains(CluePair(clues[m].id, clues[$0].id)) } }) else { continue }
            for index in members[b] { cluster[index] = a }
            members[a] += members[b]
            members[b] = []
        }

        var used: Set<String> = []
        func id(_ indices: [Int]) -> String {
            var counts: [String: Int] = [:]
            for index in indices { if let old = known[clues[index].id], !used.contains(old) { counts[old, default: 0] += 1 } }
            let id = counts.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
                ?? indices.map { clues[$0] }.min { ($0.found, $0.id) < ($1.found, $1.id) }!.id
            used.insert(id)
            return id
        }
        func make(_ indices: [Int], isSure: Bool) -> LinkedGroup {
            let ids = Set(indices.map { clues[$0].id })
            var guesses: [Clue.ID: LinkedGroup.Guess] = [:]
            // Listed best first, so the first link to a clue is its best one.
            for link in links where ids.contains(link.pair.first) != ids.contains(link.pair.second) {
                let other = ids.contains(link.pair.first) ? link.pair.second : link.pair.first
                if guesses[other] == nil, !ids.contains(where: { apart.contains(CluePair($0, other)) }) { guesses[other] = .init(clue: clues[byID[other]!], link: link) }
            }
            func when(_ clue: Clue) -> Date { clue.period?.start ?? clue.due ?? clue.made ?? .distantFuture }
            return LinkedGroup(
                id: id(indices), clues: indices.map { clues[$0] }.sorted { (when($0), $0.id) < (when($1), $1.id) },
                links: links.filter { ids.contains($0.pair.first) && ids.contains($0.pair.second) },
                guesses: guesses.values.sorted { ($1.link.score, $0.id) < ($0.link.score, $1.id) }.prefix(5).map(\.self), isSure: isSure)
        }

        var result = members.filter { $0.count > 1 }.sorted { ($1.count, $0[0]) < ($0.count, $1[0]) }.map { make($0, isSure: true) }
        // What is left may still belong together, for those who want to see everything.
        var taken = Set(result.flatMap(\.clues).map(\.id))
        for link in links where !link.isStrong && !taken.contains(link.pair.first) && !taken.contains(link.pair.second) {
            taken.formUnion([link.pair.first, link.pair.second])
            result.append(make([byID[link.pair.first]!, byID[link.pair.second]!], isSure: false))
        }
        return result
    }

    /// Keeps one thing from growing into the next: a chain of small overlaps can span a year.
    private func fits(_ a: [Int], _ b: [Int]) -> Bool {
        func span(_ indices: [Int]) -> (Date, Date)? {
            let periods = indices.map { clues[$0] }.filter { !$0.repeats }.compactMap(\.period)
            guard let start = periods.map(\.start).min(), let end = periods.map(\.end).max() else { return nil }
            return (start, end)
        }
        guard let p = span(a), let q = span(b) else { return true }
        let longest = max(p.1.timeIntervalSince(p.0), q.1.timeIntervalSince(q.0))
        return max(p.1, q.1).timeIntervalSince(min(p.0, q.0)) <= max(31 * Self.day, longest + 4 * Self.day)
    }

    /// Words that say what sort of thing something is, and not which one.
    private static let vague: Set<String> = [
        "the", "and", "for", "from", "with", "your", "you", "our", "this", "that", "are", "was", "has", "have", "will", "new", "all", "not", "its",
        "flight", "flights", "booking", "bookings", "booked", "confirmation", "confirmed", "confirm", "reservation", "reservations", "itinerary", "trip", "trips",
        "travel", "hotel", "hotels", "check", "checkin", "checkout", "boarding", "pass", "ticket", "tickets", "order", "orders", "invoice", "invoices", "receipt",
        "receipts", "payment", "payments", "bill", "bills", "due", "paid", "total", "amount", "statement", "subscription", "renewal", "meeting", "meetings", "call",
        "calls", "event", "events", "appointment", "appointments", "reminder", "reminders", "weekly", "daily", "monthly", "team", "sync", "standup", "lunch",
        "dinner", "breakfast", "coffee", "party", "birthday", "photo", "photos", "picture", "pictures", "video", "videos", "image", "img", "screenshot",
        "screenshots", "scan", "scanned", "document", "documents", "file", "files", "pdf", "doc", "docx", "txt", "jpg", "png", "note", "notes", "list", "copy",
        "final", "draft", "version", "untitled", "download", "export", "page", "info", "information", "details", "update", "updated", "welcome", "thank", "thanks",
        "please", "today", "tomorrow", "yesterday", "week", "weekend", "month", "year", "day", "days", "time", "date", "morning", "afternoon", "evening", "night",
        "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday", "mon", "tue", "wed", "thu", "fri", "sat", "sun", "january", "february",
        "march", "april", "may", "june", "july", "august", "september", "october", "november", "december", "jan", "feb", "mar", "apr", "jun", "jul", "aug", "sep",
        "sept", "oct", "nov", "dec", "online", "zoom", "teams", "meet", "google", "gmail", "microsoft", "http", "https", "www", "com", "org", "net", "street",
        "road", "avenue", "room", "floor", "building", "center", "centre", "airport", "station", "number", "code", "customer", "service", "support", "account", "email", "mail",
        "message", "reply", "company", "inc", "ltd", "gmbh", "llc", "north", "south", "east", "west", "united", "states", "kingdom", "usa",
    ]
}
