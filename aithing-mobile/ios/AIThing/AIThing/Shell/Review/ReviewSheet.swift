import AIThingCore
import SwiftUI

/// Something to approve. A Thing says what it is, and the sheet does the rest.
struct ReviewRequest: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
    /// Nil if there's only something to look at.
    let draft: ActionDraft?
    let offer: Offer?
    /// Items it is about. The draft holds those that are part of the change.
    let items: [ResourceReference]
    let onDone: (@MainActor () async -> Void)?

    init(_ offer: Offer) {
        title = offer.heading.title
        detail = offer.heading.detail
        draft = offer.draft
        self.offer = offer
        items = offer.items
        onDone = nil
    }

    init(title: String, detail: String, draft: ActionDraft, items: [ResourceReference]? = nil, onDone: (@MainActor () async -> Void)? = nil) {
        self.title = title
        self.detail = detail
        self.draft = draft
        offer = nil
        self.items = items ?? draft.targets
        self.onDone = onDone
    }
}

/// Shows exactly what a change would do, and does it only when the button is pressed. A Thing
/// can draw what is above the button. It can't press it, change its words or skip it.
struct ReviewSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    let request: ReviewRequest

    @State private var draft: ActionDraft?
    @State private var proposal: ActionProposal?
    @State private var problem: String?
    /// Set if only part of it worked.
    @State private var partial: ActionRunner.Outcome?
    @State private var isWorking = false
    @State private var opened = Date.now
    /// Whether the change was made, at least in part.
    @State private var isMade = false

    init(request: ReviewRequest) {
        self.request = request
        _draft = State(initialValue: request.draft)
    }

    private var tool: ToolDefinition? { draft.flatMap { Things.registry.tools.definition($0.call.tool) } }
    private var isAllowed: Bool { model.settings.autonomy == .approveAndAct }

    var body: some View {
        SheetPage(title: request.title, detail: request.detail, canClose: !isWorking) {
            if let partial {
                Problem(partial.message)
                if let undo = partial.undo { Button("Undo") {
                    Task {
                        await undoing(undo)()
                        dismiss()
                    }
                }.buttonStyle(.soft).padding(.top, 16) }
            } else {
                content.disabled(isWorking)
            }
        } bottom: {
            if partial != nil || draft == nil {
                Button("Done") { dismiss() }.buttonStyle(.main)
            } else {
                note.frame(maxWidth: .infinity).multilineTextAlignment(.center)
                    .tipSpot(.changeEffect)
                Button(action: approve) {
                    if isWorking { ProgressView().frame(maxWidth: .infinity) } else { Text(tool?.approval(draft?.targets.count ?? 0) ?? "Continue") }
                }
                .buttonStyle(tool?.deletes == true ? .mainDelete : .main)
                .disabled(proposal == nil || isWorking || !isAllowed)
                .tipSpot(.changeConfirm)
            }
        }
        .tips(.change, isAvailable: proposal != nil && partial == nil && !isWorking)
        .task(id: draft) { await preview() }
        .onAppear {
            guard let draft else { return Usage.log(.screen("look")) }
            Usage.log(.reviewOpened(UsageWord(draft.call.tool, in: Things.registry), items: draft.targets.count, from: router.origin))
        }
        .onDisappear {
            guard let draft, !isMade else { return }
            Usage.log(.reviewLeft(
                UsageWord(draft.call.tool, in: Things.registry), seconds: Int(Date.now.timeIntervalSince(opened)), isEdited: draft != request.draft, hadProblem: problem != nil))
        }
        .appAlert()
    }

    @ViewBuilder private var content: some View {
        if let start = draft, let tool {
            let binding = Binding(get: { draft ?? start }, set: { draft = $0 })
            let context = ElementContext(
                place: .review, data: ThingData(services, thing: tool.thing), offer: request.offer, items: request.items, draft: binding)
            Things.interface(tool.thing)?.element(context) ?? PlainReview(items: request.items, draft: binding).erased
        } else if let offer = request.offer, let thing = offer.thing {
            let context = ElementContext(place: .review, data: ThingData(services, thing: thing), offer: offer, items: request.items)
            Things.interface(thing)?.element(context) ?? ItemList(references: request.items).erased
        } else { ItemList(references: request.items) }
    }

    /// What will happen, in the words of the source itself.
    @ViewBuilder private var note: some View {
        if !isAllowed {
            Text("Changes are turned off.").font(.footnote).foregroundStyle(.secondaryText)
            Button("Change This in Privacy and Data", action: openPrivacy).buttonStyle(.soft)
        } else if let problem {
            Problem(problem)
        } else if let proposal {
            Text(words(proposal.effect)).font(.footnote).foregroundStyle(.secondaryText).fixedSize(horizontal: false, vertical: true)
        } else if draft?.isComplete == true {
            ProgressView()
        }
    }

    /// A Thing that draws a change lists the items itself, and then only the first line is
    /// needed here.
    private func words(_ effect: String) -> String {
        guard let line = effect.split(separator: "\n").first, line.count < effect.count,
              let tool, let draft, Things.interface(tool.thing)?.element(ElementContext(
                  place: .review, data: ThingData(services, thing: tool.thing), offer: request.offer, items: request.items, draft: .constant(draft))) != nil else { return effect }
        return line.hasSuffix(":") ? line.dropLast() + "." : String(line)
    }

    private func openPrivacy() {
        dismiss()
        router.push(.privacy)
    }

    private func preview() async {
        proposal = nil
        problem = nil
        guard partial == nil, let draft, draft.isComplete else { return }
        // Waits for a pause while a name is typed.
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        do {
            let result = try await services.actions.proposal(for: draft)
            if !Task.isCancelled { proposal = result }
        } catch { if !Task.isCancelled { problem = error.localizedDescription } }
    }

    private func approve() {
        guard let proposal, let draft else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                let outcome = try await services.actions.approve(proposal, draft: draft, autonomy: model.settings.autonomy, scope: model.scope)
                services.analyze(.automatic)
                isMade = true
                Usage.log(.changeMade(
                    UsageWord(draft.call.tool, in: Things.registry), outcome: outcome.outcome.usage, items: draft.targets.count, isEdited: draft != request.draft, origin: router.origin))
                // What failed stays on screen until the user has seen it.
                guard outcome.outcome == .succeeded else {
                    partial = outcome
                    return
                }
                if let offer = request.offer { await services.settle(offer, by: draft) }
                await request.onDone?()
                router.toast = Toast(text: outcome.message, undo: outcome.undo.map(undoing))
                model.wentWell()
                dismiss()
            } catch ActionRefusal.changedSinceApproval, ActionRefusal.expired {
                await preview()
                problem = problem ?? "This changed while you were looking at it. Check it again."
            } catch {
                problem = error.localizedDescription
                Usage.log(.problem("change", UsageWord(error)))
            }
        }
    }

    private func undoing(_ undo: ActionDraft) -> @MainActor () async -> Void {
        { [services, router] in router.toast = await services.undo(undo) }
    }
}

