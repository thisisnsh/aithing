import AIThingCore
import SwiftUI

/// The next two weeks, with the day as a large number, and open tasks as a checklist.
struct AgendaSection: View {
    @Environment(Router.self) private var router
    let calendar: CalendarInterface
    let data: ThingData

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let agenda = calendar.agenda {
                if agenda.days.isEmpty { EmptyNote(symbol: "calendar", title: "Nothing coming up", detail: "Your calendars are free for the next two weeks.") }
                ForEach(agenda.days) { day in
                    ForEach(day.events) { event in
                        AgendaRow(
                            event: event, day: event.reference == day.events.first?.reference ? day.date : nil,
                            account: data.accountName(of: event.reference), related: related(event), overlap: overlap(event))
                    }
                }
            } else { LoadingRow("Reading your calendars") }
            if !calendar.tasks.isEmpty {
                GroupTitle("Tasks")
                CardGroup {
                    ForEach(calendar.tasks) { task in TaskRow(task: task, account: data.accountName(of: task.reference)) }
                }
                if calendar.tasks.contains(where: \.reference.source.isLive) { Note("Google Tasks is read only. Check them off in Google Tasks.") }
            }
            GroupTitle("Before you leave")
            CardGroup {
                Button { router.push(.part(.calendar, CalendarInterface.umbrella)) } label: { LinkRow(title: "Rain on your way", value: data.commute?.name ?? "Off") }.buttonStyle(.row)
            }
        }
        .task(id: data.lastChecked) { await calendar.readAgenda(data) }
    }

    private func related(_ event: Resource) -> [Resource] {
        calendar.preparations.first { $0.event.reference == event.reference }?.related.map(\.resource) ?? []
    }

    /// At the later of the two, where there is one button for both.
    private func overlap(_ event: Resource) -> Offer? {
        data.offers.first { $0.feature == .overlaps && $0.items.last == event.reference }
    }
}

/// The circle checks a reminder off, after a review like every change.
struct TaskRow: View {
    @Environment(Router.self) private var router
    let task: Resource
    var account: String?

    private var isLate: Bool {
        task.created.map { $0 < (task.details["timed"] == "true" ? .now : Calendar.current.startOfDay(for: .now)) } ?? false
    }
    private var detail: String {
        [task.created == nil ? nil : (isLate ? "Late, " : "") + task.when, task.details["list"], account].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: ", ")
    }
    private var circle: some View { Image(systemName: "circle").font(.title3).foregroundStyle(.secondaryText) }

    var body: some View {
        HStack(spacing: 0) {
            if task.canCheckOff {
                Button { router.review = CalendarInterface.checkOff(task) } label: { circle.padding(.trailing, 10).frame(minWidth: 44, minHeight: 44, alignment: .leading).contentShape(.rect) }
                    .buttonStyle(.plain).accessibilityLabel("Check off \(task.title)")
            } else { circle.padding(.trailing, 10).frame(minWidth: 44, minHeight: 44, alignment: .leading).accessibilityHidden(true) }
            Button { router.item = task } label: { ItemRow(title: task.title, detail: detail) }
                .buttonStyle(.row).accessibilityHint("Opens the task")
        }
    }
}

/// Some events, by day.
struct AgendaList: View {
    let events: [Resource]
    let data: ThingData

    var body: some View {
        let sorted = events.sorted { $0.created ?? .distantFuture < $1.created ?? .distantFuture }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(sorted.enumerated()), id: \.element.id) { index, event in
                let isSameDay = index > 0 && sorted[index - 1].created.map { day in event.created.map { Calendar.current.isDate(day, inSameDayAs: $0) } ?? false } ?? false
                AgendaRow(event: event, day: isSameDay ? nil : event.created, account: data.accountName(of: event.reference))
            }
        }
    }
}

struct AgendaRow: View {
    @Environment(Router.self) private var router
    @ScaledMetric(relativeTo: .title2) private var dayWidth = 44.0
    let event: Resource
    /// Nil if the row above is on the same day.
    let day: Date?
    var account: String?
    var related: [Resource] = []
    var overlap: Offer?

    private var when: String {
        let start = event.created ?? .now
        let month = Calendar.current.isDate(start, equalTo: .now, toGranularity: .month) ? nil : start.formatted(.dateTime.month(.wide))
        return [month, event.hours, account].compactMap(\.self).joined(separator: ", ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                if let day {
                    Text(day, format: .dateTime.weekday(.abbreviated)).font(.footnote).foregroundStyle(.secondaryText)
                    Text(day, format: .dateTime.day()).font(.title2.weight(.semibold))
                }
            }
            .lineLimit(1).fixedSize().frame(width: dayWidth, alignment: .leading)
            .accessibilityElement(children: .ignore).accessibilityLabel(day?.formatted(.dateTime.weekday(.wide).day().month(.wide)) ?? "").accessibilityHidden(day == nil)
            VStack(alignment: .leading, spacing: 0) {
                Button { router.item = event } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(event.title).font(.body.weight(.semibold))
                        Text(when).font(.subheadline).foregroundStyle(.secondaryText)
                    }
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
                }
                .buttonStyle(.row).accessibilityHint("Opens the event")
                ForEach(related.prefix(4)) { item in
                    Button { router.item = item } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark").font(.footnote.weight(.semibold)).accessibilityHidden(true)
                            Text(item.title).lineLimit(1)
                        }
                        .font(.subheadline).frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                    }
                    .buttonStyle(.row).accessibilityLabel("Found: \(item.title)")
                }
                if let overlap { Button("Fix the overlap") { router.open(overlap) }.buttonStyle(.soft).padding(.top, 6) }
            }
        }
        .padding(.vertical, 12)
    }
}

#Preview("Agenda") {
    Page(title: "Calendar") {
        AgendaRow(event: PreviewData.events[0], day: PreviewData.events[0].created)
        AgendaRow(event: PreviewData.events[1], day: nil, overlap: PreviewData.offers[3])
        AgendaRow(event: PreviewData.event("Flight to Lisbon", 260, 262), day: PreviewData.event("", 260, 262).created, related: [PreviewData.findings[0].resource])
    }
    .previewed()
}
#Preview("Tasks") { Page(title: "Calendar") { CardGroup { ForEach(PreviewData.tasks) { TaskRow(task: $0) } } }.previewed() }
#Preview("Tasks, dark") { Page(title: "Calendar") { CardGroup { ForEach(PreviewData.tasks) { TaskRow(task: $0) } } }.previewed().preferredColorScheme(.dark) }
#Preview("Tasks, large text") { Page(title: "Calendar") { CardGroup { ForEach(PreviewData.tasks) { TaskRow(task: $0) } } }.previewed().dynamicTypeSize(.accessibility2) }
#Preview("Agenda, dark") { Page(title: "Calendar") { AgendaRow(event: PreviewData.events[0], day: .now, overlap: PreviewData.offers[3]) }.previewed().preferredColorScheme(.dark) }
