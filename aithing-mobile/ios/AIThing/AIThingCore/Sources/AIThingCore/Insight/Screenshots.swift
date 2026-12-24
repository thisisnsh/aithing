import Foundation

/// What a screenshot shows, judged by the text in it.
public enum ScreenshotCategory: String, CaseIterable, Codable, Sendable {
    case receipt, ticket, code, conversation, other

    /// Also the name of the album that is suggested.
    public var name: String {
        switch self {
        case .receipt: "Receipts"
        case .ticket: "Tickets"
        case .code: "Codes"
        case .conversation: "Conversations"
        case .other: "Other"
        }
    }

    /// Counts signs of each kind and takes the clearest. English words, so text in other
    /// languages mostly ends up in "other".
    public init(text: String) {
        let text = String(text.prefix(4_000))
        func count(_ pattern: String) -> Int {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return 0 }
            let found = regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
                Range($0.range, in: text).map { text[$0].lowercased() }
            }
            return Set(found).count
        }
        let money = count(#"[$€£¥₹]\s?\d|\d[.,]\d{2}\s?(€|eur|usd|gbp|inr|kr)\b"#)
        let paid = count(#"\b(sub)?total\b|\breceipt\b|\binvoice\b|\bamount (due|paid)\b|\bpaid\b|\bpayment\b|\btax\b|\bvat\b|\border (#|no|number|id|total)|\brefund"#)
        let travel = count(#"\bboarding\b|\bgate\b|\bseat\b|\bflight\b|\bdepart\w*|\barriv\w*|\bterminal\b|\bplatform\b|\badmit\b|\be-?tickets?\b|\btickets?\b|\bbooking (ref\w*|code|number)|\bconfirmation (number|code)|\bcheck-?in\b|\breservation\b|\brow \d+|\bpnr\b"#)
        let code = count(#"\b(verification|security|one[- ]time|login|sign-?in|access|promo|discount|coupon|voucher|referral|backup|recovery) (pass)?codes?\b|\bpasscode\b|\botp\b|\bqr code\b|\buse code \w+|\bwi-?fi password\b|\bcode is\b|\bscan (this|the|to)\b"#)
        let times = count(#"\b\d{1,2}:\d{2}(\s?[ap]\.?m\.?)?"#)
        let chat = count(#"\bimessage\b|\bdelivered\b|\bread \d{1,2}:\d{2}|\bis typing\b|\btext message\b|\bonline\b|\blast seen\b|\btype a message\b|\breply\b|\bmessage\b|\btoday \d{1,2}:\d{2}|\byesterday\b"#)

        let scores: [(ScreenshotCategory, Int)] = [
            (.ticket, travel >= 2 ? travel * 2 : 0),
            (.receipt, money > 0 && paid > 0 ? min(money, 3) + paid * 2 : 0),
            (.code, code > 0 ? code * 3 : 0),
            (.conversation, chat >= 2 || (chat == 1 && times >= 3) ? chat * 2 + min(times, 4) / 2 : 0),
        ]
        // The first of the highest, so a ticket with a price is still a ticket.
        let best = scores.reduce((ScreenshotCategory.other, 0)) { $1.1 > $0.1 ? $1 : $0 }
        self = best.0
    }
}

extension Organizer {
    /// An album for each category that has enough screenshots, and a look at the ones that
    /// have probably done their job.
    public static func screenshots(
        _ shots: [(resource: Resource, category: ScreenshotCategory)], albums: [PhotoAlbum] = [], minimum: Int = 5, now: Date = .now
    ) -> [Suggestion] {
        var found: [Suggestion] = []
        for category in ScreenshotCategory.allCases where category == .receipt || category == .ticket || category == .conversation {
            let all = shots.filter { $0.category == category }.map(\.resource)
            let album = albums.first { $0.name.localizedCaseInsensitiveCompare(category.name) == .orderedSame }
            let filed = albums.reduce(into: Set<String>()) { $0.formUnion($1.photos) }
            let loose = all.filter { !filed.contains($0.reference.identifier) }
            let references = loose.map(\.reference)
            if let album, !loose.isEmpty {
                let day = Int((loose.compactMap(\.created).max() ?? now).timeIntervalSince1970 / 86_400)
                found.append(Suggestion(
                    key: "screenshots|\(category.rawValue)|\(album.id)|\(day)", kind: .screenshots,
                    title: "Add \(loose.count) screenshot\(loose.count == 1 ? "" : "s") to “\(album.name)”",
                    reason: "The text in them looks like \(category.name.lowercased()).", confidence: .possible,
                    evidence: references, action: .addToAlbum(album.id, photos: references)))
            } else if album == nil, loose.count >= minimum {
                found.append(Suggestion(
                    key: "screenshots|\(category.rawValue)", kind: .screenshots,
                    title: "Make an album: \(category.name)",
                    reason: "The text in \(loose.count) screenshots looks like \(category.name.lowercased()).", confidence: .possible,
                    evidence: references, action: .createAlbum(named: category.name, photos: references)))
            }
        }
        // Codes stop working within days. Most others are for the moment too, but receipts
        // and tickets can matter much later.
        let old = shots.filter { shot in
            guard let created = shot.resource.created, shot.resource.details["favorite"] != "true",
                  shot.resource.details["albums"] == nil else { return false }
            switch shot.category {
            case .code: return created < now.addingTimeInterval(-30 * 86_400)
            case .other: return created < now.addingTimeInterval(-180 * 86_400)
            case .receipt, .ticket, .conversation: return false
            }
        }.map(\.resource)
        if old.count >= 10 {
            let references = old.sorted { ($0.created ?? now) < ($1.created ?? now) }.prefix(200).map(\.reference)
            found.append(Suggestion(
                // Asks again when a season's worth of new ones has aged.
                key: "screenshots|old|\(Int(now.timeIntervalSince1970 / (90 * 86_400)))", kind: .screenshots,
                title: "Check \(references.count) old screenshots",
                reason: "Codes from over a month ago, and others from over six months ago. None is selected in advance.",
                confidence: .possible, evidence: Array(references)))
        }
        return found
    }
}
