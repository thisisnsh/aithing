import AIThingCore
import Foundation
import ImageIO
import PhotosUI
import SwiftUI
import UIKit

/// Makes a photo ready to attach. It is drawn again at a smaller size, so what may be
/// sent carries no place, date or camera details.
enum PhotoAttachment {
    enum Problem: Error, LocalizedError {
        case unreadable
        var errorDescription: String? { "The photo can’t be read." }
    }

    /// `identifier` is set if it came from the library.
    static func make(_ data: Data, identifier: String?) async throws -> (item: ContextItem, photo: AttachedPhoto) {
        try await Task.detached(priority: .userInitiated) {
            // Text is read from a bigger version than the one that is attached.
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let large = image(source, side: 2_400), let small = image(source, side: 1_280),
                  let jpeg = ImageAnalysis.jpeg(small) else { throw Problem.unreadable }
            let photo = AttachedPhoto(
                image: jpeg, text: await ImageAnalysis.text(in: large), taken: taken(source),
                reference: identifier.map(PhotoSource.reference))
            let item = ContextItem(
                content: .attachment, derivedFrom: identifier == nil ? [] : [.photos], text: "Photo", image: jpeg)
            return (item, photo)
        }.value
    }

    private static func image(_ source: CGImageSource, side: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
        ] as CFDictionary)
    }

    private static func taken(_ source: CGImageSource) -> Date? {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let exif = properties?[kCGImagePropertyExifDictionary] as? [CFString: Any]
        guard let text = exif?[kCGImagePropertyExifDateTimeOriginal] as? String else { return nil }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return format.date(from: text)
    }
}

/// The system camera. The photo goes to the question only, and isn't saved to the library.
struct CameraView: UIViewControllerRepresentable {
    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    @Environment(\.dismiss) private var dismiss
    let onPhoto: (Data) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let view: CameraView

        init(_ view: CameraView) { self.view = view }

        func imagePickerController(
            _ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let data = (info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.95) { view.onPhoto(data) }
            view.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { view.dismiss() }
    }
}
