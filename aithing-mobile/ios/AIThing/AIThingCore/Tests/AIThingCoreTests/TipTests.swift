import Testing
@testable import AIThingCore

@Suite struct TipTests {
    @Test func everySpotHasOneTip() {
        let spots = TipPage.allCases.flatMap(\.tips).map(\.spot)
        #expect(Set(spots).count == spots.count && Set(spots) == Set(TipSpot.allCases))
    }

    @Test func onlyUnseenTipsForVisibleControls() throws {
        let tips = TipPage.ask.tips
        let queue = try #require(TipQueue(.ask, seen: [tips[0].key], visible: [.askField, .askAttach, .askModel, .homeAsk]))
        #expect(queue.tips.map(\.spot) == [.askAttach, .askModel])
        #expect(TipQueue(.ask, seen: [], visible: []) == nil)
        #expect(TipQueue(.ask, seen: Set(tips.map(\.key)), visible: Set(TipSpot.allCases)) == nil)
    }

    @Test func aNewRevisionIsShownAgain() {
        let old = Tip(.askField, "A", "B"), reworded = Tip(.askField, "C", "D"), new = Tip(.askField, "A", "B", revision: 2)
        #expect(old.key == reworded.key && old.key != new.key)
    }

    @Test func movesWithinItsEnds() throws {
        var queue = try #require(TipQueue(.change, seen: [], visible: Set(TipSpot.allCases)))
        queue.previous()
        #expect(queue.number == 1 && !queue.hasPrevious && queue.count == 3)
        for _ in 0..<5 { queue.next() }
        #expect(queue.number == 3 && !queue.hasNext && queue.current.spot == .changeConfirm)
        queue.previous()
        #expect(queue.current.spot == .changeEffect)
    }
}
