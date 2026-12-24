import AIThingCore
import SwiftUI

struct IntelligenceView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @State private var isAddingThing = false

    var body: some View {
        NavigationStack {
            ThemedList {
                Section("Things") {
                    ForEach(Things.registry.contracts) { thing in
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
                                        .font(.subheadline).foregroundStyle(.secondaryText)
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
                }
            }
            .navigationTitle("Intelligence")
            .thingDestinations()
            .toolbar { SettingsButton() }
            .sheet(isPresented: $isAddingThing) { CustomThingEditor(thing: CustomThing()) }
        }
        .tips(.intelligence, isAvailable: !isAddingThing)
    }
}

extension View {
    func thingDestinations() -> some View {
        navigationDestination(for: ThingID.self) { id in
            if let thing = Things.registry.contracts.first(where: { $0.id == id }) {
                ThingDetailView(thing: thing)
            }
        }
    }
}
