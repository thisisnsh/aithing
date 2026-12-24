import Foundation

extension ClueKind {
    /// Photos taken in one place, within hours or days of each other.
    public static let outing = ClueKind(rawValue: "outing")
    public static let ticket = ClueKind(rawValue: "ticket")
    public static let receipt = ClueKind(rawValue: "receipt")
    public static let screenshot = ClueKind(rawValue: "screenshot")
}

extension PhotosThing {
    /// Photos say when and where. Screenshots say what is written in them.
    public func clues(from context: SuggestionContext) async throws -> [Clue]? {
        let photos = try await context.resources(.photos)
        let start = context.now.addingTimeInterval(-Clue.daysBack * 86_400)
        var clues = Self.outings(photos, since: start)
        for shot in photos where shot.kind == .screenshot && shot.created ?? .distantPast > start {
            try Task.checkCancellation()
            let details = try await context.details(of: shot)
            guard !details.isEmpty else { continue }
            let kind: ClueKind = switch ScreenshotCategory(text: try await context.text(of: shot, limit: 4_000)) {
            case .ticket: .ticket
            case .receipt: .receipt
            default: .screenshot
            }
            var clue = Clue(id: "screenshot|\(shot.reference.identifier)", thing: id, kind: kind, title: shot.title, items: [shot.reference], found: context.now)
            clue.made = shot.created
            clue.confidence = .possible
            clue.add(details)
            clues.append(clue)
        }
        return clues
    }

    static func outings(_ photos: [Resource], since start: Date, minimum: Int = 5) -> [Clue] {
        let away = Organizer.away(photos), isAway = Set(away.flatMap { $0 }.map(\.reference))
        var groups = away.map { ($0, true) }
        var near: [[Resource]] = []
        for photo in photos.filter({ $0.kind == .photo && $0.created != nil && !isAway.contains($0.reference) }).sorted(by: { $0.created! < $1.created! }) {
            if let last = near.last?.last, photo.created!.timeIntervalSince(last.created!) < 2 * 3_600, isNear(photo, last) {
                near[near.count - 1].append(photo)
            } else { near.append([photo]) }
        }
        groups += near.map { ($0, false) }
        return groups.compactMap { group, isAway in
            guard group.count >= minimum, let first = group.first?.created, let last = group.last?.created, last > start else { return nil }
            // The day stays the same when an earlier photo is deleted or a later one arrives.
            let day = Int(first.timeIntervalSince1970 / 86_400)
            var clue = Clue(
                id: isAway ? "outing|\(day)" : "outing|near|\(group[0].reference.identifier)", thing: .photos, kind: .outing,
                title: "\(group.count.formatted()) photos", items: group.map(\.reference))
            clue.period = .init(first, last)
            clue.made = last
            clue.isAway = isAway
            clue.confidence = .certain
            let located = group.filter { $0.latitude != nil && $0.longitude != nil }
            if !located.isEmpty {
                // The one in the middle was really taken there. An average can be in the sea.
                let middle = located[located.count / 2]
                clue.place = .init(latitude: middle.latitude, longitude: middle.longitude)
            }
            return clue
        }
    }

    private static func isNear(_ a: Resource, _ b: Resource) -> Bool {
        guard let x = a.latitude, let y = a.longitude, let u = b.latitude, let v = b.longitude else { return true }
        return Organizer.kilometers((x, y), (u, v)) < 5
    }

    /// An album of the photos that belong to it, unless there is one.
    public func additions(to group: LinkedGroup, in context: SuggestionContext) async throws -> [CustomThing.Change] {
        guard await context.canRead(.photos) else { return [] }
        let wanted = Set(group.clues.filter { $0.kind == .outing }.flatMap(\.items))
        guard wanted.count >= 5 else { return [] }
        let photos = try await context.resources(.photos).filter { wanted.contains($0.reference) }
        guard !photos.isEmpty, await !context.albums().contains(where: { $0.covers(photos) }) else { return [] }
        let name = group.name ?? group.plainName
        return [.init(
            title: "Make an album: \(name)", detail: photos.count == 1 ? "1 photo" : "\(photos.count.formatted()) photos",
            draft: .createAlbum(named: name, photos: photos.map(\.reference)))]
    }
}
