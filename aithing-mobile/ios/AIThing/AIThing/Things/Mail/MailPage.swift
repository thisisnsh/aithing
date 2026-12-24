import AIThingCore
import SwiftUI

/// One group of findings, each with one button.
struct MailPage: View {
    @Environment(Router.self) private var router
    let mail: MailInterface
    let data: ThingData

    var body: some View {
        if let progress = mail.progress {
            VStack(alignment: .leading, spacing: 10) {
                LoadingRow(progress.total == 0 ? "Searching Gmail" : "Reading message \(min(progress.done + 1, progress.total)) of \(progress.total)")
                Button("Stop") { mail.stop() }.buttonStyle(.soft)
            }
            .padding(.bottom, 16)
        }
        if let problem = mail.problem { Problem(problem).padding(.bottom, 14) }
        if !mail.missing.isEmpty {
            Problem("\(mail.missing.formatted(.list(type: .and))) couldn’t be read. The rest is up to date.").padding(.bottom, 14)
        }
        if let findings = mail.findings {
            if findings.isEmpty {
                EmptyNote(symbol: "envelope.open", title: "Nothing needs you", detail: "No bookings, deadlines or messages to answer were found.")
            } else {
                CardGroup {
                    ForEach(findings) { finding in
                        MailFindingRow(finding: finding, account: data.accountName(of: finding.id), canAdd: data.canRead(.nativeCalendar)) {
                            router.item = finding.resource
                        } add: { add(finding) } putAway: { Task { await mail.putAway(finding, data) } }
                    }
                }
                Note("Add puts it in your calendar after you review it. Gmail is read only, and only the model on this iPhone reads your mail. Touch and hold something to put it away.")
            }
        } else if mail.progress == nil {
            EmptyNote(
                symbol: "envelope", title: "Not checked yet",
                detail: data.isWatched(.gmail) ? "It looks for new mail soon. You can also check now."
                    : data.model(.chat) == nil
                    ? "It looks through the last 30 days. Without a model on this iPhone, it only finds dates next to words like “flight” or “due”."
                    : "It looks through the last 30 days. Only the model on this iPhone reads the messages, and nothing is kept after you close the app.")
        }
        MailSwitch(isOn: Binding(get: { data.isWatched(.gmail) }, set: { value in Task { await mail.setWatched(value, data) } }))
    }

    private func add(_ finding: MailFinding) {
        guard let draft = finding.draft else { return }
        router.review = ReviewRequest(
            title: "Add to calendar", detail: "Found in “\(finding.resource.title)”. Check the date before you add it.", draft: draft
        ) { mail.settle(finding) }
    }
}

/// Whether mail is checked without being asked, and what that means.
struct MailSwitch: View {
    @Binding var isOn: Bool

    var body: some View {
        CardGroup {
            SwitchRow(title: "Check on its own", detail: "Often while the app is open, a few times a day when it’s closed", isOn: $isOn)
        }
        .padding(.top, 24)
        Note(isOn
            ? "Small facts from an email are kept on this iPhone, such as a date, a place or a booking number, with a link to it. They go after 30 days, and at once when you turn this off or disconnect."
            : "Turn this on to link bookings and bills with your calendar, files and photos. It keeps small facts from emails on this iPhone for up to 30 days, never the emails.")
    }
}

struct MailFindingRow: View {
    let finding: MailFinding
    var account: String?
    let canAdd: Bool
    let open: () -> Void
    let add: () -> Void
    let putAway: () -> Void

    var body: some View {
        ItemRow(title: finding.title, detail: MailText.detail(finding, account: account)) {
            if canAdd, finding.draft != nil {
                Button("Add", action: add).buttonStyle(.soft).accessibilityLabel("Add \(finding.title) to your calendar")
            } else {
                Button("Open", action: open).buttonStyle(.soft).accessibilityLabel("Open \(finding.title)")
            }
        }
        // The message itself, whatever the button does.
        .contentShape(.rect)
        .onTapGesture(perform: open)
        .accessibilityAction(named: "Open the message", open)
        .accessibilityAction(named: "Put away", putAway)
        .contextMenu {
            Button("Open Message", systemImage: "envelope", action: open)
            Button("Put Away", systemImage: "archivebox", action: putAway)
        }
    }
}

enum MailText {
    /// When it is, and who it's from. Only what the message says.
    static func detail(_ finding: MailFinding, account: String?) -> String {
        let date = finding.date.map { finding.hasTime ? $0.formatted(date: .abbreviated, time: .shortened) : $0.formatted(date: .abbreviated, time: .omitted) }
        let sender = finding.resource.details["from"].map(name)
        let from = sender.map { finding.date == nil && finding.kind == .followUp ? "\($0) may be waiting for your reply" : "from \($0)" }
        let parts = [date, from, finding.isOnCalendar ? "on your calendar" : nil, account].compactMap(\.self)
        let text = parts.joined(separator: ", ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// "Anna" from "Anna <anna@example.com>".
    static func name(_ sender: String) -> String {
        let name = sender.prefix { $0 != "<" }.trimmingCharacters(in: CharacterSet(charactersIn: " \""))
        return name.isEmpty ? sender.trimmingCharacters(in: CharacterSet(charactersIn: "<> ")) : name
    }
}

#Preview("Findings") { MailPagePreview() }
#Preview("Findings, dark") { MailPagePreview().preferredColorScheme(.dark) }

private struct MailPagePreview: View {
    @State private var isWatched = true
    var body: some View {
        Page(title: "Mail", detail: "3 things from the last 30 days in Gmail") {
            CardGroup {
                ForEach(PreviewData.findings) { MailFindingRow(finding: $0, canAdd: true, open: {}, add: {}, putAway: {}) }
            }
            MailSwitch(isOn: $isWatched)
        } bottom: { Button("Check Again") {}.buttonStyle(.main) }
    }
}
