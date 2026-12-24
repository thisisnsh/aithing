import AIThingCore
import SwiftUI

/// How the app looks, and the way to everything else that can be set.
struct SettingsPage: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    @Environment(\.openURL) private var openURL

    var body: some View {
        Page(title: "Settings") {
            ThemePicker(theme: Binding(get: { model.settings.theme }, set: { value in model.update { $0.theme = value } })).padding(.bottom, 20)
            Segments(
                label: "Appearance", selection: Binding(get: { model.settings.appearance }, set: { value in model.update { $0.appearance = value } }),
                choices: [.init(value: .system, name: "System"), .init(value: .light, name: "Light"), .init(value: .dark, name: "Dark")])
            CardGroup {
                link("Models", services.localModel(.chat)?.descriptor.name, .models)
                link("Connections", connections, .connections)
                link("What AI Thing knows", nil, .knowledge)
                link("Activity", nil, .activity)
                link("Privacy and data", nil, .privacy)
            }
            .padding(.top, 24)
            CardGroup {
                link("Send feedback", nil, .feedback(.feedback))
                link("Report a problem", nil, .feedback(.problem))
                link("Request a feature", nil, .feedback(.idea))
                if let rate = AppLinks.rate {
                    Button {
                        Usage.tap("rate", on: "settings")
                        openURL(rate)
                    } label: { LinkRow(title: "Rate AI Thing", hasChevron: false) }.buttonStyle(.row)
                }
            }
            .padding(.top, 24)
            if Usage.canTestCrash {
                Button("Crash Now", action: Usage.crash).buttonStyle(.softDelete).padding(.top, 24)
                Note("For checking that crash reports arrive.")
            }
            CardGroup {
                Button {
                    Usage.tap("replay_tips", on: "settings")
                    model.update { $0.seenTips = [] }
                    router.path = []
                } label: { LinkRow(title: "Replay tips", hasChevron: false) }.buttonStyle(.row).accessibilityHint("Goes to Home and shows them again")
                web("Privacy policy", AppLinks.privacyPolicy, "privacy_policy")
                web("Source code", AppLinks.source, "source_code")
                link("Acknowledgments", nil, .acknowledgments)
            }
            .buttonStyle(.row).padding(.top, 24)
            Text("Free and open source, version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "–")")
                .font(.footnote).foregroundStyle(.secondaryText).frame(maxWidth: .infinity).multilineTextAlignment(.center).padding(.top, 22)
        }
    }

    private func web(_ title: String, _ url: URL, _ word: UsageWord) -> some View {
        Button {
            Usage.tap(word, on: "settings")
            openURL(url)
        } label: { LinkRow(title: title, hasChevron: false) }.buttonStyle(.row).accessibilityHint("Opens the browser")
    }

    private func link(_ title: String, _ value: String?, _ route: Route) -> some View {
        Button { router.push(route) } label: { LinkRow(title: title, value: value) }.buttonStyle(.row)
    }

    /// "ChatGPT, Gmail"
    private var connections: String? {
        let names = model.settings.providers.filter(\.isEnabled).map(\.name)
            + SourceKind.allCases.filter { source in services.googleAccounts.contains { $0.sources.contains(source) } }.map(\.name)
        return names.isEmpty ? nil : names.count > 2 ? "\(names.count)" : names.joined(separator: ", ")
    }
}

/// Four squares, half background and half tint.
struct ThemePicker: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var size
    @Binding var theme: Theme

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: size.isAccessibilitySize ? 2 : 4), spacing: 14) {
            ForEach(Theme.all) { choice in
                let palette = choice.palette(scheme), isChosen = choice == theme
                Button { theme = choice } label: {
                    VStack(spacing: 9) {
                        // In dark mode, all share one background, so it's the tint that tells them apart.
                        Swatch(first: (choice == .paper || scheme == .dark ? palette.background : palette.group).color, second: palette.tint.color)
                            .aspectRatio(1, contentMode: .fit)
                            .padding(4)
                            .overlay { if isChosen { RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.ink, lineWidth: 2.5) } }
                        Text(choice.name).font(.footnote.weight(.semibold)).foregroundStyle(.ink)
                    }
                }
                .buttonStyle(.row)
                .accessibilityElement(children: .ignore).accessibilityLabel("\(choice.name) theme")
                .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton).accessibilityAction { theme = choice }
            }
        }
    }

    private struct Swatch: View {
        let first: Color
        let second: Color

        var body: some View {
            GeometryReader { frame in
                first.overlay {
                    Path { path in
                        path.move(to: CGPoint(x: frame.size.width, y: 0))
                        path.addLine(to: CGPoint(x: frame.size.width, y: frame.size.height))
                        path.addLine(to: CGPoint(x: 0, y: frame.size.height))
                        path.closeSubpath()
                    }
                    .fill(second)
                }
            }
            .clipShape(.rect(cornerRadius: 24, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.line, lineWidth: 1) }
        }
    }
}

struct AcknowledgmentsPage: View {
    private let items: [(name: String, license: String, url: String)] = [
        ("MLX Swift", "MIT License", "https://github.com/ml-explore/mlx-swift"),
        ("MLX Swift LM", "MIT License", "https://github.com/ml-explore/mlx-swift-lm"),
        ("Swift Transformers", "Apache License 2.0", "https://github.com/huggingface/swift-transformers"),
        ("Swift Jinja", "Apache License 2.0", "https://github.com/huggingface/swift-jinja"),
        ("Firebase for Apple platforms", "Apache License 2.0", "https://github.com/firebase/firebase-ios-sdk"),
        ("XGrammar", "Apache License 2.0", "https://github.com/mlc-ai/xgrammar"),
    ]

    var body: some View {
        Page(title: "Acknowledgments", detail: "AI Thing is free software under the GNU General Public License, version 3, with an exception for Google Analytics.") {
            CardGroup { ForEach(items, id: \.name) { item in Link(destination: URL(string: item.url)!) { ItemRow(title: item.name, detail: item.license) }.buttonStyle(.row) } }
            Note("Each model lists its own license.")
        }
    }
}

#Preview("Settings") { NavigationStack { SettingsPage() }.previewed() }
#Preview("Settings, dark") { NavigationStack { SettingsPage() }.previewed().preferredColorScheme(.dark) }
#Preview("Settings, Ocean") { NavigationStack { SettingsPage() }.previewed().environment(\.theme, .named("ocean")) }
#Preview("Acknowledgments") { NavigationStack { AcknowledgmentsPage() }.previewed() }
