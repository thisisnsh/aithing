import AIThingCore
import SwiftUI

/// A photo or initials, whether or not someone is a contact.
struct Face: View {
    let person: Person
    var side: CGFloat = 42

    var body: some View {
        if let contact = person.contact { ContactPicture(identifier: contact.identifier, side: side) } else { Initials(name: person.name, side: side) }
    }
}

struct PersonRow: View {
    @Environment(Router.self) private var router
    let person: Person

    var body: some View {
        Button { router.push(PeopleInterface.route(person)) } label: {
            ItemRow(title: person.name, detail: detail, leading: Face(person: person)) {
                if person.contact == nil { Text("Google").font(.footnote).foregroundStyle(.secondaryText) }
            }
        }
        .buttonStyle(.row)
    }

    private var detail: String? { [person.emails.first?.value, person.phones.first?.value].compactMap(\.self).first { $0 != person.name } }
}

/// One field for the contacts here and at Google. Google can only be searched, so its results
/// appear while typing.
struct PeopleSection: View {
    @Environment(Router.self) private var router
    let data: ThingData
    @State private var text = ""
    @State private var people: People?
    @State private var google: [Resource] = []
    @State private var problems: [String] = []
    @State private var isSearching = false

    private static let shown = 8
    private var words: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SearchField(prompt: "Find someone", text: $text).padding(.bottom, 8)
            if let people {
                if words.isEmpty { list(people) } else { results(people) }
            } else { LoadingRow("Reading your contacts") }
        }
        .task(id: data.lastChecked) { people = await PeopleInterface.people(data) }
        .task(id: words) { await search() }
    }

    @ViewBuilder private func list(_ people: People) -> some View {
        ForEach(people.all.prefix(Self.shown)) { PersonRow(person: $0) }
        if people.all.count > Self.shown {
            Button("All \(people.all.count.formatted()) Contacts") { router.push(.part(.people, PeopleInterface.all)) }.buttonStyle(.soft).padding(.top, 10)
        } else if people.all.isEmpty, data.canRead(.contacts) {
            Text("There are no contacts on this iPhone that it may read.").font(.subheadline).foregroundStyle(.secondaryText).padding(.vertical, 8)
        }
    }

    @ViewBuilder private func results(_ people: People) -> some View {
        let found = people.merged(people.search(words), with: google)
        LazyVStack(alignment: .leading, spacing: 0) { ForEach(found.prefix(100)) { PersonRow(person: $0) } }
        if isSearching { LoadingRow("Searching Google Contacts") }
        else if found.isEmpty { Text("No one found.").font(.subheadline).foregroundStyle(.secondaryText).padding(.vertical, 8) }
        ForEach(problems, id: \.self) { Problem($0).padding(.top, 8) }
        if !data.accounts(.googleContacts).isEmpty { Note("What you type here is also searched for in Google Contacts.") }
    }

    private func search() async {
        google = []
        problems = []
        let accounts = data.accounts(.googleContacts), words = words
        isSearching = words.count > 1 && !accounts.isEmpty
        guard isSearching else { return }
        // Not every letter, only what is there after a moment.
        guard (try? await Task.sleep(for: .milliseconds(450))) != nil else { return }
        let reads = accounts.map { account in (account.account, Task { try await account.source.search(words, after: nil, before: nil, limit: 20) }) }
        var found: [Resource] = [], failed: [String] = []
        for (account, read) in reads {
            do {
                found += try await withTaskCancellationHandler { try await read.value } onCancel: { read.cancel() }.map(\.resource).filter { data.isConnected($0.reference) }
                data.note(nil, .googleContacts, account: account)
            } catch is CancellationError { return } catch {
                guard !Task.isCancelled else { return }
                data.note(error.localizedDescription, .googleContacts, account: account)
                failed.append("\(accounts.count > 1 ? account : "Google Contacts") couldn’t be searched. \(error.localizedDescription)")
            }
        }
        guard !Task.isCancelled else { return }
        google = found
        problems = failed
        isSearching = false
    }
}

struct AllContactsPage: View {
    let data: ThingData
    @State private var people: People?
    @State private var text = ""

    var body: some View {
        Page(title: "Contacts", detail: people.map { $0.all.count == 1 ? "1 on this iPhone" : "\($0.all.count.formatted()) on this iPhone" }) {
            SearchField(prompt: "Find someone", text: $text).padding(.bottom, 8)
                .task { people = await PeopleInterface.people(data) }
            if let people {
                let found = people.search(text)
                if found.isEmpty { Text("No one found.").font(.subheadline).foregroundStyle(.secondaryText).padding(.vertical, 8) }
                ForEach(found) { PersonRow(person: $0) }
            } else { LoadingRow("Reading your contacts") }
        }
    }
}

