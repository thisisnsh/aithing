# Adding a Thing

A **Thing** is a job the app does for you, such as Mail or People. It has two halves:

- **Logic**, in `AIThingCore/Sources/AIThingCore/Things/<Name>/`: a `ThingModule`
- **Design**, in `AIThing/Things/<Name>/`: a `ThingInterface`

One line in `AIThing/Things/Things.swift` adds it to the app. It then shows up in the menu, onboarding, Home, Settings, notifications, Ask and the feature picker for custom Things, without changes to any of them.

## Example: Warranties

This Thing finds documents that mention a warranty. It is complete, and was compiled, tested and run as shown.

### 1. The logic

`AIThingCore/Sources/AIThingCore/Things/Warranties/WarrantiesThing.swift`

```swift
/// Finds warranties among the user's documents, so they can be found again when something breaks.
public struct WarrantiesThing: ThingModule {
    static let found = SuggestionKind(rawValue: "warranty")

    public init() {}

    public let contract = ThingContract(
        id: ThingID(rawValue: "builtin.warranties"), name: "Warranties", symbol: "checkmark.shield",
        purpose: "Finds the warranties among your documents.", summary: "In the folders you choose", sources: [.files])

    public let features = [
        ThingFeature(
            id: FeatureID(rawValue: "warranties.found"), name: "Warranties", symbol: "checkmark.shield", sources: [.files],
            work: .suggestions([found]), subject: "warranties", phrases: #"\bwarrant(y|ies)\b"#)
    ]

    public func suggestions(from context: SuggestionContext) async throws -> [Suggestion] {
        var all: [Suggestion] = []
        for file in try await context.resources(.files) {
            let text = try await context.text(of: file, limit: 2_000)
            guard text.localizedCaseInsensitiveContains("warranty") else { continue }
            all.append(Suggestion(
                key: "warranty|\(file.reference.identifier)", kind: Self.found, title: file.title,
                reason: "It mentions a warranty.", confidence: .likely, evidence: [file.reference]))
        }
        return all
    }

    /// One line for all of them. Without this, each would get its own.
    public func offers(from suggestions: [Suggestion], in context: OfferContext) -> [Offer] {
        guard !suggestions.isEmpty else { return [] }
        return [Offer(
            id: "warranties.found", thing: id, feature: features[0].id,
            title: suggestions.count == 1 ? "1 warranty" : "\(suggestions.count) warranties", detail: "Warranties, in your documents",
            reason: "These documents mention a warranty.", items: suggestions.flatMap(\.evidence), suggestions: suggestions)]
    }
}
```

- **`SuggestionContext`** holds only what the user allowed. If Files is off or its access is gone, `resources(.files)` is empty.
- **The key** of a suggestion says what it is about. The same key is never offered again after the user turned it down.
- **IDs are saved** in people's databases: Things, features, suggestion kinds, tools and changes. Never rename one.
- **`phrases`** lets a description such as "find my warranties every week" pick this feature for a custom Thing.

### 2. The design

`AIThing/Things/Warranties/WarrantiesInterface.swift`

```swift
import AIThingCore
import SwiftUI

struct WarrantiesInterface: ThingInterface {
    let module: any ThingModule = WarrantiesThing()
    let examples = ["Is my laptop still under warranty?"]

    func element(_ context: ElementContext) -> AnyView? {
        switch context.place {
        case .lead: WarrantyCard(count: context.offer?.items.count ?? 0).erased
        default: nil
        }
    }
}

private struct WarrantyCard: View {
    let count: Int

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.shield").font(.largeTitle)
            Text("\(count)").font(.title2.bold())
        }
        .foregroundStyle(.ink)
        .frame(maxWidth: .infinity, minHeight: 180)
        .background(.group, in: .rect(cornerRadius: 24))
        .accessibilityHidden(true)
    }
}

#Preview("Card") { WarrantyCard(count: 3).padding().previewed() }
#Preview("Card, dark") { WarrantyCard(count: 3).padding().previewed().preferredColorScheme(.dark) }
```

Everything here is optional. Without `element`, the app shows its plain version. These places can be designed:

| Place | Where |
| --- | --- |
| `lead` | The large picture above the first suggestion |
| `row` | The small picture of any other suggestion |
| `home` | A section on Home |
| `page`, `action` | The middle of the Thing's page, and its main button |
| `detail` | A page for one suggestion |
| `review` | What is above the button that approves a change |
| `source` | The card of an item below an answer |
| `result` | What a feature found for a custom Thing |
| `borrowed` | Part of another Thing's page |

