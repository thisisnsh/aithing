import AIThingCore
import ContactsUI
import SwiftUI

/// The photo of a contact, or their initials.
struct ContactPicture: View {
    let identifier: String
    var side: CGFloat = 42
    @State private var name = ""
    @State private var photo: UIImage?

    var body: some View {
        Group {
            if let photo { Image(uiImage: photo).resizable().scaledToFill().frame(width: side, height: side).clipShape(.circle) }
            else { Initials(name: name, side: side) }
        }
        .accessibilityHidden(true)
        .task(id: identifier) {
            let identifier = identifier
            let face = await Task.detached { ContactsConnector.face(identifier) }.value
            name = face?.name ?? ""
            photo = face?.photo.flatMap(UIImage.init)
        }
    }
}

/// For whoever has no photo.
struct Initials: View {
    @Environment(\.isInGroup) private var isInGroup
    let name: String
    var side: CGFloat = 42

    private var letters: String {
        let words = name.split(separator: " ").filter { $0.first?.isLetter == true }
        return ([words.first, words.count > 1 ? words.last : nil].compactMap { $0?.first.map { String($0) } }).joined().uppercased()
    }

    var body: some View {
        Group {
            if letters.isEmpty { Image(systemName: "person.fill").font(.system(size: side * 0.42)) }
            else { Text(letters).font(.system(size: side * 0.38, weight: .semibold)) }
        }
        .foregroundStyle(.ink).frame(width: side, height: side)
        .background(isInGroup ? .screen : .group, in: .circle)
        .accessibilityHidden(true)
    }
}

/// Addresses, numbers and the birthday. Tapping one writes or calls.
struct ContactDetails: View {
    @Environment(\.openURL) private var openURL
    let person: Person

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if person.emails.isEmpty, person.phones.isEmpty, person.birthday == nil {
                Text("There’s nothing but a name in this contact.").font(.subheadline).foregroundStyle(.secondaryText)
            } else {
                CardGroup {
                    ForEach(person.emails, id: \.self) { line(symbol: "envelope", $0, link: "mailto:\($0.value)", hint: "Writes an email") }
                    ForEach(person.phones, id: \.self) { line(symbol: "phone", $0, link: "tel:\($0.value.filter { $0.isNumber || $0 == "+" })", hint: "Calls") }
                    if let birthday = person.birthday { row(symbol: "gift", birthday.formatted, "birthday") }
                }
            }
        }
    }

    @ViewBuilder private func line(symbol: String, _ line: Person.Line, link: String, hint: LocalizedStringKey) -> some View {
        if let url = URL(string: link) {
            Button {
                Usage.tap(url.scheme == "tel" ? "call" : "write_mail", on: "contact")
                openURL(url)
            } label: { row(symbol: symbol, line.value, line.label) }.buttonStyle(.row).accessibilityRemoveTraits(.isButton).accessibilityAddTraits(.isLink).accessibilityHint(hint)
        } else { row(symbol: symbol, line.value, line.label) }
    }

    private func row(symbol: String, _ value: String, _ label: String) -> some View {
        ItemRow(title: value, detail: label.isEmpty ? nil : label, leading: RowSymbol(symbol))
    }
}

/// Lets the user share more contacts, or fewer.
struct ContactChoice: View {
    @Environment(Services.self) private var services
    @State private var isPicking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GroupTitle("Which contacts")
            CardGroup {
                Button { isPicking = true } label: { LinkRow(title: "Choose contacts") }.buttonStyle(.row)
            }
        }
        .contactAccessPicker(isPresented: $isPicking) { _ in services.analyze(.automatic, startedByUser: true) }
    }
}

#Preview("Contact") {
    Page(title: "Maya Ito", picture: Initials(name: "Maya Ito", side: 84).erased) { ContactDetails(person: PreviewData.person) }
}
#Preview("Contact, dark") {
    Page(title: "Maya Ito", picture: Initials(name: "Maya Ito", side: 84).erased) { ContactDetails(person: PreviewData.person) }.preferredColorScheme(.dark)
}
