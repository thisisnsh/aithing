import UIKit
import UniformTypeIdentifiers

/// Leaves a text from another app for AI Thing. It reads nothing else and sends nothing.
final class ShareController: UIViewController {
    private static let group = "group.com.thisisnsh.aithing"

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        Task { finish(await save()) }
    }

    private func save() async -> (String, String?) {
        guard UserDefaults(suiteName: Self.group)?.bool(forKey: "takesNotes") == true else {
            return ("Notes is off", "Turn on Notes in AI Thing first.")
        }
        var parts: [String] = []
        for item in extensionContext?.inputItems.compactMap({ $0 as? NSExtensionItem }) ?? [] {
            var found: [String] = []
            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier), !provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier),
                   let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL {
                    found.append(url.absoluteString)
                } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                          let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) {
                    if let text = text as? String { found.append(text) } else if let url = text as? URL, let text = try? String(contentsOf: url, encoding: .utf8) { found.append(text) }
                }
            }
            if let text = item.attributedContentText?.string, !text.isEmpty, !found.contains(text) { found.insert(text, at: 0) }
            parts += found
        }
        let text = parts.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return ("Nothing to save", "AI Thing can only take text and links here.") }
        do {
            guard let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.group)?.appending(path: "SharedNotes") else { throw CocoaError(.fileNoSuchFile) }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(text.prefix(200_000).utf8).write(to: folder.appending(path: UUID().uuidString + ".txt"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return ("Saved for AI Thing", nil)
        } catch { return ("It couldn’t be saved", error.localizedDescription) }
    }

    private func finish(_ result: (title: String, detail: String?)) {
        let alert = UIAlertController(title: result.title, message: result.detail, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in self?.extensionContext?.completeRequest(returningItems: nil) })
        present(alert, animated: true)
    }
}