Use the pieces in `AIThing/Design`, and only the theme's colors, such as `.ink`, `.group` and `.themeTint`. Add a preview in light and dark for every element.

### 3. The line in the list

`AIThing/Things/Things.swift`

```swift
static let interfaces: [any ThingInterface] = [
    PhotosInterface(), FilesInterface(), CalendarInterface(), MailInterface(), PeopleInterface(), WarrantiesInterface(),
]
```

The order is the order everywhere in the app.

### 4. A test

`AIThingCore/Tests/AIThingCoreTests/WarrantiesTests.swift`

```swift
import Testing
@testable import AIThingCore

@Suite struct WarrantiesTests {
    @Test func findsDocumentsThatMentionOne() async throws {
        let library = try Library(url: nil), thing = WarrantiesThing()
        try await library.index(item("fridge.pdf", .files), chunks: [IndexedChunk(text: "Two-year warranty")], space: nil)
        try await library.index(item("recipe.pdf", .files), chunks: [IndexedChunk(text: "Two eggs")], space: nil)
        let scope = AccessScope(things: ThingRegistry([thing]), enabledThings: [thing.id], authorizations: [.files: .granted])

        let found = try await thing.suggestions(from: SuggestionContext(library: library, scope: scope))
        #expect(found.map(\.title) == ["fridge.pdf"])
        #expect(thing.offers(from: found, in: OfferContext()).map(\.title) == ["1 warranty"])
    }
}
```

Also add the module to `appThings` in `TestThings.swift` (there is one in each package) and its suggestion kind to the list in `ModuleTests.idsAreUniqueAndSaved`. That list is there so a saved value can't change by accident.

## Changing something

A Thing never changes anything itself. It fills in an `ActionDraft`, and the app shows it, asks, checks the item again, makes the change and offers Undo.

1. Declare a `ToolDefinition` in the module's `tools`, with `effect: .modify`. If it takes something away, set `deletes: true`. Custom Things can't use such a tool.
2. Teach the connector of that source to `describe` and `perform` it. Return an `undo` draft if it can be reversed.
3. Put the draft in the suggestion's `action`.
4. To let custom Things suggest it, add a `ThingChange` to `changes`.

A review element may edit the draft it's given. The button isn't part of it.

**Without a source of its own:** leave `sources` in the contract empty and work with `context.clues()`, as Finance does. It then needs no access, and knows what the other Things may read.

## Linking with other Things

A Thing takes part in links by leaving clues. It needs to know nothing about the others:

```swift
public func clues(from context: SuggestionContext) async throws -> [Clue]? {
    var clues: [Clue] = []
    for file in try await context.resources(.files) where file.title.contains("warranty") {
        var clue = Clue(
            id: "warranty|\(file.reference.identifier)", thing: id, kind: ClueKind(rawValue: "warranty"), title: file.title, items: [file.reference])
        clue.add(try await context.details(of: file)) // Dates, numbers and names in its text
        clues.append(clue)
    }
    return clues
}
```

- **Every field is optional.** Fill in what the item really says, and leave the rest. `more` holds what no field fits.
- **The kind is your own.** Nothing in shared code depends on it.
- **Return `nil`** to keep the clues from before, and an empty list if there are none now.
- **`additions(to:in:)`** offers a change for a group, such as a folder for its files.
- **`joinsLinks`** on a feature moves its suggestions from Home to the page of the group.

## Using another Thing

Ask for a feature by its ID, never for the Thing: `data.find(.findMail, request)` or `data.element(.whosComing, for: items)`. If that Thing is off, you get nothing, and your page has to work without it.

## Reading from somewhere new

Most Things use sources that exist. A new one is a decision about privacy, so the compiler asks about it in every place that matters:

1. Add a case to `SourceKind`, and answer each `switch` that stops compiling.
2. **On the iPhone:** write a `Connector` in `AIThing/Connectors`, add it to `AppModel.connectors`, and describe the permission in the project's settings.
3. **In an account:** write a `LiveSource`. It can only be searched, and nothing it returns is indexed.
4. Add a search tool for it, and a feature with `work: .search`.
5. Update the [privacy policy](../aithing-website/src/pages/privacy.mdx).

## Before you finish

- `swift test` in `AIThingCore`
- Build the app
- Look at the Thing on, off, without access, empty and with an error, and at the largest text size
- Add what it does to [REQUIREMENTS.md](REQUIREMENTS.md)
