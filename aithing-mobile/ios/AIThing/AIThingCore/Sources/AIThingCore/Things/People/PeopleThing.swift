extension ThingID {
    public static let people = ThingID(rawValue: "builtin.people")
}

extension FeatureID {
    public static let findPeople = FeatureID(rawValue: "people.find")
}

public struct PeopleThing: ThingModule {
    public init() {}

    public let contract = ThingContract(
        id: .people, name: "People", symbol: "person.2", purpose: "Look up the people in your contacts.",
        summary: "Contacts and who’s coming", sources: [.googleContacts])

    public let features = [
        ThingFeature(id: .findPeople, name: "Find people", symbol: "magnifyingglass", sources: [.googleContacts], work: .search)
    ]

    public let tools = [
        ToolDefinition(id: .searchContacts, thing: .people, source: .googleContacts, effect: .read, parameters: ToolDefinition.search)
    ]
}
