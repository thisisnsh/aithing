import Foundation
import Testing
@testable import AIThingCore

@Suite struct OfferTests {
    private let now = Date(timeIntervalSince1970: 1_798_100_000)

    private func photo(_ id: String, daysAgo: Double, hash: String? = nil, blur: Double? = nil, bytes: Int? = nil) -> Resource {
        Resource(
            reference: .init(source: .photos, identifier: id), revision: "", kind: .photo, title: "Photo", created: now.addingTimeInterval(-daysAgo * 86_400),
            contentHash: hash, blur: blur, details: bytes.map { ["bytes": "\($0)"] } ?? [:])
    }

    private func context(_ items: [Resource]) -> OfferContext {
        OfferContext(items: Dictionary(uniqueKeysWithValues: items.map { ($0.reference, $0) }), now: now)
    }

    private func alike(_ photos: [Resource]) -> Suggestion {
        Suggestion(key: photos.map(\.id.identifier).joined(), kind: .similarPhotos, title: "s", reason: "r", confidence: .likely, evidence: photos.map(\.reference))
    }

    @Test func copiesBecomeOneLine() throws {
        let photos = [photo("a", daysAgo: 5, hash: "1", bytes: 4_000_000), photo("b", daysAgo: 4, hash: "1", bytes: 4_000_000),
                      photo("c", daysAgo: 90, hash: "2", bytes: 5_000_000), photo("d", daysAgo: 80, hash: "2", bytes: 5_000_000)]
        let offers = appThings.offers(from: Organizer.duplicatePhotos(photos), in: context(photos))
        #expect(offers.map(\.title) == ["2 identical copies"])
        #expect(offers[0].detail == "Photos, \(Int64(9_000_000).formatted(.byteCount(style: .file)))")
        #expect(Set(offers[0].draft?.targets.map(\.identifier) ?? []) == ["b", "d"])
        // One size that isn't known makes the sum wrong, so there is none.
        let unknown = photos.dropLast() + [photo("d", daysAgo: 80, hash: "2")]
        #expect(appThings.offers(from: Organizer.duplicatePhotos(Array(unknown)), in: context(Array(unknown)))[0].detail == "Photos, in 2 groups")

        // A group the user kept whole is settled too.
        let settled = PhotosThing().settled(offers[0], by: .deletePhotos([photos[1].reference]))
        #expect(Set(settled.values) == [.accepted, .kept] && settled.count == 2)
    }

    @Test func recentLookAlikesComeApartFromOlderOnes() {
        let new = [photo("a", daysAgo: 1), photo("b", daysAgo: 1)], old = [photo("c", daysAgo: 100), photo("d", daysAgo: 100)]
        let offers = appThings.offers(from: [alike(old), alike(new)], in: context(new + old))
        #expect(offers.map(\.title) == ["2 older photos look alike", "2 recent photos look alike"])
        #expect(offers.allSatisfy { $0.draft?.targets.isEmpty == true })
        #expect(offers[1].reason == "Taken within minutes of each other yesterday.")
        // Nothing was chosen in the older group, so it stays.
        #expect(PhotosThing().settled(offers[0], by: .deletePhotos([new[0].reference])).isEmpty)
    }

    @Test func theOrderFollowsTheBestSuggestion() {
        let a = [photo("a", daysAgo: 1), photo("b", daysAgo: 1)]
        let other = Suggestion(key: "x", kind: .custom, title: "Own", reason: "r", confidence: .certain, evidence: [])
        #expect(appThings.offers(from: [other, alike(a)], in: context(a)).map(\.title) == ["Own", "2 recent photos look alike"])
        #expect(appThings.offers(from: [alike(a), other], in: context(a)).last?.title == "Own")
    }

    @Test func aThingWithoutWordsOfItsOwnStillHasOffers() {
        struct Plain: ThingModule {
            let contract = ThingContract(id: .init(rawValue: "x"), name: "Plants", purpose: "", sources: [.photos])
            let features = [ThingFeature(id: .init(rawValue: "x.water"), name: "Water", symbol: "drop", sources: [.photos], work: .suggestions([.init(rawValue: "water")]))]
        }
        let suggestion = Suggestion(key: "k", kind: .init(rawValue: "water"), title: "Water the fern", reason: "It looks dry.", confidence: .likely, evidence: [])
        let offer = ThingRegistry([Plain()]).offers(from: [suggestion], in: OfferContext())[0]
        #expect(offer.detail == "Plants, it looks dry" && offer.reason == "It looks dry." && offer.feature?.rawValue == "x.water")
        #expect(Plain().settled(offer, by: .deletePhotos([])) == [suggestion.id: .accepted])
    }

