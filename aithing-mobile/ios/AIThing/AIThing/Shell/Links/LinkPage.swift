import AIThingCore
import SwiftUI

/// Things that belong together, why, and what can be done about them. The user has the last
/// word on what is in here.
struct LinkPage: View {
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    let id: LinkedGroup.ID

    var body: some View {
        let group = services.links.group(id)
        Page(title: group.map { $0.name ?? $0.plainName } ?? "Not linked anymore", detail: group.map(detail)) {
            if let group {
                if group.isSure { LinkActions(group: group) }
                LinkedClues(group: group, open: open, separate: { separate($0, group) }, add: add, reject: { reject($0, group) })
            } else {
                EmptyNote(symbol: "link", title: "Nothing is left here", detail: "What was in it has changed, or you took it apart.")
            }
        } bottom: {
            if let group, !group.isSure {
                Button("They Belong Together") { Task { await services.links.join(group) } }.buttonStyle(.main)
                PlainWideButton(title: "Not Related") { separate(group.clues[0], group) }
            }
        }
    }

    private func detail(_ group: LinkedGroup) -> String {
        group.isSure ? group.line : "They have something in common. Do they belong together?"
    }

    private func open(_ clue: Clue) {
        if clue.items.count > 1 {
            router.review = ReviewRequest(Offer(id: clue.id, thing: clue.thing, feature: nil, title: clue.title, detail: clue.when, items: clue.items))
        } else {
            Task {
                if let item = await services.resources(clue.items).first { router.item = item } else { router.toast = Toast(text: "It isn’t available right now", symbol: "exclamationmark.triangle") }
            }
        }
    }

    private func separate(_ clue: Clue, _ group: LinkedGroup) {
        Task {
            await services.links.separate(clue, from: group)
            await services.refreshHome()
            router.toast = undoing("\(clue.title) stays apart", group.pairs(with: clue))
        }
    }

    private func reject(_ guess: LinkedGroup.Guess, _ group: LinkedGroup) {
        Task {
            await services.links.reject(guess, from: group)
            router.toast = undoing("\(guess.clue.title) stays apart", group.clues.map { CluePair($0.id, guess.id) })
        }
    }

    private func add(_ guess: LinkedGroup.Guess) {
        Task {
            await services.links.add(guess)
            await services.refreshHome()
            router.toast = undoing("Added \(guess.clue.title)", [guess.link.pair])
        }
    }

    private func undoing(_ text: String, _ pairs: [CluePair]) -> Toast {
        Toast(text: text) { [services] in
            await services.links.undo(pairs)
            await services.refreshHome()
        }
    }
}

/// Suggestions that are part of a group, and what Things can add to it.
private struct LinkActions: View {
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    let group: LinkedGroup
    @State private var additions: [Links.Addition] = []
    /// Done since the page was opened. The next look at everything finds out by itself.
    @State private var done: Set<String> = []

    var body: some View {
        let joined = group.joined(services.allOffers, in: Things.registry).withoutRepeats()
        // One way to do something is enough.
        let covered = Set(joined.compactMap { $0.draft?.call.tool })
        let open = additions.filter { !done.contains($0.id) && !covered.contains($0.change.draft.call.tool) }
        VStack(alignment: .leading, spacing: 0) {
            if !joined.isEmpty || !open.isEmpty { GroupTitle("What you can do").padding(.top, -8) }
            OfferList(offers: joined)
            ForEach(open) { addition in
                Button { review(addition) } label: {
                    ItemRow(
                        title: addition.change.title, detail: [addition.thing.name, addition.change.detail].compactMap(\.self).joined(separator: ", "),
                        leading: IconTile(symbol: addition.thing.symbol)) { Chevron() }
                }
                .buttonStyle(.row)
            }
        }
        .task(id: group.clues.map(\.id)) { additions = await services.links.additions(to: group, services.suggestionContext()) }
    }

    private func review(_ addition: Links.Addition) {
        router.review = ReviewRequest(title: addition.change.title, detail: addition.change.detail ?? "", draft: addition.change.draft) { done.insert(addition.id) }
    }
}

/// What is in a group, and below it what may be.
struct LinkedClues: View {
    let group: LinkedGroup
    let open: (Clue) -> Void
    let separate: (Clue) -> Void
    let add: (LinkedGroup.Guess) -> Void
    let reject: (LinkedGroup.Guess) -> Void

