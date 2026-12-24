import AIThingCore
import Foundation
import os

/// Downloads model files in the background and keeps partial files for later. Uses
/// Wi-Fi only, because models are large.
final class ModelTransfers: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    static let sessionID = "com.thisisnsh.aithing.models"

    private struct State {
        var received: [String: Int64] = [:]
        var problems: [ModelID: String] = [:]
        var onChange: (@Sendable (ModelID) -> Void)?
        var lastUpdate = ContinuousClock.now
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let staging: URL
    /// Set by the app delegate when iOS wakes the app to finish a download.
    static let backgroundCompletion = OSAllocatedUnfairLock<(@Sendable () -> Void)?>(initialState: nil)

    var onChange: (@Sendable (ModelID) -> Void)? {
        get { state.withLock { $0.onChange } }
        set { state.withLock { $0.onChange = newValue } }
    }

    private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.background(withIdentifier: Self.sessionID)
        configuration.allowsExpensiveNetworkAccess = false
        configuration.sessionSendsLaunchEvents = true
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        return URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }()

    init(staging: URL) {
        self.staging = staging
        super.init()
        _ = session
    }

    func folder(_ id: ModelID) -> URL { staging.appending(path: id.rawValue) }

    private func resumeFile(_ id: ModelID, _ path: String) -> URL {
        staging.appending(path: "resume/\(id.rawValue)/\(path.replacingOccurrences(of: "/", with: "_"))")
    }

    private static func parse(_ task: URLSessionTask) -> (id: ModelID, path: String)? {
        guard let parts = task.taskDescription?.split(separator: "|", maxSplits: 1), parts.count == 2 else { return nil }
        return (ModelID(rawValue: String(parts[0])), String(parts[1]))
    }

    private func tasks(_ id: ModelID) async -> [URLSessionDownloadTask] {
        await session.allTasks.compactMap { $0 as? URLSessionDownloadTask }.filter { Self.parse($0)?.id == id }
    }

    func isActive(_ id: ModelID) async -> Bool { await !tasks(id).isEmpty }

    func hasPartial(_ id: ModelID) -> Bool {
        FileManager.default.fileExists(atPath: folder(id).path(percentEncoded: false))
            || FileManager.default.fileExists(atPath: staging.appending(path: "resume/\(id.rawValue)").path(percentEncoded: false))
    }

    private func size(_ url: URL) -> Int? {
        (try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))[.size]) as? Int
    }

    func isComplete(_ model: CatalogModel) -> Bool {
        model.files.allSatisfy { size(folder(model.id).appending(path: $0.path)) == $0.size }
    }

    func progress(of model: CatalogModel) -> Double {
        let received = state.withLock { $0.received }
        let bytes = model.files.reduce(0.0) { total, file in
            if size(folder(model.id).appending(path: file.path)) == file.size { return total + Double(file.size) }
            return total + Double(min(received["\(model.id.rawValue)|\(file.path)"] ?? 0, Int64(file.size)))
        }
        return bytes / Double(model.downloadSize)
    }

    func start(_ model: CatalogModel) async {
        let active = Set(await tasks(model.id).compactMap { Self.parse($0)?.path })
        for file in model.files where !active.contains(file.path) {
            guard size(folder(model.id).appending(path: file.path)) != file.size else { continue }
            let resume = resumeFile(model.id, file.path)
            let task: URLSessionDownloadTask
            if let data = try? Data(contentsOf: resume) {
                task = session.downloadTask(withResumeData: data)
                try? FileManager.default.removeItem(at: resume)
            } else {
                task = session.downloadTask(with: model.url(for: file))
            }
            task.taskDescription = "\(model.id.rawValue)|\(file.path)"
            task.countOfBytesClientExpectsToReceive = Int64(file.size)
            task.resume()
        }
    }

    func pause(_ id: ModelID) async {
        for task in await tasks(id) {
            guard let path = Self.parse(task)?.path else { continue }
            if let data = await task.cancelByProducingResumeData() { saveResume(data, id, path) }
        }
    }

    private func saveResume(_ data: Data, _ id: ModelID, _ path: String) {
        let url = resumeFile(id, path)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url)
    }

    func discard(_ id: ModelID) async {
        for task in await tasks(id) { task.cancel() }
        try? FileManager.default.removeItem(at: folder(id))
        try? FileManager.default.removeItem(at: staging.appending(path: "resume/\(id.rawValue)"))
        state.withLock { state in
            state.received = state.received.filter { !$0.key.hasPrefix("\(id.rawValue)|") }
            state.problems[id] = nil
        }
    }

    func takeProblem(_ id: ModelID) -> String? { state.withLock { $0.problems.removeValue(forKey: id) } }

    private func changed(_ id: ModelID) { onChange?(id) }

    // MARK: URLSessionDownloadDelegate

    func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
    ) {
        guard let (id, path) = Self.parse(downloadTask) else { return }
        let isDue = state.withLock { state in
            state.received["\(id.rawValue)|\(path)"] = totalBytesWritten
            guard ContinuousClock.now - state.lastUpdate > .milliseconds(300) else { return false }
            state.lastUpdate = .now
            return true
        }
        if isDue { changed(id) }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let (id, path) = Self.parse(downloadTask) else { return }
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            state.withLock { $0.problems[id] = "The model server replied with an error (\(status))." }
            changed(id)
            return
        }
        let destination = folder(id).appending(path: path)
        do {
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: location, to: destination)
        } catch {
            state.withLock { $0.problems[id] = error.localizedDescription }
        }
        changed(id)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        guard let error = error as NSError?, let (id, path) = Self.parse(task) else { return }
        if let data = error.userInfo[NSURLSessionDownloadTaskResumeData] as? Data { saveResume(data, id, path) }
        // Pausing also ends tasks this way.
        guard error.code != NSURLErrorCancelled else { return }
        state.withLock { $0.problems[id] = error.localizedDescription }
        changed(id)
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        let completion = Self.backgroundCompletion.withLock { value in
            defer { value = nil }
            return value
        }
        if let completion { DispatchQueue.main.async(execute: completion) }
    }
}
