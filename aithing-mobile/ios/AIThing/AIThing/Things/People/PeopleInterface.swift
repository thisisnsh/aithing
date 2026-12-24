import AIThingCore
import SwiftUI

/// Contacts are looked up when they are needed. What Google finds is kept only while it is on
/// the screen.
@MainActor @Observable
final class PeopleInterface: ThingInterface {
    let module: any ThingModule = PeopleThing()

    func summary(_ data: ThingData) -> String? {
        guard data.canRead(.contacts) else { return "Search your Google contacts" }
        let count = data.count(.contacts)
        return count == 1 ? "1 contact" : "\(count.formatted()) contacts"
    }

    static func people(_ data: ThingData) async -> People { People(await data.items(SearchFilter(sources: [.contacts]))) }

    func element(_ context: ElementContext) -> AnyView? {
        switch context.place {
        case .lead: context.offer?.items.first.map { ContactPicture(identifier: $0.identifier, side: 112).erased }
        case .row: context.offer?.items.first.map { ContactPicture(identifier: $0.identifier).erased }
        case .source: context.resources.first?.person.map { Face(person: $0, side: 60).frame(maxWidth: .infinity, maxHeight: .infinity).erased }
        case .result where context.feature?.id == .findPeople:
            VStack(alignment: .leading, spacing: 0) { ForEach(context.resources.compactMap(\.person), id: \.self) { PersonRow(person: $0) } }.erased
        case .page: PeopleSection(data: context.data).erased
        case .detail: context.offer?.items.first.map { ContactOffer(contact: $0, data: context.data).erased }
        case .borrowed where context.feature?.id == .whosComing: context.resources.first.map { FacesRow(event: $0, data: context.data).erased }
        default: nil
        }
    }

    func part(_ name: String, _ data: ThingData) -> AnyView? {
        if name == Self.all { return AllContactsPage(data: data).erased }
        return (try? JSONDecoder().decode(Person.self, from: Data(name.utf8))).map { PersonPage(person: $0, data: data).erased }
    }

    static let all = "all"

    static func route(_ person: Person) -> Route {
        .part(.people, (try? JSONEncoder().encode(person)).map { String(decoding: $0, as: UTF8.self) } ?? "")
    }
}
