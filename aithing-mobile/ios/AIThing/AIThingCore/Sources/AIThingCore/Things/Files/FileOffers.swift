import Foundation

extension FilesThing {
    public func offers(from suggestions: [Suggestion], in context: OfferContext) -> [Offer] {
        let copies = suggestions.filter { $0.kind == .duplicateFiles }
        return [self.copies(copies, context)].compactMap(\.self) + suggestions.filter { $0.kind != .duplicateFiles }.map { single($0, context) }
    }

    /// Only to look at, because AI Thing never deletes a file.
    private func copies(_ groups: [Suggestion], _ context: OfferContext) -> Offer? {
        guard !groups.isEmpty else { return nil }
        let extras = groups.reduce(0) { $0 + $1.evidence.count - 1 }
        return Offer(
            id: "files.duplicates", thing: id, feature: .duplicateFiles,
            title: extras == 1 ? "1 identical file" : "\(extras.formatted()) identical files",
            detail: "\(contract.name), \(groups.count == 1 ? "same as “\(context.resources(groups[0].evidence).first?.title ?? "another")”" : "in \(groups.count) groups")",
            reason: "Their contents are exactly the same.", items: groups.flatMap(\.evidence), suggestions: groups,
            heading: .init("Identical files", "AI Thing doesn’t delete files. Remove the ones you don’t need in Files."))
    }

    private func single(_ suggestion: Suggestion, _ context: OfferContext) -> Offer {
        guard let action = suggestion.action else { return offer(suggestion) }
        let files = context.resources(action.targets)
        switch suggestion.kind {
        case .fileName:
            guard let file = files.first else { return offer(suggestion) }
            let place = FileMoves.directory(of: file.reference.identifier).split(separator: "/").last.map(String.init) ?? file.details["folder"]
            return offer(
                suggestion, title: "Rename \(file.title)", detail: "to \(action.text("name"))",
                heading: .init("Rename file", ([file.title] + [place.map { "in \($0)" }].compactMap(\.self)).joined(separator: ", ")))
        case .fileGroup:
            let folder = action.text("directory").split(separator: "/").last.map(String.init) ?? ""
            let names = files.prefix(2).map { URL(filePath: $0.title).deletingPathExtension().lastPathComponent }
            let rest = action.targets.count - names.count
            return offer(
                suggestion, title: "Group \(action.targets.count) files into \(folder)",
                detail: rest > 0 ? "\(names.joined(separator: ", ")) and \(rest) more" : names.formatted(.list(type: .and)),
                heading: .init("Move files", suggestion.reason))
        default: return offer(suggestion)
        }
    }
}
