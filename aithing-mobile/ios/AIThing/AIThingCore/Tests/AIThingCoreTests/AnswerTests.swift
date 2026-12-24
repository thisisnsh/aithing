import Foundation
import Testing
@testable import AIThingCore

@Suite struct AnswerTests {
    private func ask(_ question: String, answer: String = "ok [1]", changes: String = "", library: Library, scope: AccessScope = fullScope) async throws -> [CustomThing.Change] {
        var found: [CustomThing.Change] = []
        let model = FollowUpModel(answer: answer, changes: changes)
        for try await event in Engine(library: library).ask(question, scope: scope, model: model, embedder: nil, usesMemory: false) {
            if case .changes(let value) = event { found = value }
        }
        return found
    }

    private func library() async throws -> Library {
        let library = try Library(url: nil)
        let day = Calendar.current.date(byAdding: .day, value: 20, to: .now)!
        let text = "Appointment confirmation\nYour appointment at the clinic is on \(day.formatted(.dateTime.month(.wide).day().year())) at 9:40 AM."
        try await library.index(item("clinic.pdf", created: .now), chunks: [IndexedChunk(text: text)], space: nil)
        return library
    }

    @Test func aDateInACitedFileCanGoOnTheCalendar() async throws {
        let library = try await library()
        let found = try await ask("clinic?", library: library)
        #expect(found.count == 1 && found.first?.draft.call.tool == .createEvent && found.first?.detail?.contains("9:40") == true)
        // Only what the answer rests on counts.
        #expect(try await ask("clinic?", answer: "I couldn’t find it.", library: library).isEmpty)
        // Without the calendar, there's nowhere to put it.
        let files = AccessScope(enabledThings: [.files], authorizations: [.files: .granted, .nativeCalendar: .granted])
        #expect(try await ask("clinic?", library: library, scope: files).isEmpty)
    }

    @Test func aChangeThatWasAskedForComesFromTheModel() async throws {
        let library = try await library()
        let changes = #"{"changes":[{"kind":"renameFile","name":"Clinic letter","items":[1]}]}"#
        let found = try await ask("rename the clinic file", changes: changes, library: library)
        #expect(found.map(\.draft.call.tool) == [.renameFile])
        // The model made something up, and what it was asked for doesn't exist.
        #expect(try await ask("rename the clinic file", changes: #"{"changes":[{"kind":"renameFile","name":"X","items":[7]}]}"#, library: library).isEmpty)
    }

    @Test func citationsAreFoundAndReplaced() {
        #expect(Citation.numbers(in: "Friday [2]. Then [1, 2] and [x], a[3]") == [2, 1, 3])
        let marked = Citation.replacing(in: AttributedString("Friday [2]. Then [1, 9] and [8] end"), sources: 2) { numbers in
            AttributedString("<\(numbers.map(String.init).joined(separator: "+"))>")
        }
        #expect(String(marked.characters) == "Friday<2>. Then<1> and end")
        #expect(String(Citation.replacing(in: AttributedString("None [1]"), sources: 0) { _ in "x" }.characters) == "None")
    }

    @Test func messagesKeepWhereTheyLooked() throws {
        var message = ChatMessage(role: .assistant, text: "Yes")
        message.searched = [.files, .gmail]
        #expect(try JSONDecoder().decode(ChatMessage.self, from: JSONEncoder().encode(message)) == message)
        // From before this was kept.
        let old = #"{"id":"\#(UUID())","role":"assistant","text":"Hi","evidence":[],"missing":[],"created":0}"#
        let read = try JSONDecoder().decode(ChatMessage.self, from: Data(old.utf8))
        #expect(read.searched == nil && read.changes == nil)
    }

    @Test func chatsAreFoundByWhatWasSaid() async throws {
        let library = try Library(url: nil)
        let trip = Conversation(title: "Trip"), rent = Conversation(title: "Résumé")
        for conversation in [trip, rent] { try await library.save(conversation) }
        try await library.save(ChatMessage(role: .assistant, text: "Your flight leaves Friday."), in: trip.id)
        #expect(try await library.conversations(matching: "flight friday").map(\.title) == ["Trip"])
        #expect(try await library.conversations(matching: "resume").map(\.title) == ["Résumé"])
        #expect(try await library.conversations(matching: "flight monday").isEmpty)
        #expect(try await library.conversations(matching: " ").count == 2)
    }
}

/// Answers, and comes up with changes when asked for them.
private struct FollowUpModel: LanguageModel {
    let answer: String
    let changes: String
    let descriptor = ModelDescriptor(id: ModelID(rawValue: "m"), name: "m", environment: .onDevice, capabilities: [.textGeneration], isAvailable: true)

    func stream(_ messages: [PromptMessage], options: GenerationOptions) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream {
            $0.yield(answer)
            $0.finish()
        }
    }

    func json(_ messages: [PromptMessage], schema: String, maxTokens: Int) async throws -> Data {
        Data((schema.contains("\"changes\"") ? changes : #"{"personal":true,"query":"clinic"}"#).utf8)
    }
}
