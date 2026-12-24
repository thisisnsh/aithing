import AIThingCore
import EventKit
import EventKitUI
import Photos
import QuickLook
import SwiftUI

extension ResourceKind {
    var symbol: String {
        switch self {
        case .photo: "photo"
        case .screenshot: "camera.viewfinder"
        case .video: "video"
        case .document: "doc.text"
        case .event: "calendar"
        case .message: "envelope"
        case .task: "checklist"
        case .contact: "person.crop.circle"
        }
    }

    var name: String {
        switch self {
        case .photo: "Photo"
        case .screenshot: "Screenshot"
        case .video: "Video"
        case .document: "Document"
        case .event: "Event"
        case .message: "Message"
        case .task: "Task"
        case .contact: "Contact"
        }
    }
}

extension Resource {
    /// When an event happens or an item was made, in the user's own format.
    var when: String {
        guard let created else { return kind.name }
        guard kind == .event else { return created.formatted(date: .abbreviated, time: .omitted) }
        if Schedule.isAllDay(self) { return created.formatted(date: .abbreviated, time: .omitted) + ", all day" }
        return created.formatted(date: .abbreviated, time: .shortened)
    }
}

struct PhotoThumbnail: View {
    let identifier: String
    var side: CGFloat = 44
    @Environment(\.displayScale) private var scale
    @State private var image: CGImage?

    var body: some View {
        Color(.secondarySystemFill)
            .overlay {
                if let image {
                    Image(decorative: image, scale: scale).resizable().scaledToFill()
                } else {
                    Image(systemName: "photo").foregroundStyle(.secondaryText)
                }
            }
            .frame(width: side, height: side)
            .clipShape(.rect(cornerRadius: 8))
            .task(id: identifier) {
                guard let asset = PhotoSource.assets([identifier]).first else { return }
                image = await PhotoSource.image(asset, side: side * scale)
            }
    }
}

