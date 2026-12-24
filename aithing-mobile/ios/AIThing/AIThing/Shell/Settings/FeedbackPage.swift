import AIThingCore
import SwiftUI
import UIKit

enum FeedbackKind: Hashable {
    case feedback, problem, idea

    var word: UsageWord {
        switch self {
        case .feedback: "feedback"
        case .problem: "problem"
        case .idea: "idea"
        }
    }

    var screen: UsageWord {
        switch self {
        case .feedback: "send_feedback"
        case .problem: "report_problem"
        case .idea: "request_feature"
        }
    }

    var title: String {
        switch self {
        case .feedback: "Send feedback"
        case .problem: "Report a problem"
        case .idea: "Request a feature"
        }
    }

    fileprivate var detail: String {
        switch self {
        case .feedback: "What do you like, and what gets in your way?"
        case .problem: "The first answer is enough. The others help to find it."
        case .idea: "What should AI Thing do for you?"
        }
    }

    /// Stays the same whatever the app shows, so emails sort together.
    fileprivate var subject: String {
        switch self {
        case .feedback: "AI Thing Feedback"
        case .problem: "AI Thing Problem"
        case .idea: "AI Thing Feature Request"
        }
    }
}

/// Writes an email. The user sees all of it before it's sent, and sends it themselves.
struct FeedbackPage: View {
    @Environment(\.openURL) private var openURL
    @Environment(Router.self) private var router
    let kind: FeedbackKind
    /// What a bad answer was like, in numbers. Never the question or the answer.
    var facts: String?
    @State private var text = ""
    @State private var expected = ""
    @State private var steps = ""
    @State private var thing: ThingID?
    @State private var hasNoMail = false

    var body: some View {
        Page(title: kind.title, detail: kind.detail) {
            VStack(alignment: .leading, spacing: 0) {
                if kind == .problem {
                    question("What happened?", "Write it here", $text)
                    question("What did you expect?", "If it isn’t clear", $expected)
                    question("How can we make it happen too?", "What you tapped, step by step", $steps)
                } else { field("Write it here", $text, lines: 5) }
                GroupTitle("What is it about?")
                CardGroup {
                    Menu {
                        Picker("What is it about?", selection: $thing) {
                            Text("AI Thing in general").tag(ThingID?.none)
                            ForEach(Things.registry.contracts) { Text($0.name).tag(ThingID?.some($0.id)) }
                        }
                    } label: { LinkRow(title: "About", value: topic) }.buttonStyle(.plain).accessibilityValue(topic)
                }
                GroupTitle("Also in the email")
                Text(also).font(.subheadline).foregroundStyle(.secondaryText)
                Note("Nothing else is added. You can change the email before you send it.")
                if hasNoMail {
                    Problem("There is no mail app on this iPhone. Copy the text and send it to \(AppLinks.address).").padding(.top, 14)
                    Button("Copy Text") {
                        UIPasteboard.general.string = message
                        router.toast = Toast(text: "Copied")
                    }
                    .buttonStyle(.soft).padding(.top, 10)
                }
            }
        } bottom: {
            Button("Write Email", action: write).buttonStyle(.main).disabled(text.allSatisfy(\.isWhitespace))
        }
        .onAppear { Usage.log(.feedback(kind.word, "opened", isAboutAnswer: facts != nil)) }
    }

    @ViewBuilder private func question(_ title: LocalizedStringKey, _ hint: LocalizedStringKey, _ text: Binding<String>) -> some View {
        GroupTitle(title)
        field(hint, text, lines: 2).accessibilityLabel(Text(title))
    }

    private func field(_ hint: LocalizedStringKey, _ text: Binding<String>, lines: Int) -> some View {
        TextField(hint, text: text, axis: .vertical).lineLimit(lines...14).padding(.vertical, 14).field()
    }

    private var topic: String { thing.flatMap { Things.registry.contract($0)?.name } ?? "AI Thing in general" }
    private var also: String { [facts, Self.device].compactMap(\.self).joined(separator: "\n") }
    private var message: String {
        func part(_ title: String, _ text: String) -> String? { text.allSatisfy(\.isWhitespace) ? nil : "\(title)\n\(text)" }
        let written = kind == .problem ? [part("What happened:", text), part("What I expected:", expected), part("Steps:", steps)].compactMap(\.self).joined(separator: "\n\n") : text
        return "\(written)\n\nAbout: \(topic)\n\(also)"
    }

    static let device: String = {
        var system = utsname()
        uname(&system)
        let model = withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let info = Bundle.main.infoDictionary
        return "AI Thing \(info?["CFBundleShortVersionString"] as? String ?? "–") (\(info?["CFBundleVersion"] as? String ?? "–")), \(model), iOS \(UIDevice.current.systemVersion)"
    }()

    private func write() {
        guard let link = AppLinks.email(subject: kind.subject, body: message) else { return }
        openURL(link) { isOpen in
            hasNoMail = !isOpen
            if isOpen { Usage.log(.feedback(kind.word, "sent", topic: UsageWord(thing), isAboutAnswer: facts != nil)) }
        }
    }
}

#Preview("Feedback") { NavigationStack { FeedbackPage(kind: .feedback) }.previewed() }
#Preview("Idea, dark") { NavigationStack { FeedbackPage(kind: .idea) }.previewed().preferredColorScheme(.dark) }
#Preview("Problem, large text") { NavigationStack { FeedbackPage(kind: .problem, facts: "Answer from a small model, 12 seconds, 4 sources. It missed something.") }.previewed().dynamicTypeSize(.accessibility2) }
