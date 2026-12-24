import AIThingCore
import SwiftUI

/// The page of a Thing: what it suggests, what it draws itself, and at the bottom what it may
/// use and the switch to turn it off.
struct ThingPage: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    @Environment(\.openURL) private var openURL
    let thing: ThingContract
    @State private var connecting: SourceKind?

    private var status: ThingStatus { model.status(of: thing) }
    private var isReady: Bool { [.ready, .partial].contains(status) }
    private var data: ThingData { ThingData(services, thing: thing.id) }
    private var interface: (any ThingInterface)? { Things.interface(thing.id) }

    var body: some View {
        Page(title: thing.name, detail: isReady ? interface?.summary(data) : thing.purpose) {
            switch status {
            case .off:
                Button("Turn On \(thing.name)") { turn(true) }.buttonStyle(.main).padding(.top, 6)
            case .needsAccess, .blocked:
                access
                sources
                switchGroup
            case .partial, .ready:
                let offers = interface?.listed(data.offers) ?? data.offers
                OfferList(offers: offers, hasLead: true)
                if let element = interface?.element(ElementContext(place: .page, data: data)) {
                    VStack(alignment: .leading, spacing: 0) { element }.padding(.top, offers.isEmpty ? 0 : 8)
                }
                sources
                switchGroup
            }
        } bottom: {
            if isReady { interface?.element(ElementContext(place: .action, data: data)) }
        }
        .connects($connecting)
    }

    private func turn(_ isOn: Bool) {
        model.setEnabled(isOn, for: thing)
        if isOn, model.status(of: thing) == .needsAccess { connecting = thing.sources.first }
    }

    @ViewBuilder private var access: some View {
        let first = thing.sources.first { model.authorizations[$0] != .granted } ?? thing.sources[0]
        let state = model.authorizations[first] ?? .notRequested
        EmptyNote(
            symbol: thing.symbol, title: "\(thing.name) needs access",
            detail: "\(state.problem ?? (first.isLive ? "You’ll see what is read before you sign in." : model.connector(first)?.setup?.detail ?? (model.connector(first)?.isPicked == true ? "Choose what it can read." : "iOS will ask you to confirm.")))"
        ) {
            if state.recovery == .openSettings {
                Button("Open Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }.buttonStyle(.compactMain)
            } else {
                Button(first.isLive ? "Connect \(first.name)" : model.connector(first)?.setup?.button ?? (model.connector(first)?.isPicked == true ? "Add Folder" : "Allow Access")) { connecting = first }
                    .buttonStyle(.compactMain)
            }
        }
    }

    @ViewBuilder private var sources: some View {
        // While nothing is connected, the button above is the way to the first one.
        let others = isReady ? thing.sources : thing.sources.filter { $0 != thing.sources.first || model.authorizations[$0]?.recovery != .request }
        ForEach(others.filter { !$0.isLive }, id: \.self) { SourceOptions(source: $0) { connecting = $0 } }
        let live = others.filter(\.isLive)
        if !live.isEmpty { GoogleGroup(sources: live) }
    }

    private var switchGroup: some View {
        CardGroup {
            SwitchRow(title: "Use \(thing.name)", detail: "Off keeps your choices, and stops its suggestions and searches.", isOn: Binding(
                get: { model.isEnabled(thing) }, set: turn))
        }
        .padding(.top, 28)
    }
}

/// What a source on this iPhone may read, and how to change that.
private struct SourceOptions: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    let source: SourceKind
    let connect: (SourceKind) -> Void

    var body: some View {
        let state = model.authorizations[source] ?? .notRequested
        let connector = model.connector(source)
        if let options = connector?.options, state.canRead || connector?.isPicked == true { options }
        if connector?.isPicked != true {
            VStack(alignment: .leading, spacing: 0) {
                GroupTitle("Access")
                CardGroup {
                    Button {
                        if state.recovery == .request { connect(source) } else { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                    } label: { LinkRow(title: source.name, value: state.label) }
                    .buttonStyle(.row).accessibilityHint(state.recovery == .request ? "Asks for access" : "Opens Settings")
                }
                if let problem = state.problem { Note("\(problem)") }
            }
        }
    }
}

#Preview("A Thing that is off") { NavigationStack { ThingPage(thing: MailThing().contract) }.previewed() }
#Preview("Needs access, dark") { NavigationStack { ThingPage(thing: PhotosThing().contract) }.previewed().preferredColorScheme(.dark) }
