import AIThingCore
import Contacts
import CryptoKit
import SwiftUI

/// The contacts on this iPhone. They are only read, and only names, email addresses, phone
/// numbers, birthdays and photos.
struct ContactsConnector: Connector {
    let source = SourceKind.contacts
    // Names and numbers are found by their letters, not by what they mean.
    let isEmbedded = false

    func authorization() -> SourceAuthorization {
        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .notDetermined: .notRequested
        case .authorized: .granted
        case .limited: .limited
        case .restricted: .restricted
        case .denied: .denied
        @unknown default: .denied
        }
    }

    func request() async -> SourceAuthorization {
        _ = try? await CNContactStore().requestAccess(for: .contacts)
        return authorization()
    }

    func observe(_ changed: @escaping @Sendable () -> Void) -> AnyObject? {
        NotificationCenter.default.addObserver(forName: .CNContactStoreDidChange, object: nil, queue: nil) { _ in changed() }
    }

    func read(_ pass: ReadingPass) async throws -> Bool {
        let contacts = try await Task.detached { try Self.contacts() }.value
        return try await IndexPass.run(
            pass.library, source: .contacts, current: contacts.mapValues(\.revision),
            checkpoint: { try Task.checkCancellation() }, progress: pass.progress
        ) { identifier in
            contacts[identifier].map { contact in
                // Numbers aren't words to search for, so questions with a number in them don't match.
                let words = [contact.title] + (contact.person?.emails.map(\.value) ?? [])
                return (contact, [IndexedChunk(text: words.joined(separator: "\n"))])
            }
        }
    }

    private nonisolated static func contacts() throws -> [String: Resource] {
        let keys = [
            CNContactGivenNameKey, CNContactMiddleNameKey, CNContactFamilyNameKey, CNContactEmailAddressesKey, CNContactPhoneNumbersKey,
            CNContactBirthdayKey,
        ].map { $0 as CNKeyDescriptor }
        var found: [String: Resource] = [:]
        try CNContactStore().enumerateContacts(with: CNContactFetchRequest(keysToFetch: keys)) { contact, _ in
            if let item = item(contact) { found[contact.identifier] = item }
        }
        return found
    }

    private nonisolated static func item(_ contact: CNContact) -> Resource? {
        func label(_ value: String?) -> String { value.map { CNLabeledValue<NSString>.localizedString(forLabel: $0) } ?? "" }
        let emails = contact.emailAddresses.map { Person.Line($0.value as String, label($0.label)) }
        let phones = contact.phoneNumbers.map { Person.Line($0.value.stringValue, label($0.label)) }
        let name = [name(contact), emails.first?.value ?? "", phones.first?.value ?? ""].first { !$0.isEmpty }
        guard let name else { return nil }
        let person = Person(
            name: name, emails: emails, phones: phones,
            birthday: contact.birthday.flatMap { Birthday(month: $0.month, day: $0.day, year: $0.year) })
        // Contacts have no date of their last change, so what was read stands for it.
        let content = "\(name)|\(emails)|\(phones)|\(String(describing: person.birthday))"
        let revision = SHA256.hash(data: Data(content.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        return .contact(person, identifier: contact.identifier, revision: revision)
    }

    private nonisolated static func name(_ contact: CNContact) -> String {
        var name = PersonNameComponents()
        name.givenName = contact.givenName
        name.middleName = contact.middleName
        name.familyName = contact.familyName
        return name.formatted(.name(style: .long)).trimmingCharacters(in: .whitespaces)
    }

    /// The photo and the name, for whoever has no photo. Nil if the contact is gone.
    nonisolated static func face(_ identifier: String) -> (name: String, photo: Data?)? {
        let keys = [CNContactGivenNameKey, CNContactMiddleNameKey, CNContactFamilyNameKey, CNContactThumbnailImageDataKey].map { $0 as CNKeyDescriptor }
        guard let contact = try? CNContactStore().unifiedContact(withIdentifier: identifier, keysToFetch: keys) else { return nil }
        return (name(contact), contact.thumbnailImageData)
    }

    func picture(of item: ResourceReference, side: CGFloat) -> AnyView? { ContactPicture(identifier: item.identifier, side: side).erased }

    func original(_ item: Resource, close: @escaping () -> Void) -> AnyView? {
        item.person.map { person in
            Page(title: person.name, picture: ContactPicture(identifier: item.reference.identifier, side: 84).erased) { ContactDetails(person: person) }.erased
        }
    }

    /// Only for whoever let the app see some of them.
    var options: AnyView? { authorization() == .limited ? ContactChoice().erased : nil }
}
