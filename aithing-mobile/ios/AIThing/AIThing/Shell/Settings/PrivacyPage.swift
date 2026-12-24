import AIThingCore
import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

/// What the app may do, how far it has read, and everything it keeps.
struct PrivacyPage: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    @State private var storage = 0
    @State private var asking: Question?

    private enum Question: Identifiable {
        case rebuild, chats, everything
        var id: Self { self }
    }

    var body: some View {
        Page(title: "Privacy and data") {
            VStack(alignment: .leading, spacing: 0) {
                Text("Changes to your items").font(.subheadline.weight(.semibold)).padding(.bottom, 8).accessibilityAddTraits(.isHeader)
                Segments(
                    label: "Changes to your items", selection: Binding(get: { model.settings.autonomy }, set: { value in model.update { $0.autonomy = value } }),
                    choices: [.init(value: .observe, name: "Never"), .init(value: .suggest, name: "Suggest"), .init(value: .approveAndAct, name: "Ask first")])
                Note("It never changes your photos, files or events without asking.")
            }
            CardGroup {
                SwitchRow(title: "Work in the background", detail: "Short checks during the day, the rest while charging", isOn: Binding(
                    get: { model.settings.analyzesInBackground }, set: { value in model.update { $0.analyzesInBackground = value } }))
                SwitchRow(title: "Notifications", detail: "About one a day, never at night. They don’t show your content", isOn: Binding(
                    get: { model.settings.notifies }, set: { value in Task { await model.setNotifications(value) } }))
            }
            .padding(.top, 20)
            Note("Leave AI Thing in the app switcher. If you swipe it away, iOS stops the checks until you open it again.")
            CardGroup {
                SwitchRow(title: "Share how you use the app", detail: "Helps to see what is useful and what breaks", isOn: Binding(
                    get: { model.settings.sharesUsage }, set: { value in model.update { $0.sharesUsage = value } }))
            }
            .padding(.top, 20)
            Note("Sends which features are used, how long things take, and crash reports to Google Analytics. Never your questions, answers, names, photos, files or anything else in them.")
            ReadingGroup(indexer: services.indexer) {
                Usage.tap("check_now", on: "privacy")
                services.analyze(.requested)
            }
            stored
        }
        .task(id: services.indexer.lastFinished) { storage = await services.library.storageBytes() }
        .confirmationDialog(title, isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), titleVisibility: .visible, presenting: asking) { question in
            switch question {
            case .rebuild: Button("Rebuild", action: rebuild)
            case .chats: Button("Delete", role: .destructive, action: deleteChats)
            case .everything:
                Button("Erase", role: .destructive) {
                    router.path = []
                    Task { await model.eraseAll() }
                }
            }
        } message: { question in
            switch question {
            case .rebuild: Text("Everything is read again. This can take a while with a large library.")
            case .chats: Text("This can’t be undone.")
            case .everything: Text("This removes the index, chats, facts, models, connections and your choices. Your photos, files and events aren’t touched.")
            }
        }
    }

    private var models: Int { services.models.installed.reduce(0) { $0 + $1.size } }

    private var title: String {
        switch asking {
        case .rebuild: "Rebuild the index?"
        case .chats: "Delete all chats?"
        case .everything, nil: "Erase all app data?"
        }
    }

    @ViewBuilder private var stored: some View {
        GroupTitle("On this iPhone")
        CardGroup {
            LinkRow(title: "Index and history", value: storage.formatted(.byteCount(style: .file)), hasChevron: false)
            Button { router.push(.models) } label: {
                LinkRow(title: "Models", value: models == 0 ? "None" : models.formatted(.byteCount(style: .file)))
            }
            .buttonStyle(.row)
            Menu {
                Picker("Keep chats for", selection: Binding(get: { model.settings.historyDays }, set: keep)) {
                    ForEach([nil, 7, 30, 90, 365], id: \.self) { Text(period($0)).tag($0) }
                }
            } label: { LinkRow(title: "Keep chats for", value: period(model.settings.historyDays)) }
                .buttonStyle(.plain).accessibilityValue(period(model.settings.historyDays))
            ShareLink(item: PersonalExport(library: services.library), preview: SharePreview("AI Thing Data")) { LinkRow(title: "Export My Data") }.buttonStyle(.row)
                .simultaneousGesture(TapGesture().onEnded { Usage.tap("export", on: "privacy") })
            Button { asking = .rebuild } label: { LinkRow(title: "Rebuild the Index", hasChevron: false) }.buttonStyle(.row)
            destructive("Delete All Chats", .chats)
            destructive("Erase All App Data", .everything)
        }
        Note("The export has your facts, chats and Things, without anything from Google. It isn’t encrypted, so keep it somewhere safe. Permissions stay as they are until you change them in the iPhone’s Settings.")
    }

    private func destructive(_ title: LocalizedStringKey, _ question: Question) -> some View {
        Button { asking = question } label: {
            Text(title).foregroundStyle(.delete).frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(.row)
    }

    private func period(_ days: Int?) -> String { days.map { "\($0) days" } ?? "Until I delete them" }

    private func keep(_ days: Int?) {
        model.update { $0.historyDays = days }
        Task { try? await services.library.pruneHistory(olderThan: days) }
    }

    private func deleteChats() {
        Usage.log(.dataDeleted("chats"))
        Task {
            do { try await services.library.deleteAllConversations() } catch { return model.fail("The chats couldn’t be deleted.", error) }
            router.newChat(nil)
        }
    }

    private func rebuild() {
        Usage.tap("rebuild_index", on: "privacy")
        Task {
            services.indexer.stop()
            await services.indexer.waitUntilStopped()
            for source in SourceKind.allCases { try? await services.library.remove(source: source) }
            await services.indexer.refreshCounts()
            services.analyze(.requested)
        }
    }
}

