import Foundation

/// A word that may be part of statistics. It can be made only from words in the source code and
/// from names that ship with the app, so nothing a person wrote or owns can end up in one.
public struct UsageWord: Hashable, Sendable, ExpressibleByStringLiteral {
    public let text: String

    private init(known text: String) { self.text = text }
    /// Takes only what stands in the code itself.
    public init(stringLiteral value: StaticString) { text = value.description }

    public init(_ thing: ThingID?) {
        let name = thing?.rawValue ?? "shell"
        self.init(known: name.hasPrefix("builtin.") ? String(name.dropFirst(8)) : thing == nil ? "shell" : "own")
    }
    /// Only features, tools and models that this version knows.
    public init(_ feature: FeatureID?, in things: ThingRegistry) { self.init(known: feature.flatMap { things.feature($0) != nil ? $0.rawValue : nil } ?? "none") }
    public init(_ tool: ToolID, in things: ThingRegistry) { self.init(known: things.tools.definition(tool) != nil ? tool.rawValue : "other") }
    public init(_ kind: SuggestionKind?, in things: ThingRegistry) {
        self.init(known: kind.flatMap { kind in kind == .linked || things.modules.contains { $0.kinds.contains(kind) } ? kind.rawValue : nil } ?? "none")
    }
    public init(_ source: SourceKind) { self.init(known: source.rawValue) }
    /// The name of a model from the catalog. One the user brought could be called anything.
    public init(_ model: ModelID?) { self.init(known: model.map { id in CatalogModel.all.contains { $0.id == id } ? String(id.rawValue.prefix(100)) : "own" } ?? "none") }
    public init(_ access: SourceAuthorization) {
        let text = switch access {
        case .notRequested: "not_asked"
        case .granted: "granted"
        case .limited: "limited"
        case .insufficient: "insufficient"
        case .denied: "denied"
        case .restricted: "restricted"
        case .unavailable: "unavailable"
        }
        self.init(known: text)
    }
    /// Only themes and colors that come with the app.
    public init(_ theme: Theme) { self.init(known: Theme.all.contains(theme) ? theme.id : "none") }
    public init(_ appearance: Appearance) { self.init(known: appearance.rawValue) }
    public init(days: Int?) { self.init(known: days.map { "\($0)" } ?? "forever") }
    public init(_ autonomy: Autonomy) {
        let text = switch autonomy {
        case .observe: "never"
        case .suggest: "suggest"
        case .approveAndAct: "ask"
        }
        self.init(known: text)
    }
    public init(_ value: Bool) { self.init(known: value ? "yes" : "no") }

    /// A size instead of a number, because an exact one could tell a person apart.
    public init(size: Int) {
        let text = switch size {
        case ...0: "0"
        case 1: "1"
        case ...5: "2-5"
        case ...20: "6-20"
        case ...100: "21-100"
        case ...1_000: "101-1k"
        case ...10_000: "1k-10k"
        default: "over_10k"
        }
        self.init(known: text)
    }

    /// What kind of error it was, never its text, which can hold a file's name.
    public init(_ error: any Error) {
        let error = error as NSError
        // The domain of an error in Swift is the name of its type.
        let domain = error.domain.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == "." || $0 == "_" }
        self.init(known: String(String.UnicodeScalarView(domain)).suffix(60) + " \(error.code)")
    }
}

/// Something that happened in the app. docs/ANALYTICS.md says which question each one answers.
public struct UsageEvent: Equatable, Sendable {
    public enum Value: Equatable, Sendable {
        case word(UsageWord)
        case number(Int)
    }

    public let name: String
    public let parameters: [String: Value]

    private init(_ name: StaticString, _ parameters: KeyValuePairs<StaticString, Value?> = [:]) {
        self.name = name.description
        self.parameters = Dictionary(parameters.compactMap { key, value in value.map { (key.description, $0) } }, uniquingKeysWith: { $1 })
    }

    public enum Origin: String, Sendable { case home, all, thing, chat, link, notification, undo }
    private static func word(_ origin: Origin) -> Value {
        let word: UsageWord = switch origin {
        case .home: "home"
        case .all: "all"
        case .thing: "thing"
        case .chat: "chat"
        case .link: "link"
        case .notification: "notification"
        case .undo: "undo"
        }
        return .word(word)
    }

    // MARK: The app

