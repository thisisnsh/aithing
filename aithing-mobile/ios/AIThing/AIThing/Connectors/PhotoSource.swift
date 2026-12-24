import AIThingCore
import CryptoKit
import Photos
import UIKit

/// Reads the photo library and changes albums. Images are never copied: the index
/// keeps identifiers, text and vectors (PH-16).
enum PhotoSource {
    static let account = ""

    static func reference(_ identifier: String) -> ResourceReference {
        ResourceReference(source: .photos, account: account, identifier: identifier)
    }

    static func assets(_ identifiers: [String]) -> [PHAsset] {
        var found: [String: PHAsset] = [:]
        PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
            .enumerateObjects { asset, _, _ in found[asset.localIdentifier] = asset }
        return identifiers.compactMap { found[$0] }
    }

    static func allRevisions() -> [String: String] {
        var revisions: [String: String] = [:]
        let options = PHFetchOptions()
        options.predicate = NSPredicate(
            format: "mediaType == %d OR mediaType == %d", PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
        PHAsset.fetchAssets(with: options).enumerateObjects { asset, _, _ in
            revisions[asset.localIdentifier] = revision(asset)
        }
        return revisions
    }

    static func revision(_ asset: PHAsset) -> String {
        String(Int((asset.modificationDate ?? asset.creationDate ?? .distantPast).timeIntervalSince1970))
    }

    /// Never downloads from iCloud (PH-15). An item that is only there keeps whatever
    /// preview is on the iPhone, or is indexed by its metadata alone.
    static func image(_ asset: PHAsset, side: CGFloat, allowsNetwork: Bool = false) async -> CGImage? {
        func request(_ mode: PHImageRequestOptionsDeliveryMode) async -> CGImage? {
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = allowsNetwork
            options.deliveryMode = mode
            options.resizeMode = .fast
            return await withCheckedContinuation { continuation in
                PHImageManager.default().requestImage(
                    for: asset, targetSize: CGSize(width: side, height: side), contentMode: .aspectFit, options: options
                ) { image, _ in continuation.resume(returning: image.flatMap(upright)) }
            }
        }
        if let image = await request(.highQualityFormat) { return image }
        return await request(.fastFormat)
    }

    /// PhotoKit may leave rotation to the image view, which would turn text sideways.
    private static func upright(_ image: UIImage) -> CGImage? {
        guard image.imageOrientation != .up else { return image.cgImage }
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }.cgImage
    }

    static func analyze(_ asset: PHAsset) async -> (Resource, [IndexedChunk]) {
        let isScreenshot = asset.mediaSubtypes.contains(.photoScreenshot)
        let kind: ResourceKind = asset.mediaType == .video ? .video : isScreenshot ? .screenshot : .photo
        var details = ["width": String(asset.pixelWidth), "height": String(asset.pixelHeight)]
        if asset.isFavorite { details["favorite"] = "true" }
        let albums = PHAssetCollection.fetchAssetCollectionsContaining(asset, with: .album, options: nil)
        var names: [String] = []
        albums.enumerateObjects { album, _, _ in names.append(album.localizedTitle ?? "") }
        if !names.isEmpty { details["albums"] = names.joined(separator: ", ") }

        var text = "", blur: Double?
        if let image = await image(asset, side: isScreenshot ? 1_600 : 1_024) {
            if kind != .video {
                text = await ImageAnalysis.text(in: image)
                if kind == .photo { blur = ImageAnalysis.blur(image) }
            }
        } else {
            details["cloudOnly"] = "true"
        }
        let title = isScreenshot
            ? text.split(separator: "\n").first.map { String($0.prefix(80)) } ?? "Screenshot"
            : kind == .video ? "Video" : "Photo"
        return (
            Resource(
                reference: reference(asset.localIdentifier), revision: revision(asset), kind: kind, title: title,
                created: asset.creationDate, modified: asset.modificationDate,
                latitude: asset.location?.coordinate.latitude, longitude: asset.location?.coordinate.longitude,
                blur: blur, details: details),
            [IndexedChunk(text: String(([text] + names).joined(separator: "\n").prefix(8_000)))])
    }

