import AIThingCore
import SwiftUI

/// One of the user's own Things: what it wrote last, what each feature found, what it
/// suggests, and a button to run it.
struct OwnThingPage: View {
    @Environment(Services.self) private var services
    let id: CustomThing.ID

    var body: some View {
        if let thing = services.customThings.first(where: { $0.id == id }) { OwnThing(thing: thing) } else {
            Page(title: "Not here anymore") { EmptyNote(symbol: "sparkles", title: "This Thing was deleted", detail: "You can make a new one from the menu.") }
        }
    }
}

struct OwnThing: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    let thing: CustomThing
    @State private var review: Services.RemoteRun?
    @State private var isPreparing = false

    private var isRunning: Bool { services.runningThings.contains(thing.id) || isPreparing }
    private var remote: Services.RemoteChoice? { thing.model.flatMap(services.remote) }

    var body: some View {
        Page(title: thing.name, detail: detail) {
            closed
            if let run = thing.lastRun { result(run) } else {
                Text(thing.purpose.isEmpty ? thing.instructions : thing.purpose).font(.title3).padding(.bottom, 10)
                Note("Run it to see what \(thing.features.isEmpty ? "it writes" : "it finds").")
            }
            if thing.environment != .onDevice { Note("You see exactly what is sent, and to whom, before every run.") }
            CardGroup {
                SwitchRow(title: "Use \(thing.name)", detail: "Off keeps it, and stops it from running on its own.", isOn: Binding(
                    get: { thing.isEnabled }, set: { isOn in save { $0.isEnabled = isOn } }))
            }
            .padding(.top, 28)
        } bottom: {
            Button(isRunning ? "Running" : thing.lastRun == nil ? "Run" : "Run Again", action: run).buttonStyle(.main).disabled(isRunning)
        }
        .toolbar { Button("Edit", systemImage: "square.and.pencil") { router.push(.editor(thing)) }.disabled(isRunning) }
        .sheet(item: $review) { run in SendReview(request: run.request) { items in Task { await services.run(run, sending: items) } } }
    }

    /// "Ran today with ChatGPT"
    private var detail: String {
        guard let run = thing.lastRun else { return remote.map { "Uses \($0.model.name)" } ?? "Hasn’t run yet" }
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: run.date), to: Calendar.current.startOfDay(for: .now)).day ?? 0
        let day = days == 0 ? "today" : days == 1 ? "yesterday" : "on \(run.date.formatted(.dateTime.month(.wide).day()))"
        return "Ran \(day)\(run.model.map { " with \($0)" } ?? "")"
    }

    /// Things it takes features from that are off or can't read what it needs.
    @ViewBuilder private var closed: some View {
        let needed = thing.known(in: Things.registry).filter { picked, owner, feature in
            !model.scope.enabledThings.contains(owner.id) || picked.sources(of: feature).isDisjoint(with: model.scope.readableSources)
        }
        let owners = Things.registry.contracts.filter { owner in needed.contains { $0.thing.id == owner.id } }
        if !owners.isEmpty {
            CardGroup {
                ForEach(owners) { owner in
                    ItemRow(title: "\(owner.name) \(model.isEnabled(owner) ? "needs access" : "is off")", detail: "This Thing can’t use it until then.") {
                        Button("Open") { router.push(.thing(owner.id)) }.buttonStyle(.soft).accessibilityLabel("Open \(owner.name)")
                    }
                }
            }
            .padding(.bottom, 20)
        }
    }

    @ViewBuilder private func result(_ run: CustomThing.Run) -> some View {
        if let failure = run.failure { Problem(failure).padding(.bottom, 10) }
        if !run.text.isEmpty {
            Text(AnswerText.formatted(run.text, isOnDevice: thing.environment == .onDevice, sources: run.evidence.count))
                .font(.title3).lineSpacing(3).textSelection(.enabled).padding(.bottom, 6)
        }
        ForEach(thing.features) { picked in
            let feature = Things.registry.feature(picked.feature)
            let found = run.results?.first { $0.id == picked.id }
            Text(feature.map { picked.title($0.feature) } ?? "Unknown feature").font(.subheadline.weight(.semibold))
                .padding(.top, 24).padding(.bottom, 8).accessibilityAddTraits(.isHeader)
            if run.results != nil, found == nil, feature != nil {
                Text("Added after this run.").font(.subheadline).foregroundStyle(.secondaryText)
            } else {
                // Runs from before there were features kept one list for all.
                FeatureResult(
                    picked: picked, items: found?.items ?? feature.map { known in run.evidence.filter { picked.sources(of: known.feature).contains($0.source) } } ?? [],
                    failure: found?.failure)
            }
        }
        if let changes = run.changes, !changes.isEmpty {
            GroupTitle("Suggested changes")
            VStack(spacing: 10) {
                ForEach(changes) { change in
                    ActionCard(title: change.title, detail: change.detail) {
                        router.review = ReviewRequest(title: change.title, detail: "Suggested by \(thing.name).", draft: change.draft) {
                            await services.settle(change, of: thing.id)
                        }
                    }
                    .contextMenu { Button("Not Now", systemImage: "hand.thumbsdown") { putAway(change) } }
                    .accessibilityAction(named: "Not now") { putAway(change) }
                }
            }
            Note("Nothing changes until you approve it.")
        }
    }

    private func putAway(_ change: CustomThing.Change) {
        Usage.tap("put_away_change", on: "own_thing")
        Task { await services.settle(change, of: thing.id) }
    }

    private func run() {
        Task {
            guard thing.environment != .onDevice else {
                await services.run(thing)
                return
            }
            isPreparing = true
            defer { isPreparing = false }
            do { review = try await services.prepare(thing) } catch { model.fail(error) }
        }
    }

    private func save(_ change: (inout CustomThing) -> Void) {
        var changed = thing
        change(&changed)
        let saved = changed
        Task { do { try await services.save(saved) } catch { model.fail(error) } }
    }
}

#Preview("Result") { NavigationStack { OwnThing(thing: PreviewData.receipts) }.previewed() }
#Preview("Result, dark") { NavigationStack { OwnThing(thing: PreviewData.receipts) }.previewed().preferredColorScheme(.dark) }
#Preview("Never run") { NavigationStack { OwnThing(thing: CustomThing(name: "Trip", purpose: "Tell me what I still need for my next trip.")) }.previewed() }
