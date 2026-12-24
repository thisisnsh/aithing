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
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { model.becameActive() }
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
        switch model.loadState {
        case .failed:
            ContentUnavailableView {
                Label("Settings Can’t Be Read", systemImage: "lock.doc")
            } description: {
                Text("Your saved settings are still on this iPhone. Unlock it and try again.")
            } actions: {
                Button("Try Again") { model.load() }
                    .buttonStyle(.borderedProminent)
            }
        case .loaded where !model.settings.hasCompletedOnboarding:
            OnboardingView()
        case .loaded:
            TabView(selection: $tab) {
                Tab("Home", systemImage: "house", value: .home) {
                    HomeView(openAsk: { tab = .ask })
                }
                Tab("Ask", systemImage: "text.bubble", value: .ask) {
                    AskView()
                }
                Tab("Intelligence", systemImage: "square.stack.3d.up", value: .intelligence) {
                    IntelligenceView()
                }
            }
        }
    }
}
