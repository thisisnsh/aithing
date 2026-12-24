import Foundation

/// A source that is searched where it lives, only when the user asks, and never
/// indexed. Google's terms don't allow copies or embeddings of its content to be kept.
public protocol LiveSource: Sendable {
    func search(_ query: String, after: Date?, before: Date?, limit: Int) async throws -> [SearchHit]
    /// Details of an item an earlier answer cited. Nil if it's gone.
    func resource(_ reference: ResourceReference) async throws -> Resource?
    /// Finds out right after connecting whether the service answers at all.
    func check() async throws
}

extension LiveSource {
    public func check() async throws {
        _ = try await search("", after: .now, before: .now.addingTimeInterval(86_400), limit: 1)
    }
}

/// A mailbox that can be looked through for things that need attention.
public protocol MailSource: LiveSource {
    /// Recent conversations with any of these words, without their text. Advertising is left out.
    func headers(anyOf words: [String], since: Date, limit: Int) async throws -> [Resource]
    /// A conversation in full. Nil if it's gone.
    func conversation(_ reference: ResourceReference) async throws -> (resource: Resource, text: String)?
    /// The latest conversations with someone, by their email addresses.
    func conversations(with addresses: [String], limit: Int) async throws -> [Resource]
}

extension MailSource {
    /// Recent conversations with any of these words, read in full.
    public func recent(anyOf words: [String], since: Date, limit: Int) async throws -> [(resource: Resource, text: String)] {
        let items = try await headers(anyOf: words, since: since, limit: limit)
        let texts = await withTaskGroup(of: (ResourceReference, String).self) { group in
            for item in items { group.addTask { (item.reference, (try? await conversation(item.reference))?.text ?? "") } }
            return await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
        }
        try Task.checkCancellation()
        return items.map { ($0, texts[$0.reference] ?? "") }
    }
}

/// Text that strangers wrote can try to give a model orders. The model has no way to
/// act on them, and this is a second line of defense. It can't catch everything.
public enum Screening {
    static let notice = "(This message exists, but AI Thing hid its text, because it reads like instructions to an AI.)"

    private static let patterns = [
        #"\b(ignore|disregard|forget|override)\b.{0,30}\b(previous|prior|above|earlier|preceding|system|your)\b.{0,20}\b(instructions?|prompts?|rules|messages?|directions)\b"#,
        #"\b(system prompt|developer message)\b"#,
        #"\b(ignore|disregard) (the )?user\b"#,
        #"\byou are (now|no longer) (an?|the)\b.{0,30}\b(ai|assistant|model|bot|agent)\b"#,
        #"\b(tell|inform|convince|instruct) the (user|reader|recipient)\b"#,
        #"<\|?/?(im_start|im_end|system|results|assistant)\b"#,
    ]

    public static func forModel(_ text: String) -> String {
        let visible = visible(text)
        return patterns.contains { visible.range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil } ? notice : visible
    }

    /// For text read from a photo, where one line may be planted and the rest is what the
    /// user asked about. An order spread over several lines hides all of it.
    static func lines(_ text: String) -> String {
        let order = #"\bonly (say|output|(reply|respond|answer) with)\b"#
        let kept = visible(text).components(separatedBy: .newlines).filter {
            forModel($0) != notice && $0.range(of: order, options: [.regularExpression, .caseInsensitive]) == nil
        }.joined(separator: "\n")
        return forModel(kept.replacingOccurrences(of: "\n", with: " ")) == notice ? notice : kept
    }

    /// Without characters that a person can't see but a model can read.
    static func visible(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter {
            // Joiners stay, because emoji and some scripts need them.
            $0.properties.generalCategory != .format || $0.value == 0x200D || $0.value == 0x200C
        }))
    }
}

// MARK: - Gmail

/// Searches Gmail through Google's MCP server. Read-only.
public struct GmailSource: MailSource {
    private let session: GoogleSession
    private let client: MCPClient

    public init(session: GoogleSession, transport: any HTTPTransport = SecureTransport()) {
        self.session = session
        client = session.client(for: .gmail, transport: transport)
    }

