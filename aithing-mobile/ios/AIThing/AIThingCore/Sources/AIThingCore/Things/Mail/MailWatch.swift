import Foundation

extension ClueKind {
    /// The same names as the kinds of `MailFinding`.
    public static let reservation = ClueKind(rawValue: "reservation")
    public static let deadline = ClueKind(rawValue: "deadline")
    public static let followUp = ClueKind(rawValue: "followUp")
}

/// What one look for new mail came to.
public struct MailUpdate: Sendable {
    /// Messages that were read for the first time, or again because someone answered.
    public let read: Int
    /// More are waiting for the next look.
    public let hasMore: Bool
    public let failures: [LiveFailure]
}

extension Engine {
    /// Reads mail that arrived since the last look and keeps a clue from each message that has
    /// one: small facts and the way back to the message, never its text. Only for users who
    /// turned that on. Without a model, as in the background, it goes by rules, and a model
    /// reads the same messages once there is one.
    public func watchMail(scope: AccessScope, model: (any LanguageModel)?, now: Date = .now, limit: Int = 8) async throws -> MailUpdate {
        do {
            try registry.validate(ToolCall(tool: .searchMail, arguments: ["query": .string("")]), in: scope)
        } catch { throw EngineError.plan(error) }
        guard model.map({ $0.descriptor.environment == .onDevice }) ?? true else { throw EngineError.conversationBelongsElsewhere }
        let accounts = live.accounts(for: .gmail).compactMap { account in
            (account.source as? any MailSource).map { (name: account.account, mail: $0) }
        }
        let words = Self.mailTopics.flatMap(\.1) + ["receipt", "order"]
        var read = 0, hasMore = false, failures: [LiveFailure] = []
        for account in accounts {
            do {
                let marks = Dictionary(uniqueKeysWithValues: try await library.readMarks(.gmail, account: account.name).map { ($0.item, $0) })
                let found = try await account.mail.headers(anyOf: words, since: now.addingTimeInterval(-Google.longestRetention), limit: 40)
                // An answer in a conversation makes it new again.
                func revision(_ item: Resource) -> String { "\(Int(item.created?.timeIntervalSince1970 ?? 0))" }
                let new = found.filter { item in
                    marks[item.reference].map { $0.revision != revision(item) || (model != nil && !$0.isByModel) } ?? true
                }
                // Something that is still ahead is read again before its time to be deleted comes.
                let seen = Set(new.map(\.reference))
                let ending = try await library.clues(scope: scope, now: now).filter { clue in
                    clue.thing == .mail && clue.items.first?.account == account.name && !seen.contains(clue.items[0])
                        && clue.expires ?? .distantFuture < now.addingTimeInterval(3 * 86_400)
                        && max(clue.period?.end ?? .distantPast, clue.due ?? .distantPast) > now
                }.compactMap(\.items.first)
                let waiting = new.map { ($0.reference, revision($0)) } + ending.map { ($0, marks[$0]?.revision ?? "") }
                hasMore = hasMore || waiting.count > limit
                for (reference, revision) in waiting.prefix(limit) {
                    try Task.checkCancellation()
                    guard let message = try await account.mail.conversation(reference) else { continue }
                    let clue = try await Self.clue(in: message.resource, text: message.text, model: model, now: now)
                    // Disconnecting or turning this off may have come in between.
                    try Task.checkCancellation()
                    if let clue { try await library.save([clue]) } else { try await library.dropClues([Clue.mail(reference)]) }
                    try await library.mark([.init(item: reference, revision: revision, isByModel: model != nil)], now: now)
                    read += 1
                }
            } catch is CancellationError { throw CancellationError() } catch {
                try Task.checkCancellation()
                failures.append(LiveFailure(source: .gmail, account: account.name, reason: error.localizedDescription, isOneOfSeveral: accounts.count > 1))
            }
        }
        return MailUpdate(read: read, hasMore: hasMore, failures: failures)
    }