/// How far reading has come, what is missing and why.
private struct ReadingGroup: View {
    let indexer: Indexer
    let check: () -> Void

    var body: some View {
        GroupTitle("What has been read")
        CardGroup {
            if let progress = indexer.progress {
                VStack(alignment: .leading, spacing: 8) {
                    ItemRow(
                        title: progress.title, detail: progress.total > 0 ? "\(min(progress.done, progress.total).formatted()) of \(progress.total.formatted())" : nil
                    ) { Button("Stop") { indexer.stop() }.buttonStyle(.soft) }
                    if progress.total > 0 {
                        ProgressView(value: Double(min(progress.done, progress.total)), total: Double(progress.total)).themedProgress().padding(.bottom, 14).accessibilityHidden(true)
                    }
                }
            } else {
                ItemRow(
                    title: indexer.lastFinished.map { "Checked \($0.formatted(.relative(presentation: .named)))" } ?? "Not read yet", detail: indexer.pauseReason
                ) { Button("Check Now", action: check).buttonStyle(.soft) }
            }
            ForEach(SourceKind.allCases.filter { indexer.counts[$0] != nil }, id: \.self) { source in
                LinkRow(title: source.name, value: indexer.counts[source]?.items.formatted(), hasChevron: false)
            }
            ForEach(indexer.failures, id: \.self) { failure in ItemRow(title: "\(failure.source.name) couldn’t be read", detail: failure.message).problem() }
        }
        if indexer.awaitingEmbedding > 0 {
            Note("\(indexer.awaitingEmbedding.formatted()) can be found by words, but not by meaning yet. That happens while the app is open, best while charging.")
        }
        if indexer.unreadable > 0 { Note("\(indexer.unreadable.formatted()) files have no text that can be read.") }
    }
}

private struct PersonalExport: Transferable {
    let library: Library

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { try await $0.library.exportPersonalData() }
            .suggestedFileName("AI Thing Data.json")
    }
}

#Preview("Privacy") { NavigationStack { PrivacyPage() }.previewed() }
#Preview("Privacy, dark") { NavigationStack { PrivacyPage() }.previewed().preferredColorScheme(.dark) }
