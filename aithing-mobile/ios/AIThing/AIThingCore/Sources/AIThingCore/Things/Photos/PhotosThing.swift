import Foundation

extension FeatureID {
    public static let findPhotos = FeatureID(rawValue: "photos.find")
    public static let duplicatePhotos = FeatureID(rawValue: "photos.duplicates")
    public static let similarPhotos = FeatureID(rawValue: "photos.similar")
    public static let blurryPhotos = FeatureID(rawValue: "photos.blurry")
    public static let albums = FeatureID(rawValue: "photos.albums")
    public static let screenshots = FeatureID(rawValue: "photos.screenshots")
}

extension SuggestionKind {
    public static let duplicatePhotos = SuggestionKind(rawValue: "duplicatePhotos")
    public static let similarPhotos = SuggestionKind(rawValue: "similarPhotos")
    public static let blurryPhotos = SuggestionKind(rawValue: "blurryPhotos")
    public static let album = SuggestionKind(rawValue: "album")
    public static let screenshots = SuggestionKind(rawValue: "screenshots")
}

public struct PhotosThing: ThingModule {
    public init() {}

    public let contract = ThingContract(
        id: .photos, name: "Photos", symbol: "photo", purpose: "Find and organize the photos you already have.",
        summary: "Duplicates, albums and search", sources: [.photos])

