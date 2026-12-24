import AIThingCore
import AIThingRuntime
import SwiftUI

struct OnboardingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Make sense of what’s already on your iPhone")
                            .font(.largeTitle.bold())
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Text("AI Thing searches and organizes your photos, files and calendar on this device. There’s no account to create.")
                            .foregroundStyle(.secondary)
                    }
                    .listRowBackground(Color.clear)
                    // Clear of the section's rounded corners, which cut off the text.
                    .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                }

                Section {
                    ForEach(ThingContract.builtIn.filter { $0.id != .mail }) { thing in
                        Toggle(isOn: Binding(
                            get: { model.isEnabled(thing) },
                            set: { isOn in
                                model.setEnabled(isOn, for: thing)
                                guard isOn else { return }
                                Task {
                                    for source in thing.sources where model.authorizations[source] == .notRequested {
                                        await model.requestAccess(to: source)
                                    }
                                }
                            }
                        )) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(thing.name)
                                    Text(thing.purpose)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: thing.symbol)
                            }
                        }
                    }
                } header: {
                    Text("Choose where to start")
                } footer: {
                    Text("iOS will ask you to allow Photos and Calendar. For Files, you pick folders later in Intelligence, where you can also connect Gmail and Google Calendar. You can change this any time.")
                }

                Section {
                    CatalogRow(model: CatalogModel.embedding)
                    if let language = CatalogModel.recommended(available: ModelRuntime.availableMemory) {
                        CatalogRow(model: language)
                    }
                } header: {
                    Text("Models")
                } footer: {
                    Text("Optional, and you can add them later. Without them, search matches words only and there are no written answers.")
                }

                Section("Good to know") {
                    Label("Changes to your photos, files or calendar always need your approval.",
                          systemImage: "checkmark.shield")
                    Label("Answers can be wrong. They list the items they came from, so you can check.",
                          systemImage: "text.magnifyingglass")
                }
            }
            .safeAreaBar(edge: .bottom) {
                Button {
                    model.completeOnboarding()
                } label: {
                    Text(model.settings.enabledThings.isEmpty ? "Skip for Now" : "Continue")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .padding()
            }
        }
    }
}
