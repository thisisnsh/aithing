import Foundation

/// Someone in the contacts or on a guest list. Two entries are the same person only if they
/// share an email address. The same name isn't enough.
public struct Person: Identifiable, Hashable, Codable, Sendable {
    /// A number or an address, and what the user calls it, such as "mobile".
    public struct Line: Hashable, Codable, Sendable {
        public let value: String
        public let label: String

        public init(_ value: String, _ label: String = "") {
            self.value = value
            self.label = label
        }
    }

    public var name: String
    public var emails: [Line]
    public var phones: [Line]
    public var birthday: Birthday?
    /// The contact on this iPhone. Nil for anyone else.
    public var contact: ResourceReference?

    public init(name: String, emails: [Line] = [], phones: [Line] = [], birthday: Birthday? = nil, contact: ResourceReference? = nil) {
        self.name = name
        self.emails = emails
        self.phones = phones
        self.birthday = birthday
        self.contact = contact
    }

    public var id: String { contact?.identifier ?? emails.first.map { Self.key($0.value) } ?? name }
    /// The addresses in the form in which they are compared.
    public var addresses: Set<String> { Set(emails.map { Self.key($0.value) }) }

    public static func key(_ email: String) -> String { email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
}

/// A day of the year. Many people leave the year out.
public struct Birthday: Hashable, Codable, Sendable {
    public let month: Int
    public let day: Int
    public let year: Int?

    public init?(month: Int?, day: Int?, year: Int? = nil) {
        guard let month, let day, (1...12).contains(month), (1...31).contains(day) else { return nil }
        self.month = month
        self.day = day
        // Some address books use 1604 for "no year".
        self.year = year.flatMap { $0 > 1604 ? $0 : nil }
    }

    /// "1990-05-04", or "05-04" without a year.
    init?(_ text: String) {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        switch parts.count {
        case 2: self.init(month: parts[0], day: parts[1])
        case 3: self.init(month: parts[1], day: parts[2], year: parts[0])
        default: return nil
        }
    }

    var text: String { (year.map { String(format: "%04d-", $0) } ?? "") + String(format: "%02d-%02d", month, day) }

    /// The next one, which can be today. February 29 is on the 28th in other years.
    public func next(from now: Date, calendar: Calendar = .current) -> Date? {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let today = gregorian.startOfDay(for: now), year = gregorian.component(.year, from: now)
        return (year...year + 1).lazy.compactMap { year -> Date? in
            let isLeap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
            return gregorian.date(from: DateComponents(year: year, month: month, day: month == 2 && day == 29 && !isLeap ? 28 : day))
        }.first { $0 >= today }
    }

    /// How old they turn on that day, if the year is known.
    public func age(on date: Date) -> Int? {
        year.map { Calendar(identifier: .gregorian).component(.year, from: date) - $0 }.flatMap { (1...130).contains($0) ? $0 : nil }
    }

    /// "May 4", with the year if it is known.
    public var formatted: String {
        guard let date = Calendar(identifier: .gregorian).date(from: DateComponents(year: year ?? 2000, month: month, day: day)) else { return text }
        return year == nil ? date.formatted(.dateTime.month(.wide).day()) : date.formatted(.dateTime.month(.wide).day().year())
    }
}

/// Someone invited to an event.
public struct Guest: Hashable, Sendable {
    public let name: String
    public let email: String
    public let hasDeclined: Bool

    public init(name: String, email: String, hasDeclined: Bool = false) {
        self.name = name
        self.email = email
        self.hasDeclined = hasDeclined
    }

