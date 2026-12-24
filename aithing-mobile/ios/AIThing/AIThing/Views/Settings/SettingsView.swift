import AIThingCore
import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

/// Opens Settings from any of the main screens.
struct SettingsButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button("Settings", systemImage: "gearshape") { model.isShowingSettings = true }
    }
}

private struct ThemeRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    let theme: Theme

    var body: some View {
        let palette = theme.palette(scheme), isChosen = model.settings.theme == theme
        Button { model.update { $0.theme = theme } } label: {
            HStack(spacing: 12) {
                HStack(spacing: -6) {
                    ForEach([palette.background, palette.card, palette.accent], id: \.self) { color in
                        Circle().fill(color.color).stroke(.secondary.opacity(0.4)).frame(width: 24, height: 24)
                    }
                }
                Text(theme.name).font(Font(WindowLook.font(theme, .body)))
                Spacer()
                if isChosen { Image(systemName: "checkmark").foregroundStyle(.tint).fontWeight(.semibold) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(theme.name) theme")
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
    }
}

/// Every setting of the app. Things, models and facts are in Intelligence.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State private var storage = 0
    @State private var isConfirmingErase = false
    @State private var isConfirmingReindex = false
    @State private var isConfirmingHistory = false

    var body: some View {
        NavigationStack {
            ThemedList {
                Section {
                    Picker("Appearance", selection: Binding(
                        get: { model.settings.appearance }, set: { value in model.update { $0.appearance = value } })
                    ) {
                        Text("System").tag(Appearance.system)
                        Text("Light").tag(Appearance.light)
                        Text("Dark").tag(Appearance.dark)
                    }
                    ForEach(Theme.all) { theme in ThemeRow(theme: theme) }
                } header: { Text("Look") }
                Section {
                    Picker("Changes", selection: Binding(
                        get: { model.settings.autonomy }, set: { value in model.update { $0.autonomy = value } })
                    ) {
                        Text("Never").tag(Autonomy.observe)
                        Text("Suggest only").tag(Autonomy.suggest)
                        Text("Ask me each time").tag(Autonomy.approveAndAct)
                    }
                } footer: { Text("Whether AI Thing may change your photos, files and calendar. It never does so without asking.") }
                Section {
                    Toggle("Work in the Background", isOn: Binding(
                        get: { model.settings.analyzesInBackground }, set: { value in model.update { $0.analyzesInBackground = value } }))
                    Toggle("Notifications", isOn: Binding(
                        get: { model.settings.notifies }, set: { value in Task { await model.setNotifications(value) } }))
                } footer: { Text("Background work looks for changes a few times a day and reads the rest while charging, when iOS allows it. Notifications come at most about once a day, never at night, and don’t show personal details.") }
                Section {
                    Button("Show Tips Again") {
                        model.update { $0.seenTips = [] }
                        dismiss()
                    }
                } footer: { Text("Short tips point at the controls on each screen.") }
                Section("Storage") {
                    LabeledContent("Index and history", value: storage.formatted(.byteCount(style: .file)))
                    LabeledContent("Models", value: services.models.installed.reduce(0) { $0 + $1.size }.formatted(.byteCount(style: .file)))
                    Button("Rebuild Index") { isConfirmingReindex = true }
                        .confirmationDialog("Rebuild the index?", isPresented: $isConfirmingReindex, titleVisibility: .visible) {
                            Button("Rebuild") { reindex() }
                        } message: { Text("Everything is read again. This can take a while with a large library.") }
                }
                Section {
                    Picker("Keep History", selection: Binding(
                        get: { model.settings.historyDays },
                        set: { value in
                            model.update { $0.historyDays = value }
                            Task { try? await services.library.pruneHistory(olderThan: value) }
                        })
                    ) {
                        Text("Until I delete it").tag(Int?.none)
                        ForEach([7, 30, 90, 365], id: \.self) { Text("\($0) days").tag(Optional($0)) }
                    }
                    Button("Delete All Conversations", role: .destructive) { isConfirmingHistory = true }
                        .confirmationDialog("Delete all conversations?", isPresented: $isConfirmingHistory, titleVisibility: .visible) {
                            Button("Delete", role: .destructive) { Task { try? await services.library.deleteAllConversations() } }
                        }
                    ShareLink(item: PersonalExport(library: services.library), preview: SharePreview("AI Thing Data")) { Text("Export My Data") }
                } header: { Text("History") } footer: {
                    Text("The export is a file with your facts, conversations and Things. It isn’t encrypted, so keep it somewhere safe.")
                }
                Section {
                    Button("Erase All App Data", role: .destructive) { isConfirmingErase = true }
                        .confirmationDialog("Erase all app data?", isPresented: $isConfirmingErase, titleVisibility: .visible) {
                            Button("Erase", role: .destructive) {
                                dismiss()
                                Task { await model.eraseAll() }
                            }
                        } message: {
                            Text("This removes the index, history, facts, models, connections and your choices. Your photos, files and events aren’t touched.")
                        }
                } footer: { Text("Permissions stay as they are. You can change them in the iPhone’s Settings.") }
                Section("About") {
                    Link("Privacy Policy", destination: AppLinks.privacyPolicy)
                    Link("Get Help", destination: AppLinks.help)
                    Link("Source Code", destination: AppLinks.source)
                    NavigationLink("Acknowledgments") { AcknowledgmentsView() }
                    LabeledContent("Version", value: Bundle.main.shortVersion)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .task { storage = await services.library.storageBytes() }
    }

    private func reindex() {
        Task {
            services.indexer.stop()
            await services.indexer.waitUntilStopped()
            for source in SourceKind.allCases { try? await services.library.remove(source: source) }
            await services.indexer.refreshCounts()
            services.analyze(.requested)
        }
    }
}

private struct PersonalExport: Transferable {
    let library: Library

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { try await $0.library.exportPersonalData() }
            .suggestedFileName("AI Thing Data.json")
    }
}

private extension Bundle {
    var shortVersion: String {
        infoDictionary?["CFBundleShortVersionString"] as? String ?? "–"
    }
}

private struct AcknowledgmentsView: View {
    private let items: [(String, String, String)] = [
        ("MLX Swift", "MIT License", "https://github.com/ml-explore/mlx-swift"),
        ("MLX Swift LM", "MIT License", "https://github.com/ml-explore/mlx-swift-lm"),
        ("Swift Transformers", "Apache License 2.0", "https://github.com/huggingface/swift-transformers"),
        ("Swift Jinja", "Apache License 2.0", "https://github.com/huggingface/swift-jinja"),
        ("XGrammar", "Apache License 2.0", "https://github.com/mlc-ai/xgrammar"),
    ]

    var body: some View {
        ThemedList {
            Section {
                ForEach(items, id: \.0) { item in
                    Link(destination: URL(string: item.2)!) {
                        LabeledContent(item.0, value: item.1)
                    }
                    .tint(.primary)
                }
            } footer: {
                Text("AI Thing is free software under the GNU General Public License, version 3. Each model lists its own license.")
            }
        }
        .navigationTitle("Acknowledgments")
        .navigationBarTitleDisplayMode(.inline)
    }
}
