import AIThingCore
import SwiftUI

struct IntelligenceView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @State private var isAddingThing = false

    var body: some View {
        NavigationStack {
            List {
                Section("Things") {
                    ForEach(ThingContract.builtIn) { thing in
                        NavigationLink(value: thing.id) {
                            ThingRow(thing: thing, status: model.status(of: thing))
                        }
                    }
                }
                Section {
                    ForEach(services.customThings) { thing in
                        NavigationLink { CustomThingView(id: thing.id) } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(thing.name)
                                    Text(thing.isEnabled ? thing.trigger.label : "Off")
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }
                            } icon: { Image(systemName: thing.symbol) }
                        }
                    }
                    Button("New Thing", systemImage: "plus") { isAddingThing = true }
                        .tipSpot(.intelligenceNewThing)
                } header: {
                    Text("Your Things")
                } footer: {
                    Text("Combine searches of your photos, files, calendar and mail into something you can run again.")
                }
                Section("Models") {
                    NavigationLink { ModelsView() } label: {
                        LabeledContent("On This iPhone", value: services.models.installed.isEmpty ? "None" : "\(services.models.installed.count)")
                            .tipSpot(.intelligenceModels)
                    }
                    NavigationLink { ProvidersView() } label: {
                        LabeledContent("Connections", value: model.settings.providers.isEmpty ? "None" : "\(model.settings.providers.count)")
                    }
                }
                Section("Personal") {
                    NavigationLink("What AI Thing Knows") { MemoriesView() }
                    NavigationLink("Activity") { ActivityView() }
                    NavigationLink("Privacy and Data") { DataView() }
                }
                Section("About") {
                    Button("Show Tips Again") { model.update { $0.seenTips = [] } }
                    LabeledContent("Version", value: Bundle.main.shortVersion)
                    Link("Source Code", destination: URL(string: "https://github.com/thisisnsh/aithing")!)
                    NavigationLink("Acknowledgments") { AcknowledgmentsView() }
                }
            }
            .navigationTitle("Intelligence")
            .thingDestinations()
            .sheet(isPresented: $isAddingThing) { CustomThingEditor(thing: CustomThing()) }
        }
        .tips(.intelligence, isAvailable: !isAddingThing)
    }
}

extension View {
    func thingDestinations() -> some View {
        navigationDestination(for: ThingID.self) { id in
            if let thing = ThingContract.builtIn.first(where: { $0.id == id }) {
                ThingDetailView(thing: thing)
            }
        }
    }
}

private extension Bundle {
    var shortVersion: String {
        infoDictionary?["CFBundleShortVersionString"] as? String ?? "–"
    }
}

private struct AcknowledgmentsView: View {
    private let items: [(String, String, String)] = [
        ("MLX Swift", "MIT License", "https://github.com/ml-explore/mlx-swift"),
        ("MLX Swift LM", "MIT License", "https://github.com/ml-explore/mlx-swift-lm"),
        ("Swift Transformers", "Apache License 2.0", "https://github.com/huggingface/swift-transformers"),
        ("Swift Jinja", "Apache License 2.0", "https://github.com/huggingface/swift-jinja"),
        ("XGrammar", "Apache License 2.0", "https://github.com/mlc-ai/xgrammar"),
    ]

    var body: some View {
        List {
            Section {
                ForEach(items, id: \.0) { item in
                    Link(destination: URL(string: item.2)!) {
                        LabeledContent(item.0, value: item.1)
                    }
                    .tint(.primary)
                }
            } footer: {
                Text("AI Thing is free software under the GNU General Public License, version 3. Each model lists its own license.")
            }
        }
        .navigationTitle("Acknowledgments")
        .navigationBarTitleDisplayMode(.inline)
    }
}
