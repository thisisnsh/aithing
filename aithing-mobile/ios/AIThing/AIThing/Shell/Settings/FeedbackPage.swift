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
        case .problem: "What happened, and what did you expect?"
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
    @State private var text = ""
    @State private var thing: ThingID?
    @State private var hasNoMail = false

    var body: some View {
        Page(title: kind.title, detail: kind.detail) {
            VStack(alignment: .leading, spacing: 0) {
                TextField("Write it here", text: $text, axis: .vertical).lineLimit(5...14).padding(.vertical, 14).field()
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
                Text(Self.device).font(.subheadline).foregroundStyle(.secondaryText)
                Note("Nothing else is added. You can change the email before you send it.")
                if hasNoMail {
                    Problem("There is no mail app on this iPhone. Copy the text and send it to help@aithing.dev.").padding(.top, 14)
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
        .onAppear { Usage.log(.feedback(kind.word, "opened")) }
    }

    private var topic: String { thing.flatMap { Things.registry.contract($0)?.name } ?? "AI Thing in general" }
    private var message: String { "\(text)\n\nAbout: \(topic)\n\(Self.device)" }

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
            if isOpen { Usage.log(.feedback(kind.word, "sent", topic: UsageWord(thing))) }
        }
    }
}

#Preview("Feedback") { NavigationStack { FeedbackPage(kind: .feedback) }.previewed() }
#Preview("Idea, dark") { NavigationStack { FeedbackPage(kind: .idea) }.previewed().preferredColorScheme(.dark) }
#Preview("Problem, large text") { NavigationStack { FeedbackPage(kind: .problem) }.previewed().dynamicTypeSize(.accessibility2) }
