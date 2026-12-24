import AIThingCore
import SwiftUI

/// Where a Thing can draw something of its own.
enum ThingPlace {
    /// The first suggestion on Home, and the first one on the Thing's page.
    case lead
    /// Any other suggestion.
    case row
    /// A short section on Home, below the suggestions.
    case home
    /// The middle of the Thing's own page.
    case page
    /// A page for one offer, such as getting ready for an event.
    case detail
    /// The body of a review. It edits the draft, and nothing more: the shell draws the button
    /// and does what was approved.
    case review
    /// The card for an item below an answer.
    case source
    /// A block in the result of one of the user's own Things.
    case result
}

/// How a Thing looks. Whatever it leaves out gets the shell's plain version, so a new Thing
/// works before anyone has designed it.
@MainActor
protocol ThingInterface {
    var module: any ThingModule { get }
    /// Lines for Home that don't come from a saved suggestion, such as an invitation to check
    /// the mail.
    var offers: [Offer] { get }
    /// Reminders to plan while the app is closed.
    var reminders: [Notice] { get }
    /// What the Thing has at the top of its page, such as "277 files in 2 folders".
    func summary(_ data: ThingData) -> String?
    /// Called when Home is refreshed. Quick things first: Home shows what is there so far.
    func refresh(_ data: ThingData) async
    /// Some of what was read from an account may not be kept any longer.
    func accessEnded(_ sources: Set<SourceKind>, account: String)
    /// The app is about to lose the screen.
    func leftForeground()
    func element(_ context: ElementContext) -> AnyView?
}

extension ThingInterface {
    var offers: [Offer] { [] }
    var reminders: [Notice] { [] }
    func summary(_ data: ThingData) -> String? { nil }
    func refresh(_ data: ThingData) async {}
    func accessEnded(_ sources: Set<SourceKind>, account: String) {}
    func leftForeground() {}
    func element(_ context: ElementContext) -> AnyView? { nil }
}

/// What an element is about.
@MainActor
struct ElementContext {
    let place: ThingPlace
    let data: ThingData
    /// For a lead, a row, a detail and a review that came from one.
    var offer: Offer?
    /// For a review: what the button would do. A Thing changes it, never carries it out.
    var draft: Binding<ActionDraft>?
    /// For a source card and a result.
    var resources: [Resource] = []
    var feature: ThingFeature?
}

extension View {
    var erased: AnyView { AnyView(self) }
}
