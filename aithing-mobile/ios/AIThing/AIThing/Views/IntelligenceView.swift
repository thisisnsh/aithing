import AIThingCore
import SwiftUI

struct IntelligenceView: View {
    @Environment(AppModel.self) private var model
    @State private var isConfirmingErase = false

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
                    LabeledContent("Installed", value: "None")
                } header: {
                    Text("Models")
                } footer: {
                    Text("Models that run on this iPhone will be listed here.")
                }

                Section {
                    Button("Erase All App Data", role: .destructive) {
                        isConfirmingErase = true
                    }
                    .confirmationDialog(
                        "Erase all app data?", isPresented: $isConfirmingErase,
                        titleVisibility: .visible
                    ) {
                        Button("Erase", role: .destructive) { model.eraseAll() }
                    } message: {
                        Text("This removes your choices and folder list from AI Thing. Your photos, files and events aren’t touched.")
                    }
                } header: {
                    Text("Privacy")
                } footer: {
                    Text("AI Thing stores your choices and the folders you add on this iPhone. This build makes no network requests. System permissions can be changed in Settings.")
                }

                Section("About") {
                    LabeledContent("Version", value: Bundle.main.shortVersion)
                    Link("Source Code", destination: URL(string: "https://github.com/thisisnsh/aithing")!)
                }
            }
            .navigationTitle("Intelligence")
            .thingDestinations()
        }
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