    @Test func periodsReadWell() {
        let calendar = Calendar.current, start = calendar.date(from: DateComponents(year: 2026, month: 9, day: 12, hour: 12))!
        func item(_ id: String, _ date: Date) -> Resource { Resource(reference: .init(source: .photos, identifier: id), revision: "", kind: .photo, title: "", created: date) }
        let items = [item("a", start), item("b", start + 6 * 86_400), item("c", start + 30 * 86_400), item("d", start - 365 * 86_400), item("e", start - 363 * 86_400)]
        let context = context(items)
        func period(_ ids: String...) -> String? { context.period(ids.map { .init(source: .photos, identifier: $0) }) }
        func day(_ date: Date) -> String { date.formatted(.dateTime.month(.wide).day()) }
        #expect(period("a") == day(start) && period("a", "b") == "\(day(start)) to 18" && period("none") == nil)
        #expect(period("a", "c") == "\(day(start)) to \(day(start + 30 * 86_400))")
        #expect(period("d", "e") == "\(day(start)) to 14, 2025")
    }

    @Test func theSharpestIsNamedOnlyWhenItIsClear() {
        #expect(Sharpness.best([photo("a", daysAgo: 0, blur: 0.2), photo("b", daysAgo: 0, blur: 0.1)])?.identifier == "b")
        #expect(Sharpness.best([photo("a", daysAgo: 0, blur: 0.11), photo("b", daysAgo: 0, blur: 0.1)]) == nil)
        #expect(Sharpness.best([photo("a", daysAgo: 0), photo("b", daysAgo: 0, blur: 0.1)]) == nil)
    }

    @Test func filesSayWhatHappensToThem() {
        let file = Resource(reference: .init(source: .files, account: "f", identifier: "Home/scan_0042.pdf"), revision: "", kind: .document, title: "scan_0042.pdf")
        let offers = appThings.offers(from: [Organizer.fileName(for: file, text: "Rental agreement 2026")!], in: context([file]))
        #expect(offers[0].title == "Rename scan_0042.pdf" && offers[0].detail == "Files, to Rental agreement 2026.pdf")
        #expect(offers[0].heading == .init("Rename file", "scan_0042.pdf, in Home"))
    }

    @Test func oneTapCountsOnce() async throws {
        let library = try Library(url: nil)
        let all = (0..<6).map { Suggestion(key: "\($0)", kind: .duplicatePhotos, title: "", reason: "", confidence: .certain, evidence: []) }
        try await library.replacePending(all, of: [.duplicatePhotos])
        try await library.decide(Dictionary(uniqueKeysWithValues: all.map { ($0.id, .dismissed) }))
        let feedback = try await library.feedback()
        #expect(feedback.dismissed[.duplicatePhotos] == 1 && !feedback.isSuppressed(.duplicatePhotos))
    }

    @Test func aDraftNeedsANameAndItems() {
        let photo = ResourceReference(source: .photos, identifier: "a")
        #expect(ActionDraft.createAlbum(named: "Lake", photos: [photo]).isComplete)
        #expect(!ActionDraft.createAlbum(named: " ", photos: [photo]).isComplete && !ActionDraft.deletePhotos([]).isComplete)
        let changed = ActionDraft.createAlbum(named: "", photos: [photo]).setting("name", to: .string("Lake")).setting(targets: [], in: "photos")
        #expect(changed.text("name") == "Lake" && changed.targets.isEmpty && !changed.isComplete)
        // Moving to the top of a folder has no name, and that's fine.
        #expect(ActionDraft.move(photo, to: "").isComplete)
        let tool = appThings.tools.definition(.deletePhotos)
        #expect(tool?.approval(0) == "Select Photos to Delete" && tool?.approval(1) == "Delete 1 Photo" && tool?.approval(4) == "Delete 4 Photos")
    }
}
