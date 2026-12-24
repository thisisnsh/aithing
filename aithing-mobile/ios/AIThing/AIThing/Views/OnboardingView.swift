import AIThingCore
import AIThingRuntime
import SwiftUI

/// The first launch: what this is, what it may use, and the models. Every step can be
/// skipped, and all of it can be changed later.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        switch model.settings.onboardingStep {
        case .welcome: WelcomeStep()
        case .things: ThingsStep()
        case .models: ModelsStep()
        }
    }
}

private struct WelcomeStep: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            // Scrolls only where it doesn't fit: a small iPhone, or large text.
            ViewThatFits(in: .vertical) {
                introduction
                ScrollView { introduction }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 16) {
                Text("No sign-in. Your data stays on this iPhone unless you choose to share it.")
                    .font(.footnote).foregroundStyle(.secondaryText).multilineTextAlignment(.center)
                Button { model.advanceOnboarding() } label: { Text("Get Started").frame(maxWidth: .infinity) }
                    .prominentButton().controlSize(.large)
                Link(destination: AppLinks.privacyPolicy) {
                    Label("Privacy Policy", systemImage: "arrow.up.right").labelStyle(TrailingIcon())
                }
                .font(.footnote)
            }
            .padding(.horizontal, 32).padding(.vertical, 24)
        }
        .themed()
    }

    private var introduction: some View {
        VStack(spacing: 32) {
            VStack(spacing: 16) {
                Image(.logo).resizable().scaledToFit().frame(width: 80, height: 80)
                    .clipShape(.rect(cornerRadius: 18)).accessibilityHidden(true)
                VStack(spacing: 8) {
                    Text("AI Thing").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Text("Make sense of what’s already on your iPhone").font(.title3).foregroundStyle(.secondaryText)
                        .multilineTextAlignment(.center)
                }
            }
            VStack(alignment: .leading, spacing: 18) {
                fact("Searches your photos, files, events and mail in one place.", "sparkle.magnifyingglass")
                fact("Changes nothing until you approve that exact change.", "checkmark.shield")
                fact("Free and open source.", "heart")
            }
        }
        .padding(.horizontal, 32).padding(.vertical, 24)
        .frame(maxWidth: .infinity)
    }

    private func fact(_ text: LocalizedStringKey, _ symbol: String) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(.tint).frame(width: 28)
        }
    }

    private struct TrailingIcon: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 4) {
                configuration.title.underline()
                configuration.icon.imageScale(.small)
            }
        }
    }
}

/// The frame around the second and third step.
private struct StepView<Content: View>: View {
    @Environment(AppModel.self) private var model
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let button: LocalizedStringKey
    @ViewBuilder let content: Content

    var body: some View {
        NavigationStack {
            ThemedList {
                Section { Text(detail).foregroundStyle(.secondaryText) }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                content
            }
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Back", systemImage: "chevron.left") { model.update { $0.returnToPreviousOnboardingStep() } }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    let steps = OnboardingStep.allCases
                    Text("\((steps.firstIndex(of: model.settings.onboardingStep) ?? 0) + 1) of \(steps.count)")
                        .font(.subheadline).foregroundStyle(.secondaryText).fixedSize()
                }
                .sharedBackgroundVisibility(.hidden)
            }
            .safeAreaBar(edge: .bottom) {
                Button { model.advanceOnboarding() } label: { Text(button).frame(maxWidth: .infinity) }
                    .prominentButton().controlSize(.large).padding()
            }
        }
    }
}

