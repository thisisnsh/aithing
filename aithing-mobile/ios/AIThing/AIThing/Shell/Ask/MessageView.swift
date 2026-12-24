import AIThingCore
import SwiftUI

/// The question in a bubble, or the answer with its sources, what to do about it, and where
/// it looked.
struct MessageView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    let message: ChatMessage
    var isWriting = false
    /// Accounts that couldn't be read, if there are several.
    var missingAccounts: [String] = []
    /// Whether the user called it good.
    var rating: Bool?
    /// Nil where an answer can't be rated.
    var rate: ((Bool, UsageWord?) -> Void)?
    var report: () -> Void = {}
    /// A change was made, so it isn't offered again.
    var settle: (CustomThing.Change) -> Void = { _ in }

    var body: some View {
        if message.role == .user { question } else { answer }
    }

    private var question: some View {
        VStack(alignment: .trailing, spacing: 6) {
            Text(message.text).textSelection(.enabled)
                .padding(.horizontal, 17).padding(.vertical, 12)
                .background(.group, in: .rect(cornerRadius: 24))
            if let photos = message.photos {
                Label(photos == 1 ? "1 photo" : "\(photos) photos", systemImage: "photo").font(.footnote).foregroundStyle(.secondaryText)
            }
        }
        .foregroundStyle(.ink)
        .frame(maxWidth: 300, alignment: .trailing).frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityElement(children: .combine)
    }

    private var answer: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !message.text.isEmpty { Text(formatted).lineSpacing(3).textSelection(.enabled).foregroundStyle(.ink) }
            if let failure = message.failure {
                VStack(alignment: .leading, spacing: 10) {
                    Problem(failure)
                    if message.provider == ChatGPT.providerID { Link("Manage ChatGPT Usage", destination: ChatGPT.manageUsage).buttonStyle(.soft) }
                }
            }
            if !message.evidence.isEmpty { SourceCards(references: message.evidence, cited: Citation.numbers(in: message.text)) }
            if !isWriting {
                ForEach(message.changes ?? []) { change in
                    ActionCard(title: change.title, detail: change.detail) {
                        router.review = ReviewRequest(title: change.title, detail: "From the answer in your chat.", draft: change.draft) { settle(change) }
                    }
                }
                if message.changes?.isEmpty != false { ItemActions(references: message.evidence) }
                if let thing = services.customThings.first(where: { $0.id == message.thing }) {
                    let changes = thing.lastRun?.changes?.count ?? 0
                    ActionCard(
                        title: thing.name, detail: changes == 0 ? "The result on its own page" : changes == 1 ? "1 suggested change" : "\(changes) suggested changes",
                        button: changes == 0 ? "Open" : "Review") { router.push(.ownThing(thing.id)) }
                }
                if let line { Text(line).font(.footnote).foregroundStyle(.secondaryText).fixedSize(horizontal: false, vertical: true) }
                if let rate, !message.text.isEmpty, message.failure == nil, model.settings.sharesUsage { RatingButtons(rating: rating, rate: rate, report: report).padding(.top, -8) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var formatted: AttributedString {
        AnswerText.formatted(message.text, isOnDevice: message.environment == .onDevice, sources: message.provider == nil ? message.evidence.count : 0) { numbers in
            var mark = AttributedString("\u{00A0}" + numbers.map(String.init).joined(separator: "\u{202F}"))
            mark.font = .footnote.weight(.semibold)
            mark.foregroundColor = .secondary
            return mark
        }
    }

    /// Who saw what, and what it was looked for in.
    private var line: String? {
        var parts: [String] = []
        if let basis = message.basis { parts.append(basis.summary) }
        if message.provider != nil {
            parts.append("\(message.model ?? "The model") saw only your messages and what you attached.")
        } else if let searched = message.searched, !searched.isEmpty {
            parts.append("Searched \(searched.map(\.name).formatted(.list(type: .and)))\(message.model.map { " with \($0)" } ?? "").")
        }
        if !message.missing.isEmpty {
            parts.append("Couldn’t read \(message.missing.map(\.name).formatted(.list(type: .and)))\(missingAccounts.isEmpty ? "" : " for \(missingAccounts.formatted(.list(type: .and)))").")
        }
        if !message.text.isEmpty, message.model != nil, message.failure == nil {
            parts.append(message.evidence.isEmpty ? "Answers can be wrong." : "Answers can be wrong, so check the sources.")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}

/// Good or bad. Only that is counted, never the question or the answer.
private struct RatingButtons: View {
    let rating: Bool?
    let rate: (Bool, UsageWord?) -> Void
    let report: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Group {
                Button("Good answer", systemImage: rating == true ? "hand.thumbsup.fill" : "hand.thumbsup") { rate(true, nil) }
                    .frame(width: 44, height: 44).contentShape(.rect).accessibilityAddTraits(rating == true ? .isSelected : [])
                Menu("Bad answer", systemImage: rating == false ? "hand.thumbsdown.fill" : "hand.thumbsdown") {
                    Button("It’s wrong") { rate(false, "wrong") }
                    Button("It missed something") { rate(false, "missed") }
                    Button("Not what I asked") { rate(false, "off_topic") }
                    Button("Too slow") { rate(false, "slow") }
                    Button("Something else") { rate(false, "other") }
                }
                .frame(width: 44, height: 44).contentShape(.rect).accessibilityAddTraits(rating == false ? .isSelected : [])
            }
            .disabled(rating != nil)
            if rating == true { Text("Thanks").font(.footnote).padding(.leading, 6) }
            if rating == false { Button("Tell Us More", action: report).labelStyle(.titleOnly).font(.footnote.weight(.semibold)).padding(.leading, 6).frame(minHeight: 44).contentShape(.rect) }
        }
        .labelStyle(.iconOnly).font(.subheadline).foregroundStyle(.secondaryText).buttonStyle(.plain)
        .padding(.leading, -12)
    }
}

/// What a model wrote, ready to show.
enum AnswerText {
    /// `mark` draws the numbers of the sources, which are left out without it.
    static func formatted(
        _ written: String, isOnDevice: Bool, sources: Int, mark: ([Int]) -> AttributedString = { _ in AttributedString() }
    ) -> AttributedString {
        guard var text = try? AttributedString(
            markdown: written, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
        else { return AttributedString(written) }
        // An email could talk the model into a link that carries what it read elsewhere.
        // The sources are listed below the answer, so it needs no links of its own.
        if isOnDevice { text.link = nil }
        return sources == 0 ? text : Citation.replacing(in: text, sources: sources, mark: mark)
    }
}

/// Something to do, on its own background, with one button.
struct ActionCard: View {
    let title: String
    var detail: String?
    var button: LocalizedStringKey = "Review"
    let action: () -> Void

    var body: some View {
        CardGroup {
            ItemRow(title: title, detail: detail) { Button(button, action: action).buttonStyle(.softMain) }
        }
    }
}

/// What the Things that own these items can do with all of them, such as an album.
private struct ItemActions: View {
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    let references: [ResourceReference]
    @State private var actions: [ItemAction] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let first = actions.first {
                ActionCard(title: first.label, detail: first.request.detail) { router.review = first.request }
                let others = actions.dropFirst()
                if !others.isEmpty {
                    Menu("Something else") { ForEach(others) { action in Button(action.label, systemImage: action.symbol) { router.review = action.request } } }
                        .buttonStyle(.soft).padding(.top, 10)
                }
            }
        }
        .task(id: references) {
            guard references.count > 1 else { return }
            let items = await services.resources(references)
            actions = Things.interfaces.flatMap { interface in
                let own = items.filter { interface.module.contract.sources.contains($0.reference.source) }
                return own.count > 1 ? interface.actions(for: own, ThingData(services, thing: interface.module.id)) : []
            }
        }
    }
}

