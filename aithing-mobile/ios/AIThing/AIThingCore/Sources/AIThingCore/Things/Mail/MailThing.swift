extension FeatureID {
    public static let findMail = FeatureID(rawValue: "mail.find")
    public static let checkMail = FeatureID(rawValue: "mail.check")
}

public struct MailThing: ThingModule {
    public init() {}

    public let contract = ThingContract(
        id: .mail, name: "Mail", symbol: "envelope", purpose: "Find reservations, deadlines and follow-ups in Gmail. It can only read.",
        summary: "Gmail, read only", sources: [.gmail])

    public let features = [
        ThingFeature(id: .findMail, name: "Find mail", symbol: "magnifyingglass", sources: [.gmail], work: .search),
        ThingFeature(id: .checkMail, name: "Check mail", symbol: "envelope.open", sources: [.gmail], work: .search, settings: []),
    ]

    public let tools = [
        ToolDefinition(id: .searchMail, thing: .mail, source: .gmail, effect: .read, parameters: ToolDefinition.search)
    ]

    /// The same look as on the page of Mail: bookings, deadlines and questions to answer.
    public func found(by picked: CustomThing.Feature, in context: FeatureContext) async throws -> [SearchHit]? {
        guard picked.feature == .checkMail else { return nil }
        let check = try await context.engine.checkMail(scope: context.scope, model: context.model, now: context.now)
        return check.findings.prefix(context.limit).map { finding in
            let date = finding.date.map { ", \($0.formatted(date: .complete, time: finding.hasTime ? .shortened : .omitted))" } ?? ""
            return SearchHit(resource: finding.resource, excerpt: finding.title + date, score: 0, similarity: nil, matchedKeywords: false)
        }
    }
}

extension MailThing {
    /// Mail is read only when the user asks, so Home has an invitation, and afterwards what
    /// came of it. `findings` is nil before the first look.
    public func offer(_ findings: [MailFinding]?) -> Offer {
        let count = findings?.count ?? 0
        return Offer(
            id: FeatureID.checkMail.rawValue, thing: id, feature: .checkMail,
            title: count == 0 ? "Check mail" : count == 1 ? "1 thing in your mail" : "\(count) things in your mail",
            detail: findings.map { found in
                found.isEmpty ? "Nothing needed you last time" : found.prefix(2).map(\.title).joined(separator: ", ") + (count > 2 ? " and \(count - 2) more" : "")
            } ?? "Bookings, deadlines and replies",
            items: findings?.map(\.id) ?? [], opens: .thing)
    }
}