private struct ThingsStep: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(\.openURL) private var openURL
    @State private var isPickingFolder = false
    @State private var isConnectingGoogle = false
    @State private var working: Set<ThingID> = []

    private let offered: [ThingID] = [.photos, .files, .calendar, .mail]

    var body: some View {
        StepView(
            title: "Choose Things",
            detail: "Each one is something AI Thing can use. All are off, and you can change this any time.",
            button: model.settings.enabledThings.isEmpty ? "Skip for Now" : "Continue"
        ) {
            ForEach(Things.registry.contracts.filter { offered.contains($0.id) }) { thing in
                Section {
                    Toggle(isOn: Binding(get: { model.isEnabled(thing) }, set: { set($0, thing) })) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(thing.name)
                                Text(connects(thing)).font(.subheadline).foregroundStyle(.secondaryText)
                            }
                        } icon: { Image(systemName: thing.symbol) }
                    }
                    .disabled(working.contains(thing.id))
                    if model.isEnabled(thing) { state(thing) }
                }
            }
        }
        .fileImporter(isPresented: $isPickingFolder, allowedContentTypes: [.folder], allowsMultipleSelection: true) { result in
            do { for url in try result.get() { model.addFolder(.success(url)) } } catch { model.addFolder(.failure(error)) }
            turnOffUnlessConnected(.files)
        } onCancellation: { turnOffUnlessConnected(.files) }
        .sheet(isPresented: $isConnectingGoogle, onDismiss: { turnOffUnlessConnected(.mail) }) {
            GoogleConnectView(offered: [.gmail, .googleCalendar].filter { services.googleAccounts[$0] == nil })
        }
    }

    private func connects(_ thing: ThingContract) -> LocalizedStringKey {
        switch thing.id {
        case .photos: "Search and organize them. iOS asks for access."
        case .files: "Search documents in folders you pick."
        case .calendar: "Prepare for what’s coming up. iOS asks for access."
        default: "Search Gmail and Google Calendar. You sign in with Google."
        }
    }

    @ViewBuilder private func state(_ thing: ThingContract) -> some View {
        let status = model.status(of: thing)
        HStack {
            Text(thing.id == .files && status == .ready
                ? model.folders.map(\.folder.name).formatted(.list(type: .and)) : status.label)
                .font(.subheadline).foregroundStyle(status.tint)
            Spacer()
            switch (thing.id, status) {
            case (_, .blocked), (.photos, .partial):
                Button("Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
            case (.files, _): Button("Add Folder") { isPickingFolder = true }
            case (_, .needsAccess): Button("Connect") { connect(thing) }
            default: EmptyView()
            }
        }
    }

    private func set(_ isOn: Bool, _ thing: ThingContract) {
        model.setEnabled(isOn, for: thing)
        if isOn, model.status(of: thing) == .needsAccess { connect(thing) }
    }

    private func connect(_ thing: ThingContract) {
        switch thing.id {
        case .files: isPickingFolder = true
        case .mail: isConnectingGoogle = true
        default:
            working.insert(thing.id)
            Task {
                defer { working.remove(thing.id) }
                for source in thing.sources where !source.isLive && model.authorizations[source] == .notRequested {
                    await model.requestAccess(to: source)
                }
            }
        }
    }

    /// Closing a picker without choosing anything means the user changed their mind.
    private func turnOffUnlessConnected(_ id: ThingID) {
        guard let thing = Things.registry.contracts.first(where: { $0.id == id }),
              model.status(of: thing) == .needsAccess else { return }
        model.setEnabled(false, for: thing)
    }
}

private struct ModelsStep: View {
    @Environment(Services.self) private var services

    var body: some View {
        StepView(
            title: "Get Models",
            detail: "Models run on this iPhone, so your data doesn’t leave it. Without them, search matches words only and there are no written answers.",
            button: services.models.installed.isEmpty && services.models.downloads.isEmpty ? "Skip for Now" : "Done"
        ) {
            Section {
                CatalogRow(model: CatalogModel.embedding)
                if let language = CatalogModel.recommended(available: ModelRuntime.availableMemory) {
                    CatalogRow(model: language)
                }
            } footer: {
                Text("Downloads come from Hugging Face over Wi-Fi and continue while you use the app. You can add or remove models later in Intelligence.")
            }
            Section("Good to Know") {
                Label("Answers can be wrong. They list the items they came from, so you can check.", systemImage: "text.magnifyingglass")
            }
        }
    }
}
