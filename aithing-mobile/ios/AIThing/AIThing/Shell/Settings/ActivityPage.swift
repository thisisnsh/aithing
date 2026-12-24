import AIThingCore
import SwiftUI

/// Every change to the user's items and everything that was sent, by day. Changes can be taken
/// back as long as their source allows it.
struct ActivityPage: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    @State private var entries: [ActivityEntry]?
    @State private var undoing: ActivityEntry.ID?
    @State private var isClearing = false

    var body: some View {
        Page(title: "Activity") {
            VStack(alignment: .leading, spacing: 0) {
                CardGroup { Button { router.push(.dismissed) } label: { LinkRow(title: "Suggestions you put away") }.buttonStyle(.row) }
                if let entries {
                    if entries.isEmpty {
                        EmptyNote(symbol: "list.bullet.rectangle", title: "Nothing yet", detail: "Changes to your items and anything you send to a connected model are listed here.").padding(.top, 14)
                    } else {
                        ActivityList(entries: entries, undoing: undoing, undo: undo)
                        Button("Clear Activity") { isClearing = true }.buttonStyle(.softDelete).padding(.top, 24)
                    }
                } else { LoadingRow("Loading").padding(.top, 14) }
            }
            .task { await load() }
        }
        .confirmationDialog("Clear the activity?", isPresented: $isClearing, titleVisibility: .visible) {
            Button("Clear", role: .destructive) {
                Usage.log(.dataDeleted("activity"))
                Task {
                    do { try await services.library.deleteActivity() } catch { model.fail(error) }
                    await load()
                }
            }
        } message: { Text("What was changed stays as it is, but can’t be undone here anymore.") }
    }

    private func load() async { entries = (try? await services.library.activity()) ?? [] }

    private func undo(_ entry: ActivityEntry) {
        guard let draft = entry.undo, undoing == nil else { return }
        undoing = entry.id
        Task {
            router.toast = await services.undo(draft)
            undoing = nil
            await load()
        }
    }
}

private struct ActivityList: View {
    let entries: [ActivityEntry]
    let undoing: ActivityEntry.ID?
    let undo: (ActivityEntry) -> Void

    var body: some View {
        let days = Dictionary(grouping: entries) { Calendar.current.startOfDay(for: $0.created) }.sorted { $0.key > $1.key }
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(days, id: \.key) { day, entries in
                Text(name(day)).font(.subheadline.weight(.semibold)).padding(.top, 24).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
                ForEach(entries) { entry in ActivityRow(entry: entry, isUndoing: undoing == entry.id) { undo(entry) } }
            }
        }
    }

    private func name(_ day: Date) -> String {
        Calendar.current.isDateInToday(day) ? "Today" : Calendar.current.isDateInYesterday(day) ? "Yesterday" : day.formatted(.dateTime.weekday(.wide).month(.wide).day())
    }
}

private struct ActivityRow: View {
    let entry: ActivityEntry
    let isUndoing: Bool
    let undo: () -> Void
    @State private var isOpen = false

    private var symbol: String {
        if entry.outcome == .failed { return "exclamationmark.triangle" }
        let tool = entry.tools.first.flatMap(Things.registry.tools.definition)
        return switch entry.kind {
        case .action: tool?.deletes == true ? "trash" : tool.flatMap { Things.registry.contract($0.thing)?.symbol } ?? "checkmark"
        case .disclosure: "cloud"
        case .workflow: "play"
        }
    }

    /// Everything that is known about it, once it's tapped.
    private var detail: String? {
        let more = [
            entry.created.formatted(date: .omitted, time: .shortened), entry.kind == .disclosure ? nil : entry.model,
            entry.sources.isEmpty ? nil : entry.sources.map(\.name).formatted(.list(type: .and)),
        ].compactMap(\.self).joined(separator: ", ")
        return isOpen ? [entry.detail, more].compactMap(\.self).joined(separator: "\n") : entry.isUndone == true ? "Undone" : entry.detail ?? more
    }

    var body: some View {
        ItemRow(title: entry.summary.hasSuffix(".") ? String(entry.summary.dropLast()) : entry.summary, detail: detail, leading: IconTile(symbol: symbol)) {
            if isUndoing { ProgressView() } else if entry.undo != nil {
                Button("Undo", action: undo).buttonStyle(.soft).accessibilityLabel("Undo \(entry.summary)")
            }
        }
        .lines(isOpen ? 40 : 2)
        .contentShape(.rect)
        .onTapGesture { withAnimation { isOpen.toggle() } }
        .accessibilityAction(named: isOpen ? "Show less" : "Show more") { isOpen.toggle() }
    }
}

private struct ActivityPreview: View {
    var body: some View { Page(title: "Activity") { ActivityList(entries: PreviewData.activity, undoing: nil) { _ in } }.previewed() }
}

#Preview("Activity") { ActivityPreview() }
#Preview("Activity, dark") { ActivityPreview().preferredColorScheme(.dark) }
