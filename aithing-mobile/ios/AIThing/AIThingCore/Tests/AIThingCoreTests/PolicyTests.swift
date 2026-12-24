import Foundation
import Testing
@testable import AIThingCore

// Synthetic tools. The app registers none yet.
private let search = ToolDefinition(
    id: ToolID(rawValue: "test.search"), thing: .photos, source: .photos, effect: .read,
    parameters: ["query": .init(.string), "limit": .init(.integer, required: false)])
private let createAlbum = ToolDefinition(
    id: ToolID(rawValue: "test.createAlbum"), thing: .photos, source: .photos, effect: .modify,
    parameters: ["name": .init(.string), "assets": .init(.strings)])
private let searchMail = ToolDefinition(
    id: ToolID(rawValue: "test.searchMail"), thing: .mail, source: .gmail, effect: .read,
    parameters: [:])

private let registry = CapabilityRegistry([search, createAlbum, searchMail])
private let scope = AccessScope(enabledThings: [.photos], authorizations: [.photos: .granted])
private let validSearch = ToolCall(tool: search.id, arguments: ["query": .string("mountains")])

@Suite struct PlanValidationTests {
    @Test func acceptsValidReadPlan() throws {
        try registry.validateReadPlan([validSearch], in: scope)
    }

    @Test func limitedAccessStillAllowsReading() throws {
        let limited = AccessScope(enabledThings: [.photos], authorizations: [.photos: .limited])
        try registry.validateReadPlan([validSearch], in: limited)
    }

    @Test(arguments: [
        (ToolCall(tool: ToolID(rawValue: "shell.run"), arguments: [:]),
         PlanViolation.unknownTool(ToolID(rawValue: "shell.run"))),
        (ToolCall(tool: search.id, arguments: [:]),
         .missingArgument(search.id, "query")),
        (ToolCall(tool: search.id, arguments: ["query": .integer(1)]),
         .wrongArgumentType(search.id, "query")),
        (ToolCall(tool: search.id, arguments: ["query": .string("a"), "path": .string("/")]),
         .unexpectedArgument(search.id, "path")),
    ])
    func rejectsInvalidCalls(call: ToolCall, violation: PlanViolation) {
        #expect(throws: violation) { try registry.validateReadPlan([call], in: scope) }
    }

    @Test func rejectsEmptyAndOversizedPlans() {
        #expect(throws: PlanViolation.empty) { try registry.validateReadPlan([], in: scope) }
        #expect(throws: PlanViolation.tooManySteps(limit: 2)) {
            try registry.validateReadPlan(
                Array(repeating: validSearch, count: 3), in: scope, maxSteps: 2)
        }
    }

    @Test func oneBadStepRejectsTheWholePlan() {
        let change = ToolCall(
            tool: createAlbum.id, arguments: ["name": .string("Trip"), "assets": .strings(["1"])])
        #expect(throws: PlanViolation.modifiesData(createAlbum.id)) {
            try registry.validateReadPlan([validSearch, change], in: scope)
        }
    }

    @Test func rejectsDisabledThing() {
        let off = AccessScope(enabledThings: [], authorizations: [.photos: .granted])
        #expect(throws: PlanViolation.thingDisabled(.photos)) {
            try registry.validateReadPlan([validSearch], in: off)
        }
    }

    @Test(arguments: [
        SourceAuthorization.notRequested, .denied, .restricted, .insufficient, .unavailable,
    ])
    func rejectsUnreadableSource(state: SourceAuthorization) {
        let blocked = AccessScope(enabledThings: [.photos], authorizations: [.photos: state])
        #expect(throws: PlanViolation.sourceNotAuthorized(.photos)) {
            try registry.validateReadPlan([validSearch], in: blocked)
        }
    }

    @Test func gatedSourceIsRefusedEvenIfMarkedGranted() {
        let forced = AccessScope(enabledThings: [.mail], authorizations: [.gmail: .granted])
        #expect(throws: PlanViolation.sourceNotAuthorized(.gmail)) {
            try registry.validateReadPlan(
                [ToolCall(tool: searchMail.id, arguments: [:])], in: forced)
        }
    }
}

