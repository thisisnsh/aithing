import Foundation

/// A piece of context that could be sent to a model.
public struct ContextItem: Identifiable, Hashable, Sendable {
    public enum Content: String, Sendable {
        /// Typed by the user in this conversation.
        case userMessage
        case attachment
        case excerpt
        case summary
        case confirmedPreference
        case embedding
        case credential
        case fullMemory
        case fullLibrary
    }

    public let id: UUID
    public let content: Content
    /// Where it came from, kept through summarizing so that a summary of an email
    /// is still treated as Gmail content (DR-08).
    public let derivedFrom: Set<SourceKind>
    /// Exactly what would be sent, for the review screen. For a photo, only its label.
    public let text: String
    /// Exactly the JPEG that would be sent, for the review screen.
    public let image: Data?

    public init(
        id: UUID = UUID(), content: Content, derivedFrom: Set<SourceKind>, text: String, image: Data? = nil
    ) {
        self.id = id
        self.content = content
        self.derivedFrom = derivedFrom
        self.text = text
        self.image = image
    }
}

public struct ModelDestination: Hashable, Sendable {
    public let providerID: String
    public let environment: ExecutionEnvironment

    public init(providerID: String, environment: ExecutionEnvironment) {
        self.providerID = providerID
        self.environment = environment
    }
}

/// The user's yes to sending these items, as shown, to this destination.
public struct DisclosureConsent: Sendable {
    public let items: Set<ContextItem>
    public let destination: ModelDestination

    public init(items: Set<ContextItem>, destination: ModelDestination) {
        self.items = items
        self.destination = destination
    }
}

public enum DisclosureDecision: Equatable, Sendable {
    case allowed
    /// Show these to the user along with the destination, and ask.
    case needsConsent([ContextItem])
    /// Never sent, whatever the user agrees to (PS-05).
    case prohibited([ContextItem])
}

/// Decides what may leave the device. Being able to read a source and being able
/// to send it to a model are separate questions (section 9 of the specification).
public enum DisclosurePolicy {
    public static func evaluate(
        _ items: [ContextItem],
        to destination: ModelDestination,
        consent: DisclosureConsent? = nil
    ) -> DisclosureDecision {
        // Secrets never enter a prompt, not even a local one (PS-06).
        let secrets = items.filter { $0.content == .credential }
        if !secrets.isEmpty { return .prohibited(secrets) }
        if destination.environment == .onDevice { return .allowed }

        let prohibited = items.filter(isNeverSentOffDevice)
        if !prohibited.isEmpty { return .prohibited(prohibited) }

        let consented = consent?.destination == destination ? consent?.items ?? [] : []
        let pending = items.filter { !isOwnMessage($0) && !consented.contains($0) }
        return pending.isEmpty ? .allowed : .needsConsent(pending)
    }

    private static func isNeverSentOffDevice(_ item: ContextItem) -> Bool {
        switch item.content {
        case .credential, .embedding, .fullMemory, .fullLibrary: true
        // Off-device sharing of Google content stays blocked until the Google gate
        // is cleared and its rules are confirmed.
        default: item.derivedFrom.contains(where: \.isGoogleDerived)
        }
    }

    /// Text the user typed themselves is sent by pressing send. Anything mixed
    /// with source content is not.
    private static func isOwnMessage(_ item: ContextItem) -> Bool {
        item.content == .userMessage && item.derivedFrom.isEmpty
    }
}
