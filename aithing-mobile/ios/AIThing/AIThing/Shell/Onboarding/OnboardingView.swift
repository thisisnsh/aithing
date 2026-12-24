import AIThingCore
import AIThingRuntime
import SwiftUI

/// The first launch: what this is, what it may use, and the models. Every step can be
/// skipped, and all of it can be changed later.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            switch model.settings.onboardingStep {
            case .welcome: WelcomeStep()
            case .things: ThingsStep()
            case .models: ModelsStep()
            }
        }
        .transition(reduceMotion ? .opacity : .push(from: .trailing))
        .animation(.smooth, value: model.settings.onboardingStep)
    }
}

struct WelcomeStep: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        ViewThatFits(in: .vertical) {
            // Small iPhones and large text get less of the wall, and then a page that scrolls.
            content.frame(maxHeight: .infinity, alignment: .bottom)
            ScrollView { content.padding(.top, 60) }
        }
        .padding(.horizontal, 28).padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .background(alignment: .top) { if !size.isAccessibilitySize { PhotoWall() } }
        .themed()
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 22) {
            LogoMark().fill(.ink).aspectRatio(LogoMark.ratio, contentMode: .fit).frame(width: 58)
                .frame(width: 92, height: 92).glassEffect(.regular, in: .rect(cornerRadius: 26)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text("AI Thing").font(.largeTitle.bold()).scaleEffect(1.15, anchor: .leading).tracking(-0.8).accessibilityAddTraits(.isHeader)
                Text("Finds, sorts and answers questions about what’s already on your iPhone.").font(.title3)
            }
            VStack(alignment: .leading, spacing: 11) {
                fact("Spots duplicates and makes albums", "square.on.square")
                fact("Answers with the photo or file it used", "magnifyingglass")
                fact("Changes nothing until you approve", "checkmark")
            }
            VStack(spacing: 14) {
                Button("Get Started") { model.advanceOnboarding() }.buttonStyle(.main)
                Text(promise)
                    .font(.footnote).foregroundStyle(.secondaryText).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
            .padding(.top, 8)
        }
        .foregroundStyle(.ink)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var promise: AttributedString {
        var link = AttributedString("Privacy policy")
        link.link = AppLinks.privacyPolicy
        link.underlineStyle = .single
        return "No sign-in. Your data stays on this iPhone unless you choose to share it. The app counts which features are used, never what’s in them. You can turn that off in Settings. " + link
    }

    private func fact(_ text: LocalizedStringKey, _ symbol: String) -> some View {
        HStack(spacing: 13) {
            RowSymbol(symbol)
            Text(text)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Tilted pictures that fade into the background.
private struct PhotoWall: View {
    private static let columns: [[Landscape.Scene]] = [[.peak, .night, .dunes], [.ocean, .alpine, .night], [.valley, .lake, .ocean], [.dunes, .ridge, .peak]]

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(Self.columns.indices, id: \.self) { column in
                VStack(spacing: 14) {
                    ForEach(Self.columns[column].indices, id: \.self) { row in
                        Landscape(scene: Self.columns[column][row]).frame(width: 128, height: 160).clipShape(.rect(cornerRadius: 24))
                    }
                }
                .offset(y: column.isMultiple(of: 2) ? -30 : 0)
            }
        }
        .rotationEffect(.degrees(-7.5))
        .offset(y: -34)
        .frame(height: 480, alignment: .top)
        .frame(maxWidth: .infinity)
        .overlay {
            // Blurs more toward the bottom, and ends in the plain background.
            Rectangle().fill(.ultraThinMaterial).mask { LinearGradient(colors: [.clear, .black], startPoint: UnitPoint(x: 0, y: 0.5), endPoint: UnitPoint(x: 0, y: 0.72)) }
            Rectangle().fill(.screen).mask { LinearGradient(colors: [.clear, .black], startPoint: UnitPoint(x: 0, y: 0.45), endPoint: UnitPoint(x: 0, y: 0.92)) }
        }
        .clipped()
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct ThingsStep: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var asking: ThingContract?
    @State private var connecting: SourceKind?

    var body: some View {
        NavigationStack {
            Page(title: "Choose your Things", detail: "Each asks for access when you turn it on. You can change this any time.") {
                ForEach(Things.registry.contracts) { thing in
                    let status = model.status(of: thing)
                    VStack(alignment: .leading, spacing: 0) {
                        Toggle(isOn: Binding(get: { model.isEnabled(thing) }, set: { set($0, thing) })) {
                            ItemRow(title: thing.name, detail: status.problem ?? thing.summary, leading: IconTile(symbol: thing.symbol, side: 52)).problem(status.problem != nil)
                        }
                        .themedSwitch().frame(minHeight: 92)
                        if status.problem != nil {
                            Button(status == .needsAccess ? "Try Again" : "Open Settings") {
                                if status == .needsAccess { connect(thing) } else { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                            }
                            .buttonStyle(.soft).padding(.leading, 65).padding(.bottom, 10)
                        }
                    }
                }
            } bottom: {
                Button("Continue") { model.advanceOnboarding() }.buttonStyle(.main)
            }
            .toolbar { BackButton() }
        }
        .connects($connecting) { turnOffUnlessConnected() }
    }

    private func set(_ isOn: Bool, _ thing: ThingContract) {
        model.setEnabled(isOn, for: thing)
        if isOn, model.status(of: thing) == .needsAccess { connect(thing) }
    }

    private func connect(_ thing: ThingContract) {
        asking = thing
        connecting = thing.sources.first
    }

    /// Closing a picker without choosing anything means the user changed their mind.
    private func turnOffUnlessConnected() {
        if let asking, model.status(of: asking) == .needsAccess { model.setEnabled(false, for: asking) }
        asking = nil
    }
}

private struct BackButton: ToolbarContent {
    @Environment(AppModel.self) private var model

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Back", systemImage: "chevron.left") { model.update { $0.returnToPreviousOnboardingStep() } }
        }
    }
}

struct ModelsStep: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @State private var left: Set<ModelID> = []
    @State private var problem: String?

    /// One for answers, if this iPhone has the memory for it, and one for search.
    private var offered: [CatalogModel] {
        [CatalogModel.recommended(available: ModelRuntime.availableMemory), CatalogModel.embedding].compactMap(\.self)
    }

    private func isThere(_ item: CatalogModel) -> Bool {
        services.models.installed.contains { $0.id == item.id } || services.models.downloads[item.id].map { if case .failed = $0 { false } else { true } } ?? false
    }

    private var wanted: [CatalogModel] { offered.filter { !left.contains($0.id) && !isThere($0) } }

    var body: some View {
        NavigationStack {
            Page(title: "Add a model", detail: "It writes answers on this iPhone, even offline. Search and suggestions work without one.") {
                CardGroup {
                    ForEach(offered) { item in
                        Button { if left.remove(item.id) == nil { left.insert(item.id) } } label: {
                            ItemRow(
                                title: item.name, detail: "\(item.purpose). \(isThere(item) ? "Added" : item.downloadSize.formatted(.byteCount(style: .file)))",
                                leading: RowSymbol(item.symbol)) { ChoiceMark(isOn: !left.contains(item.id) || isThere(item)) }
                        }
                        .buttonStyle(.row).disabled(isThere(item))
                        .accessibilityAddTraits(left.contains(item.id) ? [] : .isSelected)
                    }
                }
                Note("Answers can be wrong. They list the items they came from, so you can check.")
                if let problem { Problem(problem).padding(.top, 14) }
            } bottom: {
                if wanted.isEmpty {
                    Button("Continue") { model.advanceOnboarding() }.buttonStyle(.main)
                } else {
                    Text("\(wanted.reduce(0) { $0 + $1.downloadSize }.formatted(.byteCount(style: .file))) over Wi-Fi, from Hugging Face.")
                        .font(.footnote).foregroundStyle(.secondaryText)
                    Button("Download", action: download).buttonStyle(.main)
                    PlainWideButton(title: "Not now") { model.advanceOnboarding() }
                }
            }
            .toolbar { BackButton() }
        }
    }

    /// Goes on in the background, so there's no need to wait here.
    private func download() {
        problem = nil
        for item in wanted {
            services.models.download(item)
            if case .failed(let reason) = services.models.downloads[item.id] { problem = reason }
        }
        if problem == nil { model.advanceOnboarding() }
    }
}

extension CatalogModel {
    var purpose: String { id == CatalogModel.embedding.id ? "Search by meaning" : "Written answers" }
    var symbol: String { id == CatalogModel.embedding.id ? "magnifyingglass" : "bubble.left" }
}

#Preview("Welcome") { WelcomeStep().previewed() }
#Preview("Welcome, dark") { WelcomeStep().previewed().preferredColorScheme(.dark) }
#Preview("Things") { ThingsStep().previewed() }
#Preview("Things, dark") { ThingsStep().previewed().preferredColorScheme(.dark) }
#Preview("Models") { ModelsStep().previewed() }
#Preview("Models, dark") { ModelsStep().previewed().preferredColorScheme(.dark) }
