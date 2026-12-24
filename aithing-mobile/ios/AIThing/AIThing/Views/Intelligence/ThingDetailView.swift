import AIThingCore
import SwiftUI

struct ThingDetailView: View {
    @Environment(AppModel.self) private var model
    let thing: ThingContract

    var body: some View {
        List {
            Section {
                if thing.isAvailable {
                    Toggle("Use \(thing.name)", isOn: Binding(
                        get: { model.isEnabled(thing) },
                        set: { model.setEnabled($0, for: thing) }))
                } else {
                    LabeledContent("Status", value: ThingStatus.gated(.googleWorkspace).label)
                }
            } footer: {
                Text(thing.purpose)
            }

            ForEach(thing.sources, id: \.self) { source in
                if let gate = source.gate {
                    Section(source.name) {
                        Text(gate.explanation)
                            .foregroundStyle(.secondary)
                    }
                } else if model.isEnabled(thing) {
                    if source == .files {
                        FoldersSection()
                    } else {
                        SourceSection(source: source)
                        if source == .nativeCalendar, model.scope.readableSources.contains(source) { CalendarsSection() }
                    }
                }
            }
        }
        .navigationTitle(thing.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SourceSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    let source: SourceKind
    @State private var isRequesting = false

    private var authorization: SourceAuthorization {
        model.authorizations[source] ?? .notRequested
    }

    var body: some View {
        Section {
            LabeledContent("Access", value: authorization.label)
            switch authorization.recovery {
            case .request:
                Button("Allow Access") {
                    isRequesting = true
                    Task {
                        await model.requestAccess(to: source)
                        isRequesting = false
                    }
                }
                .disabled(isRequesting)
            case .openSettings:
                Button("Change in Settings") {
                    openURL(URL(string: UIApplication.openSettingsURLString)!)
                }
            case .reselect, nil:
                EmptyView()
            }
        } header: {
            Text(source.name)
        } footer: {
            Text(authorization.explanation)
        }
    }
}

private struct CalendarsSection: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @State private var calendars: [CalendarSource.Listed] = []

    var body: some View {
        Section {
            ForEach(calendars) { calendar in
                Toggle(isOn: Binding(
                    get: { !model.settings.hiddenCalendars.contains(calendar.id) },
                    set: { model.setHidden(!$0, calendar: calendar.id) }
                )) {
                    Text(calendar.name)
                    if !calendar.account.isEmpty { Text(calendar.account) }
                }
            }
        } header: {
            Text("Calendars")
        } footer: {
            Text("Calendars you turn off aren’t read.")
        }
        .onAppear { calendars = services.calendar.calendars() }
    }
}

private struct FoldersSection: View {
    @Environment(AppModel.self) private var model
    @State private var isPicking = false

    var body: some View {
        Section {
            ForEach(model.folders) { entry in
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.folder.name)
                        if !entry.isReachable {
                            Text("Can’t be opened. Add it again to restore access.")
                                .font(.subheadline)
                                .foregroundStyle(.orange)
                        }
                    }
                } icon: {
                    Image(systemName: entry.isReachable ? "folder" : "folder.badge.questionmark")
                }
                .swipeActions {
                    Button("Remove", role: .destructive) { model.removeFolder(entry.id) }
                }
            }
            Button("Add Folder", systemImage: "plus") { isPicking = true }
                .fileImporter(isPresented: $isPicking, allowedContentTypes: [.folder]) {
                    model.addFolder($0)
                }
        } header: {
            Text(SourceKind.files.name)
        } footer: {
            Text("AI Thing can only reach folders you add here. It reads PDF, Word, text, Markdown, CSV and RTF files, and lists others by name. Removing a folder doesn’t delete anything in it.")
        }
    }
}

private extension SourceAuthorization {
    var label: String {
        switch self {
        case .notRequested: "Not requested"
        case .granted: "Allowed"
        case .limited: "Selected items"
        case .insufficient: "Add only"
        case .denied: "Not allowed"
        case .restricted: "Restricted"
        case .unavailable: "Unavailable"
        case .gated: "Not available yet"
        }
    }

    var explanation: String {
        switch self {
        case .notRequested: "iOS will ask you to confirm."
        case .granted: "You can withdraw access any time in Settings."
        case .limited: "Only the items you selected can be used. You can choose more in Settings."
        case .insufficient: "AI Thing can add events but can’t read them. Allow full access in Settings to use this."
        case .denied: "Access is turned off. You can allow it in Settings."
        case .restricted: "Screen Time or a device profile is blocking access on this iPhone."
        case .unavailable: "This source can’t be reached right now."
        case .gated(let gate): gate.explanation
        }
    }
}
