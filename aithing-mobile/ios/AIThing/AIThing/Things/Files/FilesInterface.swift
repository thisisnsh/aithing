import AIThingCore
import SwiftUI

struct FilesInterface: ThingInterface {
    let module: any ThingModule = FilesThing()

    func summary(_ data: ThingData) -> String? {
        let count = data.count(.files), folders = data.folderCount
        guard folders > 0 else { return nil }
        return "\(count == 1 ? "1 file" : "\(count.formatted()) files") in \(folders == 1 ? "1 folder" : "\(folders) folders")"
    }

    func element(_ context: ElementContext) -> AnyView? {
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
