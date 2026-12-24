import AIThingCore
import MapKit
import SwiftUI

/// Where someone goes and when, and whether they need an umbrella for it.
struct WayPage: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    let calendar: CalendarInterface
    let data: ThingData
    /// The page of a suggestion says it at the top already.
    var isSaid = false
    @State private var isChoosing = false
    @State private var mark: Forecast.Mark?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let commute = data.commute {
                if let problem = calendar.weatherProblem { Problem(problem).padding(.bottom, 14) }
                else if isSaid {} else if let way = calendar.way { Text(way.reason(to: commute.name)).font(.title3).padding(.bottom, 8) }
                else if calendar.hasForecast { Text("No rain or snow on your next way.").font(.title3).padding(.bottom, 8) }
                attribution
            }
            GroupTitle("Where you go")
            CardGroup {
                Button { isChoosing = true } label: { LinkRow(title: data.commute?.name ?? "Choose a place", value: data.commute == nil ? nil : "Change") }.buttonStyle(.row)
            }
            if let commute = data.commute {
                GroupTitle("When")
                WeekdayPicker(days: Binding(get: { commute.weekdays }, set: { days in change { $0.weekdays = days } })).padding(.bottom, 12)
                CardGroup {
                    DatePicker("You leave", selection: time(\.leaves), displayedComponents: .hourAndMinute).frame(minHeight: 54)
                    DatePicker("You come back", selection: time(\.returns), displayedComponents: .hourAndMinute).frame(minHeight: 54)
                }
                if !model.settings.notifies {
                    Note("Notifications are off, so this shows only on Home.")
                    Button("Turn On Notifications") { Task { await model.setNotifications(true) } }.buttonStyle(.soft).padding(.top, 10)
                }
                Button("Turn Off") { set(nil) }.buttonStyle(.softDelete).padding(.top, 24)
            }
            Note("Apple Weather gets the place, rounded to about a kilometer. Apple Maps gets what you type to find it. AI Thing never looks up where you are.")
        }
        .sheet(isPresented: $isChoosing) { PlaceSearch { place in set(data.commute.map { $0.moved(to: place) } ?? place) } }
        .task(id: data.commute) {
            // Waits until the times stay as they are.
            guard data.commute != nil, (try? await Task.sleep(for: .milliseconds(600))) != nil else { return }
            await calendar.readForecast(data)
            if mark == nil { mark = await Forecast.mark() }
        }
    }

    /// Apple asks for its mark and this link next to its weather.
    private var attribution: some View {
        HStack(spacing: 10) {
            if let mark {
                AsyncImage(url: scheme == .dark ? mark.dark : mark.light) { $0.resizable().scaledToFit() } placeholder: { Text(verbatim: "\u{F8FF} Weather") }
                    .frame(height: 14).accessibilityLabel("Apple Weather")
            } else { Text(verbatim: "\u{F8FF} Weather").accessibilityLabel("Apple Weather") }
            Button("Data sources") {
                Usage.tap("weather_sources", on: "umbrella")
                openURL(mark?.legal ?? URL(string: "https://weatherkit.apple.com/legal-attribution.html")!)
            }
            .buttonStyle(.plain).underline().frame(minHeight: 44).contentShape(.rect)
        }
        .font(.footnote).foregroundStyle(.secondaryText)
    }

    private func set(_ commute: Commute?) { data.setCommute(commute) }

    private func change(_ edit: (inout Commute) -> Void) {
        guard var commute = data.commute else { return }
        edit(&commute)
        set(commute)
    }

    private func time(_ part: WritableKeyPath<Commute, Int>) -> Binding<Date> {
        Binding {
            let minutes = data.commute?[keyPath: part] ?? 0
            return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        } set: { date in
            let clock = Calendar.current.dateComponents([.hour, .minute], from: date)
            change { $0[keyPath: part] = (clock.hour ?? 0) * 60 + (clock.minute ?? 0) }
        }
    }
}

/// The days of the week, in the order the user is used to.
private struct WeekdayPicker: View {
    @Environment(\.dynamicTypeSize) private var size
    @Binding var days: Set<Int>

    var body: some View {
        let calendar = Calendar.current, order = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: size.isAccessibilitySize ? 4 : 7), spacing: 6) {
            ForEach(order, id: \.self) { day in
                let isOn = days.contains(day)
                Button { if isOn { days.remove(day) } else { days.insert(day) } } label: {
                    Text(calendar.veryShortStandaloneWeekdaySymbols[day - 1]).font(.body.weight(.semibold))
                        .foregroundStyle(isOn ? .onTint : .ink).frame(maxWidth: .infinity, minHeight: 44)
                        .background(isOn ? AnyShapeStyle(.themeTint) : AnyShapeStyle(.group), in: .rect(cornerRadius: 14))
                }
                .buttonStyle(.plain).accessibilityLabel(calendar.standaloneWeekdaySymbols[day - 1]).accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

private struct PlaceSearch: View {
    @Environment(\.dismiss) private var dismiss
    let choose: (Commute) -> Void
    @State private var text = ""
    @State private var found: [MKMapItem]?
    @State private var problem: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        SheetPage(title: "Where do you go?", detail: "Such as your office or school. Apple Maps gets what you type.") {
            TextField("Name or address", text: $text).focused($isFocused).submitLabel(.search).autocorrectionDisabled().field().padding(.bottom, 14)
            if let problem { Problem(problem) }
            else if let found {
                if found.isEmpty { Text("Nothing found.").font(.subheadline).foregroundStyle(.secondaryText) }
                ForEach(found, id: \.self) { item in
                    Button {
                        let place = item.location.coordinate
                        choose(Commute(name: item.name ?? "there", latitude: place.latitude, longitude: place.longitude))
                        dismiss()
                    } label: { ItemRow(title: item.name ?? "Unnamed place", detail: item.address?.fullAddress ?? "") }.buttonStyle(.row)
                }
            }
        } bottom: { EmptyView() }
            .onAppear { isFocused = true }
            .task(id: text) {
                problem = nil
                guard text.count > 2 else { return found = nil }
                guard (try? await Task.sleep(for: .milliseconds(400))) != nil else { return }
                let request = MKLocalSearch.Request()
                request.naturalLanguageQuery = text
                do { found = try await MKLocalSearch(request: request).start().mapItems } catch {
                    guard !Task.isCancelled else { return }
                    if (error as? MKError)?.code == .placemarkNotFound { found = [] } else {
                        problem = "Apple Maps can’t be reached right now."
                        Usage.log(.problem("place_search", UsageWord(error)))
                    }
                }
            }
    }
}
