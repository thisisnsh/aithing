import Accelerate
import Foundation

/// An album in Photos and what's in it now.
public struct PhotoAlbum: Sendable {
    public let id: String
    public let name: String
    public let photos: Set<String>

    public init(id: String, name: String, photos: Set<String>) {
        self.id = id
        self.name = name
        self.photos = photos
    }

    /// Most of these photos are in it already.
    func covers(_ group: [Resource]) -> Bool {
        group.count { photos.contains($0.reference.identifier) } * 10 >= group.count * 6
    }
}

/// Words for what a group of look-alikes shows, compared with the photos by the search
/// model. Used only as a first idea for an album's name.
public enum AlbumLabel {
    public static let queries: [String: String] = [
        "Dogs": "a photo of a dog", "Cats": "a photo of a cat", "Birds": "a photo of a bird", "Food": "a photo of food on a plate",
        "Flowers": "a photo of flowers", "Beaches": "a photo of a beach", "Mountains": "a photo of mountains",
        "Sunsets": "a photo of a sunset", "Snow": "a photo of snow", "City": "a photo of city buildings",
        "Cars": "a photo of a car", "Children": "a photo of a child", "Concerts": "a photo of a concert stage",
        "Documents": "a photo of a paper document", "Art": "a photo of a painting", "Sports": "a photo of people playing sports",
        "Gardens": "a photo of a garden", "Forests": "a photo of a forest", "Lakes": "a photo of a lake", "Bikes": "a photo of a bicycle",
    ]
}

extension Organizer {
    // MARK: By event

    /// Photos taken during an event that doesn't repeat. Longer stays are trips.
    public static func eventAlbums(
        _ photos: [Resource], events: [Resource], albums: [PhotoAlbum] = [], minimum: Int = 8
    ) -> [Suggestion] {
        let sorted = photos.filter { $0.kind == .photo && $0.created != nil }.sorted { $0.created! < $1.created! }
        var used: Set<ResourceReference> = []
        let candidates = events.compactMap { event -> (event: Resource, photos: [Resource])? in
            guard let start = event.created, let end = event.ends, end.timeIntervalSince(start) < 2 * 86_400,
                  event.details["recurring"] != "true", event.details["declined"] != "true", event.details["canceled"] != "true"
            else { return nil }
            // People take photos while arriving and leaving.
            let from = start.addingTimeInterval(-1_800), to = end.addingTimeInterval(Schedule.isAllDay(event) ? 0 : 5_400)
            let during = sorted.filter { $0.created! >= from && $0.created! <= to }
            return during.count >= minimum ? (event, during) : nil
        }.sorted { $0.photos.count > $1.photos.count }
        return candidates.compactMap { event, during in
            let free = during.filter { !used.contains($0.reference) }
            guard free.count >= minimum, !albums.contains(where: { $0.covers(free) }) else { return nil }
            used.formUnion(free.map(\.reference))
            let day = event.created!.formatted(date: .abbreviated, time: .omitted)
            let references = free.map(\.reference)
            return Suggestion(
                key: "event-album|\(event.reference.identifier)", kind: .album, title: "Make an album: \(event.title)",
                reason: "\(free.count) photos taken during “\(event.title)” on \(day). The name comes from your calendar.",
                confidence: .likely, evidence: references + [event.reference],
                action: .createAlbum(named: event.title, photos: references))
        }
    }

    // MARK: By look

    /// Photos of the same kind of thing, taken on different days. `labels` holds the
    /// vectors for `AlbumLabel.queries`, if the search model has made them.
    public static func lookAlikeAlbums(
        _ photos: [Resource], vectors: [ResourceReference: [Float]], labels: [String: [Float]] = [:], albums: [PhotoAlbum] = [],
        threshold: Float = 0.86, minimum: Int = 12, limit: Int = 4
    ) -> [Suggestion] {
        let filed = albums.reduce(into: Set<String>()) { $0.formUnion($1.photos) }
        // Comparing every pair gets slow, so it covers the newest few thousand.
        let candidates = Array(photos.filter {
            $0.kind == .photo && vectors[$0.reference] != nil && !filed.contains($0.reference.identifier)
        }.sorted { ($0.created ?? .distantPast) > ($1.created ?? .distantPast) }.prefix(4_000))
        let groups = clusters(candidates.map { vectors[$0.reference]! }, threshold: threshold, minimum: minimum)
        return groups.map { $0.map { candidates[$0] } }
            // Many shots of one moment belong to that day, not to a theme.
            .filter { days($0.filter { $0.created != nil }) >= 4 }.prefix(limit).map { group in
                let center = mean(group.map { vectors[$0.reference]! })
                let label = labels.map { ($0.key, dot($0.value, center)) }.max { $0.1 < $1.1 }
                let name = label.flatMap { $0.1 >= 0.6 ? $0.0 : nil }
                let references = group.map(\.reference)
                return Suggestion(
                    key: "look|\(name ?? references.map(\.identifier).min()!)", kind: .album,
                    title: name.map { "Make an album: \($0)" } ?? "Make an album of \(group.count) photos that look alike",
                    reason: "\(group.count) photos from different days look alike."
                        + (name == nil ? " Give it a name that fits." : " The name is a guess from how they look."),
                    confidence: .possible, evidence: references,
                    action: .createAlbum(named: name ?? "", photos: references))
            }
    }