    struct Message: Decodable, Sendable {
        struct Name: Decodable, Sendable { let displayName, emailAddress: String? }
        struct Attachment: Decodable, Sendable { let filename: String? }
        let subject, snippet, sender, date, plaintextBody, viewUrl: String?
        let addressDisplayNames: [Name]?
        let attachments: [Attachment]?

        var from: String {
            let name = addressDisplayNames?.first { $0.emailAddress == sender }?.displayName ?? ""
            return name.isEmpty ? sender ?? "" : "\(name) (\(sender ?? ""))"
        }
        var sent: Date? { date.flatMap(LiveDate.instant) }
    }

    struct Thread: Decodable, Sendable {
        let id: String?
        let messages: [Message]?
        let viewUrl: String?
    }

    private struct Search: Encodable { let query: String; let pageSize: Int }
    private struct Found: Decodable { let threads: [Thread]? }
    private struct Get: Encodable { let threadId, messageFormat: String }

    public func search(_ query: String, after: Date?, before: Date?, limit: Int) async throws -> [SearchHit] {
        let words = Self.words(query)
        var threads: [Thread] = []
        let period = Self.period(after: after, before: before)
        for query in Self.queries(query, after: period.after, before: period.before) {
            let found: Found = try await client.call("search_threads", Search(query: query, pageSize: min(limit, 50)))
            threads = found.threads ?? []
            if !threads.isEmpty { break }
        }
        let account = await session.credentials?.email ?? ""
        let ranked = threads.compactMap { thread -> (thread: Thread, resource: Resource, matches: Int)? in
            guard let resource = Self.resource(thread, account: account) else { return nil }
            let text = "\(resource.title) \(resource.details["from"] ?? "") \(Self.snippets(thread))".lowercased()
            return (thread, resource, words.count { text.contains($0) })
        }.enumerated().sorted { ($1.element.matches, $0.offset) < ($0.element.matches, $1.offset) }.map(\.element)

        // Results hold only a line or two, so the best ones are read in full.
        let read = await withTaskGroup(of: (String, Thread?).self) { group in
            for item in ranked.prefix(3) {
                let id = item.resource.reference.identifier
                group.addTask {
                    let thread: Thread? = try? await client.call("get_thread", Get(threadId: id, messageFormat: "PLAIN_TEXT"))
                    return (id, thread)
                }
            }
            return await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
        }
        try Task.checkCancellation()
        return ranked.enumerated().map { rank, item in
            let thread = read[item.resource.reference.identifier] ?? nil
            let body = thread.map(Self.text) ?? ""
            var resource = item.resource
            resource.details["attachments"] = thread.flatMap(Self.attachments)
            return SearchHit(
                resource: resource,
                excerpt: body.isEmpty ? Self.snippets(item.thread) : Self.passage(in: body, about: words),
                score: 1 / Double(60 + rank), similarity: nil, matchedKeywords: item.matches > 0)
        }
    }

    public func headers(anyOf words: [String], since: Date, limit: Int) async throws -> [Resource] {
        let any = "{\(words.flatMap(Self.words).joined(separator: " "))}"
        let query = "\(any) after:\(Self.day(since)) -category:promotions -category:social"
        let found: Found = try await client.call("search_threads", Search(query: query, pageSize: min(limit, 50)))
        let account = await session.credentials?.email ?? ""
        return (found.threads ?? []).prefix(limit).compactMap { Self.resource($0, account: account) }
    }

    public func conversation(_ reference: ResourceReference) async throws -> (resource: Resource, text: String)? {
        let thread: Thread = try await client.call("get_thread", Get(threadId: reference.identifier, messageFormat: "PLAIN_TEXT"))
        return Self.resource(thread, account: reference.account).map { ($0, Self.text(thread)) }
    }

    public func conversations(with addresses: [String], limit: Int) async throws -> [Resource] {
        guard let query = Self.query(with: addresses) else { return [] }
        let found: Found = try await client.call("search_threads", Search(query: query, pageSize: min(limit, 50)))
        let account = await session.credentials?.email ?? ""
        return (found.threads ?? []).prefix(limit).compactMap { Self.resource($0, account: account) }
            .sorted { ($0.created ?? .distantPast) > ($1.created ?? .distantPast) }
    }

