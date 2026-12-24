import Foundation

extension PhotosThing {
    /// Copies are one thing to do, however many groups there are. Look-alikes are two: the
    /// recent ones, which are easy to judge, and all the others.
    public func offers(from suggestions: [Suggestion], in context: OfferContext) -> [Offer] {
        let copies = suggestions.filter { $0.kind == .duplicatePhotos }, alike = suggestions.filter { $0.kind == .similarPhotos }
        let month = context.now.addingTimeInterval(-30 * 86_400)
        func newest(_ suggestion: Suggestion) -> Date {
            context.resources(suggestion.evidence).map(PhotoReview.added).max() ?? .distantPast
        }
        let sorted = alike.map { ($0, newest($0)) }.sorted { $0.1 > $1.1 }
        let recent = sorted.filter { $0.1 > month }, older = sorted.filter { $0.1 <= month }
        return [
            self.copies(copies.sorted { newest($0) > newest($1) }, context),
            self.alike(recent, isRecent: true, context), self.alike(older, isRecent: false, context),
        ].compactMap(\.self) + suggestions.filter { ![.duplicatePhotos, .similarPhotos].contains($0.kind) }.map { single($0, context) }
    }

    private func copies(_ groups: [Suggestion], _ context: OfferContext) -> Offer? {
        let extras = groups.flatMap { $0.action?.targets ?? [] }
        guard !extras.isEmpty else { return nil }
        return Offer(
            id: "photos.duplicates", thing: id, feature: .duplicatePhotos,
            title: extras.count == 1 ? "1 identical copy" : "\(extras.count.formatted()) identical copies",
            detail: "\(contract.name), \(context.size(extras) ?? (groups.count == 1 ? "in 1 group" : "in \(groups.count) groups"))",
            reason: "Exactly the same photo, saved more than once. The oldest of each stays.",
            items: groups.flatMap(\.evidence), suggestions: groups, draft: .deletePhotos(extras),
            heading: .init("Identical copies", "The oldest stays. Tap a copy to keep it too."))
    }

    private func alike(_ groups: [(suggestion: Suggestion, newest: Date)], isRecent: Bool, _ context: OfferContext) -> Offer? {
        guard let first = groups.first else { return nil }
        let photos = groups.flatMap(\.suggestion.evidence), count = photos.count.formatted()
        let taken = context.resources(first.suggestion.evidence).compactMap(\.created).max().map { " \(onDay($0, context))" } ?? ""
        return Offer(
            id: isRecent ? "photos.similar.recent" : "photos.similar.older", thing: id, feature: .similarPhotos,
            title: "\(count) \(isRecent ? "recent" : "older") photos look alike",
            detail: "\(contract.name), \(groups.count == 1 ? "taken within minutes of each other" : "in \(groups.count) groups")",
            reason: groups.count == 1
                ? "Taken within minutes of each other\(taken)." : "In \(groups.count) groups. The latest are from\(taken.replacingOccurrences(of: " on ", with: " ")).",
            items: photos, suggestions: groups.map(\.suggestion), draft: .deletePhotos([]),
            heading: .init("\(count) look alike", "Tap the ones to delete."))
    }

    private func onDay(_ date: Date, _ context: OfferContext) -> String {
        let day = context.day(date)
        return ["today", "yesterday", "tomorrow"].contains(day) ? day : "on \(day)"
    }

    private func single(_ suggestion: Suggestion, _ context: OfferContext) -> Offer {
        let photos = suggestion.action?.targets ?? suggestion.evidence, count = photos.count.formatted()
        let period = context.period(photos).map { " from \($0)" } ?? ""
        switch (suggestion.kind, suggestion.action?.call.tool) {
        case (.blurryPhotos, _):
            return offer(
                suggestion, detail: "choose which to delete", draft: .deletePhotos([]),
                heading: .init("\(count) may be blurry", "Some may be blurry on purpose. Tap the ones to delete."))
        case (_, .createAlbum?):
            return offer(suggestion, detail: "\(count)\(period)", heading: .init("New album", suggestion.reason))
        case (_, .addToAlbum?):
            return offer(suggestion, detail: "\(count)\(period)", heading: .init(suggestion.title, suggestion.reason))
        case (_, nil):
            return offer(
                suggestion, detail: "choose which to delete", draft: .deletePhotos([]),
                heading: .init(suggestion.title, suggestion.reason + " Tap the ones to delete."))
        default: return offer(suggestion)
        }
    }

    /// Groups that lost a photo are done. So are copies that the user chose to keep, but
    /// look-alikes nobody touched wait for another time.
    public func settled(_ offer: Offer, by draft: ActionDraft) -> [Suggestion.ID: Suggestion.Status] {
        let gone = Set(draft.targets)
        var settled: [Suggestion.ID: Suggestion.Status] = [:]
        for suggestion in offer.suggestions {
            if [.duplicatePhotos, .similarPhotos].contains(suggestion.kind), gone.isDisjoint(with: suggestion.evidence) {
                if suggestion.kind == .duplicatePhotos { settled[suggestion.id] = .kept }
            } else { settled[suggestion.id] = .accepted }
        }
        return settled
    }
}

/// Which of several look-alikes is the sharpest, from what was measured while reading them.
public enum Sharpness {
    /// Nil if any wasn't measured, or the best two are too close to tell.
    public static func best(_ photos: [Resource]) -> ResourceReference? {
        let measured = photos.compactMap { photo in photo.blur.map { (photo.reference, $0) } }.sorted { $0.1 < $1.1 }
        guard measured.count == photos.count, measured.count > 1, measured[1].1 - measured[0].1 >= 0.03 else { return nil }
        return measured[0].0
    }
}
