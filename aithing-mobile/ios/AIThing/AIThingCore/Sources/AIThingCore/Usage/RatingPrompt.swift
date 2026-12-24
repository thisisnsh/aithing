import Foundation

/// When to ask for a rating in the App Store: after things went well a few times, and then
/// every so often. iOS shows it at most three times a year, however often it's asked.
public struct RatingPrompt: Codable, Equatable, Sendable {
    public static let first = 6, every = 20
    /// Two questions in a short time are a nuisance, even if many things went well.
    public static let pause = 30.0 * 86_400

    public private(set) var moments = 0
    public private(set) var lastAsked: Date?
    private var next = Self.first

    public init() {}

    /// Something went well: a change was made, or an answer was called good. Returns whether
    /// to ask now.
    public mutating func wentWell(now: Date = .now) -> Bool {
        moments += 1
        guard moments >= next, lastAsked.map({ now.timeIntervalSince($0) > Self.pause }) ?? true else { return false }
        next = moments + Self.every
        lastAsked = now
        return true
    }
}