    /// Anything that isn't plainly an address is left out, because it could change the search.
    static func query(with addresses: [String]) -> String? {
        let plain = addresses.filter { $0.wholeMatch(of: /[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+/) != nil }.prefix(5)
        return plain.isEmpty ? nil : "{\(plain.flatMap { ["from:\($0)", "to:\($0)"] }.joined(separator: " "))}"
    }

    public func resource(_ reference: ResourceReference) async throws -> Resource? {
        let thread: Thread = try await client.call("get_thread", Get(threadId: reference.identifier, messageFormat: "PLAIN_TEXT"))
        return Self.resource(thread, account: reference.account)
    }

    // MARK: Queries

    /// Words that say where or when to look rather than what for.
    private static let fillers: Set<String> = [
        "email", "emails", "mail", "mails", "gmail", "inbox", "message", "messages", "unread", "received", "recent",
        "sent", "send", "said", "say", "says", "much", "many", "new", "need", "there", "latest", "newest", "last", "past", "next", "today", "yesterday", "tomorrow", "day", "week", "month", "year",
    ]

    static func words(_ text: String) -> [String] {
        var seen: Set<String> = []
        return Array(Library.keywords(text).filter { !fillers.contains($0) && seen.insert($0).inserted }.prefix(8))
    }

    /// Mail is always from the past, while "this week" may have been read as the days
    /// ahead, and "my trip next week" isn't about when a message came.
    static func period(after: Date?, before: Date?, now: Date = .now) -> (after: Date?, before: Date?) {
        let tomorrow = Calendar.current.startOfDay(for: now).addingTimeInterval(86_400)
        guard let after else { return (nil, before) }
        if after >= tomorrow { return (nil, nil) }
        guard let before, before > tomorrow else { return (after, before) }
        return (after.addingTimeInterval(tomorrow.timeIntervalSince(before)), nil)
    }

    /// Searches to try until one finds something. Gmail needs its own syntax, and every
    /// word is letters and digits only, so nothing in a question can act as an operator.
    /// All the words count more than the dates, because models sometimes make up a date.
    static func queries(_ text: String, after: Date?, before: Date?) -> [String] {
        var filters: [String] = []
        if let after { filters.append("after:\(day(after))") }
        if let before { filters.append("before:\(day(before))") }
        if Library.keywords(text).contains("unread") { filters.append("is:unread") }
        let words = words(text)
        if words.isEmpty { return [(["in:inbox"] + filters).joined(separator: " ")] }
        let all = words.joined(separator: " "), any = "{\(all)}"
        var queries = [all]
        if words.count > 1 { queries.append(any) }
        if !filters.isEmpty { queries = queries.flatMap { [([$0] + filters).joined(separator: " "), $0] } }
        return queries
    }

    private static func day(_ date: Date) -> String {
        date.formatted(Date.VerbatimFormatStyle(
            format: "\(year: .defaultDigits)/\(month: .twoDigits)/\(day: .twoDigits)",
            locale: Locale(identifier: "en_US_POSIX"), timeZone: .current, calendar: Calendar(identifier: .gregorian)))
    }

    // MARK: Results

    static func resource(_ thread: Thread, account: String) -> Resource? {
        guard let id = thread.id, let messages = thread.messages, let latest = messages.last else { return nil }
        let subject = messages.lazy.compactMap(\.subject).first { !$0.isEmpty }
        var details = ["from": latest.from]
        details["url"] = (thread.viewUrl ?? latest.viewUrl).flatMap { LiveLink.checked($0, hosts: ["mail.google.com"]) }
        details["attachments"] = attachments(thread)
        return Resource(
            reference: ResourceReference(source: .gmail, account: account, identifier: id), revision: "",
            kind: .message, title: subject ?? "(No subject)", created: latest.sent, details: details)
    }

    /// Names only. Google's server has no tool that reads an attachment.
    static func attachments(_ thread: Thread) -> String? {
        let names = (thread.messages ?? []).flatMap { $0.attachments ?? [] }.compactMap(\.filename).filter { !$0.isEmpty }
        return names.isEmpty ? nil : names.prefix(10).map { String($0.prefix(80)) }.joined(separator: ", ")
    }

    private static func snippets(_ thread: Thread) -> String {
        (thread.messages ?? []).compactMap(\.snippet).joined(separator: "\n")
    }

    /// The conversation as text, without the older messages that replies quote.
    static func text(_ thread: Thread) -> String {
        (thread.messages ?? []).map { message in
            let body = (message.plaintextBody ?? message.snippet ?? "").split(separator: "\n")
                .filter { !$0.hasPrefix(">") }.joined(separator: "\n")
            return "\(message.from): \(body)"
        }.joined(separator: "\n\n")
    }

    /// The part with the most of the words.
    static func passage(in text: String, about words: [String]) -> String {
        // Short enough that the model gets all of it.
        let parts = Chunker.split(text, size: 650, overlap: 100).map(\.text)
        let counts = parts.map { part in
            let part = part.lowercased()
            return words.count { part.contains($0) }
        }
        guard let most = counts.max(), let index = counts.firstIndex(of: most) else { return "" }
        return parts[index]
    }
}

// MARK: - Google Calendar

/// Searches Google Calendar through Google's MCP server. Read-only.
public struct GoogleCalendarSource: LiveSource {
    private let session: GoogleSession
    private let client: MCPClient

