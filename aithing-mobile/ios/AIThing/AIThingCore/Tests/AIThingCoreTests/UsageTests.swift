import Foundation
import Testing
@testable import AIThingCore

struct UsageTests {
    private static let offer = Offer(id: "1", thing: .calendar, feature: .overlaps, title: "Dinner with Ana", detail: "Secret", items: [])

    /// One of each.
    static let all: [UsageEvent] = [
        .appOpened(isFirst: true), .appLeft(seconds: 3, screens: 2), .screen("home"), .tapped("menu", on: "home"), .welcomeStep("things"), .welcomeFinished(things: 2, models: 1), .tipSeen("home"),
        .day(things: 1, ownThings: 1, items: 1, offers: 1, links: 1, models: 1, accounts: 1),
        .thingSwitched(.init(.photos), isOn: true), .accessAnswered(.init(.photos), .init(.limited)), .connected("google", isOn: true), .settingChanged("theme", "ocean"), .dataDeleted("chats"),
        .offer(.shown, offer, position: 1, in: appThings), .offer(.opened, offer, in: appThings), .offer(.dismissed, offer, in: appThings), .offer(.broughtBack, offer, in: appThings),
        .refreshed, .linkDecided("separate", isSure: true),
        .reviewOpened(.init(.createEvent, in: appThings), items: 1, from: .home), .reviewLeft(.init(.createEvent, in: appThings), seconds: 4, isEdited: false, hadProblem: false),
        .changeMade(.init(.createEvent, in: appThings), outcome: "succeeded", items: 1, isEdited: true, origin: .chat),
        .questionAsked(model: "none", place: "iphone", attachments: 0, isFollowUp: false, isExample: true, usesWeb: false),
        .answerFinished("answered", model: "none", seconds: 4, sources: 2, changes: 0), .answerRated(isGood: false, reason: "wrong", model: "none"), .itemOpened(.init(.files)),
        .ownThingSaved(isNew: true, features: 2, trigger: "daily", place: "iphone"), .ownThingRun(byHand: true, isFine: true, results: 3, seconds: 9), .model("none", "started"),
        .reading("requested", seconds: 3, didChange: true, failures: 0, isPaused: false), .notesReceived(new: 1, total: 30), .problem("reading", .init(CocoaError(.fileNoSuchFile))), .notification("opened"),
        .feedback("idea", "sent", topic: "music"), .ratingAsked(moments: 6),
    ]

    /// Google Analytics drops what doesn't fit these without a word.
    @Test func fitGoogleAnalytics() throws {
        let reserved: Set = ["app_open", "session_start", "first_open", "user_engagement", "app_remove", "app_update", "app_exception", "notification_open", "error", "in_app_purchase"]
        #expect(Set(Self.all.map(\.name)).count == Self.all.count)
        for event in Self.all {
            #expect(try /[a-z][a-z0-9_]{0,39}/.wholeMatch(in: event.name) != nil && !reserved.contains(event.name))
            #expect(event.parameters.count <= 25)
            for (key, value) in event.parameters {
                #expect(try /[a-z][a-z0-9_]{0,39}/.wholeMatch(in: key) != nil)
                if case .word(let word) = value { #expect(!word.text.isEmpty && word.text.count <= 100) }
            }
        }
    }

    @Test func everyEventIsInTheGuide() throws {
        var folder = URL(filePath: #filePath)
        while folder.path != "/", !FileManager.default.fileExists(atPath: folder.appending(path: "docs/DECISIONS.md").path) { folder.deleteLastPathComponent() }
        let guide = try String(contentsOf: folder.appending(path: "docs/ANALYTICS.md"), encoding: .utf8)
        for event in Self.all {
            #expect(guide.contains("`\(event.name)`"), "\(event.name) isn’t in docs/ANALYTICS.md")
            for key in event.parameters.keys { #expect(guide.contains("`\(key)`"), "\(key) isn’t in docs/ANALYTICS.md") }
        }
    }

    @Test func nothingPersonalGetsIn() {
        #expect(!String(describing: UsageEvent.offer(.shown, Self.offer, in: appThings)).contains("Ana"))
        #expect(UsageWord(ThingID(rawValue: "My divorce")).text == "own")
        #expect(UsageWord(FeatureID(rawValue: "from a newer version"), in: appThings).text == "none")
        #expect(UsageWord(ToolID(rawValue: "x"), in: appThings).text == "other" && UsageWord(SuggestionKind(rawValue: "x"), in: appThings).text == "none")
        #expect(UsageWord(ModelID(rawValue: "imported-anas-model")).text == "own")
        let error = NSError(domain: NSCocoaErrorDomain, code: 4, userInfo: [NSFilePathErrorKey: "/private/Ana.pdf", NSLocalizedDescriptionKey: "Ana.pdf is missing"])
        #expect(UsageWord(error).text == "NSCocoaErrorDomain 4")
    }

    @Test func whatTheUserSetsIsCountedOnce() {
        var new = AppSettings()
        new.enabledThings = [.music]
        new.theme = .named("ocean")
        new.watchedSources = [.gmail]
        new.onboardingStep = .things
        #expect(UsageEvent.changes(from: AppSettings(), to: new) == [
            .thingSwitched("music", isOn: true), .settingChanged("theme", "ocean"), .settingChanged("check_mail", "yes"), .welcomeStep("things")])
        #expect(UsageEvent.changes(from: new, to: new).isEmpty)
    }

    @Test func theProfileFits() {
        var settings = AppSettings()
        settings.enabledThings = [.photos]
        let profile = UsageProfile(settings: settings, things: appThings, hasModel: true, hasGoogle: false, hasChatGPT: false, memory: 8_000_000_000).properties
        #expect(profile.count <= 25 && profile["on_photos"]?.text == "yes" && profile["on_music"]?.text == "no")
        #expect(profile.allSatisfy { $0.key.count <= 24 && $0.value.text.count <= 36 })
    }

    @Test func asksForARatingNowAndThen() {
        var prompt = RatingPrompt(), asked: [Int] = []
        let start = Date(timeIntervalSince1970: 0)
        // One good moment a day.
        for day in 1...80 where prompt.wentWell(now: start.addingTimeInterval(Double(day) * 86_400)) { asked.append(day) }
        #expect(asked == [6, 37, 68])
    }

    @Test func aDamagedChoiceSendsNothing() throws {
        #expect(try JSONDecoder().decode(AppSettings.self, from: Data(#"{"sharesUsage":"x"}"#.utf8)).sharesUsage == false)
        #expect(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).sharesUsage)
    }
}
