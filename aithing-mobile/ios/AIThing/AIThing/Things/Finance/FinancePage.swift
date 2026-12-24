import AIThingCore
import SwiftUI

struct FinancePage: View {
    @Environment(Router.self) private var router
    let finance: FinanceInterface
    let data: ThingData

    var body: some View {
        if let ledger = finance.ledger {
            FinanceSections(
                ledger: ledger, reminders: Dictionary(data.offers.flatMap { offer in offer.items.map { ($0, offer) } }, uniquingKeysWith: { first, _ in first }),
                open: open, remind: { router.open($0) }, putAway: putAway, showReceipts: { router.push(.part(.finance, FinanceInterface.receipts)) })
        } else { LoadingRow("Adding up") }
    }

    private func open(_ items: [ResourceReference]) {
        Task {
            if let item = await data.resources(items).first { router.item = item } else { router.toast = Toast(text: "It isn’t available right now", symbol: "exclamationmark.triangle") }
        }
    }

    private func putAway(_ payment: Ledger.Payment) {
        Usage.tap("put_away_payment", on: "finance")
        Task {
            for clue in payment.clues { await data.putAway(clue) }
            await data.changed()
            router.toast = Toast(text: "\(payment.name) is put away") {
                for clue in payment.clues { await data.bringBack(clue) }
                await data.changed()
            }
        }
    }
}

struct FinanceSections: View {
    let ledger: Ledger
    var reminders: [ResourceReference: Offer] = [:]
    var open: ([ResourceReference]) -> Void = { _ in }
    var remind: (Offer) -> Void = { _ in }
    var putAway: (Ledger.Payment) -> Void = { _ in }
    var showReceipts: () -> Void = {}

    var body: some View {
        if ledger.isEmpty {
            EmptyNote(
                symbol: "creditcard", title: "No bills or receipts yet",
                detail: "It looks at what Files, Photos and Mail found. Add the folder with your bills, take screenshots of receipts, or let Mail check on its own.")
        } else {
            if !ledger.ahead.isEmpty {
                GroupTitle("Coming up")
                CardGroup { ForEach(ledger.ahead.prefix(12)) { ahead($0) } }
            }
            if !ledger.subscriptions.isEmpty {
                GroupTitle("Subscriptions")
                CardGroup {
                    ForEach(ledger.subscriptions) { subscription in
                        Button { open(subscription.items) } label: { MoneyRow(title: subscription.name, detail: detail(subscription), amounts: [subscription.amount]) }.buttonStyle(.row)
                    }
                }
                if !ledger.perMonth.isEmpty { Note("About \(MoneyText.list(ledger.perMonth)) a month together.") }
            }
            if let month = ledger.months.first {
                GroupTitle("Receipts")
                CardGroup {
                    MoneyRow(title: month.start.formatted(.dateTime.month(.wide)), detail: month.receipts.count == 1 ? "1 receipt" : "\(month.receipts.count) receipts", amounts: month.total)
                    Button { Usage.tap("all_receipts", on: "finance"); showReceipts() } label: { LinkRow(title: "All receipts", value: ledger.receipts.count.formatted()) }.buttonStyle(.row)
                }
            }
            Note("Added up on this iPhone from what Files, Photos and Mail found in the last 90 days. Something can be missing or wrong, so check before you pay. AI Thing can’t see your bank account.")
        }
    }

    private func ahead(_ payment: Ledger.Payment) -> some View {
        let reminder = payment.items.lazy.compactMap { reminders[$0] }.first { $0.draft != nil }
        return HStack(spacing: 4) {
            Button { open(payment.items) } label: { MoneyRow(title: payment.name, detail: detail(payment), amounts: [payment.amount]) }.buttonStyle(.row)
            Menu("Options for \(payment.name)", systemImage: "ellipsis") {
                if let reminder { Button("Add a Reminder", systemImage: "calendar.badge.plus") { remind(reminder) } }
                Button("Open", systemImage: "arrow.forward") { open(payment.items) }
                Button(payment.kind == .bill ? "Paid" : "Done", systemImage: "checkmark") { putAway(payment) }
            }
            .labelStyle(.iconOnly).frame(width: 44, height: 44).contentShape(.rect)
        }
    }

    private func detail(_ payment: Ledger.Payment) -> String {
        let day = payment.date.formatted(.dateTime.month(.wide).day())
        return switch payment.kind {
        case .bill: "Due \(day)"
        case .renewal: "Renews \(day)"
        case .sendBack: "Return by \(day)"
        case .receipt: day
        }
    }

    private func detail(_ subscription: Ledger.Subscription) -> String {
        [
            subscription.interval.map { $0 == .month ? "Every month" : "Every year" },
            subscription.next.map { "next \($0.formatted(.dateTime.month(.wide).day()))" },
            subscription.before.map { "was \($0.formatted)" },
        ].compactMap(\.self).joined(separator: ", ").capitalizedFirst
    }
}

/// A name with an amount at the end, or below it at large text sizes.
private struct MoneyRow: View {
    let title: String
    let detail: String
    let amounts: [Clue.Money?]

    var body: some View {
        ItemRow(title: title, detail: detail) {
            Text(MoneyText.list(amounts.compactMap(\.self))).font(.body.monospacedDigit().weight(.semibold)).foregroundStyle(.ink).multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

struct ReceiptsPage: View {
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    let months: [Ledger.Month]

    var body: some View {
        Page(title: "Receipts", detail: "From the last 90 days, as far as AI Thing could read them") {
            if months.isEmpty { EmptyNote(symbol: "doc.text", title: "No receipts yet", detail: "Receipts in your folders, screenshots and mail show up here.") }
            ForEach(months) { month in
                HStack(alignment: .firstTextBaseline) {
                    GroupTitle("\(month.start.formatted(.dateTime.month(.wide).year()))")
                    Spacer()
                    Text(MoneyText.list(month.total)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondaryText)
                }
                CardGroup {
                    ForEach(month.receipts) { receipt in
                        Button {
                            Task { if let item = await services.resources(receipt.items).first { router.item = item } }
                        } label: { MoneyRow(title: receipt.name, detail: receipt.date.formatted(.dateTime.month(.wide).day()), amounts: [receipt.amount]) }
                        .buttonStyle(.row)
                    }
                }
            }
        }
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

#Preview("Finance") { FinancePreview(ledger: PreviewData.ledger) }
#Preview("Finance, dark") { FinancePreview(ledger: PreviewData.ledger).preferredColorScheme(.dark) }
#Preview("Finance, large text") { FinancePreview(ledger: PreviewData.ledger).dynamicTypeSize(.accessibility2) }
#Preview("Finance, empty") { FinancePreview(ledger: Ledger([])) }
#Preview("Receipts") { NavigationStack { ReceiptsPage(months: PreviewData.ledger.months) }.previewed() }

struct FinancePreview: View {
    let ledger: Ledger
    var body: some View {
        NavigationStack { Page(title: "Finance", detail: "€126.18 in the next month") { FinanceSections(ledger: ledger) } }.previewed()
    }
}
