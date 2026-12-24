import AIThingCore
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
                        Text("AI Thing is being built to search and organize your photos, files and calendar on this device. There’s no account to create.")
                            .foregroundStyle(.secondary)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    ForEach(ThingContract.builtIn.filter(\.isAvailable)) { thing in
                        Toggle(isOn: Binding(
                            get: { model.isEnabled(thing) },
                            set: { model.setEnabled($0, for: thing) }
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
                    Text("Turning one on doesn’t share anything yet. You’ll be asked for access separately, and you can change this any time in Intelligence.")
                }

                Section("Good to know") {
                    Label("Changes to your photos, files or calendar always need your approval.",
                          systemImage: "checkmark.shield")
                    Label("This is an early build. It can manage access, but it can’t search or organize yet.",
                          systemImage: "hammer")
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
