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
    public mutating func enableThings(for sources: Set<SourceKind>) {
        for source in SourceKind.allCases where sources.contains(source) {
            let users = ThingContract.builtIn.filter { $0.sources.contains(source) }
            if !users.contains(where: { enabledThings.contains($0.id) }), let first = users.first {
                enabledThings.insert(first.id)
            }
        }
    }
}
