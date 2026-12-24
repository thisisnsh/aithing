import AIThingCore
import SwiftUI

/// Looks through Gmail only when the user presses a button, and keeps what it finds until the
/// app closes.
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

    func offers(_ data: ThingData) -> [Offer] { data.canRead(.gmail) ? [mail.offer(findings)] : [] }

    /// The page shows what was found itself.
    func listed(_ offers: [Offer]) -> [Offer] { [] }

    func summary(_ data: ThingData) -> String? {
        guard data.canRead(.gmail) else { return nil }
        guard let count = findings?.count else { return "Finds bookings, deadlines and replies in Gmail" }
        return count == 0 ? "Nothing needs you right now" : count == 1 ? "1 thing from the last 30 days in Gmail" : "\(count) things from the last 30 days in Gmail"
    }

    func check(_ data: ThingData) async {
        guard task == nil else { return }
        progress = (0, 0)
        problem = nil
        let task = Task {
            let found = try await data.engine.checkMail(scope: data.scope, model: data.model(.chat)) { done, total in
                await MainActor.run { self.progress = (done, total) }
            }
            let accounts = data.accounts(.gmail).map(\.account)
            for account in accounts { data.note(found.failures.first { $0.account == account }?.reason, .gmail, account: account) }
            missing = found.failures.map(\.account)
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
            Button(findings == nil ? "Check Mail" : "Check Again") { Task { await self.check(context.data) } }
                .buttonStyle(.main).disabled(progress != nil).erased
        default: nil
        }
    }
}