@Suite struct ApprovalTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)
    private let id = UUID()

    private func proposal(
        assets: [String] = ["a", "b"], revision: String = "1"
    ) -> ActionProposal {
        ActionProposal(
            id: id,
            call: ToolCall(
                tool: createAlbum.id,
                arguments: ["name": .string("Trip"), "assets": .strings(assets)]),
            targets: assets, effect: "Create the album Trip", sourceRevision: revision)
    }

    private func consume(
        _ ledger: inout ApprovalLedger, _ proposal: ActionProposal,
        autonomy: Autonomy = .approveAndAct, scope: AccessScope = scope, after: TimeInterval = 1
    ) throws(ActionRefusal) {
        try ledger.consume(
            proposal, autonomy: autonomy, registry: registry, scope: scope,
            at: now.addingTimeInterval(after))
    }

    @Test func approvalWorksExactlyOnce() throws {
        var ledger = ApprovalLedger()
        ledger.approve(proposal(), at: now)
        try consume(&ledger, proposal())
        #expect(throws: ActionRefusal.notApproved) { try consume(&ledger, proposal()) }
    }

    @Test func nothingRunsWithoutApproval() {
        var ledger = ApprovalLedger()
        #expect(throws: ActionRefusal.notApproved) { try consume(&ledger, proposal()) }
    }

    @Test func changedTargetsNeedNewApproval() {
        var ledger = ApprovalLedger()
        ledger.approve(proposal(), at: now)
        #expect(throws: ActionRefusal.changedSinceApproval) {
            try consume(&ledger, proposal(assets: ["a", "b", "c"]))
        }
    }

    @Test func changedSourceNeedsNewApproval() {
        var ledger = ApprovalLedger()
        ledger.approve(proposal(), at: now)
        #expect(throws: ActionRefusal.changedSinceApproval) {
            try consume(&ledger, proposal(revision: "2"))
        }
    }

    @Test func approvalExpires() {
        var ledger = ApprovalLedger(lifetime: 60)
        ledger.approve(proposal(), at: now)
        #expect(throws: ActionRefusal.expired) {
            try consume(&ledger, proposal(), after: 60)
        }
    }

    @Test(arguments: [Autonomy.observe, .suggest])
    func lowerAutonomyNeverActs(autonomy: Autonomy) {
        var ledger = ApprovalLedger()
        ledger.approve(proposal(), at: now)
        #expect(throws: ActionRefusal.autonomyForbidsActions) {
            try consume(&ledger, proposal(), autonomy: autonomy)
        }
    }

    @Test func accessRevokedAfterApprovalBlocksTheAction() {
        var ledger = ApprovalLedger()
        ledger.approve(proposal(), at: now)
        let revoked = AccessScope(enabledThings: [.photos], authorizations: [.photos: .denied])
        #expect(throws: ActionRefusal.invalid(.sourceNotAuthorized(.photos))) {
            try consume(&ledger, proposal(), scope: revoked)
        }
    }

    @Test func revokeAllClearsPendingApprovals() {
        var ledger = ApprovalLedger()
        ledger.approve(proposal(), at: now)
        ledger.revokeAll()
        #expect(throws: ActionRefusal.notApproved) { try consume(&ledger, proposal()) }
    }
}

@Suite struct DisclosureTests {
    private let cloud = ModelDestination(providerID: "cloud", environment: .cloud)
    private let server = ModelDestination(providerID: "home", environment: .selfHosted)
    private let local = ModelDestination(providerID: "device", environment: .onDevice)

    private func item(
        _ content: ContextItem.Content, from sources: Set<SourceKind> = [], text: String = "x"
    ) -> ContextItem {
        ContextItem(content: content, derivedFrom: sources, text: text)
    }

    @Test func typedMessageNeedsNoReview() {
        #expect(DisclosurePolicy.evaluate([item(.userMessage)], to: cloud) == .allowed)
    }

    @Test func personalContextNeedsConsentForSelfHostedToo() {
        let excerpt = item(.excerpt, from: [.files])
        #expect(DisclosurePolicy.evaluate([excerpt], to: cloud) == .needsConsent([excerpt]))
        #expect(DisclosurePolicy.evaluate([excerpt], to: server) == .needsConsent([excerpt]))
        #expect(DisclosurePolicy.evaluate([excerpt], to: local) == .allowed)
    }

    @Test func consentCoversOnlyTheseItemsAndThisDestination() {
        let shown = item(.excerpt, from: [.files])
        let added = item(.excerpt, from: [.photos])
        let consent = DisclosureConsent(items: [shown], destination: cloud)
        #expect(DisclosurePolicy.evaluate([shown], to: cloud, consent: consent) == .allowed)
        #expect(
            DisclosurePolicy.evaluate([shown, added], to: cloud, consent: consent)
                == .needsConsent([added]))
        #expect(
            DisclosurePolicy.evaluate([shown], to: server, consent: consent)
                == .needsConsent([shown]))
    }

    @Test func editingTextAfterConsentNeedsNewConsent() {
        let id = UUID()
        let shown = ContextItem(id: id, content: .summary, derivedFrom: [.files], text: "short")
        let edited = ContextItem(id: id, content: .summary, derivedFrom: [.files], text: "longer")
        let consent = DisclosureConsent(items: [shown], destination: cloud)
        #expect(
            DisclosurePolicy.evaluate([edited], to: cloud, consent: consent)
                == .needsConsent([edited]))
    }

    @Test(arguments: [
        ContextItem.Content.embedding, .fullMemory, .fullLibrary, .credential,
    ])
    func consentCannotReleaseProhibitedContent(content: ContextItem.Content) {
        let blocked = item(content)
        let consent = DisclosureConsent(items: [blocked], destination: cloud)
        #expect(
            DisclosurePolicy.evaluate([blocked], to: cloud, consent: consent)
                == .prohibited([blocked]))
    }

    @Test func summaryOfEmailIsStillGoogleContent() {
        let summary = item(.summary, from: [.files, .gmail])
        let consent = DisclosureConsent(items: [summary], destination: cloud)
        #expect(
            DisclosurePolicy.evaluate([summary], to: cloud, consent: consent)
                == .prohibited([summary]))
    }

    @Test func credentialsStayOutOfLocalPromptsToo() {
        let secret = item(.credential)
        #expect(DisclosurePolicy.evaluate([secret], to: local) == .prohibited([secret]))
    }
}
