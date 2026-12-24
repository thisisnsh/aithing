import AIThingCore
import CoreImage
import Foundation
import MLX
import MLXGuidedGeneration
import MLXLLM
import MLXLMCommon
import MLXVLM
import os
import Tokenizers

public enum RuntimeError: Error, Equatable, LocalizedError {
    case unsupportedDevice
    case notEnoughMemory(needed: Int, available: Int)
    case unreadableImage
    case stopped

    public var errorDescription: String? {
        switch self {
        case .unsupportedDevice: "Models don’t run in the simulator. Use an iPhone."
        case .notEnoughMemory(let needed, let available):
            "This model needs about \(needed.formatted(.byteCount(style: .memory))) and "
                + "\(available.formatted(.byteCount(style: .memory))) is free. Close other apps or pick a smaller model."
        case .unreadableImage: "The image can’t be read."
        case .stopped: "Stopped because AI Thing left the screen."
        }
    }
}

public struct GenerationStatistics: Codable, Sendable, Equatable {
    public var promptTokens = 0
    public var tokens = 0
    public var promptTokensPerSecond = 0.0
    public var tokensPerSecond = 0.0
}

/// Owns every loaded model. One request runs at a time, and requests the user is
/// waiting for go ahead of indexing (PF-01).
public actor ModelRuntime {
    public enum Priority: Sendable { case interactive, background }

    private struct Language {
        let id: ModelID
        let container: ModelContainer
        /// Whether the part that looks at images is loaded too.
        let seesImages: Bool
        var grammar: GrammarTokenizer?
        /// Compiling a schema against 250,000 tokens takes longer than using it.
        var constraints: [String: GrammarConstraint] = [:]
    }

    private var language: Language?
    private var embedding: (id: ModelID, model: EmbeddingGemma2Embedding)?
    private var isBusy = false
    private var isSuspended = false
    /// Stops the plan being generated right now, from outside the actor's queue.
    private let planStop = OSAllocatedUnfairLock(initialState: false)
    private var waiting: [(priority: Priority, continuation: CheckedContinuation<Void, any Error>)] = []
    public private(set) var lastStatistics: GenerationStatistics?

    private let freeMemory: @Sendable () -> Int

    /// `freeMemory` is replaced in tests, to see what happens when there is little.
    public init(freeMemory: @escaping @Sendable () -> Int = { ModelRuntime.availableMemory }) {
        self.freeMemory = freeMemory
        // Buffers kept for reuse. The default grows with use and would count against
        // the memory limit iOS sets for the app.
        #if !targetEnvironment(simulator)
        Memory.cacheLimit = 64 << 20
        #endif
    }

    public nonisolated static var isSupported: Bool {
        #if targetEnvironment(simulator)
        false
        #else
        true
        #endif
    }

    /// Bytes this app may still allocate before iOS ends it (PF-04).
    public nonisolated static var availableMemory: Int {
        #if os(iOS)
        os_proc_available_memory()
        #else
        Int(ProcessInfo.processInfo.physicalMemory / 2)
        #endif
    }

    public nonisolated static var peakMemory: Int {
        #if targetEnvironment(simulator)
        0
        #else
        Memory.peakMemory
        #endif
    }

    // MARK: Turns

    private func begin(_ priority: Priority) async throws {
        guard Self.isSupported else { throw RuntimeError.unsupportedDevice }
        if isSuspended { throw RuntimeError.stopped }
        if isBusy {
            try await withCheckedThrowingContinuation { waiting.append((priority, $0)) }
        }
        isBusy = true
    }

    private func end() {
        isBusy = false
        guard !waiting.isEmpty else { return }
        let next = waiting.firstIndex { $0.priority == .interactive } ?? 0
        isBusy = true
        waiting.remove(at: next).continuation.resume()
    }

    /// iOS ends apps that use the GPU in the background, so work stops before that.
    public func suspend() {
        isSuspended = true
        planStop.withLock { $0 = true }
        waiting.forEach { $0.continuation.resume(throwing: RuntimeError.stopped) }
        waiting.removeAll()
    }

    public func resume() { isSuspended = false }

    /// Frees all models. They load again when next needed.
    public func unload() {
        language = nil
        embedding = nil
        if Self.isSupported { Memory.clearCache() }
    }

    public var loadedModels: [ModelID] {
        [language?.id, embedding?.id].compactMap(\.self)
    }

    // MARK: Loading

    private func makeRoom(for weights: Int, keepEmbedding: Bool, keepLanguage: Bool) throws {
        if MemoryBudget.canLoad(weights: weights, available: freeMemory()) { return }
        // Models load one after another when they don't fit together (PF-03).
        if !keepLanguage { language = nil }
        if !keepEmbedding { embedding = nil }
        Memory.clearCache()
        let available = freeMemory()
        guard MemoryBudget.canLoad(weights: weights, available: available) else {
            throw RuntimeError.notEnoughMemory(needed: weights + 600_000_000, available: available)
        }
    }

    private static func weights(in directory: URL) -> Int {
        let files = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.fileSizeKey])
        return (files ?? []).filter { $0.pathExtension == "safetensors" }.reduce(0) {
            $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }
    }

    /// The part that looks at images takes extra memory, so it is loaded only for them.
    private func languageContainer(
        _ id: ModelID, _ directory: URL, for messages: [PromptMessage]
    ) async throws -> ModelContainer {
        let needsImages = messages.contains { !$0.images.isEmpty }
        if let language, language.id == id, language.seesImages || !needsImages { return language.container }
        language = nil
        Memory.clearCache()
        try makeRoom(for: Self.weights(in: directory), keepEmbedding: false, keepLanguage: false)
        let loader = TransformersTokenizerLoader()
        let container = needsImages
            ? try await VLMModelFactory.shared.loadContainer(from: directory, using: loader)
            : try await LLMModelFactory.shared.loadContainer(from: directory, using: loader)
        language = Language(id: id, container: container, seesImages: needsImages)
        return container
    }

    private func embeddingModel(_ id: ModelID, _ directory: URL) async throws -> EmbeddingGemma2Embedding {
        if let embedding, embedding.id == id { return embedding.model }
        embedding = nil
        // The audio encoder is in the file but never loaded.
        try makeRoom(for: Self.weights(in: directory) * 2 / 3, keepEmbedding: false, keepLanguage: false)
        let model = try await EmbeddingGemma2Embedding(
            modelDirectory: directory, tokenizerLoader: TransformersTokenizerLoader(), loadAudio: false)
        embedding = (id, model)
        return model
    }

    // MARK: Running

    func generate(
        _ id: ModelID, _ directory: URL, _ messages: [PromptMessage], _ options: GenerationOptions,
        _ emit: @Sendable (String) -> Void
    ) async throws {
        try await begin(.interactive)
        defer { end() }
        let container = try await languageContainer(id, directory, for: messages)
        let input = try await container.prepare(input: try Self.input(messages))
        let stream = try await container.generate(
            input: input,
            parameters: GenerateParameters(
                maxTokens: options.maxTokens, maxKVSize: 8_192, temperature: Float(options.temperature),
                topP: 0.9, repetitionPenalty: 1.05))
        for await event in stream {
            // Leaving the loop stops generation.
            if isSuspended { throw RuntimeError.stopped }
            try Task.checkCancellation()
            switch event {
            case .chunk(let text): emit(text)
            case .info(let info):
                lastStatistics = GenerationStatistics(
                    promptTokens: info.promptTokenCount, tokens: info.generationTokenCount,
                    promptTokensPerSecond: info.promptTokensPerSecond, tokensPerSecond: info.tokensPerSecond)
            default: break
            }
        }
    }

    /// Masks out every token that would break the schema, so the result always parses.
    func generateJSON(
        _ id: ModelID, _ directory: URL, _ messages: [PromptMessage], schema: String, maxTokens: Int, priority: Priority = .interactive
    ) async throws -> Data {
        try await begin(priority)
        defer { end() }
        let container = try await languageContainer(id, directory, for: messages)
        let grammar: GrammarTokenizer
        if let cached = language?.grammar {
            grammar = cached
        } else {
            let tokenizer = await container.tokenizer
            let vocabulary = TokenizerVocabExtractor.extractForGrammar(from: tokenizer)
            grammar = try GrammarTokenizer(
                vocab: vocabulary.vocab, vocabType: vocabulary.vocabType,
                eosTokenId: Int32(tokenizer.eosTokenId ?? 0))
            language?.grammar = grammar
        }
        let compiled: GrammarConstraint
        if let cached = language?.constraints[schema] {
            compiled = cached
        } else {
            compiled = try GrammarConstraint(
                tokenizer: grammar, jsonSchema: schema, fastForward: true, hostTokenizer: await container.tokenizer)
            language?.constraints[schema] = compiled
        }
        let constraint = try compiled.freshMatcher()
        planStop.withLock { $0 = false }
        let isStopped = planStop
        return try await withTaskCancellationHandler {
            try await container.perform { context in
                let input = try await context.processor.prepare(input: try Self.input(messages))
                var output = ""
                _ = try GuidedGenerationLoop.run(
                    input: input, context: context, constraint: constraint,
                    maxTokens: maxTokens, vocabSize: grammar.vocabSize
                ) {
                    output += $0
                    return !isStopped.withLock { $0 }
                }
                try Task.checkCancellation()
                return Data(output.utf8)
            }
        } onCancel: { isStopped.withLock { $0 = true } }
    }

    /// About 700 by 700 pixels. The model compares every part of an image with every other
    /// part, so memory grows with the square of this. Small text is read by Vision instead.
    static let imagePixels = 512 * 32 * 32

    private static func input(_ messages: [PromptMessage]) throws -> UserInput {
        UserInput(
            chat: try messages.map { message in
                switch message.role {
                case .system: .system(message.text)
                case .user:
                    .user(message.text, images: try message.images.map { data in
                        guard let image = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
                            throw RuntimeError.unreadableImage
                        }
                        return .ciImage(image)
                    })
                case .assistant: .assistant(message.text)
                }
            },
            processing: UserInput.Processing(maxPixels: imagePixels),
            // Thinking costs time and battery, and lookups don't need it (PF-06).
            additionalContext: ["enable_thinking": false])
    }

    func embed(
        _ id: ModelID, _ directory: URL, priority: Priority, task: EmbeddingTask, dimensions: Int,
        inputs: @Sendable () throws -> [EmbeddingInput]
    ) async throws -> [[Float]] {
        try await begin(priority)
        defer { end() }
        let model = try await embeddingModel(id, directory)
        return try await model.embed(try inputs(), task: task, dimensions: dimensions)
    }
}

