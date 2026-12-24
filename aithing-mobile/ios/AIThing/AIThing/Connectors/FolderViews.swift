import AIThingCore
import QuickLook
import SwiftUI

extension FoldersConnector {
    var isPicked: Bool { true }
    func original(_ item: Resource, close: @escaping () -> Void) -> AnyView? { FileOriginal(resource: item).erased }
    var options: AnyView? { FoldersGroup().erased }
}

/// The folders AI Thing may read, and a way to add one.
struct FoldersGroup: View {
    @Environment(AppModel.self) private var model
    @State private var connecting: SourceKind?
    @State private var removing: FolderAccess.Entry?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GroupTitle("Folders")
            CardGroup {
                ForEach(model.folders) { entry in
                    FolderRow(name: entry.folder.name, isReachable: entry.isReachable, id: entry.id, again: { connecting = .files }) { removing = entry }
                }
                Button { connecting = .files } label: { LinkRow(title: "Add Folder", symbol: "plus", isStrong: true, hasChevron: false) }.buttonStyle(.row)
            }
            Note("AI Thing can only reach folders you add here. It reads PDF, Word, text, Markdown, CSV and RTF files, and lists others by name.")
        }
        .connects($connecting)
        .confirmationDialog(
            "Remove \(removing?.folder.name ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            titleVisibility: .visible, presenting: removing
        ) { entry in
            Button("Remove", role: .destructive) { model.removeFolder(entry.id) }
        } message: { _ in Text("AI Thing forgets what it read there. The folder and its files stay as they are.") }
    }
}

private struct FolderRow: View {
    @Environment(Services.self) private var services
    let name: String
    let isReachable: Bool
    let id: AuthorizedFolder.ID
    let again: () -> Void
    let remove: () -> Void
    @State private var count: Int?

    var body: some View {
        ItemRow(title: name, detail: isReachable ? count.map { $0 == 1 ? "1 file" : "\($0.formatted()) files" } : "It can’t be opened. Add it again.") {
            HStack(spacing: 0) {
                if !isReachable { Button("Add", action: again).buttonStyle(.soft) }
                Menu("Options for \(name)", systemImage: "ellipsis") { Button("Remove", systemImage: "minus.circle", role: .destructive, action: remove) }
                    .labelStyle(.iconOnly).frame(width: 44, height: 44).contentShape(.rect)
            }
        }
        .problem(!isReachable)
        .task(id: services.indexer.lastFinished) { count = try? await services.library.count(source: .files, account: id.uuidString) }
    }
}

struct FileOriginal: View {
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
                EmptyNote(symbol: "doc", title: "Not available", detail: "\(problem)").padding(20)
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
