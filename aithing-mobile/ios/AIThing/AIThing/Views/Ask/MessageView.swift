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
    @Environment(Router.self) private var router
    @State private var albums: [(id: String, name: String)] = []

    private func change(_ title: String, _ detail: String, _ draft: ActionDraft, items: [ResourceReference]? = nil) {
        router.review = ReviewRequest(title: title, detail: detail, draft: draft, items: items)
    }

    private var photos: [ResourceReference] { references.filter { $0.source == .photos } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(resources) { resource in
                HStack(alignment: .firstTextBaseline) {
                    Text("\((references.firstIndex(of: resource.reference) ?? 0) + 1)")
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondaryText)
                    Button { router.item = resource } label: { ItemLine(item: resource) }
                        .buttonStyle(.plain)
                    Spacer(minLength: 0)
                    if resource.reference.source == .files {
                        Menu("Change", systemImage: "ellipsis") {
                            Button("Rename", systemImage: "pencil") {
                                change("Rename file", resource.title, .rename(resource.reference, to: resource.title))
                            }
                                                    }
                        .labelStyle(.iconOnly)
                    }
                    if resource.reference.source == .nativeCalendar, let draft = services.moveDraft(for: resource.reference) {
                        Button("Move", systemImage: "calendar.badge.clock") { change("Move \(resource.title)", resource.when, draft) }
                            .labelStyle(.iconOnly)
                    }
                }
            }
            if photos.count > 1 {
                Menu("Organize Photos", systemImage: "rectangle.stack.badge.plus") {
                    Button("New Album") {
                        change("New album", "From this answer", .createAlbum(named: "", photos: photos), items: photos)
                    }
                    ForEach(albums, id: \.id) { album in
                        Button(album.name) {
                            change("Add to \(album.name)", "From this answer", .addToAlbum(album.id, photos: photos), items: photos)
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
    }
}