struct ResourceRow: View {
    let resource: Resource

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(resource.title)
                    .lineLimit(2)
                Text([resource.when, resource.details["location"] ?? resource.details["folder"] ?? resource.details["from"] ?? resource.details["email"]]
                    .compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
                    .lineLimit(1)
            }
        } icon: {
            if resource.reference.source == .photos {
                PhotoThumbnail(identifier: resource.reference.identifier, side: 40)
            } else {
                Image(systemName: resource.kind.symbol)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Rows that open the original item. Ones that are gone from the index are left out.
struct EvidenceList: View {
    @Environment(Services.self) private var services
    let references: [ResourceReference]
    @State private var resources: [Resource] = []
    /// What `resources` was read for.
    @State private var loaded: [ResourceReference]?
    @State private var moves: [ResourceReference: ActionDraft] = [:]

    var body: some View {
        ForEach(resources) { EvidenceRow(resource: $0, move: moves[$0.reference]) }
        // A row of its own: a task on a `ForEach` without rows never runs.
        if loaded != references {
            ProgressView().task(id: references) { await load() }
        } else if resources.isEmpty, !references.isEmpty {
            Text("No longer available.").foregroundStyle(.secondaryText)
        }
    }

    private func load() async {
        let wanted = references
        let found = await services.resources(wanted)
        guard !Task.isCancelled else { return }
        resources = found
        moves = Dictionary(found.compactMap { resource in
            services.moveDraft(for: resource.reference).map { (resource.reference, $0) }
        }, uniquingKeysWith: { first, _ in first })
        loaded = wanted
    }
}

private struct EvidenceRow: View {
    let resource: Resource
    /// Set for an event that can be moved.
    let move: ActionDraft?
    @State private var isOpen = false
    @State private var isMoving = false

    var body: some View {
        HStack {
            Button { isOpen = true } label: { ResourceRow(resource: resource).frame(maxWidth: .infinity, alignment: .leading) }
                .tint(.primary)
                .accessibilityHint("Opens the original")
                .sheet(isPresented: $isOpen) { OriginalView(resource: resource) }
            if let move {
                Button("Move", systemImage: "calendar.badge.clock") { isMoving = true }
                    .labelStyle(.iconOnly)
                    .sheet(isPresented: $isMoving) { ApprovalView(title: "Move Event", draft: move) }
            }
        }
        // Without this, a tap on the row would press both.
        .buttonStyle(.borderless)
    }
}

/// Shows the original item from the app that owns it.
struct OriginalView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(\.dismiss) private var dismiss
    let resource: Resource

    var body: some View {
        switch resource.reference.source {
        case .photos: framed { PhotoOriginal(resource: resource) }
        case .files: framed { FileOriginal(resource: resource) }
        case .nativeCalendar:
            if let event = services.calendar.event(resource.reference.identifier) {
                EventOriginal(event: event) { dismiss() }.ignoresSafeArea()
            } else {
                framed { missing("This event has changed or been deleted.") }
            }
        case .gmail, .googleCalendar, .googleDrive, .googleTasks, .googleContacts: framed { GoogleOriginal(resource: resource) }
        }
    }

    private func missing(_ text: String) -> some View {
        ContentUnavailableView("Not Available", systemImage: "questionmark.folder", description: Text(text))
    }

    private func framed(@ViewBuilder _ content: () -> some View) -> some View {
        NavigationStack {
            content()
                .navigationTitle(resource.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
        }
    }
}

/// What is known about an item in a Google account, and the way to it.
private struct GoogleOriginal: View {
    let resource: Resource

    private var dateLabel: String {
        switch resource.kind {
        case .event: "When"
        case .message: "Received"
        case .task: "Due"
        default: "Changed"
        }
    }

    var body: some View {
        ThemedList {
            Section {
                Text(resource.title)
                if let sender = resource.details["from"] { LabeledContent("From", value: sender) }
                if let email = resource.details["email"] { LabeledContent("Email") { Text(email).textSelection(.enabled) } }
                if resource.created != nil { LabeledContent(dateLabel, value: resource.when) }
                if let owner = resource.details["owner"] { LabeledContent("Owner", value: owner) }
                if let files = resource.details["attachments"] { LabeledContent("Attached", value: files) }
                if let place = resource.details["location"], !place.isEmpty { LabeledContent("Where", value: place) }
                LabeledContent("Account", value: resource.reference.account)
            }
            if let notes = resource.details["notes"], !notes.isEmpty {
                Section("Notes") { Text(notes).textSelection(.enabled) }
            }
            if let url = resource.details["url"].flatMap(URL.init) {
                Section { Link("Open in \(resource.reference.source.name)", destination: url) }
            }
        }
    }
}

private struct PhotoOriginal: View {
    @Environment(Services.self) private var services
    let resource: Resource
    @State private var similar: [Resource] = []
    @State private var image: CGImage?
    @State private var isMissing = false

    var body: some View {
        VStack(alignment: .leading) {
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFit()
                    .accessibilityElement()
                    .accessibilityLabel("\(resource.kind.name), \(resource.when)")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if isMissing {
                ContentUnavailableView(
                    "Not Available", systemImage: "photo", description: Text("This item was deleted or can’t be downloaded."))
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Text([resource.when, resource.details["albums"]].compactMap(\.self).joined(separator: " · "))
                .font(.subheadline).foregroundStyle(.secondaryText).padding()
            if !similar.isEmpty {
                Text("Similar Photos").font(.headline).padding(.horizontal)
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 6) {
                        ForEach(similar) { photo in
                            NavigationLink { PhotoOriginal(resource: photo) } label: {
                                PhotoThumbnail(identifier: photo.reference.identifier, side: 84)
                            }
                            .accessibilityLabel("\(photo.kind.name), \(photo.when)")
                        }
                    }
                    .padding(.horizontal)
                }
                .frame(height: 90)
                .scrollIndicators(.hidden)
            }
        }
        .task { similar = await services.photos(similarTo: resource.reference) }
        .task {
            // The user opened this one, so getting it from iCloud is what they asked for.
            if let asset = PhotoSource.assets([resource.reference.identifier]).first {
                image = await PhotoSource.image(asset, side: 2_048, allowsNetwork: true)
            }
            isMissing = image == nil
        }
    }
}

private struct FileOriginal: View {
    @Environment(AppModel.self) private var model
    let resource: Resource
    @State private var url: URL?
    @State private var scoped: URL?
    @State private var problem: String?

    var body: some View {
        Group {
            if let url {
                QuickLookView(url: url).ignoresSafeArea(edges: .bottom)
            } else if let problem {
                ContentUnavailableView("Not Available", systemImage: "doc", description: Text(problem))
            } else {
                ProgressView()
            }
        }
        .onAppear(perform: open)
        .onDisappear { scoped?.stopAccessingSecurityScopedResource() }
    }

    private func open() {
        guard url == nil else { return }
        guard let root = model.folders.first(where: { $0.id.uuidString == resource.reference.account })?.url else {
            problem = FileSource.Problem.folderUnavailable.localizedDescription
            return
        }
        // Stays open while the preview is on screen.
        if root.startAccessingSecurityScopedResource() { scoped = root }
        do {
            let file = try FileSource.file(resource.reference.identifier, in: root)
            guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else {
                throw FileSource.Problem.missing(resource.title)
            }
            url = file
        } catch { problem = error.localizedDescription }
    }
}

private struct QuickLookView: UIViewControllerRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator { Coordinator(url: url) }

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: QLPreviewController, context: Context) {}

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem { url as NSURL }
    }
}

private struct EventOriginal: UIViewControllerRepresentable {
    let event: EKEvent
    let done: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    func makeUIViewController(context: Context) -> UINavigationController {
        let controller = EKEventViewController()
        controller.event = event
        controller.allowsEditing = true
        controller.delegate = context.coordinator
        return UINavigationController(rootViewController: controller)
    }

    func updateUIViewController(_ controller: UINavigationController, context: Context) {}

    final class Coordinator: NSObject, EKEventViewDelegate {
        let done: () -> Void
        init(done: @escaping () -> Void) { self.done = done }
        func eventViewController(_ controller: EKEventViewController, didCompleteWith action: EKEventViewAction) { done() }
    }
}
