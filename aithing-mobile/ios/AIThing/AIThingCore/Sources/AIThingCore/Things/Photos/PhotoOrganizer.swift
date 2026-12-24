import Foundation

extension Organizer {
    /// Identical bytes, which is exact evidence.
    public static func duplicatePhotos(_ photos: [Resource]) -> [Suggestion] {
        exactGroups(photos).map { group in
            let extras = Array(group.dropFirst()).map(\.reference)
            return Suggestion(
                key: key("duplicate-photos", extras), kind: .duplicatePhotos,
                title: extras.count == 1 ? "1 duplicate photo" : "\(extras.count) duplicate photos",
                reason: "These are identical copies. The oldest one is kept.",
                confidence: .certain, evidence: group.map(\.reference), action: .deletePhotos(extras))
        }
    }

    /// Photos taken close together that look alike. Only a similarity, so nothing is
    /// preselected for deletion: the user picks.
    public static func similarPhotos(
        _ photos: [Resource], vectors: [ResourceReference: [Float]],
        threshold: Float = 0.94, window: TimeInterval = 120
    ) -> [Suggestion] {
        let sorted = photos.filter { $0.kind == .photo && $0.created != nil && vectors[$0.reference] != nil }
            .sorted { $0.created! < $1.created! }
        var groups: [[Resource]] = []
        for photo in sorted {
            if let last = groups.last?.last,
               photo.created!.timeIntervalSince(last.created!) <= window,
               photo.contentHash == nil || photo.contentHash != last.contentHash,
               dot(vectors[photo.reference]!, vectors[last.reference]!) >= threshold {
                groups[groups.count - 1].append(photo)
            } else {
                groups.append([photo])
            }
        }
        return groups.filter { $0.count > 1 }.map { group in
            Suggestion(
                key: key("similar-photos", group.map(\.reference)), kind: .similarPhotos,
                title: "\(group.count) similar photos",
                reason: "They were taken within minutes of each other and look alike. Check before removing any.",
                confidence: .likely, evidence: group.map(\.reference))
        }
    }

    /// Measured on photos blurred on purpose: sharp ones score up to 0.25, and ones that
    /// are plainly out of focus 0.65 and more.
    public static func blurryPhotos(_ photos: [Resource], threshold: Double = 0.7) -> [Suggestion] {
        let blurry = photos.filter { $0.kind == .photo && ($0.blur ?? 0) >= threshold }
        guard blurry.count >= 3 else { return [] }
        let shown = Array(blurry.prefix(60)).map(\.reference)
        return [Suggestion(
            key: key("blurry", shown), kind: .blurryPhotos, title: "\(shown.count) photos may be blurry",
            reason: "They have very little sharp detail. Some may be blurry on purpose.",
            confidence: .possible, evidence: shown)]
    }

    /// Groups photos taken away from where most photos are taken, in the order they were taken.
    static func away(_ photos: [Resource]) -> [[Resource]] {
        let located = photos.filter { $0.kind == .photo && $0.latitude != nil && $0.longitude != nil && $0.created != nil }
            .sorted { $0.created! < $1.created! }
        struct Cell: Hashable { let x, y: Int }
        let cells = Dictionary(grouping: located) {
            Cell(x: Int(($0.latitude! * 2).rounded()), y: Int(($0.longitude! * 2).rounded()))
        }
        // Home is the area with photos on the most different days, not the most photos.
        guard let home = cells.max(by: { days($0.value) < days($1.value) }), days(home.value) >= 5 else { return [] }
        let center = (home.value.map { $0.latitude! }.reduce(0, +) / Double(home.value.count),
                      home.value.map { $0.longitude! }.reduce(0, +) / Double(home.value.count))

        var groups: [[Resource]] = []
        for photo in located where kilometers(center, (photo.latitude!, photo.longitude!)) > 100 {
            if let last = groups.last?.last, photo.created!.timeIntervalSince(last.created!) < 36 * 3_600 {
                groups[groups.count - 1].append(photo)
            } else {
                groups.append([photo])
            }
        }
        return groups
    }

    /// An album for each time away.
    public static func trips(
        _ photos: [Resource], events: [Resource] = [], albums: [PhotoAlbum] = [], minimum: Int = 8
    ) -> [Suggestion] {
        away(photos).filter { group in group.count >= minimum && !albums.contains { $0.covers(group) } }.map { group in
            let start = group.first!.created!, end = group.last!.created!
            let event = events.filter { event in
                guard let from = event.created, let to = event.ends else { return false }
                return from < end && to > start && to.timeIntervalSince(from) >= 86_400
            }.first
            let dates = (start..<max(end, start.addingTimeInterval(1)))
                .formatted(.interval.month(.abbreviated).day().year())
            let name = event?.title ?? "Trip, \(dates)"
            let references = group.map(\.reference)
            return Suggestion(
                // Later photos from the same trip shouldn't bring back a dismissed album.
                key: "trip|\(Int(start.timeIntervalSince1970 / 86_400))", kind: .album,
                title: "Make an album: \(name)",
                reason: "\(group.count) photos taken away from your usual area, \(dates)."
                    + (event == nil ? "" : " The name comes from your calendar."),
                confidence: .likely, evidence: references + (event.map { [$0.reference] } ?? []),
                action: .createAlbum(named: name, photos: references))
        }
    }

    /// Photos that could be identical, going by what is known without reading them in full.
    public static func possibleCopies(
        _ photos: [Resource], vectors: [ResourceReference: [Float]]
    ) -> [Resource] {
        var found: [ResourceReference: Resource] = [:]
        let bySize = Dictionary(grouping: photos) { "\($0.details["width"] ?? "")x\($0.details["height"] ?? "")" }
        for group in bySize.values where group.count > 1 {
            for same in Dictionary(grouping: group, by: { $0.created }).values where same.count > 1 {
                for photo in same { found[photo.reference] = photo }
            }
            // Identical pixels measure exactly the same.
            for same in Dictionary(grouping: group.filter { $0.blur != nil }, by: \.blur).values where same.count > 1 {
                for photo in same { found[photo.reference] = photo }
            }
            // Comparing every pair gets slow, so very common sizes rely on capture time.
            guard group.count <= 1_500 else { continue }
            let known = group.compactMap { photo in vectors[photo.reference].map { (photo, $0) } }
            for i in known.indices {
                for j in known.index(after: i)..<known.endIndex where zip(known[i].1, known[j].1).reduce(0, { $0 + $1.0 * $1.1 }) > 0.995 {
                    found[known[i].0.reference] = known[i].0
                    found[known[j].0.reference] = known[j].0
                }
            }
        }
        return Array(found.values)
    }
}
