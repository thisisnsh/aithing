import AIThingCore
import SwiftUI

/// Sums and dates from what other Things noticed. Nothing of it is saved again.
@MainActor @Observable
final class FinanceInterface: ThingInterface {
    let module: any ThingModule = FinanceThing()
    /// Nil until it was worked out for the first time.
    private(set) var ledger: Ledger?

    func summary(_ data: ThingData) -> String? {
        guard let ledger, !ledger.isEmpty else { return nil }
        let due = ledger.due(until: .now.addingTimeInterval(31 * 86_400)), total = Ledger.total(due.map(\.amount))
        return due.isEmpty ? "Nothing to pay in the next month, as far as it knows" : "\(total.isEmpty ? "\(due.count) to pay" : MoneyText.list(total)) in the next month"
    }

    func refresh(_ data: ThingData) async {
        ledger = Ledger(await data.allClues(), putAway: await data.putAwayClues())
    }

    func forget() { ledger = nil }

    /// Everything that is ahead is on the page already, with its button.
    func listed(_ offers: [Offer]) -> [Offer] { [] }

    func element(_ context: ElementContext) -> AnyView? {
        switch context.place {
        case .page: FinancePage(finance: self, data: context.data).erased
        default: nil
        }
    }

    func part(_ name: String, _ data: ThingData) -> AnyView? {
        name == Self.receipts ? ReceiptsPage(months: ledger?.months ?? []).erased : nil
    }

    static let receipts = "receipts"

    let examples = ["What do I have to pay this month?", "What do my subscriptions cost?"]
}

enum MoneyText {
    static func list(_ money: [Clue.Money]) -> String { money.map(\.formatted).formatted(.list(type: .and)) }
}
