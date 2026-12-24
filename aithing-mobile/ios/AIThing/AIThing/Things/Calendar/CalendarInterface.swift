import AIThingCore
import SwiftUI

/// What's on today, and what to get ready for. Kept until the app closes.
@MainActor @Observable
final class CalendarInterface: ThingInterface {
    private let calendar = CalendarThing()
    var module: any ThingModule { calendar }

    private(set) var today: [Resource] = []
    private(set) var preparations: [Briefing.Preparation] = []
    /// The next two weeks, and open tasks. Nil until they were read once.
    private(set) var agenda: Agenda?
    var tasks: [Resource] { Reminder.sorted(openReminders + googleTasks) }
    private var openReminders: [Resource] = []
    private var googleTasks: [Resource] = []
    @ObservationIgnored private var liveAhead: (events: [Resource], read: Date)?
    /// Google's events for today, read at most every five minutes.
    @ObservationIgnored private var live: (events: [Resource], read: Date)?

    /// Overlaps are listed right at the event.
    func listed(_ offers: [Offer]) -> [Offer] {
        let shown = agenda?.references ?? []
        return offers.filter { offer in offer.feature != .overlaps || !offer.items.contains(where: shown.contains) }
    }

    func offers(_ data: ThingData) -> [Offer] {
        let umbrella = zip([way].compactMap(\.self), [data.commute].compactMap(\.self)).map { calendar.offer($0, $1, in: OfferContext()) }
        return umbrella + preparations.map { calendar.offer($0, in: OfferContext()) }
    }
    var reminders: [Notice] { [way?.notice()].compactMap(\.self) + Notices.reminders(preparations) }

    // MARK: Umbrella

    static let umbrella = "umbrella"
    private var forecast: (commute: Commute, hours: [ForecastHour], read: Date)?
    private(set) var weatherProblem: String?
    var hasForecast: Bool { forecast != nil }
    /// Worked out again each time, because the next way changes as the day goes on.
    var way: WetWay? { forecast.flatMap { WetWay($0.commute, $0.hours) } }

    /// Asks at most once an hour, and only on days when the user sets off within a day.
    func readForecast(_ data: ThingData) async {
        guard let commute = data.commute else {
            forecast = nil
            weatherProblem = nil
            return
        }
        if let forecast, forecast.commute == commute, forecast.read > .now.addingTimeInterval(-3_600) { return }
        guard let next = commute.next(after: .now), next.leaves.timeIntervalSinceNow < 24 * 3_600 else {
            forecast = nil
            return
        }
        do {
            let hours = try await Forecast.hours(commute, from: next.leaves.addingTimeInterval(-3_600), to: next.returns.addingTimeInterval(2 * 3_600))
            guard data.commute == commute else { return }
            forecast = (commute, hours, .now)
            weatherProblem = nil
        } catch {
            guard !Task.isCancelled, data.commute == commute else { return }
            // An old forecast for other times or another place is worse than none.
            if forecast?.commute != commute || (forecast?.read ?? .distantPast) < .now.addingTimeInterval(-6 * 3_600) { forecast = nil }
            if weatherProblem == nil { Usage.log(.problem("weather", UsageWord(error))) }
            weatherProblem = "Apple Weather can’t be reached right now."
        }
    }

    func part(_ name: String, _ data: ThingData) -> AnyView? {
        name == Self.umbrella ? Page(title: "Rain on your way", detail: "A word before you leave, if rain or snow is likely.") { WayPage(calendar: self, data: data) }.erased : nil
    }

    func preparation(for offer: Offer) -> Briefing.Preparation? {
        preparations.first { $0.event.reference == offer.items.first }
    }

    func refresh(_ data: ThingData) async {
        // Today's events show at once. Google's follow when it replies, and related items when
        // the model has loaded.
        show(try? await data.engine.briefing(scope: data.scope, embedder: nil, liveEvents: live?.events ?? []))
        // In the background too, or it would come too late.
        await readForecast(data)
        guard data.isActive else { return }
        await readLive(data)
        show(try? await data.engine.briefing(scope: data.scope, embedder: data.embedder, liveEvents: live?.events ?? []))
    }

    private func show(_ briefing: Briefing?) {
        guard let briefing else { return }
        today = briefing.today
        preparations = briefing.preparations
    }

    /// What is on this iPhone first, and Google's part when it replies.
    func readAgenda(_ data: ThingData) async {
        let start = Calendar.current.startOfDay(for: .now), end = Calendar.current.date(byAdding: .day, value: Agenda.daysAhead, to: start)!
        // Long trips that began earlier are still on.
        let own = await data.items(SearchFilter(sources: [.nativeCalendar], after: start.addingTimeInterval(-30 * 86_400), before: end))
        agenda = Agenda(own + (liveAhead?.events ?? []))
        openReminders = await data.items(SearchFilter(sources: [.reminders]), newestFirst: false)
        if (liveAhead?.read ?? .distantPast) < .now.addingTimeInterval(-300) {
            liveAhead = (await events(data, from: start, to: end, keeping: liveAhead?.events ?? []), .now)
            googleTasks = await openTasks(data)
        }
        guard !Task.isCancelled else { return }
        agenda = Agenda(own + (liveAhead?.events ?? []))
    }

