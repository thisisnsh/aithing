import AIThingCore
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var tipTargets = TipTargets()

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
            .appAlert(isActive: !model.isReviewing)
            .environment(\.theme, model.settings.theme)
            .environment(tipTargets)
    }

    private struct Look: Equatable {
        let appearance: Appearance
        let isActive: Bool
    }

    @ViewBuilder private var content: some View {
        if let services = model.services {
            Group {
                if model.settings.hasCompletedOnboarding {
                    ShellView(services: services)
                } else {
                    OnboardingView()
                }
            }
            .themed()
            .environment(services)
        } else {
            Page(title: "Your data can’t be read", detail: "It’s still on this iPhone. Unlock it, make sure there is free storage, and try again.") {
            } bottom: { Button("Try Again") { model.load() }.buttonStyle(.main) }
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
