import AIThingCore
import SwiftUI

/// An event with what may be useful for it, below its title.
struct PreparationPage: View {
    @Environment(Router.self) private var router
    let preparation: Briefing.Preparation
    let data: ThingData
    @State private var summary = ""
    @State private var problem: String?
    @State private var task: Task<Void, Never>?

    var body: some View {
        let event = preparation.event
        CardGroup {
            Button { router.item = event } label: {
                ItemRow(title: event.title, detail: [event.when, event.details["location"]].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: ", ")) { Chevron() }
            }
            .buttonStyle(.row).accessibilityHint("Opens the event")
        }
        data.element(.whosComing, for: [event])
        GroupTitle("May be useful")
        ItemList(references: preparation.related.map(\.id))
        GroupTitle("Summary")
        if !summary.isEmpty { Text(summary).textSelection(.enabled).padding(.bottom, 12) }
        if let problem { Problem(problem).padding(.bottom, 12) }
        if data.model(.chat) == nil {
            Text("Add a language model to get a summary.").font(.subheadline).foregroundStyle(.secondaryText)
            Button("Get a Model") { router.push(.models) }.buttonStyle(.soft).padding(.top, 10)
        } else if task != nil {
            HStack {
                LoadingRow("Writing")
                Button("Stop") { task?.cancel() }.buttonStyle(.soft)
            }
        } else {
            Button(summary.isEmpty ? "Write a Summary" : "Write Again", action: summarize).buttonStyle(.soft)
            Note("Written on this iPhone from the items above. It can be wrong.")
        }
        Color.clear.frame(height: 0).onDisappear { task?.cancel() }
    }

    private func summarize() {
        Usage.tap("write_summary", on: "get_ready")
        guard let model = data.model(.chat) else { return }
        summary = ""
        problem = nil
        task = Task {
            defer { task = nil }
            do {
                for try await piece in try await data.engine.prepare(preparation.event, related: preparation.related, model: model) { summary += piece }
            } catch is CancellationError {} catch { problem = error.localizedDescription }
        }
    }
}
