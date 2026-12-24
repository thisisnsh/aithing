import AIThingCore
import AIThingRuntime
import Foundation
import Photos

/// The photo library.
struct PhotosConnector: Connector {
    let source = SourceKind.photos
    let batch = 8

    // Creating albums needs read and write access. PhotoKit has no read-only level.
    func authorization() -> SourceAuthorization { Self.map(PHPhotoLibrary.authorizationStatus(for: .readWrite)) }

    func request() async -> SourceAuthorization { Self.map(await PHPhotoLibrary.requestAuthorization(for: .readWrite)) }

    private static func map(_ status: PHAuthorizationStatus) -> SourceAuthorization {
        switch status {
        case .notDetermined: .notRequested
        case .authorized: .granted
        case .limited: .limited
        case .restricted: .restricted
        case .denied: .denied
        @unknown default: .denied
        }
    }

    // MARK: Reading

    func observe(_ changed: @escaping @Sendable () -> Void) -> AnyObject? { PhotoChanges(changed) }

    func read(_ pass: ReadingPass) async throws -> Bool {
        let current = await Task.detached { PhotoSource.allRevisions() }.value
        var assets: [String: PHAsset] = [:]
        return try await IndexPass.run(
            pass.library, source: .photos, account: PhotoSource.account, current: current,
            // Newest first, so partial results are the useful ones (UX-22).
            order: { changed in
                let sorted = await Task.detached {
                    PhotoSource.assets(changed).sorted { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) }
                }.value
                assets = Dictionary(uniqueKeysWithValues: sorted.map { ($0.localIdentifier, $0) })
                return sorted.map(\.localIdentifier)
            },
            checkpoint: pass.checkpoint, progress: pass.progress,
            read: { identifier in
                guard let asset = assets[identifier] else { return nil }
                return await PhotoSource.analyze(asset)
            })
    }

    func vectors(for item: Resource, _ embedder: LocalEmbedder, _ library: Library) async throws -> [[Float]]? {
        guard let asset = PhotoSource.assets([item.reference.identifier]).first,
              let image = await PhotoSource.image(asset, side: 512), let data = ImageAnalysis.jpeg(image) else { return nil }
        return try await embedder.embed(images: [data])
    }

    /// Hashing reads whole originals, so it is done only for photos that could match:
    /// the same size, and the same capture time, edge measurement or nearly the same picture.
    func finish(_ pass: ReadingPass, space: EmbeddingSpace?) async throws {
        let photos = try await pass.library.resources(SearchFilter(sources: [.photos]))
        let vectors = if let space {
            try await pass.library.vectors(source: .photos, space: space)
        } else { [ResourceReference: [Float]]() }
        let candidates = await Task.detached { Organizer.possibleCopies(photos, vectors: vectors) }.value
        for photo in candidates where photo.contentHash == nil || photo.details["bytes"] == nil {
            try pass.checkpoint()
            guard let asset = PhotoSource.assets([photo.reference.identifier]).first,
                  let original = await PhotoSource.contentHash(asset) else { continue }
            try await pass.library.setContentHash(original.hash, bytes: original.bytes, for: photo.reference)
        }
    }

    func existing(_ items: [ResourceReference]) -> [ResourceReference] {
        let there = Set(PhotoSource.assets(items.map(\.identifier)).map(\.localIdentifier))
        return items.filter { there.contains($0.identifier) }
    }

    // MARK: Changing

    func describe(_ draft: ActionDraft) async throws -> ChangeDescription {
        var arguments = draft.call.arguments
        let assets = PhotoSource.assets(arguments.strings("photos"))
        guard !assets.isEmpty else { throw ActionRunner.Problem.nothingLeft }
        let targets = assets.map(\.localIdentifier)
        arguments["photos"] = .strings(targets)
        let count = assets.count == 1 ? "1 photo" : "\(assets.count) photos"
        let effect: String
        switch draft.call.tool {
        case .createAlbum:
            effect = "Create the album “\(arguments.string("name"))” in Photos with \(count)."
        case .addToAlbum:
            guard let album = PhotoSource.album(arguments.string("album")) else { throw ActionRunner.Problem.albumMissing }
            effect = "Add \(count) to the album “\(album.localizedTitle ?? "")”."
        case .removeAlbum:
            guard let album = PhotoSource.album(arguments.string("album")) else { throw ActionRunner.Problem.albumMissing }
            // Whatever was added since may not be anywhere else in this order.
            guard PhotoSource.photos(in: album).isSubset(of: targets) else { throw ActionRunner.Problem.albumChanged }
            effect = "Remove the album “\(album.localizedTitle ?? "")”. Its photos stay in your library."
        case .removeFromAlbum:
            guard let album = PhotoSource.album(arguments.string("album")) else { throw ActionRunner.Problem.albumMissing }
            effect = "Take \(count) out of the album “\(album.localizedTitle ?? "")”. They stay in your library."
        case .deletePhotos:
            effect = "Delete \(count) from your library, every album, and iCloud Photos on all your devices. "
                + "They stay in Recently Deleted for up to 30 days."
        default: throw ActionRefusal.invalid(.unknownTool(draft.call.tool))
        }
        return ChangeDescription(
            call: ToolCall(tool: draft.call.tool, arguments: arguments), targets: targets, effect: effect,
            revision: assets.map(PhotoSource.revision).joined(separator: ","))
    }

    func perform(_ proposal: ActionProposal, _ library: Library) async throws -> ActionRunner.Outcome {
        let arguments = proposal.call.arguments, assets = PhotoSource.assets(proposal.targets)
        switch proposal.call.tool {
        case .createAlbum:
            let id = try await PhotoSource.createAlbum(arguments.string("name"), assets)
            return try added(assets, to: id, verb: "Created", undo: .removeAlbum(id, photos: proposal.targets.map(PhotoSource.reference)))
        case .addToAlbum:
            guard let album = PhotoSource.album(arguments.string("album")) else { throw ActionRunner.Problem.albumMissing }
            // Undo leaves the ones that were in it before.
            let before = PhotoSource.photos(in: album), new = proposal.targets.filter { !before.contains($0) }
            try await PhotoSource.add(assets, to: album)
            return try added(
                assets, to: album.localIdentifier, verb: "Updated",
                undo: new.isEmpty ? nil : .removeFromAlbum(album.localIdentifier, photos: new.map(PhotoSource.reference)))
        case .removeAlbum:
            guard let album = PhotoSource.album(arguments.string("album")) else { throw ActionRunner.Problem.albumMissing }
            let name = album.localizedTitle ?? ""
            do { try await PhotoSource.remove(album) } catch let error as PHPhotosError where error.code == .userCancelled {
                throw ActionRunner.Problem.canceled
            }
            guard PhotoSource.album(arguments.string("album")) == nil else { throw ActionRunner.Problem.albumChanged }
            return .init(message: "Removed the album “\(name)”.", outcome: .succeeded)
        case .removeFromAlbum:
            guard let album = PhotoSource.album(arguments.string("album")) else { throw ActionRunner.Problem.albumMissing }
            try await PhotoSource.remove(assets, from: album)
            let left = PhotoSource.count(in: album, of: assets)
            return .init(
                message: "Took \(assets.count - left) of \(assets.count) photos out of “\(album.localizedTitle ?? "")”.", outcome: left == 0 ? .succeeded : .partial)
        case .deletePhotos:
            do { try await PhotoSource.delete(assets) } catch let error as PHPhotosError where error.code == .userCancelled {
                // The user said no in the confirmation that iOS adds.
                throw ActionRunner.Problem.canceled
            }
            let left = Set(PhotoSource.assets(proposal.targets).map(\.localIdentifier))
            let gone = proposal.targets.filter { !left.contains($0) }
            try await library.remove(gone.map(PhotoSource.reference))
            return .init(
                message: "Moved \(gone.count) \(gone.count == 1 ? "photo" : "photos") to Recently Deleted"
                    + (left.isEmpty ? "." : ". \(left.count) couldn’t be deleted."),
                outcome: left.isEmpty ? .succeeded : gone.isEmpty ? .failed : .partial)
        default: throw ActionRefusal.invalid(.unknownTool(proposal.call.tool))
        }
    }

    /// Reads the album back instead of assuming the change worked (XT-06).
    private func added(_ assets: [PHAsset], to id: String, verb: String, undo: ActionDraft?) throws -> ActionRunner.Outcome {
        guard let album = PhotoSource.album(id) else { throw ActionRunner.Problem.albumMissing }
        let count = PhotoSource.count(in: album, of: assets)
        return .init(
            message: "\(verb) “\(album.localizedTitle ?? "")” with \(count) of \(assets.count) photos.",
            outcome: count == assets.count ? .succeeded : count > 0 ? .partial : .failed, undo: undo)
    }
}

/// Hears about new, edited and deleted photos.
private final class PhotoChanges: NSObject, PHPhotoLibraryChangeObserver {
    private let changed: @Sendable () -> Void

    init(_ changed: @escaping @Sendable () -> Void) {
        self.changed = changed
        super.init()
        PHPhotoLibrary.shared().register(self)
    }

    deinit { PHPhotoLibrary.shared().unregisterChangeObserver(self) }

    func photoLibraryDidChange(_ change: PHChange) { changed() }
}
