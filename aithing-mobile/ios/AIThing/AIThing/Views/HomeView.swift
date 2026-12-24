import AIThingCore
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    let openAsk: () -> Void

    private var enabled: [ThingContract] {
        ThingContract.builtIn.filter { $0.isAvailable && model.isEnabled($0) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if enabled.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing Turned On", systemImage: "square.stack.3d.up")
                    } description: {
                        Text("Turn on Photos, Files or Calendar in the Intelligence tab to get started.")
                    }
                } else {
                    List {
                        Section {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Nothing analyzed yet")
                                    .font(.headline)
                                Text("This early build can manage access, but it doesn’t read your photos, files or events yet.")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Section("Sources") {
                            ForEach(enabled) { thing in
                                NavigationLink(value: thing.id) {
                                    ThingRow(thing: thing, status: model.status(of: thing))
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Home")
            .thingDestinations()
            .toolbar {
                Button("Ask", systemImage: "text.bubble", action: openAsk)
            }
        }
    }
}