/// The items an answer came from, numbered as the answer cites them. Those it cites come first.
struct SourceCards: View {
    @Environment(Services.self) private var services
    @Environment(\.dynamicTypeSize) private var size
    let references: [ResourceReference]
    var cited: [Int] = []
    @State private var items: [Resource] = []

    private var sorted: [(number: Int, item: Resource)] {
        let known = Dictionary(items.map { ($0.reference, $0) }, uniquingKeysWith: { first, _ in first })
        let numbered = references.enumerated().compactMap { index, reference in known[reference].map { (index + 1, $0) } }
        return numbered.filter { cited.contains($0.0) } + numbered.filter { !cited.contains($0.0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if size.isAccessibilitySize {
                ForEach(sorted, id: \.item.id) { SourceCard(number: $0.number, item: $0.item, isRow: true) }
            } else if !items.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 10) {
                        ForEach(sorted, id: \.item.id) { SourceCard(number: $0.number, item: $0.item) }
                    }
                    .padding(.horizontal, 20).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, -20)
            }
        }
        .task(id: references) { items = await services.resources(references) }
    }
}

/// One item. Its Thing draws what it looks like, and the shell adds what it is and from where.
struct SourceCard: View {
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    @Environment(\.zoom) private var zoom
    @ScaledMetric(relativeTo: .footnote) private var scale = 1.0
    @State private var actions: [ItemAction] = []
    let number: Int
    let item: Resource
    var isRow = false

