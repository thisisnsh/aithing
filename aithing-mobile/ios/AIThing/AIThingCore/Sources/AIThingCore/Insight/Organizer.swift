import Foundation

/// Finds things worth suggesting by comparing metadata, hashes and embeddings.
/// All of it is ordinary computation, with no language model (IE-12).
public enum Organizer {
    // MARK: Photos

    /// Identical bytes, which is exact evidence.
    public static func duplicatePhotos(_ photos: [Resource]) -> [Suggestion] {
        exactGroups(photos).map { group in
            let extras = Array(group.dropFirst()).map(\.reference)
            return Suggestion(
                key: key("duplicate-photos", extras), kind: .duplicatePhotos,
                title: extras.count == 1 ? "1 duplicate photo" : "\(extras.count) duplicate photos",
                reason: "These are identical copies. The oldest one is kept.",
                confidence: .certain, evidence: group.map(\.reference), action: .deletePhotos(extras))
        }
    }

    /// Photos taken close together that look alike. Only a similarity, so nothing is
    /// preselected for deletion: the user picks.
    public static func similarPhotos(
        _ photos: [Resource], vectors: [ResourceReference: [Float]],
        threshold: Float = 0.94, window: TimeInterval = 120
    ) -> [Suggestion] {
        let sorted = photos.filter { $0.kind == .photo && $0.created != nil && vectors[$0.reference] != nil }
            .sorted { $0.created! < $1.created! }
        var groups: [[Resource]] = []
        for photo in sorted {
            if let last = groups.last?.last,
               photo.created!.timeIntervalSince(last.created!) <= window,
               photo.contentHash == nil || photo.contentHash != last.contentHash,
               dot(vectors[photo.reference]!, vectors[last.reference]!) >= threshold {
                groups[groups.count - 1].append(photo)
            } else {
                groups.append([photo])
            }
        }
        return groups.filter { $0.count > 1 }.map { group in
            Suggestion(
                key: key("similar-photos", group.map(\.reference)), kind: .similarPhotos,
                title: "\(group.count) similar photos",
                reason: "They were taken within minutes of each other and look alike. Check before removing any.",
                confidence: .likely, evidence: group.map(\.reference))
        }
    }

    /// Measured on photos blurred on purpose: sharp ones score up to 0.25, and ones that
    /// are plainly out of focus 0.65 and more.
    public static func blurryPhotos(_ photos: [Resource], threshold: Double = 0.7) -> [Suggestion] {
        let blurry = photos.filter { $0.kind == .photo && ($0.blur ?? 0) >= threshold }
        guard blurry.count >= 3 else { return [] }
        let shown = Array(blurry.prefix(60)).map(\.reference)
        return [Suggestion(
            key: key("blurry", shown), kind: .blurryPhotos, title: "\(shown.count) photos may be blurry",
            reason: "They have very little sharp detail. Some may be blurry on purpose.",
            confidence: .possible, evidence: shown)]
    }

    /// Groups photos taken away from where most photos are taken.
    public static func trips(_ photos: [Resource], events: [Resource] = [], minimum: Int = 8) -> [Suggestion] {
        let located = photos.filter { $0.kind == .photo && $0.latitude != nil && $0.longitude != nil && $0.created != nil }
            .sorted { $0.created! < $1.created! }
        struct Cell: Hashable { let x, y: Int }
        let cells = Dictionary(grouping: located) {
            Cell(x: Int(($0.latitude! * 2).rounded()), y: Int(($0.longitude! * 2).rounded()))
        }
        // Home is the area with photos on the most different days, not the most photos.
        guard let home = cells.max(by: { days($0.value) < days($1.value) }), days(home.value) >= 5 else { return [] }
        let center = (home.value.map { $0.latitude! }.reduce(0, +) / Double(home.value.count),
                      home.value.map { $0.longitude! }.reduce(0, +) / Double(home.value.count))

        var groups: [[Resource]] = []
        for photo in located where kilometers(center, (photo.latitude!, photo.longitude!)) > 100 {
            if let last = groups.last?.last, photo.created!.timeIntervalSince(last.created!) < 36 * 3_600 {
                groups[groups.count - 1].append(photo)
            } else {
                groups.append([photo])
            }
        }
        return groups.filter { $0.count >= minimum }.map { group in
            let start = group.first!.created!, end = group.last!.created!
            let event = events.filter { event in
                guard let from = event.created, let to = event.ends else { return false }
                return from < end && to > start && to.timeIntervalSince(from) >= 86_400
            }.first
            let dates = (start..<max(end, start.addingTimeInterval(1)))
                .formatted(.interval.month(.abbreviated).day().year())
            let name = event?.title ?? "Trip, \(dates)"
            let references = group.map(\.reference)
            return Suggestion(
                // Later photos from the same trip shouldn't bring back a dismissed album.
                key: "trip|\(Int(start.timeIntervalSince1970 / 86_400))", kind: .album,
                title: "Make an album: \(name)",
                reason: "\(group.count) photos taken away from your usual area, \(dates)."
                    + (event == nil ? "" : " The name comes from your calendar."),
                confidence: .likely, evidence: references + (event.map { [$0.reference] } ?? []),
                action: .createAlbum(named: name, photos: references))
        }
    }

    // MARK: Files

