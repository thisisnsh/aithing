import AIThingCore
import SwiftUI

/// An upcoming event with what may be useful for it.
struct PreparationView: View {
    @Environment(Services.self) private var services
    let preparation: Briefing.Preparation
    @State private var summary = ""
    @State private var problem: String?
    @State private var task: Task<Void, Never>?

    private func related(_ isPhoto: Bool) -> [ResourceReference] {
        preparation.related.map(\.id).filter { ($0.source == .photos) == isPhoto }
    }

    var body: some View {
        ThemedList {
            Section("Event") { EvidenceList(references: [preparation.event.reference]) }
            Section {
                if !summary.isEmpty { Text(summary).textSelection(.enabled) }
                if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                if task != nil {
                    HStack {
                        ProgressView()
                        Button("Stop") { task?.cancel() }
                    }
                } else {
                    Button(summary.isEmpty ? "Write a Summary" : "Write Again", systemImage: "text.badge.star", action: summarize)
                        .disabled(services.localModel(.chat) == nil)
                }
            } header: { Text("Summary") } footer: {
                Text(services.localModel(.chat) == nil
                    ? "Install a language model in Intelligence to get a summary."
                    : "Written on this iPhone from the items below. It can be wrong.")
            }
            if !related(false).isEmpty { Section("Related Files") { EvidenceList(references: related(false)) } }
            if !related(true).isEmpty { Section("Related Photos") { EvidenceList(references: related(true)) } }
        }
        .navigationTitle(preparation.event.title)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { task?.cancel() }
    }

    private func summarize() {
        summary = ""
        problem = nil
        task = Task {
            defer { task = nil }
            do {
                guard let stream = try await services.prepare(preparation) else { return }
                for try await piece in stream { summary += piece }
            } catch is CancellationError {
            } catch { problem = error.localizedDescription }
        }
    }
}
