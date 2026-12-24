import AIThingCore
import FirebaseAnalytics
import FirebaseCore
import FirebaseCrashlytics
import Foundation
import os

/// Counts how the app is used, for whoever builds it. What an event can hold is decided by
/// `UsageEvent`, and nothing else in the app talks to Google Analytics.
@MainActor
final class Usage {
    static let shared = Usage()

    /// The real configuration isn't in the repository. Without it, or with the made-up one,
    /// nothing is ever sent.
    private static let isReal: Bool = {
        guard let file = Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist"),
              let values = NSDictionary(contentsOf: file), let id = values["GOOGLE_APP_ID"] as? String else { return false }
        return !id.contains(":000000000000:")
    }()

    private let console = Logger(subsystem: "com.thisisnsh.aithing", category: "usage")
    private(set) var isOn = false
    private var profile: UsageProfile?
    private var opened: Date?
    private var screens = 0
    /// Lines that were counted as shown since launch.
    private var shown: Set<String> = []

    /// Follows the user's choice. Nothing is counted before they've read what this is.
    func follow(_ settings: AppSettings) {
        let shouldBeOn = settings.sharesUsage && (settings.hasCompletedOnboarding || settings.onboardingStep != .welcome)
        guard shouldBeOn != isOn else { return }
        if !settings.sharesUsage { log(.settingChanged("shares_usage", "no")) }
        isOn = shouldBeOn
        guard Self.isReal else { return }
        if FirebaseApp.app() == nil {
            guard shouldBeOn else { return }
            FirebaseApp.configure()
        }
        Analytics.setAnalyticsCollectionEnabled(shouldBeOn)
        Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(shouldBeOn)
        if !shouldBeOn { forget() }
        if let profile, shouldBeOn { send(profile) }
    }

    /// The ID that events were counted under goes, and so do reports that weren't sent yet.
    func forget() {
        shown = []
        guard FirebaseApp.app() != nil else { return }
        Analytics.resetAnalyticsData()
        Crashlytics.crashlytics().deleteUnsentReports()
    }

    func log(_ event: UsageEvent) {
        guard isOn else { return }
        if event.name == "screen_view" { screens += 1 }
        let parameters = event.parameters.mapValues { value -> Any in
            switch value {
            case .word(let word): word.text
            case .number(let number): number
            }
        }
        let line = event.name + " " + parameters.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
        #if DEBUG
        console.info("\(line, privacy: .public)")
        #endif
        guard FirebaseApp.app() != nil else { return }
        Analytics.logEvent(event.name, parameters: parameters)
        Crashlytics.crashlytics().log(line)
    }

    static func log(_ event: UsageEvent) { shared.log(event) }
    static func tap(_ button: UsageWord, on screen: UsageWord) { shared.log(.tapped(button, on: screen)) }

    func update(_ new: UsageProfile) {
        guard new != profile else { return }
        profile = new
        if isOn { send(new) }
    }

    private func send(_ profile: UsageProfile) {
        #if DEBUG
        console.info("properties \(profile.properties.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value.text)" }.joined(separator: " "), privacy: .public)")
        #endif
        guard FirebaseApp.app() != nil else { return }
        for (name, value) in profile.properties { Analytics.setUserProperty(value.text, forName: name) }
    }

    /// Set in Xcode's scheme, to check that crash reports arrive. It's CueCard's name for it too.
    static let canTestCrash = ProcessInfo.processInfo.environment["CRASHLYTICS_TEST_CRASH"] == "1"
    static func crash() { fatalError("A crash on purpose") }

    // MARK: Visits

    private var wasOpened = false

    func appOpened() {
        opened = .now
        screens = 0
        log(.appOpened(isFirst: !wasOpened))
        wasOpened = true
    }

    func appLeft() {
        guard let opened else { return }
        log(.appLeft(seconds: Int(Date.now.timeIntervalSince(opened)), screens: screens))
        self.opened = nil
    }

    /// Each line counts once until the next launch, so that coming back to Home doesn't make
    /// it look ignored.
    func shows(_ offers: [Offer]) {
        guard isOn else { return }
        for (index, offer) in offers.enumerated() where shown.insert(offer.id).inserted { log(.offer(.shown, offer, position: index + 1, in: Things.registry)) }
    }

    /// Once a day.
    func day(_ event: () -> UsageEvent) {
        let key = "usage.day", today = Calendar.current.startOfDay(for: .now)
        guard isOn, UserDefaults.standard.object(forKey: key) as? Date != today else { return }
        UserDefaults.standard.set(today, forKey: key)
        log(event())
    }
}

extension Route {
    var usage: UsageEvent {
        switch self {
        case .suggestions: .screen("all_suggestions")
        case .links: .screen("all_links")
        case .link: .screen("link")
        case .thing(let id): .screen("thing", thing: UsageWord(id))
        case .part(let id, _): .screen("thing_part", thing: UsageWord(id))
        case .offer(let offer): .screen("offer", thing: UsageWord(offer.thing))
        case .ownThing: .screen("own_thing")
        case .editor: .screen("own_thing_editor")
        case .chat: .screen("chat")
        case .chats: .screen("chats")
        case .person: .screen("known_person")
        case .settings: .screen("settings")
        case .models: .screen("models")
        case .speed: .screen("speed")
        case .connections: .screen("connections")
        case .knowledge: .screen("knowledge")
        case .activity: .screen("activity")
        case .dismissed: .screen("put_away")
        case .privacy: .screen("privacy")
        case .acknowledgments: .screen("acknowledgments")
        case .feedback(let kind, _): .screen(kind.screen)
        }
    }
}

extension TipPage {
    var usage: UsageWord {
        switch self {
        case .home: "home"
        case .change: "review"
        case .ask: "chat"
        case .thing: "thing"
        case .models: "models"
        }
    }
}

extension ActivityEntry.Outcome {
    var usage: UsageWord {
        switch self {
        case .succeeded: "succeeded"
        case .partial: "partial"
        case .failed: "failed"
        }
    }
}
