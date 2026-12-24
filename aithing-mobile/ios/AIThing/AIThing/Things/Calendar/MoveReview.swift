import AIThingCore
import SwiftUI

/// Another time for an event: the day with what is on it, and up to three times that are free
/// on every calendar.
struct MoveReview: View {
    let calendar: CalendarInterface
    let context: ElementContext
    @Binding var draft: ActionDraft
    @State private var moving: Resource?
    @State private var events: [Resource] = []
    @State private var times: [Schedule.FreeTime]?
    @State private var isComplete = true
    @State private var picksOther = false

    init(calendar: CalendarInterface, context: ElementContext, draft: Binding<ActionDraft>) {
        self.calendar = calendar
        self.context = context
        _draft = draft
    }

    private var start: Date { draft.date("start") ?? .now }
    private var end: Date { draft.date("end") ?? start.addingTimeInterval(3_600) }
    private var isMoved: Bool { start != moving?.created || end != moving?.ends }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let moving {
                DayTimeline(events: events, moving: moving, start: start, end: end, isMoved: isMoved).padding(.top, 8)
            }
            if let times {
                CardGroup {
                    ForEach(times, id: \.self) { time in
                        choice(time.title(for: moving!), note(time), isOn: !picksOther && time.start == start) {
                            picksOther = false
                            move(time.start, time.end)
                        }
                    }
                    choice("Another time", times.isEmpty ? "No free time was found in the next days" : nil, isOn: picksOther) { picksOther = true }
                }
                if picksOther { EventTimes(draft: $draft) }
                if moving?.details["recurring"] == "true" { span }
            } else { LoadingRow("Looking for free times") }
        }
        .task { await load() }
        .sensoryFeedback(.selection, trigger: start)
    }

    private func choice(_ title: String, _ detail: String?, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { ItemRow(title: title, detail: detail) { ChoiceMark(isOn: isOn) } }
            .buttonStyle(.row).accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func note(_ time: Schedule.FreeTime) -> String {
        if let after = time.after { return "Right after \(after)" }
        return isComplete ? "Free on all your calendars" : "Free on this iPhone’s calendars. Google couldn’t be checked."
    }

    private var span: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("It repeats. What should move?").font(.subheadline.weight(.semibold))
            Segments(
                label: "What should move",
                selection: Binding(get: { EventSpan(rawValue: draft.text("span")) ?? .this }, set: { draft = draft.setting("span", to: .string($0.rawValue)) }),
                choices: [.init(value: .this, name: "Only this"), .init(value: .future, name: "Later ones"), .init(value: .all, name: "All")])
        }
    }

    private func move(_ start: Date, _ end: Date) { draft = draft.setting("start", to: .date(start)).setting("end", to: .date(end)) }

    private func load() async {
        guard times == nil, let item = draft.targets.first else { return }
        guard let event = await context.data.resources([item]).first else {
            times = []
            picksOther = true
            return
        }
        moving = event
        let busy = await calendar.busy(context.data, around: event)
        guard !Task.isCancelled else { return }
        (events, isComplete) = busy
        let found = Schedule.freeTimes(for: event, among: busy.events)
        times = found
        // Nothing to choose from an answer that already names a time.
        if isMoved { picksOther = !found.contains { $0.start == start } }
        else if let first = found.first { move(first.start, first.end) } else { picksOther = true }
    }
}

/// Part of a day, with the event that moves outlined and its new time filled.
struct DayTimeline: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .footnote) private var hour = 48.0
    @ScaledMetric(relativeTo: .footnote) private var labels = 54.0
    let events: [Resource]
    let moving: Resource
    let start: Date
    let end: Date
    let isMoved: Bool

    private var isSameDay: Bool { Calendar.current.isDate(start, inSameDayAs: moving.created ?? start) }

    var body: some View {
        // On its own day, the old time shows as well. Another day shows what is on it.
        let from = isSameDay ? min(start, moving.created ?? start) : start, to = isSameDay ? max(end, moving.ends ?? end) : end
        let line = Timeline(events, around: from..<max(to, from.addingTimeInterval(60)))
        VStack(alignment: .leading, spacing: 12) {
            if !isSameDay { Text(start, format: .dateTime.weekday(.wide).month(.wide).day()).font(.subheadline.weight(.semibold)) }
            GeometryReader { geometry in
                let width = max(0, geometry.size.width - labels)
                ZStack(alignment: .topLeading) {
                    ForEach(0...max(1, line.hours), id: \.self) { index in
                        HStack(spacing: 8) {
                            Text(line.start.addingTimeInterval(Double(index) * 3_600), format: .dateTime.hour()).font(.footnote).foregroundStyle(.secondaryText).fixedSize()
                            Rectangle().fill(.line).frame(height: 0.7)
                        }
                        .frame(height: 18).offset(y: Double(index) * hour - 9)
                    }
                    ForEach(line.blocks) { block in
                        let isMoving = block.event.reference == moving.reference
                        let column = width / Double(block.columns)
                        self.block(block.event.title, block.event.created!, block.event.ends!, line, isMoving ? .old : .busy)
                            .frame(width: max(0, column - (block.columns > 1 ? 3 : 0))).offset(x: labels + Double(block.column) * column + (block.column > 0 ? 3 : 0))
                    }
                    if isMoved { block("New time", start, end, line, .new).frame(width: width).offset(x: labels) }
                }
            }
            .frame(height: Double(line.hours) * hour + 10)
            .animation(reduceMotion ? nil : .smooth, value: start)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            (isMoved ? "New time: \(start.formatted(date: .complete, time: .shortened)) to \(end.formatted(date: .omitted, time: .shortened)). " : "")
                + "Also on that day: " + line.blocks.filter { $0.event.reference != moving.reference }.map { "\($0.event.title), \($0.event.hours)" }.joined(separator: ". "))
    }

    private enum Look { case busy, old, new }

    private func block(_ title: String, _ from: Date, _ to: Date, _ line: Timeline, _ look: Look) -> some View {
        let top = max(0, from.timeIntervalSince(line.start) / 3_600), bottom = min(Double(line.hours), to.timeIntervalSince(line.start) / 3_600)
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        let height = max(20, (bottom - top) * hour - 2)
        return Text(title).font(.footnote.weight(.semibold)).lineLimit(height > 40 ? 2 : 1)
            .foregroundStyle(look == .new ? AnyShapeStyle(.onTint) : look == .old ? AnyShapeStyle(.secondaryText) : AnyShapeStyle(.ink))
            .padding(.horizontal, 12).padding(.vertical, height > 30 ? 5 : 1)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
            .background(look == .new ? AnyShapeStyle(.themeTint) : look == .old ? AnyShapeStyle(.screen) : AnyShapeStyle(.group), in: shape)
            .overlay { if look != .new { shape.strokeBorder(.line, lineWidth: look == .old ? 1.2 : 0.7) } }
            .offset(y: top * hour + 1)
    }
}

#Preview("Timeline") {
    DayTimeline(events: PreviewData.events, moving: PreviewData.events[1], start: PreviewData.events[1].ends!, end: PreviewData.events[1].ends!.addingTimeInterval(3_600), isMoved: true)
        .padding(20).themed()
}
#Preview("Timeline, dark Forest") {
    DayTimeline(events: PreviewData.events, moving: PreviewData.events[1], start: PreviewData.events[1].ends!, end: PreviewData.events[1].ends!.addingTimeInterval(3_600), isMoved: true)
        .padding(20).themed().environment(\.theme, .named("forest")).preferredColorScheme(.dark)
}
