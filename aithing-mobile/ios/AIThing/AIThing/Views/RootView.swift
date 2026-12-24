import AIThingCore
import SwiftUI

enum AppTab: Hashable {
    case home, ask, intelligence
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab = AppTab.home

    var body: some View {
        @Bindable var model = model
        content
            .onChange(of: scenePhase, initial: true) { _, phase in
                switch phase {
                case .active: model.becameActive()
                // Stops early, so no GPU work is left when the app reaches the background.
                case .inactive: model.services?.indexer.stop()
                case .background: model.leftForeground()
                default: break
                }
            }
            .alert(
                "Something Went Wrong",
                isPresented: Binding(
                    get: { model.alert != nil }, set: { if !$0 { model.alert = nil } }),
                presenting: model.alert
            ) { _ in
                Button("OK") {}
            } message: { Text($0) }
    }

    @ViewBuilder private var content: some View {
        if let services = model.services {
            Group {
                if model.settings.hasCompletedOnboarding {
                    TabView(selection: $tab) {
                        Tab("Home", systemImage: "house", value: .home) {
                            HomeView(openAsk: { tab = .ask }, openIntelligence: { tab = .intelligence })
                        }
                        Tab("Ask", systemImage: "text.bubble", value: .ask) {
                            AskView()
                        }
                        Tab("Intelligence", systemImage: "square.stack.3d.up", value: .intelligence) {
                            IntelligenceView()
                        }
                    }
                } else {
                    OnboardingView()
                }
            }
            .environment(services)
        } else {
            ContentUnavailableView {
                Label("Data Can’t Be Read", systemImage: "lock.doc")
            } description: {
                Text("Your data is still on this iPhone. Unlock it, make sure there is free storage, and try again.")
            } actions: {
                Button("Try Again") { model.load() }
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}