    /// SHA-256 and size of the original, or nil if it isn't on this iPhone.
    static func contentHash(_ asset: PHAsset) async -> (hash: String, bytes: Int64)? {
        let resources = PHAssetResource.assetResources(for: asset)
        guard let original = resources.first(where: { $0.type == .photo || $0.type == .video }) else { return nil }
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = false
        final class Hasher: @unchecked Sendable { var value = SHA256(), bytes: Int64 = 0 }
        let hasher = Hasher()
        return await withCheckedContinuation { continuation in
            // PhotoKit delivers the parts in order, one at a time, before completing.
            PHAssetResourceManager.default().requestData(for: original, options: options) {
                hasher.value.update(data: $0)
                hasher.bytes += Int64($0.count)
            } completionHandler: { error in
                continuation.resume(returning: error == nil
                    ? (hasher.value.finalize().map { String(format: "%02x", $0) }.joined(), hasher.bytes) : nil)
            }
        }
    }

    // MARK: Albums

    static func albums() -> [PHAssetCollection] {
        var found: [PHAssetCollection] = []
        PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil)
            .enumerateObjects { album, _, _ in found.append(album) }
        return found.sorted { ($0.localizedTitle ?? "").localizedCompare($1.localizedTitle ?? "") == .orderedAscending }
    }

    /// The user's own albums that photos can be added to, with what's in them.
    static func contentsOfAlbums() -> [PhotoAlbum] {
        albums().filter { $0.canPerform(.addContent) }.map { album in
            var photos: Set<String> = []
            PHAsset.fetchAssets(in: album, options: nil).enumerateObjects { asset, _, _ in photos.insert(asset.localIdentifier) }
            return PhotoAlbum(id: album.localIdentifier, name: album.localizedTitle ?? "", photos: photos)
        }
    }

    static func album(_ identifier: String) -> PHAssetCollection? {
        PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [identifier], options: nil).firstObject
    }

    static func createAlbum(_ name: String, _ assets: [PHAsset]) async throws -> String {
        final class Created: @unchecked Sendable { var id = "" }
        let created = Created()
        nonisolated(unsafe) let assets = assets as NSArray
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: name)
            request.addAssets(assets)
            created.id = request.placeholderForCreatedAssetCollection.localIdentifier
        }
        return created.id
    }

    static func add(_ assets: [PHAsset], to album: PHAssetCollection) async throws {
        nonisolated(unsafe) let assets = assets as NSArray
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest(for: album)?.addAssets(assets)
        }
    }

    /// iOS shows its own confirmation as well. Photos keeps the items in Recently
    /// Deleted for up to 30 days.
    static func delete(_ assets: [PHAsset]) async throws {
        nonisolated(unsafe) let assets = assets as NSArray
        try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.deleteAssets(assets) }
    }

    /// The album only. Its photos stay in the library, and iOS asks as well.
    static func remove(_ album: PHAssetCollection) async throws {
        nonisolated(unsafe) let albums = [album] as NSArray
        try await PHPhotoLibrary.shared().performChanges { PHAssetCollectionChangeRequest.deleteAssetCollections(albums) }
    }

    static func remove(_ assets: [PHAsset], from album: PHAssetCollection) async throws {
        nonisolated(unsafe) let assets = assets as NSArray
        try await PHPhotoLibrary.shared().performChanges { PHAssetCollectionChangeRequest(for: album)?.removeAssets(assets) }
    }

    static func photos(in album: PHAssetCollection) -> Set<String> {
        var found: Set<String> = []
        PHAsset.fetchAssets(in: album, options: nil).enumerateObjects { asset, _, _ in found.insert(asset.localIdentifier) }
        return found
    }

    static func count(in album: PHAssetCollection, of assets: [PHAsset]) -> Int {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "localIdentifier IN %@", assets.map(\.localIdentifier))
        return PHAsset.fetchAssets(in: album, options: options).count
    }
}
