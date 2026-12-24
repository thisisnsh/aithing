import AIThingCore
import SwiftUI

/// Looks through Gmail when the user presses a button, and keeps what it finds until the app
/// closes. If the user turned it on, it also looks on its own and shows what it noted.
@MainActor @Observable
final class MailInterface: ThingInterface {
    private let mail = MailThing()
    var module: any ThingModule { mail }

    /// Nil before the first look.
    private(set) var findings: [MailFinding]?
    private(set) var progress: (done: Int, total: Int)?
    private(set) var problem: String?
    /// Accounts that couldn't be read, if others could.
    private(set) var missing: [String] = []
    private var task: Task<Void, any Error>?

    func offers(_ data: ThingData) -> [Offer] {
        guard data.canRead(.gmail) else { return [] }
        // Nobody has to be asked to check what is checked anyway.
        return data.isWatched(.gmail) && findings?.isEmpty != false ? [] : [mail.offer(findings)]
    }

    /// The page shows what was found itself.
    func listed(_ offers: [Offer]) -> [Offer] { [] }

    func summary(_ data: ThingData) -> String? {
        guard data.canRead(.gmail) else { return nil }
        guard let count = findings?.count else { return "Finds bookings, deadlines and replies in Gmail" }
        return count == 0 ? "Nothing needs you right now" : count == 1 ? "1 thing from the last 30 days in Gmail" : "\(count) things from the last 30 days in Gmail"
    }

    /// New mail, a little at a time.
    func watch(_ data: ThingData) async -> Bool {
        guard data.isWatched(.gmail), task == nil else { return false }
        return await readNew(data, limit: 8)
    }

    private func readNew(_ data: ThingData, limit: Int) async -> Bool {
        do {
            let update = try await data.engine.watchMail(scope: data.scope, model: data.backgroundModel(.chat), limit: limit)
            note(update.failures, data)
            problem = nil
            await showNoted(data)
            return update.read > 0
        } catch is CancellationError { return false } catch {
            problem = error.localizedDescription
            return false
        }
    }

    private func note(_ failures: [LiveFailure], _ data: ThingData) {
        for account in data.accounts(.gmail).map(\.account) { data.note(failures.first { $0.account == account }?.reason, .gmail, account: account) }
        missing = failures.map(\.account)
    }

    private func showNoted(_ data: ThingData) async {
        let events = await data.items(SearchFilter(sources: [.nativeCalendar], after: .now))
        findings = MailThing.findings(await data.clues(), events: events, putAway: await data.putAwayClues())
    }

    func refresh(_ data: ThingData) async { if data.isWatched(.gmail) { await showNoted(data) } }

    func setWatched(_ isOn: Bool, _ data: ThingData) async {
        await data.setWatched(.gmail, isOn)
        // What was noted is deleted by now.
        if !isOn { findings = nil }
    }

    /// The user is done with it.
    func putAway(_ finding: MailFinding, _ data: ThingData) async {
        Usage.tap("put_away_mail", on: "mail")
        settle(finding)
        if data.isWatched(.gmail) { await data.putAway(Clue.mail(finding.id)) }
    }

    func check(_ data: ThingData) async {
        guard task == nil else { return }
        progress = (0, 0)
        problem = nil
        let isWatched = data.isWatched(.gmail)
        let task = Task {
            if isWatched {
                _ = await readNew(data, limit: 40)
                return
            }
            let found = try await data.engine.checkMail(scope: data.scope, model: data.model(.chat)) { done, total in
                await MainActor.run { self.progress = (done, total) }
            }
            note(found.failures, data)
            let findings = found.findings.filter { data.isConnected($0.resource.reference) }
            data.remember(findings.map(\.resource))
            self.findings = findings
        }
        self.task = task
        defer {
            self.task = nil
            progress = nil
        }
        do { try await task.value } catch is CancellationError {} catch { problem = error.localizedDescription }
    }

    func stop() { task?.cancel() }

    /// Added to the calendar, so it isn't offered again.
    func settle(_ finding: MailFinding) { findings?.removeAll { $0.id == finding.id } }

    /// The latest emails with someone, from every account. Nothing of it is kept.
    func find(_ feature: FeatureID, _ request: FeatureRequest, _ data: ThingData) async throws -> [Resource] {
        guard feature == .findMail else { return [] }
        let reads = data.accounts(.gmail).compactMap { account in
            (account.source as? any MailSource).map { mail in
                (account.account, Task { try await mail.conversations(with: request.addresses.sorted(), limit: request.limit) })
            }
        }
        var found: [Resource] = [], failure: (any Error)?
        for (account, read) in reads {
            do {
                found += try await read.value.filter { data.isConnected($0.reference) }
                data.note(nil, .gmail, account: account)
            } catch {
                data.note(error.localizedDescription, .gmail, account: account)
                failure = error
            }
        }
        if found.isEmpty, let failure { throw failure }
        return Array(found.sorted { ($0.created ?? .distantPast) > ($1.created ?? .distantPast) }.prefix(request.limit))
    }

    let examples = ["Did I get a booking confirmation?", "What do I need to answer?"]

    func leftForeground() { stop() }

    func accessEnded(_ sources: Set<SourceKind>, account: String) {
        guard sources.contains(.gmail) else { return }
        stop()
        findings?.removeAll { $0.id.account == account }
        missing.removeAll { $0 == account }
        if findings?.isEmpty == true { findings = nil }
    }

    func forget() {
        stop()
        findings = nil
        problem = nil
        missing = []
    }

    func element(_ context: ElementContext) -> AnyView? {
        switch context.place {
        case .source: context.resources.first.map { mail in
            // "Name (address)", of which the name is enough here.
            SmallCard(
                title: mail.details["from"]?.components(separatedBy: " (").first ?? mail.title,
                lines: [mail.created?.formatted(date: .abbreviated, time: .omitted), mail.details["attachments"]].compactMap(\.self)).erased
        }
        case .page where context.data.canRead(.gmail): MailPage(mail: self, data: context.data).erased
        case .action where context.data.canRead(.gmail):
            Button(findings == nil ? "Check Mail" : "Check Again") {
                Usage.tap("check_mail", on: "home")
                Task { await self.check(context.data) }
            }
                .buttonStyle(.main).disabled(progress != nil).erased
        default: nil
        }
    }
}