/// A language model on this device.
public struct LocalLanguageModel: AIThingCore.LanguageModel {
    public let descriptor: ModelDescriptor
    let runtime: ModelRuntime
    let directory: URL
    /// For structured replies. Text is always for someone who waits.
    let priority: ModelRuntime.Priority

    public init(descriptor: ModelDescriptor, directory: URL, runtime: ModelRuntime, priority: ModelRuntime.Priority = .interactive) {
        self.priority = priority
        self.descriptor = descriptor
        self.directory = directory
        self.runtime = runtime
    }

    public func stream(
        _ messages: [PromptMessage], options: GenerationOptions
    ) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await runtime.generate(descriptor.id, directory, messages, options) { continuation.yield($0) }
                    continuation.finish()
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func json(_ messages: [PromptMessage], schema: String, maxTokens: Int) async throws -> Data {
        try await runtime.generateJSON(descriptor.id, directory, messages, schema: schema, maxTokens: maxTokens, priority: priority)
    }
}

/// EmbeddingGemma 2 for text and images. Vectors are cut to 256 values, which the
/// model is trained to allow, so an index of 20,000 photos takes about 20 MB.
public struct LocalEmbedder: Embedder {
    public let space: EmbeddingSpace
    public let minimumSimilarity: [SourceKind: Double]
    let runtime: ModelRuntime
    let directory: URL
    let priority: ModelRuntime.Priority

