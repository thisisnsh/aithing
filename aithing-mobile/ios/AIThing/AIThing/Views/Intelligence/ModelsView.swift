import AIThingCore
import AIThingRuntime
import SwiftUI

struct ModelsView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @State private var isImporting = false
    @State private var isWorking = false

    var body: some View {
        let models = services.models
        ThemedList {
            if !ModelRuntime.isSupported {
                Section { Label("Models don’t run in the simulator.", systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
            }
            Section {
                ForEach(CatalogModel.all) { CatalogRow(model: $0) }
            } header: {
                Text("Available")
            } footer: {
                Text("Downloads come from Hugging Face over Wi-Fi and are checked before use. After that, these models work without a connection.")
            }
            let imported = models.installed.filter(\.isImported)
            Section {
                ForEach(imported) { item in
                    LabeledContent(item.name, value: item.size.formatted(.byteCount(style: .file)))
                        .swipeActions { Button("Remove", role: .destructive) { remove(item.id) } }
                }
                Button("Import From Files", systemImage: "square.and.arrow.down") { isImporting = true }
                    .disabled(isWorking)
                    .tipSpot(.modelImport)
            } header: {
                Text("Imported")
            } footer: {
                Text("Pick a folder that holds an MLX version of a Qwen 3.5 or Gemma 4 model. AI Thing can’t vouch for imported models.")
            }
            if models.languages.count > 1 {
                Section {
                    ForEach([ModelRole.chat, .workflow], id: \.self) { role in
                        Picker(role == .chat ? "Ask" : "Your Things", selection: Binding(
                            get: { model.settings.assignments[role].flatMap { id in models.languages.contains { $0.id == id } ? id : nil } },
                            set: { id in model.update { $0.assignments[role] = id } })
                        ) {
                            Text("Automatic").tag(ModelID?.none)
                            ForEach(models.languages) { Text($0.name).tag(Optional($0.id)) }
                        }
                    }
                } header: {
                    Text("Use For")
                } footer: {
                    Text("Automatic uses the largest installed model.")
                }
            }
            Section {
                NavigationLink("Test Speed") { BenchmarkView() }
            }
        }
        .navigationTitle("On This iPhone")
        .navigationBarTitleDisplayMode(.inline)
        .tips(.models, isAvailable: !isImporting)
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.folder]) { result in
            isWorking = true
            Task {
                defer { isWorking = false }
                do { try await models.importModel(from: try result.get()) } catch CocoaError.userCancelled {
                } catch { model.alert = "That model couldn’t be imported. \(error.localizedDescription)" }
            }
        }
    }

    private func remove(_ id: ModelID) {
        Task {
            do { try await services.models.remove(id) } catch { model.alert = error.localizedDescription }
        }
    }
}

struct CatalogRow: View {
    @Environment(AppModel.self) private var app
    @Environment(Services.self) private var services
    let model: CatalogModel
    @State private var isConfirmingRemoval = false

    private var removalEffect: String {
        if model.id == CatalogModel.embedding.id { return "Search will match words only until you install it again." }
        if services.models.languages.count <= 1 { return "Ask will show matching items without written answers." }
        return app.settings.assignments.values.contains(model.id)
            ? "You chose this model for some tasks. Another installed model will take over." : "You can download it again later."
    }

    private var isInstalled: Bool { services.models.installed.contains { $0.id == model.id } }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(model.name).font(.headline)
                if model.id == CatalogModel.recommended(available: ModelRuntime.availableMemory)?.id || model.id == CatalogModel.embedding.id {
                    Text("Recommended").font(.caption).foregroundStyle(.tint)
                }
                Spacer()
                action
            }
            Text(model.summary).font(.subheadline).foregroundStyle(.secondaryText)
            Text("\(model.downloadSize.formatted(.byteCount(style: .file))) download · about \(model.estimatedMemory.formatted(.byteCount(style: .memory))) of memory · \(model.maker) · \(model.license)")
                .font(.caption).foregroundStyle(.secondaryText)
            status
        }
        .padding(.vertical, 2)
        .swipeActions {
            if isInstalled {
                Button("Remove", role: .destructive) { isConfirmingRemoval = true }
            }
        }
        .confirmationDialog("Remove \(model.name)?", isPresented: $isConfirmingRemoval, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                Task {
                    do { try await services.models.remove(model.id) } catch { app.alert = error.localizedDescription }
                    await services.indexer.refreshCounts()
                }
            }
        } message: { Text(removalEffect) }
    }

    @ViewBuilder private var action: some View {
        if isInstalled {
            Label("Installed", systemImage: "checkmark").font(.subheadline).foregroundStyle(.green)
        } else {
            switch services.models.downloads[model.id] {
            case nil, .failed: Button("Get") { services.models.download(model) }.buttonStyle(.bordered).tipSpot(.modelGet)
            case .running: Button("Pause") { services.models.pause(model.id) }.buttonStyle(.bordered)
            case .paused: Button("Resume") { services.models.download(model) }.buttonStyle(.bordered)
            case .checking: ProgressView()
            }
        }
    }

    @ViewBuilder private var status: some View {
        switch services.models.downloads[model.id] {
        case .running(let value), .paused(let value):
            HStack {
                ProgressView(value: min(1, max(0, value)))
                Text(value.formatted(.percent.precision(.fractionLength(0)))).font(.caption).monospacedDigit()
                Button("Cancel", systemImage: "xmark") { services.models.cancel(model.id) }.labelStyle(.iconOnly).buttonStyle(.borderless)
            }
        case .checking: Text("Checking the download").font(.caption).foregroundStyle(.secondaryText)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
        case nil: EmptyView()
        }
    }
}

/// Measures the installed models on this iPhone (PF-10).
private struct BenchmarkView: View {
    @Environment(Services.self) private var services
    @State private var results: [(String, String)] = []
    @State private var isRunning = false
    @State private var problem: String?

    var body: some View {
        ThemedList {
            Section {
                Button(isRunning ? "Measuring" : "Start") { run() }
                    .disabled(isRunning || services.models.installed.isEmpty)
                if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
            } footer: {
                Text("Uses made-up text, not your data. Nothing is sent anywhere.")
            }
            if !results.isEmpty {
                Section("Results") {
                    ForEach(results, id: \.0) { LabeledContent($0.0, value: $0.1) }
                }
                ShareLink("Share Results", item: results.map { "\($0.0): \($0.1)" }.joined(separator: "\n"))
            }
        }
        .navigationTitle("Test Speed")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func run() {
        isRunning = true
        results = []
        problem = nil
        Task {
            defer { isRunning = false }
            do {
                let clock = ContinuousClock()
                let models = services.models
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
                    for try await _ in model.stream(prompt, options: GenerationOptions(maxTokens: 200)) where first == nil {
                        first = clock.now - start
                    }
                    if let first {
                        results.append(("\(installed.name), first word", first.formatted(.units(allowed: [.seconds], fractionalPart: .show(length: 2)))))
                    }
                    if let speed = await models.runtime.lastStatistics?.tokensPerSecond {
                        results.append(("\(installed.name), speed", "\(speed.formatted(.number.precision(.fractionLength(0)))) tokens/s"))
                    }
                }
                results.append(("Most model memory used", ModelRuntime.peakMemory.formatted(.byteCount(style: .memory))))
                results.append(("Temperature", ProcessInfo.processInfo.thermalState == .nominal ? "Normal" : "Warm"))
            } catch { problem = error.localizedDescription }
        }
    }
}
