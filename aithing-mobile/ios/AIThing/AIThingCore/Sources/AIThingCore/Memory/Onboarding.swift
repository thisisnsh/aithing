/// The steps of the first launch, in order. The current one is saved, so closing the app
/// continues there.
public enum OnboardingStep: String, CaseIterable, Codable, Sendable {
    case welcome, things, models

    public var next: OnboardingStep? { neighbor(1) }
    public var previous: OnboardingStep? { neighbor(-1) }

    private func neighbor(_ offset: Int) -> OnboardingStep? {
        let index = Self.allCases.firstIndex(of: self)! + offset
        return Self.allCases.indices.contains(index) ? Self.allCases[index] : nil
    }
}

extension AppSettings {
    /// Moves on, and is done after the last step.
    public mutating func advanceOnboarding() {
        if let next = onboardingStep.next { onboardingStep = next } else { hasCompletedOnboarding = true }
    }

    public mutating func returnToPreviousOnboardingStep() {
        onboardingStep = onboardingStep.previous ?? onboardingStep
    }

    /// Turns on a Thing for each connected source that no Thing in use covers, so that
    /// connecting Google Calendar next to Gmail isn't without effect.
    public mutating func enableThings(for sources: Set<SourceKind>, things: ThingRegistry) {
        for source in SourceKind.allCases where sources.contains(source) {
            let users = things.contracts.filter { $0.sources.contains(source) }
            if !users.contains(where: { enabledThings.contains($0.id) }), let first = users.first {
                enabledThings.insert(first.id)
            }
        }
    }
    /// Whoever had the former Google Thing on keeps every service they connected, under the
    /// Things that use them now. What those Things read on the iPhone stays off until the user
    /// allows it, if it was off before.
    public mutating func moveGoogleServices(connected: Set<SourceKind>, things: ThingRegistry) {
        guard enabledThings.contains(.formerGoogle), !connected.isEmpty else { return }
        enabledThings.remove(.formerGoogle)
        let before = Set(things.contracts.filter { enabledThings.contains($0.id) }.flatMap(\.sources))
        for thing in things.contracts where !enabledThings.contains(thing.id) && !connected.isDisjoint(with: thing.sources) {
            enabledThings.insert(thing.id)
            pausedSources.formUnion(thing.sources.filter { !$0.isLive && !before.contains($0) })
        }
    }
}