    /// Groups of indices, biggest first. Each member is this similar to the one in the middle.
    static func clusters(_ vectors: [[Float]], threshold: Float, minimum: Int) -> [[Int]] {
        guard let width = vectors.first?.count, vectors.count >= minimum else { return [] }
        let count = vectors.count, flat = vectors.flatMap(\.self)
        guard flat.count == count * width else { return [] }
        var isNear = [Bool](repeating: false, count: count * count)
        let block = 256
        var columns = [Float](repeating: 0, count: flat.count)
        vDSP_mtrans(flat, 1, &columns, 1, vDSP_Length(width), vDSP_Length(count))
        for start in stride(from: 0, to: count, by: block) {
            let rows = min(block, count - start)
            var scores = [Float](repeating: 0, count: rows * count)
            flat.withUnsafeBufferPointer {
                vDSP_mmul($0.baseAddress! + start * width, 1, columns, 1, &scores, 1, vDSP_Length(rows), vDSP_Length(count), vDSP_Length(width))
            }
            for (offset, score) in scores.enumerated() where score >= threshold { isNear[start * count + offset] = true }
        }
        var isLeft = [Bool](repeating: true, count: count)
        var near = (0..<count).map { row in (0..<count).count { isNear[row * count + $0] } }
        var found: [[Int]] = []
        while let middle = near.indices.filter({ isLeft[$0] }).max(by: { (near[$0], $1) < (near[$1], $0) }), near[middle] >= minimum {
            let group = (0..<count).filter { isLeft[$0] && isNear[middle * count + $0] }
            found.append(group)
            for member in group {
                isLeft[member] = false
                for other in 0..<count where isNear[member * count + other] { near[other] -= 1 }
            }
        }
        return found
    }

    private static func mean(_ vectors: [[Float]]) -> [Float] {
        let sum = vectors.dropFirst().reduce(vectors[0]) { vDSP.add($0, $1) }
        let length = sqrt(vDSP.sumOfSquares(sum))
        return length > 0 ? vDSP.divide(sum, length) : sum
    }

    // MARK: Existing albums

    /// Photos in no album that fit one: taken in the same days and place, or looking like
    /// several photos in it.
    public static func albumAdditions(
        _ photos: [Resource], albums: [PhotoAlbum], vectors: [ResourceReference: [Float]], now: Date = .now
    ) -> [Suggestion] {
        let filed = albums.reduce(into: Set<String>()) { $0.formUnion($1.photos) }
        let loose = photos.filter { $0.kind == .photo && $0.created != nil && !filed.contains($0.reference.identifier) }
        var used: Set<ResourceReference> = []
        return albums.compactMap { album in
            let members = photos.filter { album.photos.contains($0.reference.identifier) && $0.created != nil }
                .sorted { $0.created! < $1.created! }
            guard members.count >= 5, let first = members.first?.created, let last = members.last?.created else { return nil }
            var fitting: [Resource], why: String
            if last.timeIntervalSince(first) <= 21 * 86_400 {
                let places = members.filter { $0.latitude != nil && $0.longitude != nil }
                fitting = loose.filter { photo in
                    guard photo.created! >= first.addingTimeInterval(-7_200), photo.created! <= last.addingTimeInterval(7_200) else { return false }
                    guard let latitude = photo.latitude, let longitude = photo.longitude, !places.isEmpty else { return true }
                    return places.contains { kilometers(($0.latitude!, $0.longitude!), (latitude, longitude)) <= 50 }
                }
                why = "were taken in the same days as the photos in it"
            } else {
                let known = members.compactMap { vectors[$0.reference] }
                guard known.count >= 8 else { return nil }
                // Older photos were left out on purpose, as far as anyone can tell.
                fitting = loose.filter { photo in
                    guard photo.created! > now.addingTimeInterval(-90 * 86_400), let vector = vectors[photo.reference] else { return false }
                    return known.lazy.filter { dot($0, vector) >= 0.9 }.prefix(3).count == 3
                }
                why = "look like several photos in it"
            }
            fitting = Array(fitting.filter { !used.contains($0.reference) }.sorted { $0.created! < $1.created! }.prefix(200))
            guard fitting.count >= 2 else { return nil }
            used.formUnion(fitting.map(\.reference))
            let references = fitting.map(\.reference)
            return Suggestion(
                // Photos from a later day are a new idea, even after this one was turned down.
                key: "album-add|\(album.id)|\(Int(fitting.last!.created!.timeIntervalSince1970 / 86_400))", kind: .album,
                title: "Add \(fitting.count) photos to “\(album.name)”",
                reason: "They aren’t in any album and \(why).", confidence: .possible, evidence: references,
                action: .addToAlbum(album.id, photos: references))
        }
    }
}
