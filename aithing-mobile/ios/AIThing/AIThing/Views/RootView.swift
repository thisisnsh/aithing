import AIThingCore
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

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
            .onChange(of: Look(appearance: model.settings.appearance, isActive: scenePhase == .active), initial: true) {
                WindowLook.apply($1.appearance)
            }
            .appAlert(isActive: !model.isShowingSettings)
            .environment(\.theme, model.settings.theme)
    }

    private struct Look: Equatable {
        let appearance: Appearance
        let isActive: Bool
    }

    @ViewBuilder private var content: some View {
        @Bindable var model = model
        if let services = model.services {
            Group {
                if model.settings.hasCompletedOnboarding {
                    ShellView(services: services)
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
