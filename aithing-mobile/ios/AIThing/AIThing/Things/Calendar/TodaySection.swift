import AIThingCore
import SwiftUI

/// What's left of today, below the suggestions on Home.
struct TodaySection: View {
    @Environment(Router.self) private var router
    let events: [Resource]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GroupTitle("Today")
            CardGroup {
                ForEach(events) { event in
                    Button { router.item = event } label: {
                        ItemRow(title: event.title, detail: [event.hours, event.details["location"]].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: ", "))
                    }
                    .buttonStyle(.row).accessibilityHint("Opens the event")
                }
            }
        }
    }
}

extension Resource {
    /// "1:30 to 2:30 PM", or "All day".
    var hours: String {
        guard let start = created else { return "" }
        if Schedule.isAllDay(self) { return "All day" }
        guard let ends, ends > start else { return start.formatted(date: .omitted, time: .shortened) }
        guard Calendar.current.isDate(start, inSameDayAs: ends) else {
            return "\(start.formatted(date: .omitted, time: .shortened)) to \(ends.formatted(date: .abbreviated, time: .shortened))"
        }
        return (start..<ends).formatted(date: .omitted, time: .shortened).replacingOccurrences(of: " – ", with: " to ").replacingOccurrences(of: "–", with: " to ")
    }
}

#Preview("Today") { Page(title: "Worth a look") { TodaySection(events: PreviewData.events) }.previewed() }
#Preview("Today, dark") { Page(title: "Worth a look") { TodaySection(events: PreviewData.events) }.previewed().preferredColorScheme(.dark) }