    public let features = [
        ThingFeature(id: .findPhotos, name: "Find photos", symbol: "magnifyingglass", sources: [.photos], work: .search),
        ThingFeature(
            id: .duplicatePhotos, name: "Identical copies", symbol: "square.on.square", sources: [.photos],
            work: .suggestions([.duplicatePhotos]), subject: "removing duplicate photos",
            phrases: #"\b(duplicate|identical)\b.{0,30}\b(photo|picture|image)s?\b|\b(photo|picture|image)s?\b.{0,30}\b(duplicates?|copies)\b"#),
        ThingFeature(
            id: .similarPhotos, name: "Similar photos", symbol: "photo.stack", sources: [.photos],
            work: .suggestions([.similarPhotos]), subject: "tidying similar photos",
            phrases: #"\b(similar|look-?alike|alike)\b.{0,30}\b(photo|picture|shot)s?\b|\b(photo|picture|shot)s?\b.{0,30}\b(similar|alike)\b"#),
        ThingFeature(
            id: .blurryPhotos, name: "Blurry photos", symbol: "camera.metering.unknown", sources: [.photos],
            work: .suggestions([.blurryPhotos]), phrases: #"\bblurr?(y|ed)\b"#),
        ThingFeature(
            id: .albums, name: "Albums", symbol: "rectangle.stack", sources: [.photos], work: .suggestions([.album]), subject: "photo albums",
            joinsLinks: .all),
        ThingFeature(
            id: .screenshots, name: "Screenshots", symbol: "camera.viewfinder", sources: [.photos], work: .suggestions([.screenshots]),
            settings: [.choice(name: "Type", ScreenshotCategory.allCases.map { .init(id: $0.rawValue, name: $0.name) }), .period]),
    ]

    public let tools = [
        ToolDefinition(id: .searchPhotos, thing: .photos, source: .photos, effect: .read, parameters: ToolDefinition.search),
        ToolDefinition(id: .createAlbum, thing: .photos, source: .photos, effect: .modify,
                       parameters: ["name": .init(.string), "photos": .init(.strings)], approval: "Create Album"),
        ToolDefinition(id: .addToAlbum, thing: .photos, source: .photos, effect: .modify,
                       parameters: ["album": .init(.string), "photos": .init(.strings)],
                       approval: ApprovalLabel { $0 == 1 ? "Add 1 Photo" : "Add \($0) Photos" }),
        ToolDefinition(id: .removeAlbum, thing: .photos, source: .photos, effect: .modify, deletes: true,
                       parameters: ["album": .init(.string), "photos": .init(.strings)], approval: "Remove Album"),
        ToolDefinition(id: .removeFromAlbum, thing: .photos, source: .photos, effect: .modify, deletes: true,
                       parameters: ["album": .init(.string), "photos": .init(.strings)], approval: "Remove From Album"),
        ToolDefinition(id: .deletePhotos, thing: .photos, source: .photos, effect: .modify, deletes: true,
                       parameters: ["photos": .init(.strings)],
                       approval: ApprovalLabel { $0 == 0 ? "Select Photos to Delete" : $0 == 1 ? "Delete 1 Photo" : "Delete \($0) Photos" }),
    ]

    /// Screenshots of one type, or all, newest first.
    public func found(by picked: CustomThing.Feature, in context: FeatureContext) async throws -> [SearchHit]? {
        guard picked.feature == .screenshots else { return nil }
        let start = picked.days.map { context.now.addingTimeInterval(-Double($0) * 86_400) } ?? .distantPast
        let shots = try await context.items.resources(.photos).filter { $0.kind == .screenshot && $0.created ?? .distantPast >= start }
            .sorted { $0.created ?? .distantPast > $1.created ?? .distantPast }
        var found: [SearchHit] = []
        for shot in shots where found.count < context.limit {
            let text = try await context.items.text(of: shot, limit: 4_000)
            guard picked.choice == nil || ScreenshotCategory(text: text).rawValue == picked.choice else { continue }
            found.append(SearchHit(resource: shot, excerpt: String(text.prefix(600)), score: 0, similarity: nil, matchedKeywords: false))
        }
        return found
    }

    /// Albums made from an event need events, which the context has only if the user allowed them.
    public func suggestions(from context: SuggestionContext) async throws -> [Suggestion] {
        let photos = try await context.resources(.photos)
        guard !photos.isEmpty else { return [] }
        let events = try await context.resources(.nativeCalendar)
        let vectors = try await context.vectors(.photos)
        let labels = vectors.isEmpty ? [:] : await context.vectors(for: AlbumLabel.queries)
        let albums = await context.albums()
        var shots: [(resource: Resource, category: ScreenshotCategory)] = []
        for photo in photos where photo.kind == .screenshot {
            shots.append((photo, ScreenshotCategory(text: try await context.text(of: photo, limit: 4_000))))
        }
        try Task.checkCancellation()

        let trips = Organizer.trips(photos, events: events, albums: albums)
        // A photo from a trip isn't offered for a second album as well.
        let onTrips = Set(trips.flatMap(\.evidence))
        let atHome = photos.filter { !onTrips.contains($0.reference) }
        return Organizer.duplicatePhotos(photos) + Organizer.similarPhotos(photos, vectors: vectors)
            + Organizer.blurryPhotos(photos) + trips
            + Organizer.eventAlbums(atHome, events: events, albums: albums)
            + Organizer.lookAlikeAlbums(atHome, vectors: vectors, labels: labels, albums: albums)
            + Organizer.albumAdditions(photos, albums: albums, vectors: vectors)
            + Organizer.screenshots(shots, albums: albums, now: context.now)
    }

    public let changes = [
        ThingChange(
            id: .newAlbum, name: "Create an album", tool: .createAlbum, source: .photos, items: 60,
            rule: { _ in
                "Name one new album for the photos that were found. \"name\" is the album's name. "
                    + CustomThing.Proposal.newAlbum.example(#""name":"Garden","items":[]"#)
            },
            draft: { idea, material in
                // A model on the iPhone can't tell these photos apart, so the user leaves some out.
                let photos = photos(in: material)
                guard !photos.isEmpty else { return nil }
                return .init(title: "New album: \(idea.name)", draft: .createAlbum(named: idea.name, photos: photos))
            },
            isAskedFor: { ThingChange.matches(#"\balbums?\b"#, $0) && !ThingChange.matches(existingAlbum, $0) }),
        ThingChange(
            id: .addToAlbum, name: "Add to an album", tool: .addToAlbum, source: .photos, items: 60,
            rule: { material in
                guard !material.albums.isEmpty else { return nil }
                return "Choose the existing album that the photos belong in. \"name\" is one of: "
                    + material.albums.prefix(40).map { "“\($0.name.prefix(60))”" }.joined(separator: ", ") + ". "
                    + CustomThing.Proposal.addToAlbum.example(#""name":"Garden","items":[]"#)
            },
            draft: { idea, material in
                guard let album = material.albums.first(where: { $0.name.localizedCaseInsensitiveCompare(idea.name) == .orderedSame })
                else { return nil }
                let new = photos(in: material).filter { !album.photos.contains($0.identifier) }
                guard !new.isEmpty else { return nil }
                return .init(title: "Add \(new.count) photos to “\(album.name)”", draft: .addToAlbum(album.id, photos: new))
            },
            isAskedFor: { ThingChange.matches(existingAlbum, $0) }),
    ]

    private static let existingAlbum = #"\b(to|in|into) (my|the) [\w’' ]{1,40}\balbum\b"#

    private static func photos(in material: ThingChange.Material) -> [ResourceReference] {
        material.hits.map(\.id).filter { $0.source == .photos }
    }
}
