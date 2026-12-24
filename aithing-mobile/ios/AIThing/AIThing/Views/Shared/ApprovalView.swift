import AIThingCore
import SwiftUI

/// Shows exactly what a change would do, and does it only when the button is pressed.
struct ApprovalView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(\.dismiss) private var dismiss
    let title: String
    let reason: String?
    /// Photos to choose from. Those in the draft start out selected.
    let photos: [ResourceReference]
    let onSuccess: () async -> Void

    @State private var draft: ActionDraft
    @State private var selected: Set<ResourceReference>
    @State private var name: String
    @State private var proposal: ActionProposal?
    @State private var problem: String?
    @State private var outcome: ActionRunner.Outcome?
    @State private var isWorking = false
    @State private var didUndo = false

    init(
        title: String, reason: String? = nil, draft: ActionDraft, photos: [ResourceReference] = [],
        onSuccess: @escaping () async -> Void = {}
    ) {
        self.title = title
        self.reason = reason
        self.photos = photos
        self.onSuccess = onSuccess
        _draft = State(initialValue: draft)
        _selected = State(initialValue: Set(draft.targets))
        let key = switch draft.call.tool {
        case .createEvent: "title"
        case .moveFiles: "directory"
        default: "name"
        }
        if case .string(let text)? = draft.call.arguments[key] {
            // Only the new folder's own name can be edited, not where it goes.
            _name = State(initialValue: draft.call.tool == .moveFiles ? text.split(separator: "/").last.map(String.init) ?? "" : text)
        } else {
            _name = State(initialValue: "")
        }
    }

    private var tool: ToolID { draft.call.tool }
    private var isDeletion: Bool { tool == .deletePhotos }
    private var hasName: Bool { [.createAlbum, .renameFile, .createEvent, .moveFiles].contains(tool) }

    var body: some View {
        NavigationStack {
            ThemedForm {
                if let outcome {
                    result(outcome)
                } else {
                    if let reason { Section { Text(reason).foregroundStyle(.secondaryText) } }
                    if hasName {
                        Section(tool == .createEvent ? "Title" : tool == .moveFiles ? "Folder" : "Name") {
                            TextField("Name", text: $name).submitLabel(.done)
                        }
                    }
                    if tool == .createEvent || tool == .updateEvent { EventTimes(draft: $draft) }
                    if let span { spanPicker(span) }
                    if tool == .moveFiles {
                        Section {
                            ForEach(draft.targets, id: \.self) { file in
                                Toggle(file.identifier.split(separator: "/").last.map(String.init) ?? "", isOn: Binding(
                                    get: { selected.contains(file) },
                                    set: { if $0 { selected.insert(file) } else { selected.remove(file) } }))
                            }
                        } header: { Text("\(selected.count) of \(draft.targets.count) selected") }
                    }
                    if !photos.isEmpty {
                        Section {
                            PhotoPickerGrid(photos: photos, selected: $selected).tipSpot(.changeItems)
                        } header: {
                            Text("\(selected.count) of \(photos.count) selected")
                        } footer: {
                            Text(isDeletion ? "Selected photos will be deleted." : "Tap a photo to include it or leave it out.")
                        }
                    }
                    Section("What will happen") {
                        if let problem {
                            Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                        }
                        if let proposal {
                            Text(proposal.effect).tipSpot(.changeEffect)
                        } else if problem == nil {
                            ProgressView()
                        }
                    }
                    if model.settings.autonomy != .approveAndAct {
                        Section {
                            Text("Changes are turned off. You can allow them in Settings.")
                                .foregroundStyle(.secondaryText)
                        }
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if outcome == nil {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(verb, role: isDeletion ? .destructive : nil, action: approve)
                            .disabled(proposal == nil || isWorking || model.settings.autonomy != .approveAndAct)
                            .tipSpot(.changeConfirm)
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
            }
            .interactiveDismissDisabled(isWorking)
            .task(id: current) { await preview() }
        }
        .tips(.change, isAvailable: proposal != nil && outcome == nil && !isWorking)
    }

    private var verb: String {
        switch tool {
        case .deletePhotos: "Delete"
        case .renameFile: "Rename"
        case .moveFile, .moveFiles, .updateEvent: "Move"
        case .createAlbum: "Create"
        default: "Add"
        }
    }

    /// Set for a repeating event.
    private var span: EventSpan? {
        guard tool == .updateEvent, case .string(let value)? = draft.call.arguments["span"] else { return nil }
        return EventSpan(rawValue: value)
    }

    private func spanPicker(_ span: EventSpan) -> some View {
        Section {
            Picker("Repeats", selection: Binding(get: { span }, set: { value in
                var arguments = draft.call.arguments
                arguments["span"] = .string(value.rawValue)
                draft = ActionDraft(call: ToolCall(tool: tool, arguments: arguments), targets: draft.targets)
            })) {
                Text("Only This Event").tag(EventSpan.this)
                Text("This and Later Events").tag(EventSpan.future)
                Text("All Events").tag(EventSpan.all)
            }
        } header: { Text("Change") }
    }

    /// The draft with the user's edits.
    private var current: ActionDraft {
        var arguments = draft.call.arguments
        var targets = draft.targets
        if !photos.isEmpty {
            targets = photos.filter(selected.contains)
            arguments["photos"] = .strings(targets.map(\.identifier))
        }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        switch tool {
        case .createAlbum: arguments["name"] = .string(name)
        case .renameFile: arguments["name"] = .string(Organizer.sanitizedFileName(name))
        case .createEvent: arguments["title"] = .string(name)
        case .moveFiles:
            targets = draft.targets.filter(selected.contains)
            arguments["files"] = .strings(targets.map(\.identifier))
            if case .string(let path)? = arguments["directory"] {
                let parent = FileMoves.directory(of: path), folder = Organizer.sanitizedFileName(name)
                arguments["directory"] = .string(parent.isEmpty ? folder : "\(parent)/\(folder)")
            }
        default: break
        }
        return ActionDraft(call: ToolCall(tool: tool, arguments: arguments), targets: targets)
    }

    private func preview() async {
        proposal = nil
        problem = nil
        if hasName, name.allSatisfy(\.isWhitespace) {
            problem = "Enter a name."
            return
        }
        if !photos.isEmpty, selected.isEmpty {
            problem = "Select at least one photo."
            return
        }
        if tool == .moveFiles, selected.isEmpty {
            problem = "Select at least one file."
            return
        }
        do {
            let result = try await services.actions.proposal(for: current)
            if !Task.isCancelled { proposal = result }
        } catch {
            if !Task.isCancelled { problem = error.localizedDescription }
        }
    }

    private func approve() {
        guard let proposal else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                let result = try await services.actions.approve(
                    proposal, draft: current, autonomy: model.settings.autonomy, scope: model.scope)
                outcome = result
                if result.outcome != .failed { await onSuccess() }
                services.analyze(.automatic)
            } catch ActionRefusal.changedSinceApproval, ActionRefusal.expired {
                await preview()
                problem = problem ?? "This changed while you were looking at it. Check it again."
            } catch let refusal as ActionRefusal {
                problem = refusal == .autonomyForbidsActions ? "Changes are turned off." : "This change isn’t allowed right now."
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    @ViewBuilder private func result(_ outcome: ActionRunner.Outcome) -> some View {
        Section {
            Label(outcome.message, systemImage: outcome.outcome == .succeeded ? "checkmark.circle" : "exclamationmark.triangle")
                .foregroundStyle(outcome.outcome == .succeeded ? .green : .orange)
        }
        if let undo = outcome.undo, !didUndo {
            Section {
                Button("Undo") {
                    isWorking = true
                    Task {
                        defer { isWorking = false }
                        do {
                            // Pressing Undo is the approval for exactly this reversal.
                            let proposal = try await services.actions.proposal(for: undo)
                            self.outcome = try await services.actions.approve(
                                proposal, draft: undo, autonomy: model.settings.autonomy, scope: model.scope)
                            didUndo = true
                            services.analyze(.automatic)
                        } catch {
                            self.outcome = ActionRunner.Outcome(
                                message: "Couldn’t undo. \(error.localizedDescription)", outcome: .failed)
                        }
                    }
                }
                .disabled(isWorking)
            }
        }
    }
}

private struct EventTimes: View {
    @Binding var draft: ActionDraft

    var body: some View {
        Section {
            DatePicker("Starts", selection: date("start"), displayedComponents: isAllDay ? .date : [.date, .hourAndMinute])
            if !isAllDay {
                DatePicker("Ends", selection: date("end"), in: date("start").wrappedValue...)
            }
        }
    }

    private var isAllDay: Bool { draft.call.arguments["allDay"] == .boolean(true) }

    private func date(_ key: String) -> Binding<Date> {
        Binding {
            if case .date(let value)? = draft.call.arguments[key] { value } else { .now }
        } set: { value in
            var arguments = draft.call.arguments
            if key == "start", case .date(let start)? = arguments["start"], case .date(let end)? = arguments["end"] {
                // Keeps the length when the start moves.
                arguments["end"] = .date(value.addingTimeInterval(max(0, end.timeIntervalSince(start))))
            }
            arguments[key] = .date(value)
            draft = ActionDraft(call: ToolCall(tool: draft.call.tool, arguments: arguments), targets: draft.targets)
        }
    }
}

struct PhotoPickerGrid: View {
    let photos: [ResourceReference]
    @Binding var selected: Set<ResourceReference>

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], spacing: 6) {
            ForEach(photos, id: \.self) { photo in
                let isSelected = selected.contains(photo)
                Button {
                    if isSelected { selected.remove(photo) } else { selected.insert(photo) }
                } label: {
                    PhotoThumbnail(identifier: photo.identifier, side: 84)
                        .opacity(isSelected ? 1 : 0.6)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.black.opacity(0.3)))
                                .padding(4)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Photo \((photos.firstIndex(of: photo) ?? 0) + 1)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}