    public init(
        id: ModelID, directory: URL, runtime: ModelRuntime, priority: ModelRuntime.Priority = .interactive
    ) {
        space = EmbeddingSpace(model: id, dimensions: 256)
        minimumSimilarity = Self.floors
        self.directory = directory
        self.runtime = runtime
        self.priority = priority
    }

    /// Measured with RuntimeTests: related text scored 0.68 to 0.76 and unrelated text up
    /// to 0.64. Images overlap more, so large libraries also use a relative cutoff.
    static let floors: [SourceKind: Double] = [.photos: 0.6, .files: 0.65, .nativeCalendar: 0.65]

    public func embed(query: String) async throws -> [Float] {
        let vectors = try await runtime.embed(
            space.model, directory, priority: priority, task: .searchQuery, dimensions: space.dimensions
        ) { [EmbeddingInput(text: query.isEmpty ? "anything" : String(query.prefix(2_000)))] }
        return vectors[0]
    }

    public func embed(documents: [(title: String, text: String)]) async throws -> [[Float]] {
        try await runtime.embed(
            space.model, directory, priority: priority, task: .document, dimensions: space.dimensions
        ) {
            documents.map { document in
                // The model rejects empty input, so an item without text uses its title.
                let text = document.text.allSatisfy(\.isWhitespace) ? document.title : document.text
                return text.isEmpty
                    ? EmbeddingInput(text: "Untitled")
                    : EmbeddingInput(text: String(text.prefix(6_000)), title: document.title.isEmpty ? nil : document.title)
            }
        }
    }

