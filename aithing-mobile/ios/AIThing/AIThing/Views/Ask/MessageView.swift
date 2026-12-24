import AIThingCore
import SwiftUI

struct MessageView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    let message: ChatMessage
    let isLast: Bool
    /// Accounts that couldn't be read, if there are several.
    var missingAccounts: [String] = []

    var body: some View {
        if message.role == .user {
            VStack(alignment: .trailing, spacing: 6) {
                Text(message.text)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(.tint.opacity(0.15), in: .rect(cornerRadius: 18))
                if let photos = message.photos {
                    Label(photos == 1 ? "1 photo" : "\(photos) photos", systemImage: "photo")
                        .font(.caption).foregroundStyle(.secondaryText)
                }
            }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 40)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if !message.text.isEmpty {
                    Text(formatted).textSelection(.enabled)
                }
                if let failure = message.failure {
                    Label(failure, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    if message.provider == ChatGPT.providerID {
                        Link("Manage ChatGPT Usage", destination: ChatGPT.manageUsage).font(.subheadline)
                    }
                }
                if !message.evidence.isEmpty { EvidenceCard(references: message.evidence) }
                if let thing = services.customThings.first(where: { $0.id == message.thing }) {
                    let changes = thing.lastRun?.changes?.count ?? 0
                    NavigationLink { CustomThingView(id: thing.id) } label: {
                        Label(
                            changes == 0 ? "Open “\(thing.name)”" : "Review \(changes == 1 ? "1 suggested change" : "\(changes) suggested changes")",
                            systemImage: thing.symbol)
                    }
                    .font(.subheadline)
                }
                if !isLast { provenance }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var formatted: AttributedString {
        guard var text = try? AttributedString(
            markdown: message.text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
        else { return AttributedString(message.text) }
        // An email could talk the model into a link that carries what it read elsewhere.
        // The sources are listed below the answer, so it needs no links of its own.
        if message.environment == .onDevice { text.link = nil }
        return text
    }

    private var provenance: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let environment = message.environment {
                let source = message.provider == ChatGPT.providerID ? "Using ChatGPT plan" : environment.label
                Label("\(message.model ?? "Search") · \(source)", systemImage: environment.symbol)
            }
            if let basis = message.basis { Text(basis.summary) }
            if !message.missing.isEmpty {
                Text("Couldn’t read \(message.missing.map(\.name).formatted(.list(type: .and)))\(missingAccounts.isEmpty ? "" : " for \(missingAccounts.formatted(.list(type: .and)))").")
            }
        }
        .font(.caption).foregroundStyle(.secondaryText)
    }
}

/// The items an answer came from, numbered as the answer cites them, and what can
/// be done with them.
private struct EvidenceCard: View {
    @Environment(Services.self) private var services
    let references: [ResourceReference]
    @State private var resources: [Resource] = []
    @State private var opened: Resource?
    @State private var change: Change?
    @State private var moving: Resource?
    @State private var albums: [(id: String, name: String)] = []

    private struct Change: Identifiable {
        let id = UUID()
        let title: String
        let draft: ActionDraft
        var photos: [ResourceReference] = []
    }

    private var photos: [ResourceReference] { references.filter { $0.source == .photos } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(resources) { resource in
                HStack(alignment: .firstTextBaseline) {
                    Text("\((references.firstIndex(of: resource.reference) ?? 0) + 1)")
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondaryText)
                    Button { opened = resource } label: { ResourceRow(resource: resource) }
                        .buttonStyle(.plain)
                    Spacer(minLength: 0)
                    if resource.reference.source == .files {
                        Menu("Change", systemImage: "ellipsis") {
                            Button("Rename", systemImage: "pencil") {
                                change = Change(title: "Rename File", draft: .rename(resource.reference, to: resource.title))
                            }
                            Button("Move", systemImage: "folder") { moving = resource }
                        }
                        .labelStyle(.iconOnly)
                    }
                    if resource.reference.source == .nativeCalendar, let draft = services.moveDraft(for: resource.reference) {
                        Button("Move", systemImage: "calendar.badge.clock") { change = Change(title: "Move Event", draft: draft) }
                            .labelStyle(.iconOnly)
                    }
                }
            }
            if photos.count > 1 {
                Menu("Organize Photos", systemImage: "rectangle.stack.badge.plus") {
                    Button("New Album") {
                        change = Change(title: "New Album", draft: .createAlbum(named: "", photos: photos), photos: photos)
                    }
                    ForEach(albums, id: \.id) { album in
                        Button(album.name) {
                            change = Change(title: "Add to Album", draft: .addToAlbum(album.id, photos: photos), photos: photos)
                        }
                    }
                }
                .font(.subheadline)
                .task { albums = PhotoSource.albums().map { ($0.localIdentifier, $0.localizedTitle ?? "Album") } }
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 14))
        .task(id: references) { resources = await services.resources(references) }
        .sheet(item: $opened) { OriginalView(resource: $0) }
        .sheet(item: $change) { ApprovalView(title: $0.title, draft: $0.draft, photos: $0.photos) }
        .sheet(item: $moving) { file in
            FolderPicker(file: file) { directory in
                moving = nil
                Task {
                    // Waits for the first sheet to close before opening the next.
                    try? await Task.sleep(for: .milliseconds(500))
                    change = Change(title: "Move File", draft: .move(file.reference, to: directory))
                }
            }
        }
    }
}

/// Folders inside the same authorized folder, the only places a file can move to.
private struct FolderPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let file: Resource
    let choose: (String) -> Void
    @State private var directories: [String] = []
    @State private var new = ""

    var body: some View {
        NavigationStack {
            ThemedList {
                Section {
                    ForEach(directories, id: \.self) { directory in
                        Button(directory.isEmpty ? file.details["folder"] ?? "Top Level" : directory, systemImage: "folder") {
                            choose(directory)
                        }
                    }
                }
                Section("New Folder") {
                    TextField("Name", text: $new)
                    Button("Move to New Folder") { choose(Organizer.sanitizedFileName(new)) }
                        .disabled(new.allSatisfy(\.isWhitespace))
                }
            }
            .navigationTitle("Move “\(file.title)”")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task {
                guard let folder = model.folders.first(where: { $0.id.uuidString == file.reference.account })?.folder else { return }
                let current = file.reference.identifier.split(separator: "/").dropLast().joined(separator: "/")
                directories = ((try? await FileSource.withAccess(folder) { root in
                    await Task.detached { FileSource.directories(in: root) }.value
                }) ?? []).filter { $0 != current }
            }
        }
    }
}
