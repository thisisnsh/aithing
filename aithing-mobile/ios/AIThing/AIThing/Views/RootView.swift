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
        content
            .onChange(of: scenePhase, initial: true) { _, phase in
                switch phase {
                case .active: model.becameActive()
                // Stops early, so no GPU work is left when the app reaches the background.
                case .inactive: model.becameInactive()
                case .background: model.leftForeground()
                default: break
                }
            }
            .onChange(of: Look(theme: model.settings.theme, appearance: model.settings.appearance, isActive: scenePhase == .active), initial: true) {
                WindowLook.apply($1.theme, $1.appearance)
            }
            .appAlert(isActive: !model.isShowingSettings)
            .onChange(of: model.destination, initial: true) { if $1 != nil { tab = .home } }
    }

    private struct Look: Equatable {
        let theme: Theme
        let appearance: Appearance
        let isActive: Bool
    }

    @ViewBuilder private var content: some View {
        @Bindable var model = model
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
            .themed()
            .sheet(isPresented: $model.isShowingSettings) { SettingsView().appAlert() }
            .environment(services)
        } else {
            ContentUnavailableView {
                Label("Data Can’t Be Read", systemImage: "lock.doc")
            } description: {
                Text("Your data is still on this iPhone. Unlock it, make sure there is free storage, and try again.")
            } actions: {
                Button("Try Again") { model.load() }
                    .prominentButton()
            }
        }
    }
}

private struct AppAlert: ViewModifier {
    @Environment(AppModel.self) private var model
    let isActive: Bool

    func body(content: Content) -> some View {
        content.alert(
            "Something Went Wrong",
            isPresented: Binding(get: { isActive && model.alert != nil }, set: { if !$0 { model.alert = nil } }),
            presenting: model.alert
        ) { _ in
            Button("OK") {}
        } message: { Text($0) }
    }
}

extension View {
    /// Shows failures. A sheet needs its own, because iOS shows nothing behind one.
    func appAlert(isActive: Bool = true) -> some View { modifier(AppAlert(isActive: isActive)) }
}
