import AIThingCore
import AIThingRuntime
import SwiftUI

/// The models on this iPhone, those it can get, and what each is used for.
struct ModelsPage: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    @State private var isImporting = false
    @State private var isWorking = false
    @State private var removing: ModelStore.Installed?

    var body: some View {
        let models = services.models
        Page(title: "Models", detail: "These run on this iPhone, without a connection.") {
            if !ModelRuntime.isSupported { Problem("Models don’t run in the simulator.").padding(.bottom, 16) }
            if !models.installed.isEmpty {
                CardGroup {
                    ForEach(models.installed) { item in
                        InstalledRow(item: item, isUsed: isUsed(item)) { removing = item }
                    }
                }
            }
            let available = CatalogModel.all.filter { item in !models.installed.contains { $0.id == item.id } }
            if !available.isEmpty {
                if models.installed.isEmpty { Text("Available").font(.subheadline.weight(.semibold)).padding(.bottom, 8).accessibilityAddTraits(.isHeader) } else { GroupTitle("Available") }
                CardGroup { ForEach(available) { item in AvailableRow(item: item, isSpot: item.id == available.first?.id) } }
                Note("Downloads come from Hugging Face over Wi-Fi and are checked before use.")
            }
            if models.languages.count > 1 {
                GroupTitle("Use for")
                CardGroup { ForEach([ModelRole.chat, .workflow], id: \.self, content: role) }
                Note("Automatic uses the largest one.")
            }
            CardGroup {
                Button { router.push(.speed) } label: { LinkRow(title: "Test speed") }.buttonStyle(.row).disabled(models.installed.isEmpty)
                Button { isImporting = true } label: { LinkRow(title: isWorking ? "Importing" : "Import from Files") }
                    .buttonStyle(.row).disabled(isWorking).tipSpot(.modelImport)
            }
            .padding(.top, 24)
            Note("To import, pick a folder with an MLX version of a Qwen 3.5 or Gemma 4 model. AI Thing can’t vouch for imported models.")
        }
        .tips(.models, isAvailable: router.isClear && !isImporting && removing == nil)
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.folder], onCompletion: add)
        .confirmationDialog(
            "Remove \(removing?.name ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing
        ) { item in Button("Remove", role: .destructive) { remove(item) } } message: { Text(effect(of: $0)) }
    }

    private func isUsed(_ item: ModelStore.Installed) -> Bool {
        item.id == CatalogModel.embedding.id || [ModelRole.chat, .workflow].contains { services.localModel($0)?.descriptor.id == item.id }
    }

    private func role(_ role: ModelRole) -> some View {
        let languages = services.models.languages
        let picked = model.settings.assignments[role].flatMap { id in languages.first { $0.id == id } }
        let title = role == .chat ? "Ask" : "Your own Things"
        return Menu {
            Picker(title, selection: Binding(get: { picked?.id }, set: { id in model.update { $0.assignments[role] = id } })) {
                Text("Automatic").tag(ModelID?.none)
                ForEach(languages) { Text($0.name).tag(Optional($0.id)) }
            }
        } label: { LinkRow(title: title, value: picked?.name ?? "Automatic") }
            .buttonStyle(.plain).accessibilityValue(picked?.name ?? "Automatic")
    }

    private func effect(of item: ModelStore.Installed) -> String {
        if item.id == CatalogModel.embedding.id { return "Search will match words only until you get it again." }
        if services.models.languages.count <= 1 { return "Ask will show matching items without written answers." }
        return model.settings.assignments.values.contains(item.id)
            ? "You chose this model for some tasks. Another one on this iPhone will take over." : item.isImported ? "You can import it again later." : "You can get it again later."
    }

    private func remove(_ item: ModelStore.Installed) {
        Task {
            do { try await services.models.remove(item.id) } catch { model.fail(error) }
            await services.indexer.refreshCounts()
        }
    }

    private func add(_ result: Result<URL, any Error>) {
        Usage.tap("import_model", on: "models")
        isWorking = true
        Task {
            defer { isWorking = false }
            do { try await services.models.importModel(from: try result.get()) } catch CocoaError.userCancelled {
            } catch { model.fail("That model couldn’t be imported.", error) }
        }
    }
}

