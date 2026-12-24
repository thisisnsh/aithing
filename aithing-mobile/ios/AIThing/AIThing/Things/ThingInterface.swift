import AIThingCore
import SwiftUI

/// Where a Thing can draw something of its own.
enum ThingPlace {
    /// The large picture above the first suggestion on Home and on the Thing's page. The shell
    /// adds the words and the buttons.
    case lead
    /// The small picture at the start of any other suggestion.
    case row
    /// A short section on Home, below the suggestions.
    case home
    /// The middle of the Thing's own page.
    case page
    /// The main button at the bottom of that page, if it needs one.
    case action
    /// A page for one offer, such as getting ready for an event.
    case detail
    /// The body of a review. It edits the draft, and nothing more: the shell draws the button
    /// and does what was approved. Without a draft there is only something to look at.
    case review
    /// The card for an item below an answer.
    case source
    /// What a feature found for one of the user's own Things. Without a design, items become
    /// rows and suggestions look as they do on Home.
    case result
    /// Part of a page of another Thing, which asked for it by feature.
    case borrowed
}

/// How a Thing looks. Whatever it leaves out gets the shell's plain version, so a new Thing
/// works before anyone has designed it.
@MainActor
protocol ThingInterface {
    var module: any ThingModule { get }
    /// Lines for Home that don't come from a saved suggestion, such as an invitation to check
    /// the mail.
    func offers(_ data: ThingData) -> [Offer]
    /// The suggestions that the shell lists on the Thing's page. A Thing that shows some in its
    /// own part of the page leaves those out.
    func listed(_ offers: [Offer]) -> [Offer]
    /// Reminders to plan while the app is closed.
    var reminders: [Notice] { get }
    /// What the Thing has at the top of its page, such as "277 files in 2 folders".
    func summary(_ data: ThingData) -> String?
    /// Called when Home is refreshed. Quick things first: Home shows what is there so far.
    func refresh(_ data: ThingData) async
    /// Reads what is new in an account that the user lets the app watch. Returns whether there
    /// was anything. In the background it has to do without a model.
    func watch(_ data: ThingData) async -> Bool
    /// Some of what was read from an account may not be kept any longer.
    func accessEnded(_ sources: Set<SourceKind>, account: String)
    /// The app is about to lose the screen.
    func leftForeground()
    /// The user erased everything.
    func forget()
    func element(_ context: ElementContext) -> AnyView?
    /// Another page of this Thing, opened with `Route.part`.
    func part(_ name: String, _ data: ThingData) -> AnyView?
    /// Questions to start a chat with, best first.
    var examples: [String] { get }
    /// What can be done with items that came up somewhere, each of which opens a review.
    func actions(for items: [Resource], _ data: ThingData) -> [ItemAction]
    /// Looks something up for another Thing.
    func find(_ feature: FeatureID, _ request: FeatureRequest, _ data: ThingData) async throws -> [Resource]
}

/// A change that starts from an item, such as renaming a file below an answer.
struct ItemAction: Identifiable {
    let label: String
    let symbol: String
    let request: ReviewRequest
    var id: String { label }
}

/// What one Thing can ask another for.
struct FeatureRequest: Sendable {
    /// Everything that has to do with one of these email addresses.
    let addresses: Set<String>
    let limit: Int
}

extension ThingInterface {
    func offers(_ data: ThingData) -> [Offer] { [] }
    func listed(_ offers: [Offer]) -> [Offer] { offers }
    var reminders: [Notice] { [] }
    func summary(_ data: ThingData) -> String? { nil }
    func refresh(_ data: ThingData) async {}
    func watch(_ data: ThingData) async -> Bool { false }
    func accessEnded(_ sources: Set<SourceKind>, account: String) {}
    func leftForeground() {}
    func forget() {}
    func element(_ context: ElementContext) -> AnyView? { nil }
    func part(_ name: String, _ data: ThingData) -> AnyView? { nil }
    func find(_ feature: FeatureID, _ request: FeatureRequest, _ data: ThingData) async throws -> [Resource] { [] }
    var examples: [String] { [] }
    func actions(for items: [Resource], _ data: ThingData) -> [ItemAction] { [] }
}

/// What an element is about.
@MainActor
struct ElementContext {
    let place: ThingPlace
    let data: ThingData
    /// For a lead, a row, a detail and a review that came from one.
    var offer: Offer?
    /// For a review: everything it is about, of which the draft holds what is part of the change.
    var items: [ResourceReference] = []
    /// For a review: what the button would do. A Thing changes it, never carries it out.
    var draft: Binding<ActionDraft>?
    /// For a source card, a result and what another Thing asked for.
    var resources: [Resource] = []
    var feature: ThingFeature?
}

extension View {
    var erased: AnyView { AnyView(self) }
}
