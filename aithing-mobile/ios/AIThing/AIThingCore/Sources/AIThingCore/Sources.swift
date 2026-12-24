/// A place user data comes from. Each source is authorized separately, even when
/// two of them belong to the same Thing or the same account (CA-02, PS-02).
public enum SourceKind: String, CaseIterable, Codable, Sendable {
    case photos
    case files
    case nativeCalendar
    case gmail
    case googleCalendar

    /// Google-derived content carries its own transport, retention, training and
    /// sharing rules (MA-12, CA-13).
    public var isGoogleDerived: Bool {
        self == .gmail || self == .googleCalendar
    }

    /// Whether this build is allowed to connect the source at all.
    public var gate: ReleaseGate? {
        isGoogleDerived ? .googleWorkspace : nil
    }
}

/// An external condition that must be met before a feature may operate.
/// See docs/MILESTONES.md for what clears each gate.
public enum ReleaseGate: String, Codable, Sendable {
    case googleWorkspace
}

/// What the app may currently do with a source, normalized across platform APIs.
public enum SourceAuthorization: Equatable, Sendable {
    case notRequested
    /// Everything the user can share through this source is readable.
    case granted
    /// Only part of the source is readable, such as selected photos.
    case limited
    /// Access exists but does not allow reading, such as add-only calendar access.
    case insufficient
    case denied
    /// Blocked by device policy or Screen Time. The user may be unable to change it.
    case restricted
    /// Previously authorized, but it can't be reached now, such as a moved folder.
    case unavailable
    case gated(ReleaseGate)

    public var canRead: Bool {
        self == .granted || self == .limited
    }

    /// The one step that could improve this state (UX-24).
    public var recovery: Recovery? {
        switch self {
        case .granted, .restricted, .gated: nil
        case .notRequested: .request
        case .limited, .insufficient, .denied: .openSettings
        case .unavailable: .reselect
        }
    }

    public enum Recovery: Sendable {
        case request
        case openSettings
        case reselect
    }

    /// Files has no single system permission: its state follows from whether each
    /// folder the user picked can still be opened.
    public static func folders(reachable: Int, total: Int) -> SourceAuthorization {
        if total == 0 { return .notRequested }
        if reachable == 0 { return .unavailable }
        return reachable == total ? .granted : .limited
    }
}