extension CatalogModel {
    /// For whoever wants to know more, after a tap.
    var facts: String { "About \(estimatedMemory.formatted(.byteCount(style: .memory))) of memory while it runs. Made by \(maker), \(license)." }
}

private struct InstalledRow: View {
    let item: ModelStore.Installed
    let isUsed: Bool
    let remove: () -> Void
    @State private var isOpen = false

    var body: some View {
        let catalog = CatalogModel.all.first { $0.id == item.id }
        let size = item.size.formatted(.byteCount(style: .file))
        ItemRow(title: item.name, detail: "\(catalog?.purpose ?? "Imported"). \(size)" + (isOpen ? catalog.map { ". \($0.facts)" } ?? "" : "")) {
            HStack(spacing: 4) {
                if isUsed { Text("In use").font(.subheadline).foregroundStyle(.secondaryText) }
                Menu("Options for \(item.name)", systemImage: "ellipsis") {
                    if catalog != nil { Button(isOpen ? "Hide Details" : "Show Details", systemImage: "info.circle") { withAnimation { isOpen.toggle() } } }
                    Button("Remove", systemImage: "trash", role: .destructive, action: remove)
                }
                .labelStyle(.iconOnly).foregroundStyle(.ink).frame(minWidth: 44, minHeight: 44).contentShape(.rect)
            }
        }
        .lines(6)
    }
}

private struct AvailableRow: View {
    @Environment(Services.self) private var services
    let item: CatalogModel
    let isSpot: Bool
    @State private var isOpen = false

    private var download: ModelStore.Download? { services.models.downloads[item.id] }
    private var isRecommended: Bool { item.id == CatalogModel.embedding.id || item.id == CatalogModel.recommended(available: ModelRuntime.availableMemory)?.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ItemRow(title: item.name, detail: detail) { action }.lines(isOpen ? 12 : 3)
                .contentShape(.rect).onTapGesture { withAnimation { isOpen.toggle() } }
                .accessibilityAction(named: isOpen ? "Hide details" : "Show details") { isOpen.toggle() }
            switch download {
            case .running(let value), .paused(let value):
                ProgressView(value: min(1, max(0, value))).themedProgress().padding(.bottom, 14).accessibilityLabel("Download of \(item.name)")
            case .failed(let message): Problem(message).padding(.bottom, 14)
            case .checking, nil: EmptyView()
            }
        }
    }

    private var detail: String {
        func size(_ bytes: Double) -> String { Int(bytes).formatted(.byteCount(style: .file)) }
        let total = Double(item.downloadSize)
        return switch download {
        case .running(let value): "\(size(total * value)) of \(size(total))"
        case .paused(let value): "Paused at \(size(total * value)) of \(size(total))"
        case .checking: "Checking the download"
        case .failed, nil: "\(item.summary) \(size(total))\(isRecommended ? ". Right for this iPhone" : "")" + (isOpen ? ". \(item.facts)" : "")
        }
    }

    @ViewBuilder private var action: some View {
        switch download {
        case nil, .failed:
            Group {
                if isSpot { Button("Get") { services.models.download(item) }.tipSpot(.modelGet) } else { Button("Get") { services.models.download(item) } }
            }
            .buttonStyle(.soft).accessibilityLabel("Get \(item.name)")
        case .running:
            HStack(spacing: 6) {
                round("Pause", "pause.fill") { services.models.pause(item.id) }
                round("Cancel", "xmark") { services.models.cancel(item.id) }
            }
        case .paused:
            HStack(spacing: 6) {
                round("Resume", "arrow.down") { services.models.download(item) }
                round("Cancel", "xmark") { services.models.cancel(item.id) }
            }
        case .checking: ProgressView()
        }
    }

    private func round(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: symbol, action: action).labelStyle(.iconOnly).font(.subheadline.weight(.semibold))
            .frame(width: 44, height: 44).background(.screen, in: .circle).contentShape(.circle).buttonStyle(.row)
            .accessibilityLabel("\(title) \(item.name)")
    }
}

