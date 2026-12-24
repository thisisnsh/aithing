import AIThingCore
import SwiftUI

/// The first lines of a file, as they are in it.
struct FilePage: View {
    let text: String

    private var lines: [String] {
        text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let first = lines.first {
                Text(first).font(.headline).lineLimit(2)
                Text(lines.dropFirst().prefix(4).joined(separator: "\n")).font(.subheadline).lineLimit(5)
            } else { Text("This file has no text that could be read.").font(.subheadline).foregroundStyle(.gray) }
            // There is more, but it doesn't help to tell what the file is.
            if lines.count > 5 {
                ForEach([1, 0.92, 0.7], id: \.self) { width in
                    Capsule().fill(Color(white: 0.89)).frame(height: 6).containerRelativeFrame(.horizontal) { length, _ in max(0, length - 88) * width }
                }
                .padding(.top, 3).accessibilityHidden(true)
            }
        }
        // Paper stays white in dark mode.
        .foregroundStyle(Color(white: 0.1))
        .padding(24).frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: .rect(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(.black.opacity(0.12), lineWidth: 0.7) }
        .shadow(color: .black.opacity(0.12), radius: 20, y: 12)
        .accessibilityElement(children: .combine).accessibilityLabel("The file starts with: \(lines.prefix(5).joined(separator: ". "))")
    }
}

/// The first lines of a file, as small as they fit on a card.
struct FileCard: View {
    let file: Resource
    let data: ThingData
    @State private var lines: [String] = []

    var body: some View {
        SmallCard(title: lines.first ?? file.title, lines: lines.isEmpty ? [file.details["owner"]].compactMap(\.self) : Array(lines.dropFirst()))
            .task {
                let text = await data.text(of: file.reference, limit: 400)
                lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            }
    }
}

struct RenameReview: View {
    let context: ElementContext
    @Binding var draft: ActionDraft
    @State private var text: String?

    init(context: ElementContext, draft: Binding<ActionDraft>) {
        self.context = context
        _draft = draft
    }

    private var type: String { URL(filePath: draft.targets.first?.identifier ?? "").pathExtension }
    private var losesType: Bool {
        !type.isEmpty && !draft.text("name").isEmpty && URL(filePath: draft.text("name")).pathExtension.lowercased() != type.lowercased()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let text { FilePage(text: text) } else { LoadingRow("Opening the file") }
            VStack(alignment: .leading, spacing: 12) {
                TextField("New name", text: Binding(get: { draft.text("name") }, set: { draft = draft.setting("name", to: .string($0)) }))
                    .submitLabel(.done).autocorrectionDisabled().field()
                if losesType { Problem("Keep .\(type) at the end, or the file may not open.") }
                Text("\(context.offer == nil ? "" : "The name comes from its first line. ")You can undo this in Activity.")
                    .font(.subheadline).foregroundStyle(.secondaryText).padding(.horizontal, 2)
            }
        }
        .task {
            guard text == nil, let file = draft.targets.first else { return }
            text = await context.data.text(of: file, limit: 1_200)
        }
    }
}

/// Files that go into a folder together, each with its old and its new place.
struct MovesReview: View {
    let context: ElementContext
    @Binding var draft: ActionDraft

    init(context: ElementContext, draft: Binding<ActionDraft>) {
        self.context = context
        _draft = draft
    }

    private var parent: String { FileMoves.directory(of: draft.text("directory")) }
    private var name: Binding<String> {
        Binding {
            draft.text("directory").split(separator: "/", omittingEmptySubsequences: false).last.map(String.init) ?? ""
        } set: { new in
            // A slash would make another folder inside.
            let name = new.replacingOccurrences(of: "/", with: "-")
            draft = draft.setting("directory", to: .string(parent.isEmpty ? name : "\(parent)/\(name)"))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Folder name", text: name).submitLabel(.done).field()
            Text("\(draft.targets.count) \(draft.targets.count == 1 ? "file" : "files"). Tap one to leave it where it is.")
                .font(.subheadline).foregroundStyle(.secondaryText).contentTransition(.numericText()).padding(.horizontal, 2)
            CardGroup {
                ForEach(context.items, id: \.self) { file in
                    let isIn = draft.targets.contains(file), directory = FileMoves.directory(of: file.identifier)
                    Button {
                        draft = draft.setting(targets: context.items.filter { $0 == file ? !isIn : draft.targets.contains($0) }, in: "files")
                    } label: {
                        ItemRow(
                            title: file.identifier.split(separator: "/").last.map(String.init) ?? file.identifier,
                            detail: isIn ? "\(directory.isEmpty ? "To" : "From \(directory) to") \(draft.text("directory"))" : "Stays where it is"
                        ) { ChoiceMark(isOn: isIn) }
                    }
                    .buttonStyle(.row).accessibilityAddTraits(isIn ? .isSelected : [])
                }
            }
        }
        .sensoryFeedback(.selection, trigger: draft.targets)
    }
}

