import AIThingCore
import EventKit
import Photos

/// Reads and requests one system permission.
@MainActor
protocol SourceAuthorizing {
    func current() -> SourceAuthorization
    /// Shows the system prompt if it hasn't been answered yet.
    func request() async -> SourceAuthorization
}

struct PhotosAuthorizer: SourceAuthorizing {
    // Creating albums needs read and write access. PhotoKit has no read-only level.
    func current() -> SourceAuthorization {
        Self.map(PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    func request() async -> SourceAuthorization {
        Self.map(await PHPhotoLibrary.requestAuthorization(for: .readWrite))
    }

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
}

struct CalendarAuthorizer: SourceAuthorizing {
    private let store = EKEventStore()

    func current() -> SourceAuthorization {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined: .notRequested
        case .fullAccess: .granted
        case .writeOnly: .insufficient
        case .restricted: .restricted
        case .denied: .denied
        @unknown default: .denied
        }
    }

    func request() async -> SourceAuthorization {
        // A thrown error and a refusal look the same to the user, and the status
        // read afterwards is accurate for both.
        _ = try? await store.requestFullAccessToEvents()
        return current()
    }
}