    public static func appOpened(isFirst: Bool) -> Self { .init("app_opened", ["is_launch": .word(.init(isFirst))]) }
    public static func appLeft(seconds: Int, screens: Int) -> Self { .init("app_left", ["seconds": .number(seconds), "screens": .number(screens)]) }
    /// The name that Google Analytics uses for its own reports about screens.
    public static func screen(_ name: UsageWord, thing: UsageWord? = nil) -> Self { .init("screen_view", ["screen_name": .word(name), "thing": thing.map(Value.word)]) }
    public static func tapped(_ button: UsageWord, on screen: UsageWord) -> Self { .init("button_click", ["button_name": .word(button), "screen_name": .word(screen)]) }
    public static func welcomeStep(_ step: UsageWord) -> Self { .init("welcome_step", ["step": .word(step)]) }
    public static func welcomeFinished(things: Int, models: Int) -> Self { .init("welcome_finished", ["things": .number(things), "models": .number(models)]) }
    public static func tipSeen(_ page: UsageWord) -> Self { .init("tip_seen", ["page": .word(page)]) }
    /// Once a day: what is turned on, so that something nobody uses isn't mistaken for something nobody has.
    public static func day(things: Int, ownThings: Int, items: Int, offers: Int, links: Int, models: Int, accounts: Int) -> Self {
        .init("day_summary", [
            "things": .number(things), "own_things": .number(ownThings), "items": .word(.init(size: items)), "offers": .word(.init(size: offers)),
            "links": .word(.init(size: links)), "models": .number(models), "accounts": .number(accounts)])
    }

    // MARK: Things and access

    public static func thingSwitched(_ thing: UsageWord, isOn: Bool) -> Self { .init("thing_switched", ["thing": .word(thing), "is_on": .word(.init(isOn))]) }
    public static func accessAnswered(_ source: UsageWord, _ answer: UsageWord) -> Self { .init("access_answered", ["source": .word(source), "answer": .word(answer)]) }
    public static func connected(_ service: UsageWord, isOn: Bool) -> Self { .init("service_connected", ["service": .word(service), "is_on": .word(.init(isOn))]) }
    public static func settingChanged(_ setting: UsageWord, _ value: UsageWord) -> Self { .init("setting_changed", ["setting": .word(setting), "value": .word(value)]) }
    public static func dataDeleted(_ what: UsageWord) -> Self { .init("data_deleted", ["what": .word(what)]) }

    /// What the user set, whichever screen it was on.
    public static func changes(from old: AppSettings, to new: AppSettings) -> [Self] {
        var events: [Self] = []
        for thing in old.enabledThings.symmetricDifference(new.enabledThings).sorted(by: { $0.rawValue < $1.rawValue }) {
            events.append(.thingSwitched(UsageWord(thing), isOn: new.enabledThings.contains(thing)))
        }
        func note<T: Equatable>(_ setting: UsageWord, _ value: KeyPath<AppSettings, T>, _ word: (T) -> UsageWord) {
            if old[keyPath: value] != new[keyPath: value] { events.append(.settingChanged(setting, word(new[keyPath: value]))) }
        }
        note("theme", \.theme) { UsageWord($0) }
        note("appearance", \.appearance) { UsageWord($0) }
        note("changes", \.autonomy) { UsageWord($0) }
        note("personalize", \.usesPersonalization) { UsageWord($0) }
        note("notifications", \.notifies) { UsageWord($0) }
        note("background", \.analyzesInBackground) { UsageWord($0) }
        note("keep_chats", \.historyDays) { UsageWord(days: $0) }
        note("check_mail", \.watchedSources) { UsageWord($0.contains(.gmail)) }
        note("hidden_calendars", \.hiddenCalendars) { UsageWord(size: $0.count) }
        note("umbrella", \.commute) { UsageWord($0 != nil) }
        note("models", \.assignments) { UsageWord(size: $0.count) }
        note("servers", \.providers) { UsageWord(size: $0.count) }
        if old.onboardingStep != new.onboardingStep, !new.hasCompletedOnboarding {
            let step: UsageWord = switch new.onboardingStep {
            case .welcome: "welcome"
            case .things: "things"
            case .models: "models"
            }
            events.append(.welcomeStep(step))
        }
        return events
    }

    // MARK: Suggestions

    public enum OfferStep: Sendable { case shown, opened, dismissed, broughtBack }

    public static func offer(_ step: OfferStep, _ offer: Offer, position: Int? = nil, in things: ThingRegistry) -> Self {
        let parameters: KeyValuePairs<StaticString, Value?> = [
            "thing": .word(.init(offer.thing)), "feature": .word(.init(offer.feature, in: things)), "kind": .word(.init(offer.suggestions.first?.kind, in: things)),
            "position": position.map(Value.number),
        ]
        return switch step {
        case .shown: .init("offer_shown", parameters)
        case .opened: .init("offer_opened", parameters)
        case .dismissed: .init("offer_dismissed", parameters)
        case .broughtBack: .init("offer_brought_back", parameters)
        }
    }
    public static let refreshed = UsageEvent("refreshed_by_hand")
    public static func linkDecided(_ decision: UsageWord, isSure: Bool) -> Self { .init("link_decided", ["decision": .word(decision), "is_sure": .word(.init(isSure))]) }

    // MARK: Changes

