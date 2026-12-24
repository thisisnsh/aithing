import AIThingCore
import SwiftUI

struct FilesInterface: ThingInterface {
    let module: any ThingModule = FilesThing()

    func summary(_ data: ThingData) -> String? {
        let count = data.count(.files), folders = data.folderCount
        guard folders > 0 else { return nil }
        return "\(count == 1 ? "1 file" : "\(count.formatted()) files") in \(folders == 1 ? "1 folder" : "\(folders) folders")"
    }

    let examples = ["What’s left to pay on my rental?", "Which files mention insurance?", "Find my latest PDF"]

    /// Files on this iPhone only. Drive can't be changed.
    func actions(for items: [Resource], _ data: ThingData) -> [ItemAction] {
        guard items.count == 1, let file = items.first, file.reference.source == .files else { return [] }
        return [ItemAction(label: "Rename", symbol: "pencil", request: ReviewRequest(
            title: "Rename file", detail: file.title, draft: .rename(file.reference, to: file.title)))]
    }

    func element(_ context: ElementContext) -> AnyView? {
        if context.place == .source { return context.resources.first.map { FileCard(file: $0, data: context.data).erased } }
        guard context.place == .review else { return nil }
        guard let draft = context.draft else { return CopiesList(context: context).erased }
        switch draft.wrappedValue.call.tool {
        case .renameFile: return RenameReview(context: context, draft: draft).erased
        case .moveFile: return PlaceReview(context: context, draft: draft).erased
        case .moveFiles: return MovesReview(context: context, draft: draft).erased
        default: return nil
        }
    }
}