    var body: some View {
        GroupTitle(group.isSure ? "What belongs together" : "What it is about")
        ForEach(group.clues) { clue in
            ClueRow(clue: clue, reason: group.reason(for: clue), open: { open(clue) }) {
                if group.isSure {
                    Menu("Options for \(clue.title)", systemImage: "ellipsis") {
                        Button("Open", systemImage: "arrow.forward") { open(clue) }
                        Button("Not Related", systemImage: "link.badge.minus") { separate(clue) }
                    }
                    .labelStyle(.iconOnly).frame(width: 44, height: 44).contentShape(.rect)
                }
            }
            .accessibilityAction(named: "Not related") { if group.isSure { separate(clue) } }
        }
        if group.isSure, !group.guesses.isEmpty {
            GroupTitle("This may belong here too")
            ForEach(group.guesses) { guess in
                ClueRow(clue: guess.clue, reason: guess.link.reasons.max { $0.tells < $1.tells }, open: { open(guess.clue) }) {
                    HStack(spacing: 4) {
                        Button("Add") { add(guess) }.buttonStyle(.soft).accessibilityLabel("Add \(guess.clue.title)")
                        Button("Not Related", systemImage: "xmark") { reject(guess) }
                            .labelStyle(.iconOnly).frame(width: 44, height: 44).contentShape(.rect).buttonStyle(.row).accessibilityLabel("\(guess.clue.title) isn’t related")
                    }
                }
            }
        }
        Note("Linked on this iPhone, by what these have in common. It can be wrong, and you can take anything out.")
    }
}

struct ClueRow<Trailing: View>: View {
    let clue: Clue
    let reason: ClueLink.Reason?
    let open: () -> Void
    @ViewBuilder let trailing: Trailing

    var body: some View {
        let thing = Things.registry.contract(clue.thing)
        ItemRow(
            title: clue.title, detail: [[thing?.name, clue.when].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: ", "), reason?.text].compactMap(\.self).joined(separator: "\n"),
            leading: Group {
                if let first = clue.items.first { ItemPicture(item: first, symbol: thing?.symbol ?? "square.dashed") }
            }) { trailing }
            .lines(3)
            .contentShape(.rect)
            .onTapGesture(perform: open)
            .accessibilityAction(named: "Open", open)
    }
}

/// Everything that is linked, also what the app isn't sure about.
struct AllLinksPage: View {
    @Environment(Services.self) private var services

    var body: some View {
        Page(title: "Linked", detail: "What seems to belong together in everything you let AI Thing read.") {
            LinkRows(sure: services.links.sure, possible: services.links.possible)
        }
    }
}

struct LinkRows: View {
    @Environment(Router.self) private var router
    let sure: [LinkedGroup]
    let possible: [LinkedGroup]

    var body: some View {
        if sure.isEmpty, possible.isEmpty {
            EmptyNote(symbol: "link", title: "Nothing is linked yet", detail: "When an email, an event and a ticket are about the same trip, you see them here together.")
        }
        ForEach(sure) { group in row(group, "\(group.sources(in: Things.registry)), \(group.clues.count) items", "link") }
        if !possible.isEmpty {
            GroupTitle("Not sure about these")
            ForEach(possible) { group in
                row(group, group.clues.first.flatMap(group.reason)?.text ?? "", "questionmark", title: group.clues.map(\.title).formatted(.list(type: .and)))
            }
        }
    }

    private func row(_ group: LinkedGroup, _ detail: String, _ symbol: String, title: String? = nil) -> some View {
        Button { router.push(.link(group.id)) } label: {
            ItemRow(title: title ?? group.title(), detail: detail, leading: IconTile(symbol: symbol)) { Chevron() }
        }
        .buttonStyle(.row)
    }
}

extension LinkedGroup {
    /// "January 3 to 8, from Calendar and Mail"
    @MainActor var line: String {
        let sources = "from \(sources(in: Things.registry))"
        return period.map { "\($0.days()), \(sources)" } ?? "Linked \(sources)"
    }
}

extension Clue {
    /// When it takes place or is due, or else when it was made.
    var when: String {
        if let period { return period.days() }
        if let due { return "due \(due.formatted(date: .abbreviated, time: .omitted))" }
        return made?.formatted(date: .abbreviated, time: .omitted) ?? ""
    }
}

#Preview("Linked") { LinkPreview() }
#Preview("Linked, dark") { LinkPreview().preferredColorScheme(.dark) }
#Preview("Linked, large text") { LinkPreview().dynamicTypeSize(.accessibility2) }
#Preview("All links") {
    NavigationStack {
        Page(title: "Linked", detail: "What seems to belong together in everything you let AI Thing read.") { LinkRows(sure: PreviewData.links.filter(\.isSure), possible: PreviewData.links.filter { !$0.isSure }) }
    }
    .previewed()
}
#Preview("No links") { NavigationStack { AllLinksPage() }.previewed() }

private struct LinkPreview: View {
    var body: some View {
        let group = PreviewData.links[0]
        NavigationStack {
            Page(title: group.plainName, detail: group.line) {
                LinkedClues(group: group, open: { _ in }, separate: { _ in }, add: { _ in }, reject: { _ in })
            }
        }
        .previewed()
    }
}