/// Where one file goes, out of the folders that are there.
struct PlaceReview: View {
    let context: ElementContext
    @Binding var draft: ActionDraft
    @State private var places: [String]?

    init(context: ElementContext, draft: Binding<ActionDraft>) {
        self.context = context
        _draft = draft
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let places {
                CardGroup {
                    ForEach(places, id: \.self) { place in
                        let isOn = draft.text("directory") == place, parent = FileMoves.directory(of: place)
                        Button { draft = draft.setting("directory", to: .string(place)) } label: {
                            ItemRow(
                                title: place.isEmpty ? "Not in a folder" : place.split(separator: "/").last.map(String.init) ?? place,
                                detail: place.isEmpty ? nil : parent.isEmpty ? nil : "In \(parent)", leading: RowSymbol(place.isEmpty ? "tray" : "folder")
                            ) { ChoiceMark(isOn: isOn) }
                        }
                        .buttonStyle(.row).accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
            } else { LoadingRow("Reading the folder") }
        }
        .task { if let file = draft.targets.first { places = await context.data.places(for: file) } }
        .sensoryFeedback(.selection, trigger: draft.text("directory"))
    }
}

/// Files with the same contents, to look at. The shell adds nothing to approve.
struct CopiesList: View {
    @Environment(Router.self) private var router
    let context: ElementContext
    @State private var files: [ResourceReference: Resource]?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let files {
                let groups = (context.offer?.suggestions ?? []).map { $0.evidence.compactMap { files[$0] } }.filter { $0.count > 1 }
                if groups.isEmpty { EmptyNote(symbol: "checkmark", title: "Nothing left to look at", detail: "The others are gone already.") }
                ForEach(groups, id: \.first?.reference) { group in
                    GroupTitle("\(group.count) copies")
                    CardGroup {
                        ForEach(group) { file in
                            let directory = FileMoves.directory(of: file.reference.identifier)
                            ItemRow(
                                title: file.title, detail: ([file.details["folder"] ?? ""] + directory.split(separator: "/").map(String.init)).joined(separator: ", "),
                                leading: RowSymbol(file.kind.symbol))
                                .accessibilityElement(children: .combine)
                        }
                    }
                }
            } else { LoadingRow("Loading") }
        }
        .task { files = Dictionary(await context.data.resources(context.items).map { ($0.reference, $0) }, uniquingKeysWith: { $1 }) }
    }
}

private struct FileReviewPreview: View {
    @State var draft: ActionDraft
    var body: some View {
        let context = ElementContext(place: .review, data: PreviewData.data(.files), items: draft.targets, draft: $draft)
        SheetPage(title: draft.call.tool == .renameFile ? "Rename file" : "Move files", detail: "scan_0042.pdf, in Documents") {
            if draft.call.tool == .renameFile {
                FilePage(text: "Rental agreement 2026\nThis agreement is made on January 1, 2026 between the owner and the tenant.\nA\nB\nC\nD").padding(.bottom, 18)
                RenameReview(context: context, draft: $draft)
            } else { MovesReview(context: context, draft: $draft) }
        } bottom: { Button("Continue") {}.buttonStyle(.main) }
    }
}

private let previewFiles = ["Lease.pdf", "Inventory.pdf", "Deposit.pdf"].map { ResourceReference(source: .files, account: "1", identifier: $0) }
#Preview("Rename") { FileReviewPreview(draft: .rename(previewFiles[0], to: "Rental agreement 2026.pdf")).previewed() }
#Preview("Move") { FileReviewPreview(draft: .move(previewFiles, together: "Apartment")).previewed() }
#Preview("Rename, dark") { FileReviewPreview(draft: .rename(previewFiles[0], to: "Rental agreement 2026.pdf")).previewed().preferredColorScheme(.dark) }
