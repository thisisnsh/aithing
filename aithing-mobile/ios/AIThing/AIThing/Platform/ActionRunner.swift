import AIThingCore
import Foundation
import Photos

/// The only place that changes the user's photos, files or calendar. Each change is
/// described from the source's current state, approved, checked again and then done.
@MainActor
final class ActionRunner {
    struct Outcome {
        let message: String
        let outcome: ActivityEntry.Outcome
        /// Reverses the change, if the source allows that.
        var undo: ActionDraft?
    }

    enum Problem: Error, LocalizedError {
        case canceled, nothingLeft, albumMissing, eventMissing, eventExists, readOnly, sameTime, seriesDay

        var errorDescription: String? {
            switch self {
            case .canceled: "Nothing was changed."
            case .nothingLeft: "Those items aren’t available anymore."
            case .albumMissing: "That album isn’t available anymore."
            case .eventMissing: "That event has changed or been deleted."
            case .eventExists: "That event is already on your calendar."
            case .sameTime: "Pick another time."
            case .seriesDay: "A repeating event can only move to another time on the same day. Change the day in Calendar, or move only this occurrence."
            case .readOnly: "That calendar can’t be changed."
            }
        }
    }

    private var ledger = ApprovalLedger()
    private let library: Library
    private let calendar: CalendarSource
    private let folders: () -> [AuthorizedFolder]
    private let registry = CapabilityRegistry.standard

    init(library: Library, calendar: CalendarSource, folders: @escaping () -> [AuthorizedFolder]) {
        self.library = library
        self.calendar = calendar
        self.folders = folders
    }

