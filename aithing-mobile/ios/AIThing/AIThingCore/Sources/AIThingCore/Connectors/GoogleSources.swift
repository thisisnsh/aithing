import Foundation

// MARK: - Google Drive

/// Searches Google Drive through Google's MCP server. Read-only.
public struct GoogleDriveSource: LiveSource {
    private let session: GoogleSession
    private let client: MCPClient

    public init(session: GoogleSession, transport: any HTTPTransport = SecureTransport()) {
        self.session = session
        client = session.client(for: .googleDrive, transport: transport)
    }

    struct File: Decodable, Sendable {
        let id, title, mimeType, viewUrl, modifiedTime, contentSnippet, ownerName: String?
    }

    private struct Search: Encodable { let query: String; let pageSize: Int; let orderBy: String? }
    private struct Found: Decodable { let files: [File]? }
    private struct Content: Decodable { let fileContent: String? }

    public func search(_ query: String, after: Date?, before: Date?, limit: Int) async throws -> [SearchHit] {
        let words = Self.words(query)
        var files: [File] = []
        for query in Self.queries(words, after: after, before: before) {
            let found: Found = try await client.call("search_files", Search(
                query: query, pageSize: min(limit, 50), orderBy: words.isEmpty ? "modifiedTime desc" : nil))
            files = found.files ?? []
            if !files.isEmpty { break }
        }
        let account = await session.credentials?.email ?? ""
        let items = files.compactMap { file in Self.resource(file, account: account).map { (file, $0) } }
        // The snippet says what a file is about, and the answer is often elsewhere in it.
        let texts = await withTaskGroup(of: (String, String).self) { group in
            for (_, item) in items.prefix(3) {
                let id = item.reference.identifier
                group.addTask {
                    let content: Content? = try? await client.call("read_file_content", ["fileId": id])
                    return (id, content?.fileContent ?? "")
                }
            }
            return await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
        }
        try Task.checkCancellation()
        return items.enumerated().map { rank, item in
            let text = String((texts[item.1.reference.identifier] ?? "").prefix(200_000))
            return SearchHit(
                resource: item.1,
                excerpt: text.isEmpty ? item.0.contentSnippet ?? "" : GmailSource.passage(in: text, about: words),
                score: 1 / Double(60 + rank), similarity: nil, matchedKeywords: !words.isEmpty)
        }
    }

    public func resource(_ reference: ResourceReference) async throws -> Resource? {
        let file: File = try await client.call("get_file_metadata", ["fileId": reference.identifier])
        return Self.resource(file, account: reference.account)
    }

    /// Google asks that the kind of file isn't searched for as a word.
    private static let fillers: Set<String> = [
        "google", "drive", "gdrive", "doc", "docs", "sheet", "sheets", "slide", "slides", "spreadsheet", "spreadsheets",
        "presentation", "pdf", "folder", "folders", "latest", "newest", "recent", "last", "says", "say", "much", "many",
    ]

    static func words(_ text: String) -> [String] {
        var seen: Set<String> = []
        return Array(Library.keywords(text).filter { !fillers.contains($0) && seen.insert($0).inserted }.prefix(6))
    }

    /// All the words, then any of them. Words are letters and digits only, so nothing in
    /// a question can end the quotes and add an operator.
    static func queries(_ words: [String], after: Date?, before: Date?) -> [String] {
        let format = Date.ISO8601FormatStyle()
        var filters: [String] = []
        if let after { filters.append("modifiedTime >= '\(after.formatted(format))'") }
        if let before { filters.append("modifiedTime < '\(before.formatted(format))'") }
        // With nothing to look for, this lists the files changed last.
        if words.isEmpty { return [(["trashed = false"] + filters).joined(separator: " and ")] }
        let terms = words.map { "fullText contains '\($0)'" }
        var queries = [(terms + filters).joined(separator: " and ")]
        if terms.count > 1 { queries.append((["(\(terms.joined(separator: " or ")))"] + filters).joined(separator: " and ")) }
        return queries
    }

    static func resource(_ file: File, account: String) -> Resource? {
        guard let id = file.id, file.mimeType != "application/vnd.google-apps.folder" else { return nil }
        var details: [String: String] = [:]
        details["owner"] = file.ownerName
        details["url"] = file.viewUrl.flatMap { LiveLink.checked($0, hosts: ["drive.google.com", "docs.google.com"]) }
        let modified = file.modifiedTime.flatMap(LiveDate.instant)
        return Resource(
            reference: ResourceReference(source: .googleDrive, account: account, identifier: id),
            revision: file.modifiedTime ?? "", kind: .document, title: file.title ?? "(No name)",
            created: modified, modified: modified, details: details)
    }
}

// MARK: - Google Tasks

/// Reads Google Tasks through Google's MCP server. Read-only.
public struct GoogleTasksSource: LiveSource {
    private let session: GoogleSession
    private let client: MCPClient

    public init(session: GoogleSession, transport: any HTTPTransport = SecureTransport()) {
        self.session = session
        client = session.client(for: .googleTasks, transport: transport)
    }

    struct Item: Decodable, Sendable {
        let id, title, description, scheduledDate, scheduledTime, deadlineDate, lastModified, link: String?
        let completed, deleted: Bool?
    }

    private struct List: Encodable {
        struct Filter: Encodable {
            struct Time: Encodable { let property = "SCHEDULED_TIME"; let startDate, endDate: String? }
            let state: String
            let timeFilter: Time?
        }
        let filter: Filter
        let pageSize = 100
    }
    private struct Found: Decodable { let tasks: [Item]? }

