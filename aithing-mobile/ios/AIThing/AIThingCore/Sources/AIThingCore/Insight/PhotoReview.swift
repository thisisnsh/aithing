import Foundation

/// Many groups of copies or look-alikes, gone through at once. Nothing is deleted here:
/// what the user selects becomes one change to approve.
public struct PhotoReview: Equatable, Sendable {
    public enum Scope: String, CaseIterable, Codable, Sendable {
        /// Copies and look-alikes among photos that are new since the last review.
        case recent
        case duplicates
        case similar
    }

    public struct Group: Identifiable, Equatable, Sendable {
        /// The suggestion this comes from, so a decision here counts there too.
        public let id: Suggestion.ID
        /// Oldest first.
        public let photos: [ResourceReference]
        /// Identical bytes. Look-alikes are never selected in advance.
        public let isExact: Bool
    }

    public let scope: Scope
    public private(set) var groups: [Group]
    public private(set) var selected: Set<ResourceReference> = []

    public init(_ scope: Scope, groups: [Group]) {
        self.scope = scope
        self.groups = groups
        for group in groups where group.isExact { selected.formUnion(group.photos.dropFirst()) }
    }

    /// Groups from the suggestions still open. A photo appears in one group only, and a
    /// recent review needs at least one new photo in the group.
    public static func make(
        _ scope: Scope, from suggestions: [Suggestion], photos: [ResourceReference: Resource], lastReview: Date?, now: Date = .now
    ) -> PhotoReview {
        let since = lastReview ?? now.addingTimeInterval(-30 * 86_400)
        var used: Set<ResourceReference> = []
        let kinds: [SuggestionKind] = switch scope {
        case .recent: [.duplicatePhotos, .similarPhotos]
        case .duplicates: [.duplicatePhotos]
        case .similar: [.similarPhotos]
        }
        var groups: [Group] = []
        for kind in kinds {
            for suggestion in suggestions where suggestion.kind == kind {
                let found = suggestion.evidence.filter { photos[$0] != nil && !used.contains($0) }
                guard found.count > 1 else { continue }
                if scope == .recent, !found.contains(where: { added(photos[$0]!) > since }) { continue }
                used.formUnion(found)
                groups.append(Group(id: suggestion.id, photos: found, isExact: kind == .duplicatePhotos))
            }
        }
        // The newest first, because those are easiest to remember.
        func newest(_ group: Group) -> Date { group.photos.compactMap { photos[$0]?.created }.max() ?? .distantPast }
        return PhotoReview(scope, groups: groups.sorted { newest($0) > newest($1) })
    }

    /// Photos doesn't say when an item was added. A saved or received one counts as
    /// changed at that moment, even if it was taken long ago.
    static func added(_ photo: Resource) -> Date {
        max(photo.created ?? .distantPast, photo.modified ?? .distantPast)
    }

    /// Selects a photo or leaves it out. One of every group always stays: in a group of
    /// copies, picking the last one left keeps the oldest other one instead. Returns
    /// false if nothing changed.
    @discardableResult
    public mutating func toggle(_ photo: ResourceReference) -> Bool {
        guard let group = groups.first(where: { $0.photos.contains(photo) }) else { return false }
        if selected.remove(photo) != nil { return true }
        if group.photos.allSatisfy({ $0 == photo || selected.contains($0) }) {
            guard group.isExact, let other = group.photos.first(where: { $0 != photo }) else { return false }
            selected.remove(other)
        }
        selected.insert(photo)
        return true
    }

    /// Keeps this photo and selects the rest of its group.
    public mutating func keepOnly(_ photo: ResourceReference) {
        guard let group = groups.first(where: { $0.photos.contains(photo) }) else { return }
        selected.formUnion(group.photos)
        selected.remove(photo)
    }

    /// Takes a group out of the review with nothing of it selected.
    public mutating func keepAll(_ id: Group.ID) {
        guard let group = groups.first(where: { $0.id == id }) else { return }
        selected.subtract(group.photos)
        groups.removeAll { $0.id == id }
    }

    /// The selected photos in the order they're shown.
    public var deletions: [ResourceReference] { groups.flatMap(\.photos).filter(selected.contains) }

    /// After a change: photos that are gone leave, and so do groups with one photo left.
    /// Returns the groups that are settled.
    public mutating func remove(_ gone: Set<ResourceReference>) -> [Group.ID] {
        var settled: [Group.ID] = []
        groups = groups.compactMap { group in
            let left = group.photos.filter { !gone.contains($0) }
            guard left.count > 1 else {
                settled.append(group.id)
                return nil
            }
            return left.count == group.photos.count ? group : Group(id: group.id, photos: left, isExact: group.isExact)
        }
        selected.subtract(gone)
        return settled
    }
}