    private var owner: (any ThingInterface)? { Things.interfaces.first { $0.module.contract.sources.contains(item.reference.source) } }
    private var place: String {
        [item.reference.source.name, item.kind == .screenshot ? "screenshot" : nil, services.accountName(of: item.reference)].compactMap(\.self).joined(separator: ", ")
    }

    var body: some View {
        Button { router.item = item } label: {
            if isRow { ItemRow(title: "\(number) \(item.title)", detail: place) } else { card }
        }
        .buttonStyle(.row)
        .zoomSource(AnyHashable(item.reference), in: zoom)
        .contextMenu {
            Button("Open", systemImage: "arrow.up.forward.app") { router.item = item }
            ForEach(actions) { action in Button(action.label, systemImage: action.symbol) { router.review = action.request } }
        }
        .task(id: item.reference) { actions = owner.map { $0.actions(for: [item], ThingData(services, thing: $0.module.id)) } ?? [] }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Source \(number), \(item.title), \(place)").accessibilityAddTraits(.isButton)
        .accessibilityAction { router.item = item }
        .accessibilityActions { ForEach(actions) { action in Button(action.label) { router.review = action.request } } }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            Group {
                if let owner, let element = owner.element(ElementContext(place: .source, data: ThingData(services, thing: owner.module.id), resources: [item])) { element }
                else { Image(systemName: item.kind.symbol).font(.title2).frame(maxWidth: .infinity, maxHeight: .infinity).background(.screen) }
            }
            .frame(height: 74 * min(scale, 1.4)).clipShape(.rect(cornerRadius: 12)).padding(.horizontal, -2)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(number) \(item.title)").fontWeight(.semibold).foregroundStyle(.ink).lineLimit(2)
                Text(place).foregroundStyle(.secondaryText).lineLimit(1)
            }
            .font(.footnote).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 12)
        .frame(width: 148 * min(scale, 1.4), alignment: .leading)
        .background(.group, in: .rect(cornerRadius: 20))
        .environment(\.isInGroup, true)
    }
}

/// A few words on paper or on the screen's color, for a source without a picture.
struct SmallCard: View {
    let title: String
    var lines: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).fontWeight(.semibold).lineLimit(lines.isEmpty ? 3 : 1)
            ForEach(lines.prefix(2), id: \.self) { Text($0).lineLimit(1) }
        }
        .font(.caption).foregroundStyle(.ink).multilineTextAlignment(.leading)
        .padding(.horizontal, 11).padding(.vertical, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.screen, in: .rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.line, lineWidth: 0.7) }
    }
}

private struct MessagesPreview: View {
    var body: some View {
        Page(title: "") {
            VStack(alignment: .leading, spacing: 18) {
                MessageView(message: ChatMessage(role: .user, text: "When is my flight to Lisbon, and what do I still need?"))
                MessageView(message: PreviewData.answer)
            }
        }
        .previewed()
    }
}

#Preview("Answer") { MessagesPreview() }
#Preview("Answer, dark") { MessagesPreview().preferredColorScheme(.dark) }
