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
        ThingFeature(id: .checkMail, name: "Check mail", symbol: "envelope.open", sources: [.gmail], work: .search),
    ]

    public let tools = [
        ToolDefinition(id: .searchMail, thing: .mail, source: .gmail, effect: .read, parameters: ToolDefinition.search)
    ]
}
