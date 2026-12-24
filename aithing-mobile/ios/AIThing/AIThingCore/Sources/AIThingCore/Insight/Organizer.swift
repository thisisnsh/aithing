import Foundation

/// Finds things worth suggesting by comparing metadata, hashes and embeddings.
/// All of it is ordinary computation, with no language model (IE-12).
public enum Organizer {
    static func exactGroups(_ resources: [Resource]) -> [[Resource]] {
        Dictionary(grouping: resources.filter { $0.contentHash != nil }) { $0.contentHash! }.values
            .filter { $0.count > 1 }
            .map { $0.sorted { ($0.created ?? .distantFuture, $0.id.identifier) < ($1.created ?? .distantFuture, $1.id.identifier) } }
            .sorted { $0[0].id.identifier < $1[0].id.identifier }
    }

    static func key(_ prefix: String, _ references: [ResourceReference]) -> String {
        prefix + "|" + references.map(\.identifier).sorted().joined(separator: ",")
    }

    static func days(_ photos: [Resource]) -> Int {
        Set(photos.map { Int($0.created!.timeIntervalSince1970 / 86_400) }).count
    }

    static func dot(_ a: [Float], _ b: [Float]) -> Float {
        zip(a, b).reduce(0) { $0 + $1.0 * $1.1 }
    }

    static func kilometers(_ a: (Double, Double), _ b: (Double, Double)) -> Double {
        let r = Double.pi / 180
        let h = pow(sin((b.0 - a.0) * r / 2), 2) + cos(a.0 * r) * cos(b.0 * r) * pow(sin((b.1 - a.1) * r / 2), 2)
        return 2 * 6_371 * asin(min(1, sqrt(h)))
    }
}