    private func openTasks(_ data: ThingData) async -> [Resource] {
        var found: [Resource] = []
        for account in data.accounts(.googleTasks) {
            do {
                found += try await account.source.search("", after: nil, before: nil, limit: 50).map(\.resource).filter { data.isConnected($0.reference) }
                data.note(nil, .googleTasks, account: account.account)
            } catch {
                data.note(error.localizedDescription, .googleTasks, account: account.account)
                found += googleTasks.filter { $0.reference.account == account.account }
            }
        }
        data.remember(found)
        return found
    }

    /// Everything on every calendar in the days in which another time is looked for, and
    /// whether all of them could be read.
    func busy(_ data: ThingData, around event: Resource) async -> (events: [Resource], isComplete: Bool) {
        guard let start = event.created.map(Calendar.current.startOfDay) else { return ([], true) }
        let end = Calendar.current.date(byAdding: .day, value: Schedule.daysAhead + 1, to: start)!
        let own = await data.items(SearchFilter(sources: [.nativeCalendar], after: start.addingTimeInterval(-30 * 86_400), before: end))
        var isComplete = true, live: [Resource] = []
        for account in data.accounts(.googleCalendar) {
            guard let source = account.source as? GoogleCalendarSource, let found = try? await source.events(from: start, to: end) else {
                isComplete = false
                continue
            }
            live += found
        }
        return (own + live, isComplete)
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

    /// Events that someone is invited to. The iPhone's calendars know a year ahead, and Google
    /// is asked for two months.
    func find(_ feature: FeatureID, _ request: FeatureRequest, _ data: ThingData) async throws -> [Resource] {
        guard feature == .upcomingEvents else { return [] }
        let end = Date.now.addingTimeInterval(60 * 86_400)
        let own = await data.items(SearchFilter(sources: [.nativeCalendar], after: .now), newestFirst: false)
        let all = own + (await events(data, from: .now, to: end))
        try Task.checkCancellation()
        return Array(Schedule.deduplicated(all.filter { $0.isShared(with: request.addresses) && $0.details["canceled"] != "true" })
            .sorted { ($0.created ?? .distantFuture) < ($1.created ?? .distantFuture) }.prefix(request.limit))
    }

    func accessEnded(_ sources: Set<SourceKind>, account: String) {
        if sources.contains(.googleTasks) { googleTasks.removeAll { $0.reference.account == account } }
        guard sources.contains(.googleCalendar) else { return }
        live = nil
        liveAhead = nil
        agenda = nil
        today.removeAll { $0.reference.source == .googleCalendar && $0.reference.account == account }
    }

    func forget() {
        live = nil
        liveAhead = nil
        agenda = nil
        openReminders = []
        googleTasks = []
        today = []
        preparations = []
        forecast = nil
        weatherProblem = nil
    }

    let examples = ["What do I need for Monday?", "What’s on this week?", "What’s on tomorrow?"]

    static func checkOff(_ task: Resource) -> ReviewRequest {
        ReviewRequest(title: "Check off", detail: "It’s marked as done in Reminders.", draft: .check(task.reference))
    }

    /// Events and reminders on this iPhone that may be changed. Google's can't be.
    func actions(for items: [Resource], _ data: ThingData) -> [ItemAction] {
        guard items.count == 1, let event = items.first else { return [] }
        if event.canCheckOff { return [ItemAction(label: "Check Off", symbol: "checkmark.circle", request: Self.checkOff(event))] }
        guard let draft = data.moveDraft(event.reference) else { return [] }
        return [ItemAction(label: "Move", symbol: "calendar.badge.clock", request: ReviewRequest(title: "Move \(event.title)", detail: event.when, draft: draft))]
    }

    func element(_ context: ElementContext) -> AnyView? {
        switch context.place {
        case .home where !today.isEmpty: TodaySection(events: today).erased
        case .source: context.resources.first.map { item in
            SmallCard(
                title: item.created?.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) ?? item.title,
                lines: [item.kind == .event ? item.hours : nil, item.details["location"]].compactMap(\.self).filter { !$0.isEmpty }).erased
        }
        case .result where context.feature?.id == .upcomingEvents: AgendaList(events: context.resources, data: context.data).erased
        case .page: AgendaSection(calendar: self, data: context.data).erased
        case .review: context.draft.flatMap { $0.wrappedValue.call.tool == .updateEvent ? MoveReview(calendar: self, context: context, draft: $0).erased : nil }
        case .detail where context.offer?.feature == .umbrella: WayPage(calendar: self, data: context.data, isSaid: true).erased
        case .detail: context.offer.flatMap(preparation).map { PreparationPage(preparation: $0, data: context.data).erased }
        default: nil
        }
    }
}