    /// Reads the source and says exactly what would happen. Called for the preview and
    /// again right before the change.
    func proposal(for draft: ActionDraft, id: UUID = UUID()) async throws -> ActionProposal {
        let arguments = draft.call.arguments
        var targets = draft.targets.map(\.identifier)
        var call = draft.call
        let effect: String, revision: String

        switch draft.call.tool {
        case .createAlbum, .addToAlbum, .deletePhotos:
            let assets = PhotoSource.assets(arguments.strings("photos"))
            guard !assets.isEmpty else { throw Problem.nothingLeft }
            targets = assets.map(\.localIdentifier)
            var updated = arguments
            updated["photos"] = .strings(targets)
            call = ToolCall(tool: draft.call.tool, arguments: updated)
            revision = assets.map(PhotoSource.revision).joined(separator: ",")
            let count = assets.count == 1 ? "1 photo" : "\(assets.count) photos"
            switch draft.call.tool {
            case .createAlbum:
                effect = "Create the album “\(arguments.string("name"))” in Photos with \(count)."
            case .addToAlbum:
                guard let album = PhotoSource.album(arguments.string("album")) else { throw Problem.albumMissing }
                effect = "Add \(count) to the album “\(album.localizedTitle ?? "")”."
            default:
                effect = "Delete \(count) from your library, every album, and iCloud Photos on all your devices. "
                    + "They stay in Recently Deleted for up to 30 days."
            }
        case .renameFile, .moveFile:
            let (folder, path) = try target(arguments)
            let destination = try destination(draft.call)
            revision = try await FileSource.withAccess(folder) { root in
                let url = try FileSource.file(path, in: root)
                _ = try FileSource.file(destination, in: root)
                guard let revision = FileSource.revision(url) else {
                    throw FileSource.Problem.missing(url.lastPathComponent)
                }
                return revision
            }
            let name = URL(filePath: path).lastPathComponent
            effect = draft.call.tool == .renameFile
                ? "Rename “\(name)” to “\(URL(filePath: destination).lastPathComponent)” in “\(folder.name)”."
                : "Move “\(name)” to “\(([folder.name] + arguments.string("directory").split(separator: "/").map(String.init)).joined(separator: "/"))”."
        case .moveFiles:
            let folder = try folder(arguments)
            let moves = try self.moves(arguments)
            revision = try await FileSource.withAccess(folder) { root in
                try moves.moves.map { move in
                    let url = try FileSource.file(move.from, in: root), destination = try FileSource.file(move.to, in: root)
                    guard let revision = FileSource.revision(url) else { throw FileSource.Problem.missing(url.lastPathComponent) }
                    guard !FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)) else {
                        throw FileSource.Problem.alreadyExists(destination.lastPathComponent)
                    }
                    return revision
                }.joined(separator: ",")
            }
            effect = moves.effect(in: folder.name)
        case .createEvent:
            let start = try arguments.date("start")
            guard !calendar.exists(title: arguments.string("title"), start: start) else { throw Problem.eventExists }
            let when = arguments["allDay"] == .boolean(true)
                ? start.formatted(date: .complete, time: .omitted) + ", all day"
                : start.formatted(date: .complete, time: .shortened)
            effect = "Add “\(arguments.string("title"))” on \(when) to the calendar “\(calendar.defaultCalendarName ?? "Default")”."
            revision = calendar.defaultCalendarName ?? ""
        case .updateEvent:
            guard let event = calendar.event(arguments.string("event")) else { throw Problem.eventMissing }
            guard event.calendar.allowsContentModifications else { throw Problem.readOnly }
            let from = event.startDate.formatted(date: .abbreviated, time: .shortened)
            let start = try arguments.date("start")
            let to = start.formatted(date: .abbreviated, time: .shortened)
            let end = try arguments.date("end")
            guard start != event.startDate || end != event.endDate else { throw Problem.sameTime }
            let span = EventSpan(rawValue: arguments.string("span")) ?? .this
            guard span == .this || calendar.first(of: event, movingTo: start) != nil else { throw Problem.seriesDay }
            effect = "Move “\(event.title ?? "Event")” from \(from) to \(to)."
                + (event.hasRecurrenceRules ? " " + span.effect : "")
                + (event.hasAttendees ? " Your calendar may notify the other people invited." : "")
            revision = "\(Int(event.lastModifiedDate?.timeIntervalSince1970 ?? 0))"
        default:
            throw ActionRefusal.invalid(.unknownTool(draft.call.tool))
        }
        return ActionProposal(id: id, call: call, targets: targets, effect: effect, sourceRevision: revision)
    }

    /// Call only from the button that shows this proposal's effect.
    func approve(
        _ approved: ActionProposal, draft: ActionDraft, autonomy: Autonomy, scope: AccessScope
    ) async throws -> Outcome {
        ledger.approve(approved)
        let current = try await proposal(for: draft, id: approved.id)
        try ledger.consume(current, autonomy: autonomy, registry: registry, scope: scope)
        let source = registry.source(of: current.call.tool)
        // What came from Google isn't kept, so the record leaves out what the change was about.
        let origin = draft.targets.first { $0.source.isLive }?.source
        do {
            let outcome = try await perform(current)
            try? await library.record(ActivityEntry(
                kind: .action, outcome: outcome.outcome,
                summary: origin == nil ? outcome.message : "Added an event found in Google to your calendar.",
                detail: origin == nil ? current.effect : nil,
                tools: [current.call.tool], sources: [source, origin].compactMap(\.self)))
            return outcome
        } catch let error as PHPhotosError where error.code == .userCancelled {
            // The user said no in the confirmation that iOS adds.
            throw Problem.canceled
        } catch {
            try? await library.record(ActivityEntry(
                kind: .action, outcome: .failed, summary: "Couldn’t finish: \(error.localizedDescription)",
                detail: origin == nil ? current.effect : nil, tools: [current.call.tool], sources: [source].compactMap(\.self)))
            throw error
        }
    }

    func revokeAll() { ledger.revokeAll() }

    private func perform(_ proposal: ActionProposal) async throws -> Outcome {
        let arguments = proposal.call.arguments
        switch proposal.call.tool {
        case .createAlbum:
            let assets = PhotoSource.assets(proposal.targets)
            let id = try await PhotoSource.createAlbum(arguments.string("name"), assets)
            return try added(assets, to: id, verb: "Created")
        case .addToAlbum:
            let assets = PhotoSource.assets(proposal.targets)
            guard let album = PhotoSource.album(arguments.string("album")) else { throw Problem.albumMissing }
            try await PhotoSource.add(assets, to: album)
            return try added(assets, to: album.localIdentifier, verb: "Updated")
        case .deletePhotos:
            try await PhotoSource.delete(PhotoSource.assets(proposal.targets))
            let left = PhotoSource.assets(proposal.targets).count
            let gone = proposal.targets.count - left
            try await library.remove(proposal.targets.filter { id in PhotoSource.assets([id]).isEmpty }.map(PhotoSource.reference))
            return Outcome(
                message: "Moved \(gone) \(gone == 1 ? "photo" : "photos") to Recently Deleted" + (left > 0 ? ". \(left) couldn’t be deleted." : "."),
                outcome: left == 0 ? .succeeded : gone > 0 ? .partial : .failed)
        case .renameFile, .moveFile:
            let (folder, path) = try target(arguments)
            let destination = try destination(proposal.call)
            try await FileSource.withAccess(folder) { root in
                try FileSource.move(try FileSource.file(path, in: root), to: try FileSource.file(destination, in: root))
            }
            let old = ResourceReference(source: .files, account: folder.id.uuidString, identifier: path)
            let new = ResourceReference(source: .files, account: folder.id.uuidString, identifier: destination)
            try await library.remove([old])
            let undo = proposal.call.tool == .renameFile
                ? ActionDraft.rename(new, to: URL(filePath: path).lastPathComponent)
                : ActionDraft.move(new, to: FileMoves.directory(of: path))
            return Outcome(
                message: proposal.call.tool == .renameFile
                    ? "Renamed to “\(URL(filePath: destination).lastPathComponent)”." : "Moved “\(URL(filePath: path).lastPathComponent)”.",
                outcome: .succeeded, undo: undo)
        case .moveFiles:
            let folder = try folder(arguments)
            var moves = try self.moves(arguments)
            try await FileSource.withAccess(folder) { root in
                for move in moves.moves {
                    do {
                        try FileSource.move(try FileSource.file(move.from, in: root), to: try FileSource.file(move.to, in: root))
                        moves.record(move, nil)
                    } catch { moves.record(move, error) }
                }
            }
            func reference(_ path: String) -> ResourceReference {
                ResourceReference(source: .files, account: folder.id.uuidString, identifier: path)
            }
            try await library.remove(moves.moved.map { reference($0.from) })
            // One undo can bring files back to one folder only.
            let origins = Set(moves.moved.map { FileMoves.directory(of: $0.from) })
            return Outcome(
                message: moves.message, outcome: moves.outcome,
                undo: origins.count == 1 ? .move(moves.moved.map { reference($0.to) }, together: origins.first!) : nil)
        case .createEvent:
            let start = try arguments.date("start")
            let id = try calendar.create(
                title: arguments.string("title"), start: start, end: try arguments.date("end"),
                isAllDay: arguments["allDay"] == .boolean(true), notes: arguments["notes"].flatMap {
                    if case .string(let text) = $0 { text } else { nil }
                })
            guard calendar.event(id) != nil else { throw Problem.eventMissing }
            return Outcome(message: "Added “\(arguments.string("title"))” to your calendar.", outcome: .succeeded)
        case .updateEvent:
            let id = arguments.string("event")
            guard let event = calendar.event(id) else { throw Problem.eventMissing }
            let (oldStart, oldEnd) = (event.startDate!, event.endDate!)
            let start = try arguments.date("start")
            let title = event.title ?? "Event"
            let account = event.calendar.calendarIdentifier
            let span = EventSpan(rawValue: arguments.string("span"))
            let newID = try calendar.reschedule(event, start: start, end: try arguments.date("end"), span: span ?? .this)
            // Read back instead of assuming that it worked (XT-06).
            guard calendar.event(newID) != nil else { throw Problem.eventMissing }
            let reference = ResourceReference(source: .nativeCalendar, account: account, identifier: newID)
            return Outcome(
                message: "Moved “\(title)”.", outcome: .succeeded,
                undo: .moveEvent(reference, start: oldStart, end: oldEnd, span: span))
        default:
            throw ActionRefusal.invalid(.unknownTool(proposal.call.tool))
        }
    }

    /// Reads the album back instead of assuming the change worked (XT-06).
    private func added(_ assets: [PHAsset], to id: String, verb: String) throws -> Outcome {
        guard let album = PhotoSource.album(id) else { throw Problem.albumMissing }
        let count = PhotoSource.count(in: album, of: assets)
        return Outcome(
            message: "\(verb) “\(album.localizedTitle ?? "")” with \(count) of \(assets.count) photos.",
            outcome: count == assets.count ? .succeeded : count > 0 ? .partial : .failed)
    }

    private func folder(_ arguments: [String: ArgumentValue]) throws -> AuthorizedFolder {
        guard let folder = folders().first(where: { $0.id.uuidString == arguments.string("folder") }) else {
            throw FileSource.Problem.folderUnavailable
        }
        return folder
    }

    private func target(_ arguments: [String: ArgumentValue]) throws -> (AuthorizedFolder, String) {
        (try folder(arguments), arguments.string("file"))
    }

    private func moves(_ arguments: [String: ArgumentValue]) throws -> FileMoves {
        let directory = arguments.string("directory").split(separator: "/")
        guard !directory.contains(where: { $0.hasPrefix(".") }) else { throw FileSource.Problem.outsideFolder }
        return try FileMoves(arguments.strings("files"), to: directory.joined(separator: "/"))
    }

    private func destination(_ call: ToolCall) throws -> String {
        let path = call.arguments.string("file")
        if call.tool == .renameFile {
            let name = call.arguments.string("name")
            guard !name.isEmpty, !name.contains("/"), !name.hasPrefix(".") else { throw FileSource.Problem.outsideFolder }
            let directory = FileMoves.directory(of: path)
            return directory.isEmpty ? name : "\(directory)/\(name)"
        }
        let directory = call.arguments.string("directory").split(separator: "/")
        guard !directory.contains(where: { $0.hasPrefix(".") }) else { throw FileSource.Problem.outsideFolder }
        return (directory + [Substring(URL(filePath: path).lastPathComponent)]).joined(separator: "/")
    }
}

private extension [String: ArgumentValue] {
    func string(_ key: String) -> String {
        if case .string(let value)? = self[key] { value } else { "" }
    }

    func strings(_ key: String) -> [String] {
        if case .strings(let value)? = self[key] { value } else { [] }
    }

    func date(_ key: String) throws -> Date {
        if case .date(let value)? = self[key] { return value }
        throw CocoaError(.coderInvalidValue)
    }
}