    public static func duplicateFiles(_ files: [Resource]) -> [Suggestion] {
        exactGroups(files).map { group in
            Suggestion(
                key: key("duplicate-files", group.map(\.reference)), kind: .duplicateFiles,
                title: "\(group.count) copies of “\(group[0].title)”",
                reason: "The contents are identical. AI Thing doesn’t delete files, so remove extras in Files.",
                confidence: .certain, evidence: group.map(\.reference))
        }
    }

    /// Names a file from its first line when the current name says nothing.
    public static func fileName(for file: Resource, text: String) -> Suggestion? {
        let url = URL(filePath: file.title)
        let stem = url.deletingPathExtension().lastPathComponent
        guard isUninformative(stem) else { return nil }
        let line = text.split(whereSeparator: \.isNewline).lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { $0.count >= 6 && $0.filter(\.isLetter).count * 2 > $0.count }
        guard let line else { return nil }
        let name = sanitizedFileName(line) + (url.pathExtension.isEmpty ? "" : ".\(url.pathExtension)")
        guard name != file.title else { return nil }
        return Suggestion(
            key: "file-name|\(file.reference.account)|\(file.reference.identifier)", kind: .fileName,
            title: "Rename “\(file.title)”", reason: "The new name, “\(name)”, comes from its first line.",
            confidence: .possible, evidence: [file.reference], action: .rename(file.reference, to: name))
    }

    static func isUninformative(_ stem: String) -> Bool {
        let pattern = /(?i)^(img|image|scan|scanned|document|doc|untitled|download|file|new document|export|output)?[\s_\-.()]*[0-9\s_\-.()]*$/
        let hash = /(?i)^[0-9a-f]{8}(-?[0-9a-f]{4}){3}-?[0-9a-f]{12}$|^[0-9a-f]{24,}$/
        return stem.wholeMatch(of: pattern) != nil || stem.wholeMatch(of: hash) != nil
    }

    /// Safe as a single path component on any file provider.
    public static func sanitizedFileName(_ text: String) -> String {
        let cleaned = text.components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters))
            .joined(separator: " ")
            .split(separator: " ").joined(separator: " ")
        var name = String(cleaned.prefix(60)).trimmingCharacters(in: .whitespaces)
        while name.hasPrefix(".") { name.removeFirst() }
        return name.isEmpty ? "Document" : name
    }

    // MARK: Dates found in text

    /// Proposes events for future dates that appear next to words like "flight".
    public static func events(
        in resource: Resource, text: String, existing: [Resource], now: Date = .now
    ) -> [Suggestion] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else { return [] }
        let text = String(text.prefix(8_000))
        let range = NSRange(text.startIndex..., in: text)
        let cues = [
            "flight": "Flight", "departure": "Departure", "check-in": "Check-in", "reservation": "Reservation",
            "appointment": "Appointment", "concert": "Concert", "boarding": "Flight", "due date": "Payment due",
            "payment due": "Payment due", "renewal": "Renewal", "deadline": "Deadline",
        ]
        for match in detector.matches(in: text, range: range) {
            guard let date = match.date, date > now, date < now.addingTimeInterval(366 * 86_400),
                  let position = Range(match.range, in: text) else { continue }
            let start = text.index(position.lowerBound, offsetBy: -80, limitedBy: text.startIndex) ?? text.startIndex
            let context = text[start..<position.upperBound].lowercased()
            guard let cue = cues.keys.sorted().first(where: context.contains) else { continue }
            let matched = String(text[position])
            let hasTime = matched.range(of: #"\d{1,2}:\d{2}|\d\s?(am|pm)"#, options: [.regularExpression, .caseInsensitive]) != nil
            let day = Calendar.current.startOfDay(for: date)
            // Something that day already mentions it, so don't offer a second event.
            if existing.contains(where: {
                guard let created = $0.created else { return false }
                return Calendar.current.isDate(created, inSameDayAs: date)
                    && $0.title.lowercased().contains(cues[cue]!.lowercased().split(separator: " ")[0])
            }) { continue }
            let from = hasTime ? date : day
            let title = "\(cues[cue]!): \(URL(filePath: resource.title).deletingPathExtension().lastPathComponent)"
            return [Suggestion(
                key: "event|\(cue)|\(Int(day.timeIntervalSince1970 / 86_400))", kind: .newEvent,
                title: "Add “\(cues[cue]!)” to your calendar",
                reason: "“\(matched)” appears near “\(cue)” in “\(resource.title)”.",
                confidence: .possible, evidence: [resource.reference],
                action: .createEvent(
                    title: title, start: from, end: hasTime ? from.addingTimeInterval(3_600) : from, allDay: !hasTime))]
        }
        return []
    }

    // MARK: Helpers

    private static func exactGroups(_ resources: [Resource]) -> [[Resource]] {
        Dictionary(grouping: resources.filter { $0.contentHash != nil }) { $0.contentHash! }.values
            .filter { $0.count > 1 }
            .map { $0.sorted { ($0.created ?? .distantFuture, $0.id.identifier) < ($1.created ?? .distantFuture, $1.id.identifier) } }
            .sorted { $0[0].id.identifier < $1[0].id.identifier }
    }

    private static func key(_ prefix: String, _ references: [ResourceReference]) -> String {
        prefix + "|" + references.map(\.identifier).sorted().joined(separator: ",")
    }

    private static func days(_ photos: [Resource]) -> Int {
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