    /// How an event keeps them.
    public static func encode(_ guests: [Guest]) -> String? {
        func clean(_ text: String) -> String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        let lines = guests.filter { !$0.name.isEmpty || !$0.email.isEmpty }.prefix(100).map {
            "\(clean($0.email))\t\(clean($0.name))\t\($0.hasDeclined ? "declined" : "")"
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
}

extension Resource {
    /// Everyone else invited to an event, as far as the calendar says.
    public var guests: [Guest] {
        (details["guests"] ?? "").split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            return parts.count == 3 ? Guest(name: parts[1], email: parts[0], hasDeclined: parts[2] == "declined") : nil
        }
    }

    public func isShared(with addresses: Set<String>) -> Bool { guests.contains { addresses.contains(Person.key($0.email)) } }

    /// A contact as the index keeps it.
    public static func contact(_ person: Person, identifier: String, revision: String) -> Resource {
        func text(_ lines: [Person.Line]) -> String? { lines.isEmpty ? nil : lines.map { "\($0.value)\t\($0.label)" }.joined(separator: "\n") }
        var details: [String: String] = [:]
        details["email"] = person.emails.first?.value
        details["emails"] = text(person.emails)
        details["phones"] = text(person.phones)
        details["birthday"] = person.birthday?.text
        return Resource(
            reference: ResourceReference(source: .contacts, identifier: identifier), revision: revision, kind: .contact,
            title: person.name, details: details)
    }

    /// The person behind a contact, from the iPhone or from Google.
    public var person: Person? {
        guard kind == .contact else { return nil }
        func lines(_ key: String) -> [Person.Line] {
            (details[key] ?? "").split(separator: "\n").map { line in
                let parts = line.split(separator: "\t", maxSplits: 1).map(String.init)
                return Person.Line(parts[0], parts.count > 1 ? parts[1] : "")
            }
        }
        let emails = lines("emails")
        return Person(
            name: title, emails: emails.isEmpty ? details["email"].map { [Person.Line($0)] } ?? [] : emails, phones: lines("phones"),
            birthday: details["birthday"].flatMap(Birthday.init), contact: reference.source == .contacts ? reference : nil)
    }
}

/// The contacts on this iPhone, and how others are matched with them.
public struct People: Sendable {
    public let all: [Person]
    private let byAddress: [String: [Int]]

    public init(_ contacts: [Resource]) {
        all = contacts.compactMap(\.person).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        var byAddress: [String: [Int]] = [:]
        for (index, person) in all.enumerated() { for address in person.addresses { byAddress[address, default: []].append(index) } }
        self.byAddress = byAddress
    }

    /// The contact with this address. Families share one sometimes, and then the name decides.
    public func contact(email: String, name: String) -> Person? {
        let found = (byAddress[Person.key(email)] ?? []).map { all[$0] }
        guard found.count > 1 else { return found.first }
        let same = found.filter { Library.personKey($0.name) == Library.personKey(name) }
        return same.count == 1 ? same[0] : nil
    }

    /// Those with every word in the name, or in an address or a number.
    public func search(_ text: String) -> [Person] {
        let words = Library.personKey(text).split(separator: " ").map(String.init)
        let whole = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), digits = text.filter(\.isNumber)
        guard !whole.isEmpty else { return all }
        return all.filter { person in
            let name = Library.personKey(person.name).split(separator: " ")
            if !words.isEmpty, words.allSatisfy({ word in name.contains { $0.hasPrefix(word) } }) { return true }
            if person.addresses.contains(where: { $0.contains(whole) }) { return true }
            return digits.count > 2 && digits.count == whole.filter({ !" +-()/".contains($0) }).count
                && person.phones.contains { $0.value.filter(\.isNumber).contains(digits) }
        }
    }

    /// The people to show for a search: contacts first, then what Google has and the iPhone doesn't.
    public func merged(_ found: [Person], with google: [Resource]) -> [Person] {
        var result = found, seen = Set(found.map(\.id)), others: [String: Int] = [:]
        for person in google.compactMap(\.person) {
            guard let email = person.emails.first?.value else { continue }
            if let contact = contact(email: email, name: person.name) {
                if seen.insert(contact.id).inserted { result.append(contact) }
            } else if others[Person.key(email)] == nil {
                others[Person.key(email)] = result.count
                result.append(person)
            }
        }
        return result
    }

    /// Who is invited, with their contact where the address matches. Those who said no are left out.
    public func coming(to event: Resource) -> [Person] {
        var seen: Set<String> = []
        return event.guests.filter { !$0.hasDeclined }.compactMap { guest in
            let person = (guest.email.isEmpty ? nil : contact(email: guest.email, name: guest.name))
                ?? Person(name: guest.name.isEmpty ? guest.email : guest.name, emails: guest.email.isEmpty ? [] : [.init(guest.email)])
            return seen.insert(person.id).inserted ? person : nil
        }
    }
}
