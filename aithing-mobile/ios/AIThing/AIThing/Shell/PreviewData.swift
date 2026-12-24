import AIThingCore
import SwiftUI

/// Made-up items for previews.
@MainActor
enum PreviewData {
    static let model: AppModel = {
        let model = AppModel(directory: .temporaryDirectory.appending(path: "Previews-\(UUID())"))
        model.update { $0.enabledThings = Set(Things.registry.contracts.map(\.id)) }
        return model
    }()

    static func data(_ thing: ThingID) -> ThingData { ThingData(model.services!, thing: thing) }

    private static let day = Calendar.current.startOfDay(for: .now).addingTimeInterval(86_400)

    static let tasks = [
        Reminder(id: "1", title: "Return library books", list: "Home", due: .now - 2 * 86_400), Reminder(id: "2", title: "Call the dentist", list: "Health", due: .now + 3_600, hasTime: true),
        Reminder(id: "3", title: "Find a gift for Ana", list: "Shared", isReadOnly: true),
    ].map(\.item.0)

    static func event(_ title: String, _ from: Double, _ to: Double, _ details: [String: String] = [:]) -> Resource {
        Resource(
            reference: .init(source: .nativeCalendar, identifier: title), revision: "", kind: .event, title: title,
            created: day.addingTimeInterval(from * 3_600), ends: day.addingTimeInterval(to * 3_600), details: details)
    }

    static let events = [event("Dentist", 13.5, 14.5, ["location": "Main Street 4"]), event("Design review", 14, 15)]

    static let person = Person(
        name: "Maya Ito", emails: [.init("maya@example.com", "work")], phones: [.init("555 0100", "mobile")], birthday: Birthday(month: 5, day: 4))
    static let lunch = event("Lunch", 12, 13, ["guests": Guest.encode([
        Guest(name: "Maya Ito", email: "maya@example.com"), Guest(name: "Sam Lee", email: "sam@example.com"), Guest(name: "", email: "kim@example.com"),
    ]) ?? ""])

    static let photos = (1...9).map { ResourceReference(source: .photos, identifier: "preview-\($0)") }

    private static func mail(_ subject: String, from sender: String) -> Resource {
        Resource(
            reference: .init(source: .gmail, account: "you@example.com", identifier: subject), revision: "", kind: .message, title: subject,
            created: .now.addingTimeInterval(-86_400), details: ["from": sender, "url": "https://example.com"])
    }

    static let findings = [
        MailFinding(resource: mail("Your booking", from: "Hotel Mar <stay@example.com>"), kind: .reservation, title: "Hotel booked", date: day.addingTimeInterval(9 * 86_400), hasTime: false, isOnCalendar: false),
        MailFinding(resource: mail("New rent", from: "Landlord"), kind: .deadline, title: "Answer landlord", date: day.addingTimeInterval(5 * 86_400), hasTime: false, isOnCalendar: false),
        MailFinding(resource: mail("Saturday?", from: "Sam <sam@example.com>"), kind: .followUp, title: "Answer about Saturday", date: nil, hasTime: false, isOnCalendar: false),
    ]

    /// A trip that four Things know something about, and two notes that may have to do with each other.
    static let links: [LinkedGroup] = {
        func clue(_ id: String, _ thing: ThingID, _ kind: ClueKind, _ title: String, _ item: ResourceReference, _ change: (inout Clue) -> Void) -> Clue {
            var clue = Clue(id: id, thing: thing, kind: kind, title: title, items: [item])
            change(&clue)
            return clue
        }
        let start = day.addingTimeInterval(9 * 86_400), end = start.addingTimeInterval(5 * 86_400)
        return Linker([
            clue("1", .calendar, .event, "Lisbon", events[0].reference) { $0.period = .init(start, end, isAllDay: true); $0.confidence = .certain },
            clue("2", .mail, .reservation, "Flight to Lisbon", findings[0].id) { $0.period = .init(start, end); $0.codes = ["K7QX2M"]; $0.isAway = true; $0.words = ["Lisbon"] },
            clue("3", .files, .document, "Boarding pass", .init(source: .files, identifier: "pass.pdf")) { $0.codes = ["K7QX2M"] },
            clue("4", .files, .document, "Lisbon notes", .init(source: .files, identifier: "notes.txt")) { $0.words = ["Lisbon", "Alfama"]; $0.made = .now; $0.period = .init(end.addingTimeInterval(3_600)) },
            clue("5", .calendar, .event, "Garden show", events[1].reference) { $0.period = .init(day.addingTimeInterval(40 * 86_400)) },
            clue("6", .files, .document, "Garden plan", .init(source: .files, identifier: "plan.pdf")) { $0.period = .init(day.addingTimeInterval(41 * 86_400)) },
        ]).groups()
    }()

    static let note = NoteCopy(id: "1", text: "Lisbon\n- [ ] Pack the camera\n- [ ] Print the tickets\nThe wifi code is on the fridge.", origin: .shortcut, created: day)

    static let song = Song(
        id: "1", title: "Slow Rain", artist: "The Pines", album: "Weather", genres: ["Jazz"], plays: 41, lastPlayed: day.addingTimeInterval(-200 * 86_400))