    static func clue(in message: Resource, text: String, model: (any LanguageModel)?, now: Date) async throws -> Clue? {
        let subject = Screening.forModel(message.title), body = Screening.forModel(text)
        guard subject != Screening.notice, body != Screening.notice else { return nil }
        let finding = try await finding(in: message, text: text, model: model, events: [], now: now)
        let details = ClueDetails("\(subject)\n\(body)")
        // Paid already, so nothing to do, but worth knowing.
        let isReceipt = finding == nil && details.amount != nil && ScreenshotCategory(text: body) == .receipt
        guard finding != nil || isReceipt else { return nil }
        let sender = MailSender(message.details["from"] ?? "")
        var clue = Clue(
            id: Clue.mail(message.reference), thing: .mail, kind: finding.map { ClueKind(rawValue: $0.kind.rawValue) } ?? .receipt,
            title: finding?.title ?? sender.name, items: [message.reference], found: now)
        clue.made = message.created
        clue.confidence = model == nil ? .possible : .likely
        clue.expires = now.addingTimeInterval(Google.longestRetention)
        // Automatic senders write for a company. Their address says nothing about a person.
        if finding?.kind == .followUp { clue.people = [.init(name: sender.name, email: sender.address)] } else if !sender.name.isEmpty { clue.organization = sender.name }
        if let date = finding?.date {
            if finding?.kind == .deadline { clue.due = date } else if details.period.map({ !Calendar.current.isDate($0.start, inSameDayAs: date) }) ?? true {
                clue.period = .init(date, isAllDay: finding?.hasTime == false)
            }
        }
        if finding?.kind == .followUp { clue.needs = .answer }
        clue.add(details)
        clue.more["url"] = message.details["url"]
        clue.more["from"] = message.details["from"]
        if finding?.hasTime == true { clue.more["hasTime"] = "true" }
        return clue
    }
}

/// "Anna (anna@example.com)" in its parts.
struct MailSender {
    let name: String
    let address: String?

    init(_ text: String) {
        let match = text.firstMatch(of: /([A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+)/)
        address = match.map { String($0.1) }
        let before = text.prefix { $0 != "(" && $0 != "<" }.trimmingCharacters(in: CharacterSet(charactersIn: " \""))
        name = before.contains("@") ? "" : before
    }
}

extension Clue {
    public static func mail(_ message: ResourceReference) -> Clue.ID { "mail|\(message.account)|\(message.identifier)" }
}

extension MailThing {
    /// Mail saves its clues while it reads, and only if the user turned that on.
    public func clues(from context: SuggestionContext) async throws -> [Clue]? { nil }

    /// What was found while watching, as on the page after a check by hand.
    public static func findings(_ clues: [Clue], events: [Resource], putAway: Set<Clue.ID> = [], now: Date = .now) -> [MailFinding] {
        clues.compactMap { clue -> MailFinding? in
            guard clue.thing == .mail, !putAway.contains(clue.id), let kind = MailFinding.Kind(rawValue: clue.kind.rawValue), let item = clue.items.first else { return nil }
            let date = kind == .deadline ? clue.due : clue.period?.start
            if let end = kind == .deadline ? clue.due : clue.period?.end, end < Calendar.current.startOfDay(for: now) { return nil }
            var details: [String: String] = [:]
            details["from"] = clue.more["from"]
            details["url"] = clue.more["url"]
            return MailFinding(
                resource: Resource(reference: item, revision: "", kind: .message, title: clue.title, created: clue.made, details: details),
                kind: kind, title: clue.title, date: date, hasTime: clue.more["hasTime"] == "true",
                isOnCalendar: date.map { Schedule.mentions(clue.title, on: $0, in: events) } ?? false)
        }.sorted { ($0.date ?? .distantFuture, $1.resource.created ?? .distantPast) < ($1.date ?? .distantFuture, $0.resource.created ?? .distantPast) }
    }
}