struct PersonPage: View {
    let person: Person
    let data: ThingData

    var body: some View {
        Page(title: person.name, picture: Face(person: person, side: 84).erased) { PersonDetails(person: person, data: data) }
    }
}

/// How to reach someone, and what the calendar and the mail say about them, as long as those
/// Things are on. Nothing is said about what isn't known, such as calls.
struct PersonDetails: View {
    @Environment(Router.self) private var router
    let person: Person
    let data: ThingData
    @State private var events: [Resource]?
    @State private var emails: [Resource]?
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ContactDetails(person: person)
            if person.addresses.isEmpty {
                Note("Events and emails are matched by email address, and there is none here.")
            } else {
                if data.canUse(.upcomingEvents) {
                    GroupTitle("Coming up")
                    list(events, none: "No upcoming events with this address.", loading: "Looking in your calendars")
                }
                if data.canUse(.findMail) {
                    GroupTitle("Recent emails")
                    if let problem { Problem(problem).padding(.bottom, 8) }
                    if problem == nil || emails?.isEmpty == false { list(emails, none: "No emails with this address.", loading: "Searching Gmail") }
                    Note("Gmail is searched for the address each time you open this. The emails aren’t kept.")
                }
            }
        }
        .task {
            guard !person.addresses.isEmpty else { return }
            async let events = try? data.find(.upcomingEvents, .init(addresses: person.addresses, limit: 5))
            async let emails = mail()
            self.events = await events ?? []
            self.emails = await emails
        }
    }

    private func mail() async -> [Resource] {
        do { return try await data.find(.findMail, .init(addresses: person.addresses, limit: 5)) } catch {
            if !(error is CancellationError) { problem = error.localizedDescription }
            return []
        }
    }

    @ViewBuilder private func list(_ items: [Resource]?, none: LocalizedStringKey, loading: LocalizedStringKey) -> some View {
        if let items {
            if items.isEmpty { Text(none).font(.subheadline).foregroundStyle(.secondaryText) }
            ForEach(items) { item in
                Button { router.item = item } label: { ItemLine(item: item, account: data.accountName(of: item.reference)) }.buttonStyle(.row)
            }
        } else { LoadingRow(loading) }
    }
}

/// The page behind a birthday.
struct ContactOffer: View {
    let contact: ResourceReference
    let data: ThingData
    @State private var person: Person?
    @State private var isLoaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ContactPicture(identifier: contact.identifier, side: 84).padding(.bottom, 18)
            if let person { PersonDetails(person: person, data: data) }
            else if isLoaded { Text("No longer in your contacts.").font(.subheadline).foregroundStyle(.secondaryText) }
            else { LoadingRow("Loading") }
        }
        .task {
            person = await data.resources([contact]).first?.person
            isLoaded = true
        }
    }
}

/// Who is invited to an event. Someone is shown as a contact only if the address matches.
struct FacesRow: View {
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var size
    let event: Resource
    let data: ThingData
    @State private var people: [Person] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !people.isEmpty {
                GroupTitle("Who’s coming")
                if size.isAccessibilitySize {
                    ForEach(people) { person in
                        Button { router.push(PeopleInterface.route(person)) } label: { ItemRow(title: person.name, leading: Face(person: person)) }.buttonStyle(.row)
                    }
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 14) {
                            ForEach(people) { person in
                                Button { router.push(PeopleInterface.route(person)) } label: {
                                    VStack(spacing: 6) {
                                        Face(person: person, side: 58)
                                        Text(person.name.split(separator: " ").first.map(String.init) ?? person.name)
                                            .font(.footnote).foregroundStyle(.ink).lineLimit(1).frame(width: 66)
                                    }
                                }
                                .buttonStyle(.row).accessibilityLabel(person.name)
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .padding(.horizontal, -20)
                }
            }
        }
        .task(id: event.reference) { people = await PeopleInterface.people(data).coming(to: event) }
    }
}

#Preview("People") { NavigationStack { Page(title: "People") { PeopleSection(data: PreviewData.data(.people)) } }.previewed() }
#Preview("Person") { NavigationStack { PersonPage(person: PreviewData.person, data: PreviewData.data(.people)) }.previewed() }
#Preview("Person, dark") { NavigationStack { PersonPage(person: PreviewData.person, data: PreviewData.data(.people)) }.previewed().preferredColorScheme(.dark) }
#Preview("Who’s coming") { Page(title: "Lunch") { FacesRow(event: PreviewData.lunch, data: PreviewData.data(.people)) }.previewed() }
#Preview("Who’s coming, dark") { Page(title: "Lunch") { FacesRow(event: PreviewData.lunch, data: PreviewData.data(.people)) }.previewed().preferredColorScheme(.dark) }
