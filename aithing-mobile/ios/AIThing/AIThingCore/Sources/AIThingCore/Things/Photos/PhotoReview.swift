import Foundation

/// Many groups of copies or look-alikes, gone through at once. Holds the groups only: what is
/// selected is the change that waits for approval.
public struct PhotoReview: Equatable, Sendable {
    public struct Group: Identifiable, Equatable, Sendable {
        /// The suggestion this comes from.
        public let id: Suggestion.ID
        /// Oldest first.
        public let photos: [ResourceReference]
        /// Identical bytes.
        public let isExact: Bool
    }

    public let groups: [Group]

    /// A photo appears in one group only. Groups that are down to one photo, because the
    /// others were deleted elsewhere, are done.
    public init(_ suggestions: [Suggestion], among photos: Set<ResourceReference>) {
        var used: Set<ResourceReference> = []
        groups = suggestions.compactMap { suggestion in
            let found = suggestion.evidence.filter { photos.contains($0) && !used.contains($0) }
            guard found.count > 1 else { return nil }
            used.formUnion(found)
            return Group(id: suggestion.id, photos: found, isExact: suggestion.kind == .duplicatePhotos)
        }
    }

    /// The selected photos in the order they're shown, with one of every group left out.
    public func valid(_ selected: [ResourceReference]) -> [ResourceReference] {
        let selected = Set(selected)
        return groups.flatMap { group in
            let chosen = group.photos.filter(selected.contains)
            return chosen.count == group.photos.count ? Array(chosen.dropFirst()) : chosen
        }
    }

    /// Selects a photo or leaves it out. One of every group always stays: in a group of
    /// copies, picking the last one left keeps the oldest other one instead. Nil if the photo
    /// has to stay.
    public func toggling(_ photo: ResourceReference, in selected: [ResourceReference]) -> [ResourceReference]? {
        guard let group = groups.first(where: { $0.photos.contains(photo) }) else { return nil }
        var chosen = Set(selected)
        if chosen.remove(photo) == nil {
            if group.photos.allSatisfy({ $0 == photo || chosen.contains($0) }) {
                guard group.isExact, let other = group.photos.first(where: { $0 != photo }) else { return nil }
                chosen.remove(other)
            }
            chosen.insert(photo)
        }
        return valid(Array(chosen))
    }

    /// Everything but the sharpest of each group. Groups where that can't be told stay as they are.
    public func allButSharpest(_ sharpest: [Group.ID: ResourceReference], _ selected: [ResourceReference]) -> [ResourceReference] {
        var chosen = Set(selected)
        for group in groups {
            guard let best = sharpest[group.id] else { continue }
            chosen.formUnion(group.photos)
            chosen.remove(best)
        }
        return valid(Array(chosen))
    }

    /// Photos doesn't say when an item was added. A saved or received one counts as
    /// changed at that moment, even if it was taken long ago.
    static func added(_ photo: Resource) -> Date {
        max(photo.created ?? .distantPast, photo.modified ?? .distantPast)
    }
}