/// Measures the installed models on this iPhone (PF-10).
struct SpeedPage: View {
    @Environment(Services.self) private var services
    @State private var results: [(name: String, value: String)] = []
    @State private var isRunning = false
    @State private var problem: String?

    var body: some View {
        Page(title: "Test speed", detail: "With made-up text, not your data. Nothing is sent anywhere.") {
            if !results.isEmpty {
                CardGroup { ForEach(results, id: \.name) { LinkRow(title: $0.name, value: $0.value, hasChevron: false) } }
                if !isRunning {
                    ShareLink(item: results.map { "\($0.name): \($0.value)" }.joined(separator: "\n")) { Text("Share Results") }.buttonStyle(.soft).padding(.top, 14)
                }
            }
            if isRunning { LoadingRow("Measuring").padding(.top, 10) }
            if let problem { Problem(problem).padding(.top, 10) }
        } bottom: {
            Button(results.isEmpty ? "Start" : "Start Again", action: run).buttonStyle(.main).disabled(isRunning || services.models.installed.isEmpty)
        }
    }

    private func run() {
        Usage.tap("start", on: "speed")
        isRunning = true
        results = []
        problem = nil
        Task {
            defer { isRunning = false }
            do { try await measure() } catch { problem = error.localizedDescription }
        }
    }

    private func measure() async throws {
        let clock = ContinuousClock(), models = services.models
        var start = clock.now
        func seconds(since start: ContinuousClock.Instant) -> String {
            (clock.now - start).formatted(.units(allowed: [.seconds], fractionalPart: .show(length: 2)))
        }
        await models.runtime.unload()
        results.append(("Memory available", ModelRuntime.availableMemory.formatted(.byteCount(style: .memory))))
        if let embedder = models.embedder() {
            start = clock.now
            _ = try await embedder.embed(query: "warm up")
            results.append(("Search model, first use", seconds(since: start)))
            start = clock.now
            _ = try await embedder.embed(query: "a red bicycle by the sea")
            results.append(("One search", seconds(since: start)))
            let passages = Array(repeating: ("Note", String(repeating: "The meeting moved to Tuesday afternoon. ", count: 20)), count: 16)
            start = clock.now
            _ = try await embedder.embed(documents: passages)
            results.append(("16 passages", seconds(since: start)))
        }
        for installed in models.languages {
            guard let model = models.language(installed.id) else { continue }
            let prompt = [PromptMessage(.user, "Describe how a bicycle works in about 150 words.")]
            await models.runtime.unload()
            var first: Duration?
            start = clock.now
            for try await _ in model.stream(prompt, options: GenerationOptions(maxTokens: 200)) where first == nil { first = clock.now - start }
            if let first { results.append(("\(installed.name), first word", first.formatted(.units(allowed: [.seconds], fractionalPart: .show(length: 2))))) }
            if let speed = await models.runtime.lastStatistics?.tokensPerSecond {
                results.append(("\(installed.name), speed", "\(speed.formatted(.number.precision(.fractionLength(0)))) tokens/s"))
            }
        }
        results.append(("Most model memory used", ModelRuntime.peakMemory.formatted(.byteCount(style: .memory))))
        results.append(("Temperature", ProcessInfo.processInfo.thermalState == .nominal ? "Normal" : "Warm"))
    }
}

#Preview("Models") { NavigationStack { ModelsPage() }.previewed() }
#Preview("Models, dark") { NavigationStack { ModelsPage() }.previewed().preferredColorScheme(.dark) }
#Preview("Speed") { NavigationStack { SpeedPage() }.previewed() }