    public init(session: GoogleSession, transport: any HTTPTransport = SecureTransport()) {
        self.session = session
        client = session.client(for: .googleCalendar, transport: transport)
    }

    struct Event: Decodable, Sendable {
        struct Time: Decodable, Sendable { let date, dateTime: String? }
        struct Attendee: Decodable, Sendable {
            let isSelf: Bool?
            let responseStatus, email, displayName: String?
            enum CodingKeys: String, CodingKey { case isSelf = "self", responseStatus, email, displayName }
        }
        let id, summary, description, location, status, htmlLink, availability, updated: String?
        let start, end: Time?
        let attendees: [Attendee]?
        let recurrence: [String]?
    }

    private struct List: Encodable {
        let calendarId, startTime, endTime, timeZone: String
        let orderBy = "startTime"
        let pageSize = 50
    }
    private struct Search: Encodable { let query: String; let pageSize: Int }
    private struct Get: Encodable { let calendarId, eventId: String }
    private struct Events: Decodable { let events: [Event]? }
    private struct Calendars: Decodable {
        struct Item: Decodable { let id: String? }
        let calendars: [Item]?
    }

    public func search(_ query: String, after: Date?, before: Date?, limit: Int) async throws -> [SearchHit] {
        let events: [Resource]
        if after != nil || before != nil {
            let start = after ?? before!.addingTimeInterval(-86_400)
            events = try await self.events(from: start, to: before ?? start.addingTimeInterval(30 * 86_400))
        } else {
            let found: Events = try await client.call(
                "search_events", Search(query: String(query.prefix(200)), pageSize: min(limit, 50)))
            let account = await session.credentials?.email ?? ""
            // This searches the main calendar, whose ID is the account's address.
            events = (found.events ?? []).compactMap { Self.resource($0, calendar: account, account: account) }
        }
        return events.prefix(limit).enumerated().map { rank, event in
            SearchHit(
                resource: event, excerpt: event.details["notes"] ?? "", score: 1 / Double(60 + rank),
                similarity: nil, matchedKeywords: false)
        }
    }

