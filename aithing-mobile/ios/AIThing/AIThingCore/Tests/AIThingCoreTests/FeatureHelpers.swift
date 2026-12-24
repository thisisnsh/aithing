@testable import AIThingCore

extension CustomThing.Feature {
    /// Looks for words in one source, with the feature that searches it.
    static func search(_ source: SourceKind, _ words: String, days: Int? = nil) -> Self {
        Self(appThings.search(of: source)!.id, words: words, days: days, sources: [source])
    }
}

extension CustomThing {
    /// "photos.find dogs 30 [photos]", to compare without the IDs.
    var summary: [String] {
        known(in: appThings).map { picked, _, feature in
            "\(picked.feature.rawValue) \(picked.words) \(picked.days ?? 0) \(picked.sources(of: feature).map(\.rawValue).sorted())"
        }
    }
}
