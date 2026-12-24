import AIThingCore
import SwiftUI

/// What's on today, and what to get ready for. Kept until the app closes.
@MainActor @Observable
final class CalendarInterface: ThingInterface {
    private let calendar = CalendarThing()
    var module: any ThingModule { calendar }

    private(set) var today: [Resource] = []
    private(set) var preparations: [Briefing.Preparation] = []
    /// Google's events for today, read at most every five minutes.
    @ObservationIgnored private var live: (events: [Resource], read: Date)?

    func offers(_ data: ThingData) -> [Offer] { preparations.map { calendar.offer($0, in: OfferContext()) } }
    var reminders: [Notice] { Notices.reminders(preparations) }

    func preparation(for offer: Offer) -> Briefing.Preparation? {
        preparations.first { $0.event.reference == offer.items.first }
    }

    func refresh(_ data: ThingData) async {
        // Today's events show at once. Google's follow when it replies, and related items when
        // the model has loaded.
        show(try? await data.engine.briefing(scope: data.scope, embedder: nil, liveEvents: live?.events ?? []))
        guard data.isActive else { return }
        await readLive(data)
        show(try? await data.engine.briefing(scope: data.scope, embedder: data.embedder, liveEvents: live?.events ?? []))
    }

    private func show(_ briefing: Briefing?) {
        guard let briefing else { return }
        today = briefing.today
        preparations = briefing.preparations
    }

    private func readLive(_ data: ThingData) async {
        let start = Calendar.current.startOfDay(for: .now)
        if let live, live.read > max(start, .now.addingTimeInterval(-300)) { return }
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start)!
        live = (await events(data, from: start, to: end, keeping: live?.events ?? []), .now)
    }

    /// Events of every connected account at once. If one can't be read, its earlier ones stay.
    func events(_ data: ThingData, from start: Date, to end: Date, keeping old: [Resource] = []) async -> [Resource] {
        let reads = data.accounts(.googleCalendar).compactMap { account in
            (account.source as? GoogleCalendarSource).map { source in (account.account, Task { try await source.events(from: start, to: end) }) }
        }
        var found: [Resource] = []
        for (account, read) in reads {
            do {
                found += try await read.value.filter { data.isConnected($0.reference) }
                data.note(nil, .googleCalendar, account: account)
            } catch {
                data.note(error.localizedDescription, .googleCalendar, account: account)
                found += old.filter { $0.reference.account == account }
            }
        }
        data.remember(found)
        return found
    }

    func accessEnded(_ sources: Set<SourceKind>, account: String) {
        guard sources.contains(.googleCalendar) else { return }
        live = nil
        today.removeAll { $0.reference.source == .googleCalendar && $0.reference.account == account }
    }

    func forget() {
        live = nil
        today = []
        preparations = []
    }

    func element(_ context: ElementContext) -> AnyView? {
        switch context.place {
        case .home where !today.isEmpty: TodaySection(events: today).erased
        case .detail: context.offer.flatMap(preparation).map { PreparationPage(preparation: $0, data: context.data).erased }
        default: nil
        }
    }
}