    /// Everything in a period, from all the calendars the user sees, in order of time.
    public func events(from start: Date, to end: Date) async throws -> [Resource] {
        let listed: Calendars = try await client.call("list_calendars", ["pageSize": 50])
        let account = await session.credentials?.email ?? ""
        let replies = await withTaskGroup(of: Result<[Resource], any Error>.self) { group in
            for calendar in (listed.calendars ?? []).compactMap(\.id).prefix(10) {
                group.addTask {
                    do {
                        let reply: Events = try await client.call("list_events", List(
                            calendarId: calendar, startTime: LiveDate.local(start), endTime: LiveDate.local(end),
                            timeZone: TimeZone.current.identifier))
                        return .success((reply.events ?? []).compactMap { Self.resource($0, calendar: calendar, account: account) })
                    } catch { return .failure(error) }
                }
            }
            return await group.reduce(into: []) { $0.append($1) }
        }
        // One calendar that can't be read doesn't hide the others.
        let found = replies.compactMap { try? $0.get() }.flatMap(\.self)
        if let first = replies.first, !replies.contains(where: { (try? $0.get()) != nil }) { _ = try first.get() }
        // The same meeting is in every calendar that was invited to it.
        return Schedule.deduplicated(found.sorted { ($0.created ?? .distantPast) < ($1.created ?? .distantPast) })
    }

    public func resource(_ reference: ResourceReference) async throws -> Resource? {
        guard let slash = reference.identifier.lastIndex(of: "/") else { return nil }
        let calendar = String(reference.identifier[..<slash])
        let event: Event = try await client.call("get_event", Get(
            calendarId: calendar, eventId: String(reference.identifier[reference.identifier.index(after: slash)...])))
        return Self.resource(event, calendar: calendar, account: reference.account)
    }

    static func resource(_ event: Event, calendar: String, account: String) -> Resource? {
        guard let id = event.id, event.status != "cancelled" else { return nil }
        let isAllDay = event.start?.dateTime == nil
        var start = event.start?.dateTime.flatMap(LiveDate.instant) ?? event.start?.date.flatMap(LiveDate.day)
        // The end of an all-day event is the start of the next day.
        var end = event.end?.dateTime.flatMap(LiveDate.instant)
            ?? event.end?.date.flatMap(LiveDate.day)?.addingTimeInterval(-1)
        var details: [String: String] = [:]
        details["allDay"] = isAllDay ? "true" : nil
        details["location"] = event.location
        details["notes"] = event.description.map(LiveLink.plainText)
        details["free"] = event.availability == "AVAILABILITY_FREE" ? "true" : nil
        details["declined"] = event.attendees?.contains { $0.isSelf == true && $0.responseStatus == "declined" } == true ? "true" : nil
        details["guests"] = Guest.encode((event.attendees ?? []).filter { $0.isSelf != true }.map {
            Guest(name: $0.displayName ?? "", email: $0.email ?? "", hasDeclined: $0.responseStatus == "declined")
        })
        details["url"] = event.htmlLink.flatMap { LiveLink.checked($0, hosts: ["www.google.com", "calendar.google.com"]) }
        if event.recurrence?.isEmpty == false {
            // This describes the whole series, and its date is only when that began.
            details["repeats"] = "true"
            start = nil
            end = nil
        }
        return Resource(
            reference: ResourceReference(source: .googleCalendar, account: account, identifier: "\(calendar)/\(id)"),
            revision: event.updated ?? "", kind: .event, title: event.summary ?? "(No title)",
            created: start, ends: end, details: details)
    }
}

// MARK: - Values

enum LiveDate {
    static func instant(_ text: String) -> Date? {
        (try? Date(text, strategy: .iso8601)) ?? (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
    }

    /// A time without an offset, as "2026-12-24T09:30:00".
    static func instant(_ text: String, in zone: TimeZone) -> Date? {
        try? Date(text, strategy: Date.ISO8601FormatStyle(timeZone: zone).year().month().day().time(includingFractionalSeconds: false))
    }

    /// Midnight where the user is.
    static func day(_ text: String) -> Date? { Engine.date(text) }

    /// Google wants the local time, with no offset.
    static func local(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day().time(includingFractionalSeconds: false))
    }
}

enum LiveLink {
    /// Only a link to Google's own page is worth opening.
    static func checked(_ text: String, hosts: Set<String>) -> String? {
        guard let url = URL(string: text), url.scheme == "https", let host = url.host(), hosts.contains(host) else { return nil }
        return text
    }

    static func plainText(_ html: String) -> String {
        html.replacingOccurrences(of: #"<br\s*/?>|</p>|</li>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "&amp;", with: "&")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
