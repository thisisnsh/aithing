import Foundation
import Testing
@testable import AIThingCore

@Suite struct UmbrellaTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()
    /// Monday to Friday, from 8:30 to 18:00.
    private let office = Commute(name: "Office", latitude: 52.51627, longitude: 13.37770)

    /// January 2030 starts on a Tuesday.
    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date { calendar.date(from: DateComponents(year: 2030, month: 1, day: day, hour: hour, minute: minute))! }
    private func wet(_ hours: [ForecastHour], _ commute: Commute? = nil, now: Date) -> WetWay? { WetWay(commute ?? office, hours, now: now, calendar: calendar) }

    @Test func thePlaceIsRounded() { #expect(office.latitude == 52.52 && office.longitude == 13.38) }

    @Test func findsTheNextWay() {
        #expect(office.next(after: at(2, 7), calendar: calendar)?.leaves == at(2, 8, 30))
        #expect(office.next(after: at(2, 9), calendar: calendar)?.leaves == at(3, 8, 30))
        // Friday evening to Monday.
        #expect(office.next(after: at(4, 20), calendar: calendar)?.leaves == at(7, 8, 30))
        var night = office
        (night.leaves, night.returns) = (22 * 60, 6 * 60)
        #expect(night.next(after: at(2, 12), calendar: calendar)?.returns == at(3, 6))
        night.weekdays = []
        #expect(night.next(after: at(2, 12), calendar: calendar) == nil)
    }

    @Test func speaksUpOnlyForTheWayItself() {
        let now = at(2, 7)
        #expect(wet([.init(start: at(2, 8), chance: 0.7)], now: now)?.part == .there)
        #expect(wet([.init(start: at(2, 18), chance: 0.7)], now: now)?.part == .back)
        #expect(wet([.init(start: at(2, 9), chance: 0.6), .init(start: at(2, 18), chance: 0.8)], now: now)?.chance == 0.8)
        // While at work, unlikely, or just after.
        #expect(wet([.init(start: at(2, 13), chance: 1)], now: now) == nil)
        #expect(wet([.init(start: at(2, 8), chance: 0.4)], now: now) == nil)
        #expect(wet([.init(start: at(2, 10), chance: 1), .init(start: at(2, 7), chance: 1)], now: now) == nil)
        // Not on a Saturday, and not for Monday already.
        #expect(wet([.init(start: at(5, 8), chance: 1), .init(start: at(7, 8), chance: 1)], now: at(4, 20)) == nil)
    }

    @Test func saysWhatToTake() {
        let snow = wet([.init(start: at(2, 8), chance: 0.7, isSnow: true)], now: at(2, 7))
        #expect(snow?.title == "Dress for snow" && snow?.reason(to: "Office") == "70% chance of snow on your way to Office.")
        let both = wet([.init(start: at(2, 8), chance: 0.7, isSnow: true), .init(start: at(2, 18), chance: 0.5)], now: at(2, 7))
        #expect(both?.title == "Take an umbrella" && both?.reason(to: "Office") == "70% chance of rain on your way to Office and back.")
    }

    @Test func comesBeforeLeavingButNeverAtNight() {
        let rain = [ForecastHour(start: at(3, 8), chance: 1), .init(start: at(3, 6), chance: 1), .init(start: at(3, 9), chance: 1)]
        var later = office
        later.leaves = 9 * 60
        let usual = wet(rain, later, now: at(2, 12))?.notice(now: at(2, 12), calendar: calendar)
        #expect(usual?.date == at(3, 8, 30) && usual?.body == "Rain is likely on your way today.")
        // 8:30 means 8:00, the first minute that isn't night.
        #expect(wet(rain, now: at(2, 12))?.notice(now: at(2, 12), calendar: calendar)?.date == at(3, 8))
        var early = office
        early.leaves = 6 * 60 + 30
        let evening = wet(rain, early, now: at(2, 12))?.notice(now: at(2, 12), calendar: calendar)
        #expect(evening?.date == at(2, 20) && evening?.body == "Rain is likely on your way tomorrow.")
        #expect(wet(rain, early, now: at(2, 23))?.notice(now: at(2, 23), calendar: calendar) == nil)
        #expect(usual?.body.contains("Office") == false)
    }

    @Test func theOfferGoesWhenTheyLeave() throws {
        let way = try #require(wet([.init(start: at(2, 8), chance: 0.7)], now: at(2, 7)))
        let offer = CalendarThing().offer(way, office, in: OfferContext(now: at(2, 7)))
        #expect(offer.due == at(2, 8, 30) && offer.feature == .umbrella && offer.detail.contains("Apple Weather"))
        #expect(appThings.feature(.umbrella)?.feature.isPickable == false)
    }

    @Test func isOffUntilAPlaceIsPicked() throws {
        #expect(AppSettings().commute == nil)
        var settings = AppSettings()
        settings.commute = office
        #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)).commute == office)
        #expect(try JSONDecoder().decode(AppSettings.self, from: Data(#"{"commute":7}"#.utf8)).commute == nil)
        let events = UsageEvent.changes(from: AppSettings(), to: settings)
        #expect(events == [.settingChanged("umbrella", "yes")] && !String(describing: events).contains("Office"))
    }
}