    static let ledger: Ledger = {
        let start = day
        func clue(_ id: String, _ from: String, _ amount: String?, _ days: Double, _ need: ClueNeed?, every: String? = nil) -> Clue {
            var clue = Clue(id: id, thing: .files, kind: need == nil ? .receipt : .document, title: from, items: [.init(source: .files, identifier: id)])
            clue.organization = from
            clue.amount = amount.map { .init(Decimal(string: $0)!, "EUR") }
            clue.needs = need
            if need == nil { clue.made = start.addingTimeInterval(days * 86_400) } else { clue.due = start.addingTimeInterval(days * 86_400) }
            clue.more["every"] = every
            return clue
        }
        return Ledger([
            clue("1", "City Power", "84.20", 6, .pay), clue("2", "Stream Box", "11.99", 9, .renew, every: "month"), clue("3", "Shoe Shop", nil, 12, .sendBack),
            clue("4", "Water Works", "29.99", 20, .pay), clue("5", "Stream Box", "9.99", -21, nil), clue("6", "Corner Books", "24.50", -2, nil), clue("7", "Cafe Luz", "8.40", -1, nil),
        ], now: day)
    }()

    static let answer: ChatMessage = {
        var message = ChatMessage(
            role: .assistant, text: "You fly on **Friday, January 8 at 9:40 PM** from Boston [1]. Your hotel is booked until January 14 [2].\n\nI couldn’t find travel insurance in your files or mail.",
            evidence: [photos[0], events[0].reference], model: "Qwen3.5 2B", environment: .onDevice)
        message.searched = [.photos, .files, .nativeCalendar, .gmail]
        message.changes = [.init(
            title: "Add “Check-in opens”", detail: "Thursday, January 7 at 9:40 PM",
            draft: .createEvent(title: "Check-in opens", start: .now, end: .now + 3_600, allDay: false))]
        return message
    }()

    static let disclosure = DisclosureRequest(
        question: "When is my flight to Lisbon, and what do I still need?",
        items: [
            ContextItem(content: .attachment, derivedFrom: [], text: "Boarding pass\nBOS to LIS, Jan 8, 9:40 PM"),
            ContextItem(content: .attachment, derivedFrom: [], text: "Lisbon notes\nAdapter, sunscreen, train"),
        ], provider: Provider(id: ChatGPT.providerID, kind: .chatGPT, name: "ChatGPT", baseURL: URL(string: "https://example.com")!, environment: .cloud), model: "ChatGPT")

    /// One of the user's own Things after a run. It has a feature from a later version too.
    static let receipts: CustomThing = {
        var thing = CustomThing(
            name: "Receipts", symbol: "creditcard", purpose: "Find receipts in my photos and files, and tell me what I spent.", instructions: "List what I spent.",
            features: [
                .init(.screenshots, days: 30, choice: "receipt"), .init(.findFiles, words: "receipt, invoice", sources: [.files]), .init(.duplicatePhotos),
                .init(FeatureID(rawValue: "finance.total")),
            ])
        thing.proposals = [.newAlbum]
        thing.lastRun = .init(
            text: "Four receipts from December: dinner at **Trattoria**, two shops, and the pharmacy.", evidence: [], changes: [
                .init(title: "Put the photos in an album", detail: "4 photos, called Receipts", draft: .createAlbum(named: "Receipts", photos: Array(photos.prefix(4)))),
            ], results: [
                .init(id: thing.features[0].id, items: Array(photos.prefix(4))), .init(id: thing.features[1].id, items: []),
                .init(id: thing.features[2].id, items: [], failure: "A source this needs is off or can’t be read."),
            ], model: "Qwen3.5 2B")
        return thing
    }()

    static let memories = [
        Memory(kind: .confirmed, text: "Your home airport is Boston"), Memory(kind: .inferred, text: "Usually accepts suggestions for photo albums.", confidence: .likely),
        Memory(kind: .inferred, text: "You meet most Tuesdays.", confidence: .possible, evidence: [events[0].reference], person: "Maya Ito"),
    ]

    static let activity = [
        ActivityEntry(kind: .action, outcome: .succeeded, summary: "Renamed to “Passport copy.pdf”.", detail: "Rename “IMG_2291.pdf” in Documents.", tools: [.renameFile], sources: [.files],
                      undo: .rename(.init(source: .files, identifier: "Passport copy.pdf"), to: "IMG_2291.pdf")),
        ActivityEntry(kind: .disclosure, outcome: .succeeded, summary: "Sent a message to ChatGPT", detail: "412 characters, 1 attachment", model: "ChatGPT"),
        ActivityEntry(kind: .action, outcome: .succeeded, summary: "Created “Summer lake” with 41 of 41 photos.", tools: [.createAlbum], sources: [.photos], created: .now - 86_400,
                      undo: .removeAlbum("a", photos: photos)),
        ActivityEntry(kind: .action, outcome: .succeeded, summary: "Moved 4 photos to Recently Deleted.", tools: [.deletePhotos], sources: [.photos], created: .now - 86_400),
    ]

    static let offers = [
        Offer(id: "1", thing: .photos, feature: .similarPhotos, title: "9 recent photos look alike", detail: "Photos, taken within minutes of each other",
              reason: "Taken within minutes of each other on Sunday.", items: photos),
        Offer(id: "2", thing: .photos, feature: .duplicatePhotos, title: "7 identical copies", detail: "Photos, 31 MB"),
        Offer(id: "3", thing: .files, feature: .fileNames, title: "Rename scan_0042.pdf", detail: "Files, to Rental agreement 2026.pdf"),
        Offer(id: "4", thing: .calendar, feature: .overlaps, title: "Dentist overlaps Design review", detail: "Calendar, Monday at 2:00 PM"),
        MailThing().offer(nil),
    ]
}

extension Router {
    static var preview: Router { Router(services: PreviewData.model.services!) }
}

extension View {
    /// Everything the shell puts around a page.
    func previewed() -> some View {
        environment(PreviewData.model).environment(PreviewData.model.services!).environment(Router.preview)
    }
}