    public static func reviewOpened(_ tool: UsageWord, items: Int, from origin: Origin) -> Self {
        .init("review_opened", ["tool": .word(tool), "items": .word(.init(size: items)), "origin": word(origin)])
    }
    /// Closed without a change. Where people hesitate, something is unclear.
    public static func reviewLeft(_ tool: UsageWord, seconds: Int, isEdited: Bool, hadProblem: Bool) -> Self {
        .init("review_left", ["tool": .word(tool), "seconds": .number(seconds), "is_edited": .word(.init(isEdited)), "had_problem": .word(.init(hadProblem))])
    }
    public static func changeMade(_ tool: UsageWord, outcome: UsageWord, items: Int, isEdited: Bool, origin: Origin) -> Self {
        .init("change_made", ["tool": .word(tool), "outcome": .word(outcome), "items": .word(.init(size: items)), "is_edited": .word(.init(isEdited)), "origin": word(origin)])
    }

    // MARK: Ask

    public static func questionAsked(model: UsageWord, place: UsageWord, attachments: Int, isFollowUp: Bool, isExample: Bool, usesWeb: Bool) -> Self {
        .init("question_asked", [
            "model": .word(model), "place": .word(place), "attachments": .number(attachments), "is_follow_up": .word(.init(isFollowUp)),
            "is_example": .word(.init(isExample)), "uses_web": .word(.init(usesWeb))])
    }
    public static func answerFinished(_ result: UsageWord, model: UsageWord, seconds: Int, sources: Int, changes: Int) -> Self {
        .init("answer_finished", ["result": .word(result), "model": .word(model), "seconds": .number(seconds), "sources": .number(sources), "changes": .number(changes)])
    }
    public static func answerRated(isGood: Bool, reason: UsageWord? = nil, model: UsageWord) -> Self {
        .init("answer_rated", ["is_good": .word(.init(isGood)), "reason": reason.map(Value.word), "model": .word(model)])
    }
    public static func itemOpened(_ source: UsageWord) -> Self { .init("item_opened", ["source": .word(source)]) }

    // MARK: Own Things and models

    public static func ownThingSaved(isNew: Bool, features: Int, trigger: UsageWord, place: UsageWord) -> Self {
        .init("own_thing_saved", ["is_new": .word(.init(isNew)), "features": .number(features), "trigger": .word(trigger), "place": .word(place)])
    }
    public static func ownThingRun(byHand: Bool, isFine: Bool, results: Int, seconds: Int) -> Self {
        .init("own_thing_run", ["by_hand": .word(.init(byHand)), "is_fine": .word(.init(isFine)), "results": .word(.init(size: results)), "seconds": .number(seconds)])
    }
    public static func model(_ model: UsageWord, _ step: UsageWord) -> Self { .init("model_changed", ["model": .word(model), "step": .word(step)]) }

    // MARK: Reading, and what goes wrong

    public static func reading(_ reason: UsageWord, seconds: Int, didChange: Bool, failures: Int, isPaused: Bool) -> Self {
        .init("reading_finished", [
            "reason": .word(reason), "seconds": .number(seconds), "did_change": .word(.init(didChange)), "failures": .number(failures), "is_paused": .word(.init(isPaused))])
    }
    public static func notesReceived(new: Int, total: Int) -> Self { .init("notes_received", ["new": .word(.init(size: new)), "total": .word(.init(size: total))]) }
    public static func problem(_ place: UsageWord, _ error: UsageWord) -> Self { .init("problem", ["place": .word(place), "error": .word(error)]) }
    public static func notification(_ step: UsageWord) -> Self { .init("notification", ["step": .word(step)]) }

    // MARK: Hearing from people

    public static func feedback(_ kind: UsageWord, _ step: UsageWord, topic: UsageWord? = nil, isAboutAnswer: Bool = false) -> Self {
        .init("feedback", ["kind": .word(kind), "step": .word(step), "topic": topic.map(Value.word), "about_answer": .word(.init(isAboutAnswer))])
    }
    public static func ratingAsked(moments: Int) -> Self { .init("review_prompt_requested", ["moments": .number(moments)]) }
}

/// What is true about this installation for a while. Every event can be compared by these.
public struct UsageProfile: Equatable, Sendable {
    public private(set) var properties: [String: UsageWord] = [:]

    public init(settings: AppSettings, things: ThingRegistry, hasModel: Bool, hasGoogle: Bool, hasChatGPT: Bool, memory: UInt64) {
        for thing in things.contracts { properties["on_\(UsageWord(thing.id).text)"] = UsageWord(settings.enabledThings.contains(thing.id)) }
        properties["has_model"] = UsageWord(hasModel)
        properties["has_google"] = UsageWord(hasGoogle)
        properties["has_chatgpt"] = UsageWord(hasChatGPT)
        properties["has_server"] = UsageWord(settings.providers.contains { $0.isEnabled && $0.kind != .chatGPT })
        properties["changes"] = UsageWord(settings.autonomy)
        properties["notifies"] = UsageWord(settings.notifies)
        properties["in_background"] = UsageWord(settings.analyzesInBackground)
        properties["checks_mail"] = UsageWord(settings.watchedSources.contains(.gmail))
        // Decides which models an iPhone can run.
        properties["memory"] = switch memory / 1_000_000_000 {
        case ..<7: "6gb"
        case ..<10: "8gb"
        default: "12gb"
        }
    }
}