/// For a change that no Thing has designed: the name, the times and the items, each of which
/// can be left out if the change is about several.
struct PlainReview: View {
    let items: [ResourceReference]
    @Binding var draft: ActionDraft

    private var name: String? { ["name", "title"].first { draft.call.arguments[$0] != nil } }
    /// The argument that lists the items.
    private var list: String? {
        draft.call.arguments.first { $0.value == .strings(draft.targets.map(\.identifier)) }?.key
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let name {
                TextField("Name", text: Binding(get: { draft.text(name) }, set: { draft = draft.setting(name, to: .string($0)) }))
                    .submitLabel(.done).field()
            }
            if draft.date("start") != nil { EventTimes(draft: $draft) }
            if let list, items.count > 1 { ItemChoices(items: items, selected: draft.targets) { draft = draft.setting(targets: $0, in: list) } }
            else if !items.isEmpty { ItemList(references: items) }
        }
    }
}

/// Items with a mark each. Tapping one leaves it out or takes it back in.
struct ItemChoices: View {
    @Environment(Services.self) private var services
    let items: [ResourceReference]
    let selected: [ResourceReference]
    let choose: ([ResourceReference]) -> Void
    @State private var known: [ResourceReference: Resource] = [:]

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            Text("\(selected.count) of \(items.count) selected").font(.subheadline).foregroundStyle(.secondaryText).padding(.bottom, 4)
            ForEach(items, id: \.self) { item in
                let isOn = selected.contains(item)
                Button { choose(items.filter { $0 == item ? !isOn : selected.contains($0) }) } label: {
                    ItemRow(
                        title: known[item]?.title ?? item.identifier, detail: known[item]?.line(),
                        leading: ItemPicture(item: item, symbol: known[item]?.kind.symbol ?? "square.dashed")) { ChoiceMark(isOn: isOn) }
                }
                .buttonStyle(.row).accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .task { known = Dictionary(await services.resources(items).map { ($0.reference, $0) }, uniquingKeysWith: { $1 }) }
    }
}

/// When an event starts and ends. The length stays the same when the start moves.
struct EventTimes: View {
    @Binding var draft: ActionDraft

    private var isAllDay: Bool { draft.call.arguments["allDay"] == .boolean(true) }
    @State private var lasts = false

    var body: some View {
        CardGroup {
            DatePicker("Starts", selection: date("start"), displayedComponents: isAllDay ? .date : [.date, .hourAndMinute]).frame(minHeight: 54)
            // Most things that go on all day are over the same day, and need no second line.
            if !isAllDay || lasts {
                DatePicker("Ends", selection: date("end"), in: date("start").wrappedValue..., displayedComponents: isAllDay ? .date : [.date, .hourAndMinute]).frame(minHeight: 54)
            }
        }
        .onAppear { lasts = (draft.date("end") ?? .now).timeIntervalSince(draft.date("start") ?? .now) >= 86_400 }
    }

    private func date(_ key: String) -> Binding<Date> {
        Binding { draft.date(key) ?? .now } set: { value in
            var next = draft
            if key == "start", let start = draft.date("start"), let end = draft.date("end") {
                next = next.setting("end", to: .date(value.addingTimeInterval(max(0, end.timeIntervalSince(start)))))
            }
            draft = next.setting(key, to: .date(value))
        }
    }
}

#Preview("Plain review") { PlainReviewPreview().previewed() }
#Preview("Plain review, dark") { PlainReviewPreview().previewed().preferredColorScheme(.dark) }

private struct PlainReviewPreview: View {
    @State private var draft = ActionDraft.createEvent(title: "Return library books", start: .now, end: .now + 3_600, allDay: false)
    var body: some View { SheetPage(title: "Add to calendar", detail: "Found in “Library”.") { PlainReview(items: [], draft: $draft) } bottom: { Button("Add to Calendar") {}.buttonStyle(.main) } }
}