    /// The service has no search by words, so open tasks are read and matched here.
    public func search(_ query: String, after: Date?, before: Date?, limit: Int) async throws -> [SearchHit] {
        let asked = Set(Library.keywords(query))
        let wantsDone = !asked.isDisjoint(with: ["done", "completed", "finished"])
        let words = asked.subtracting(Self.fillers)
        var time: List.Filter.Time?
        if after != nil || before != nil {
            // The last day is part of Google's period, and ours ends right before it.
            time = .init(startDate: after.map(Self.day), endDate: before.map { Self.day($0.addingTimeInterval(-1)) })
        }
        let found: Found = try await client.call(
            "list_tasks", List(filter: .init(state: wantsDone ? "ALL" : "UNCOMPLETED", timeFilter: time)))
        let account = await session.credentials?.email ?? ""
        let ranked = (found.tasks ?? []).compactMap { task -> (resource: Resource, notes: String, matches: Int)? in
            guard let resource = Self.resource(task, account: account) else { return nil }
            let text = "\(resource.title) \(task.description ?? "")".lowercased()
            return (resource, task.description ?? "", words.count { text.contains($0) })
        }
        // "What do I still have to do?" has no words to match, and asks for all of them.
        let kept = words.isEmpty || time != nil ? ranked : ranked.filter { $0.matches > 0 }
        return kept.sorted {
            ($1.matches, $0.resource.created ?? .distantFuture) < ($0.matches, $1.resource.created ?? .distantFuture)
        }.prefix(limit).enumerated().map { rank, item in
            SearchHit(
                resource: item.resource, excerpt: String(item.notes.prefix(650)), score: 1 / Double(60 + rank),
                similarity: nil, matchedKeywords: item.matches > 0)
        }
    }

    public func resource(_ reference: ResourceReference) async throws -> Resource? {
        let task: Item = try await client.call("get_task", ["taskId": reference.identifier])
        return Self.resource(task, account: reference.account)
    }

    private static let fillers: Set<String> = [
        "google", "task", "tasks", "todo", "todos", "list", "lists", "do", "due", "still", "need", "open", "left", "done",
        "completed", "finished", "today", "tomorrow", "yesterday", "week", "month", "next", "last", "there", "remind", "reminders",
    ]

    private static func day(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
    }

    static func resource(_ task: Item, account: String) -> Resource? {
        guard let id = task.id, task.deleted != true else { return nil }
        let day = task.scheduledDate ?? task.deadlineDate
        let due = day.flatMap { day in
            task.scheduledDate == nil ? nil : task.scheduledTime.flatMap { LiveDate.instant("\(day)T\($0)", in: .current) }
        } ?? day.flatMap(LiveDate.day)
        var details: [String: String] = [:]
        details["notes"] = task.description
        details["completed"] = task.completed == true ? "true" : nil
        details["url"] = task.link.flatMap { LiveLink.checked($0, hosts: ["tasks.google.com", "calendar.google.com"]) }
        return Resource(
            reference: ResourceReference(source: .googleTasks, account: account, identifier: id),
            revision: task.lastModified ?? "", kind: .task, title: task.title ?? "(No title)", created: due, details: details)
    }
}

// MARK: - Google Contacts

/// Looks up names and email addresses through Google's MCP server. Read-only.
public struct GoogleContactsSource: LiveSource {
    private let session: GoogleSession
    private let client: MCPClient

    public init(session: GoogleSession, transport: any HTTPTransport = SecureTransport()) {
        self.session = session
        client = session.client(for: .googleContacts, transport: transport)
    }

    struct Contact: Decodable, Hashable, Sendable { let name, email: String? }
    private struct Search: Encodable { let query: String; let maxResults: Int }
    private struct Found: Decodable { let results: [Contact]? }

    private func find(_ query: String, limit: Int) async throws -> [Contact] {
        let found: Found = try await client.call("search_contacts", Search(query: query, maxResults: min(limit, 30)))
        return found.results ?? []
    }

    public func check() async throws { _ = try await find("a", limit: 1) }

    /// The words together, then one by one: "Ana Ruiz work" finds nobody as a whole.
    public func search(_ query: String, after: Date?, before: Date?, limit: Int) async throws -> [SearchHit] {
        let words = Library.keywords(query).filter { !Self.fillers.contains($0) }.prefix(4)
        guard !words.isEmpty else { return [] }
        var found = try await find(words.joined(separator: " "), limit: limit)
        if found.isEmpty, words.count > 1 {
            for word in words { found += try await find(word, limit: limit) }
        }
        let account = await session.credentials?.email ?? ""
        var seen: Set<Contact> = []
        return found.filter { seen.insert($0).inserted }.compactMap { Self.resource($0, account: account) }
            .prefix(limit).enumerated().map { rank, contact in
                SearchHit(resource: contact, excerpt: "", score: 1 / Double(60 + rank), similarity: nil, matchedKeywords: true)
            }
    }

    public func resource(_ reference: ResourceReference) async throws -> Resource? {
        try await find(reference.identifier, limit: 5).first { $0.email == reference.identifier }
            .flatMap { Self.resource($0, account: reference.account) }
    }

    private static let fillers: Set<String> = [
        "google", "contact", "contacts", "email", "emails", "mail", "address", "addresses", "phone", "number", "whose", "name",
    ]

    static func resource(_ contact: Contact, account: String) -> Resource? {
        guard let email = contact.email, !email.isEmpty else { return nil }
        let name = contact.name ?? ""
        return Resource(
            reference: ResourceReference(source: .googleContacts, account: account, identifier: email),
            revision: "", kind: .contact, title: name.isEmpty ? email : name, details: ["email": email])
    }
}