    public func embed(images: [Data]) async throws -> [[Float]] {
        try await runtime.embed(
            space.model, directory, priority: priority, task: .document, dimensions: space.dimensions
        ) {
            try images.map { data in
                guard let image = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
                    throw RuntimeError.unreadableImage
                }
                return EmbeddingInput(images: [.ciImage(image)])
            }
        }
    }
}

private struct TransformersTokenizerLoader: TokenizerLoader {
    func load(from directory: URL) async throws -> any MLXLMCommon.Tokenizer {
        Bridge(upstream: try await AutoTokenizer.from(modelFolder: directory))
    }

    private struct Bridge: MLXLMCommon.Tokenizer {
        let upstream: any Tokenizers.Tokenizer

        func encode(text: String, addSpecialTokens: Bool) -> [Int] {
            upstream.encode(text: text, addSpecialTokens: addSpecialTokens)
        }
        func decode(tokenIds: [Int], skipSpecialTokens: Bool) -> String {
            upstream.decode(tokens: tokenIds, skipSpecialTokens: skipSpecialTokens)
        }
        func convertTokenToId(_ token: String) -> Int? { upstream.convertTokenToId(token) }
        func convertIdToToken(_ id: Int) -> String? { upstream.convertIdToToken(id) }
        var bosToken: String? { upstream.bosToken }
        var eosToken: String? { upstream.eosToken }
        var unknownToken: String? { upstream.unknownToken }

        func applyChatTemplate(
            messages: [[String: any Sendable]], tools: [[String: any Sendable]]?,
            additionalContext: [String: any Sendable]?
        ) throws -> [Int] {
            do {
                return try upstream.applyChatTemplate(
                    messages: messages, tools: tools, additionalContext: additionalContext)
            } catch Tokenizers.TokenizerError.missingChatTemplate {
                throw MLXLMCommon.TokenizerError.missingChatTemplate
            }
        }
    }
}
