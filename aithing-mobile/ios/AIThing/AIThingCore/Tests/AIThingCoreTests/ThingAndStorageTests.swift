import Foundation
import Testing
@testable import AIThingCore

@Suite struct ThingStatusTests {
    private func contract(_ id: ThingID) -> ThingContract {
        appThings.contract(id)!
    }

    private func status(
        _ id: ThingID, enabled: Bool = true, _ states: [SourceKind: SourceAuthorization] = [:]
    ) -> ThingStatus {
        .derive(for: contract(id), isEnabled: enabled, authorizations: states)
    }

    @Test func aSourceThatWasNeverConnectedIsNotMissed() {
        #expect(status(.calendar, [.nativeCalendar: .granted]) == .ready)
        #expect(status(.calendar, [.googleCalendar: .granted]) == .ready)
        #expect(status(.calendar, [.googleCalendar: .granted, .nativeCalendar: .denied]) == .partial)
        #expect(status(.mail) == .needsAccess)
        #expect(status(.mail, [.gmail: .granted]) == .ready)
        let scope = AccessScope(enabledThings: [.calendar, .mail], authorizations: [.nativeCalendar: .granted])
        #expect(scope.unreadableSources == [.gmail])
    }

    @Test func accessDoesNotTurnAThingOn() {
        #expect(status(.photos, enabled: false, [.photos: .granted]) == .off)
    }

    @Test func followsAuthorization() {
        #expect(status(.photos) == .needsAccess)
        #expect(status(.photos, [.photos: .limited]) == .partial)
        #expect(status(.photos, [.photos: .denied]) == .blocked)
        #expect(status(.calendar, [.nativeCalendar: .insufficient]) == .blocked)
    }

    @Test func folderAuthorizationReflectsReachability() {
        #expect(SourceAuthorization.folders(reachable: 0, total: 0) == .notRequested)
        #expect(SourceAuthorization.folders(reachable: 2, total: 2) == .granted)
        #expect(SourceAuthorization.folders(reachable: 1, total: 2) == .limited)
        #expect(SourceAuthorization.folders(reachable: 0, total: 2) == .unavailable)
    }
}

@Suite final class StorageTests {
    private let directory = FileManager.default.temporaryDirectory
        .appending(path: "AIThingCoreTests-\(UUID().uuidString)")
    private var store: ProtectedStore<AppSettings> {
        ProtectedStore(directory: directory, name: "settings")
    }

    deinit { try? FileManager.default.removeItem(at: directory) }

    private func write(_ json: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: store.url)
    }

    @Test func everythingStartsOff() {
        #expect(AppSettings().enabledThings.isEmpty)
        #expect(!AppSettings().hasCompletedOnboarding)
    }

    @Test func theFirstLaunchContinuesWhereItStopped() throws {
        var settings = AppSettings()
        #expect(settings.onboardingStep == .welcome)
        settings.returnToPreviousOnboardingStep()
        settings.advanceOnboarding()
        try store.save(settings)
        settings = try #require(try store.load())
        #expect(settings.onboardingStep == .things && !settings.hasCompletedOnboarding)
        settings.advanceOnboarding()
        settings.returnToPreviousOnboardingStep()
        #expect(settings.onboardingStep == .things)
        settings.advanceOnboarding()
        settings.advanceOnboarding()
        #expect(settings.hasCompletedOnboarding)
    }

    @Test func peopleWhoFinishedDoNotSeeTheFirstLaunchAgain() throws {
        // As saved before there were steps.
        try write(#"{"hasCompletedOnboarding": true}"#)
        #expect(try store.load()?.hasCompletedOnboarding == true)
    }

    @Test func connectingTurnsOnAThingThatUsesIt() {
        var settings = AppSettings()
        settings.enabledThings = [.mail]
        settings.enableThings(for: [.gmail, .googleCalendar], things: appThings)
        #expect(settings.enabledThings == [.mail, .calendar])
        settings.enableThings(for: [.googleDrive, .gmail], things: appThings)
        #expect(settings.enabledThings == [.mail, .calendar, .files])
    }

    @Test func roundTripsAndErases() throws {
        #expect(try store.load() == nil)
        var settings = AppSettings()
        settings.enabledThings = [.photos]
        settings.hasCompletedOnboarding = true
        try store.save(settings)
        #expect(try store.load() == settings)
        try store.erase()
        #expect(try store.load() == nil)
        try store.erase()
    }

    @Test func savedFilesStayOutOfBackups() throws {
        try store.save(AppSettings())
        try store.save(AppSettings())
        let values = try store.url.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
    }

    @Test func damagedFieldFallsBackToOff() throws {
        try write(#"{"hasCompletedOnboarding": true, "enabledThings": "all", "autonomy": "yolo", "usesPersonalization": 7}"#)
        let settings = try #require(try store.load())
        #expect(settings.hasCompletedOnboarding)
        #expect(settings.enabledThings.isEmpty)
        #expect(settings.autonomy == .observe)
        #expect(!settings.usesPersonalization)
        #expect(settings.analyzesInBackground)
    }

    @Test func damagedFileReadsAsNothingSaved() throws {
        try write("not json")
        #expect(try store.load() == nil)
    }

    @Test func unreadableFileThrowsInsteadOfLookingEmpty() throws {
        try store.save(AppSettings())
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: store.url.path)
        #expect(throws: (any Error).self) { try store.load() }
    }
}
