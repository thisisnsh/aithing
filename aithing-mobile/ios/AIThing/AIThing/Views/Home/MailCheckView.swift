import AIThingCore
import SwiftUI

struct MailCheckLink: View {
    @Environment(Services.self) private var services

    var body: some View {
        NavigationLink { MailCheckView() } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Check Mail")
                    Text(services.mailFindings.map { $0.isEmpty ? "Nothing needed you last time" : "\($0.count) found" }
                        ?? "Find reservations, deadlines and messages to answer")
                        .font(.subheadline).foregroundStyle(.secondaryText)
                }
            } icon: { Image(systemName: "envelope.badge") }
        }
    }
}

extension MailFinding.Kind {
    var title: String {
        switch self {
        case .reservation: "Reservations"
        case .deadline: "Deadlines"
        case .followUp: "To Answer"
        }
    }
}

/// Looks through Gmail only when the button is pressed, and keeps what it finds until
/// the app closes.
struct MailCheckView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @State private var problem: String?
    @State private var draft: MailFinding?

    var body: some View {
        ThemedList {
            Section {
                if let progress = services.mailProgress {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(progress.total == 0 ? "Searching Gmail" : "Reading message \(progress.done + 1) of \(progress.total)")
                        ProgressView(value: progress.total == 0 ? nil : Double(progress.done) / Double(progress.total))
                    }
                    Button("Stop") { services.stopCheckingMail() }
                } else {
                    Button(services.mailFindings == nil ? "Check Mail" : "Check Again") { check() }
                }
                if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
            } footer: {
                Text(services.localModel(.chat) == nil
                    ? "Searches the last 30 days. Without a model on this iPhone, it only finds dates next to words like “flight” or “due”."
                    : "Searches the last 30 days. Only the model on this iPhone reads the messages, and nothing is kept after you close the app.")
            }
            if let findings = services.mailFindings {
                ForEach(MailFinding.Kind.allCases, id: \.self) { kind in
                    let found = findings.filter { $0.kind == kind }
                    if !found.isEmpty {
                        Section(kind.title) { ForEach(found) { MailFindingRow(finding: $0) { draft = $0 } } }
                    }
                }
                if findings.isEmpty, services.mailProgress == nil {
                    Section { Text("No reservations, deadlines or messages to answer were found.").foregroundStyle(.secondaryText) }
                }
            }
        }
        .navigationTitle("Check Mail")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $draft) { finding in
            if let draft = finding.draft {
                ApprovalView(title: "Add to Calendar", reason: "Found in “\(finding.resource.title)”. Check the date before you add it.", draft: draft) {
                    services.settle(finding)
                }
            }
        }
    }

    private func check() {
        problem = nil
        Task { do { try await services.checkMail() } catch { problem = error.localizedDescription } }
    }
}

private struct MailFindingRow: View {
    @Environment(AppModel.self) private var model
    let finding: MailFinding
    let add: (MailFinding) -> Void
    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { isOpen = true } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(finding.title)
                    if let date = finding.date {
                        Text(date.formatted(date: .complete, time: finding.hasTime ? .shortened : .omitted)).font(.subheadline)
                    }
                    Text([finding.resource.details["from"], finding.resource.title].compactMap(\.self).joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondaryText).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain).accessibilityHint("Opens the message details")
            if finding.isOnCalendar {
                Label("On your calendar", systemImage: "checkmark").font(.subheadline).foregroundStyle(.secondaryText)
            } else if finding.draft != nil, model.scope.readableSources.contains(.nativeCalendar) {
                Button("Add to Calendar", systemImage: "calendar.badge.plus") { add(finding) }
                    .buttonStyle(.bordered).controlSize(.small)
            }
        }
        .sheet(isPresented: $isOpen) { OriginalView(resource: finding.resource) }
    }
}
