import AIThingCore
import SwiftUI

extension View {
    /// Asks for access to a source in the way it needs: a system prompt, a folder picker or a
    /// sign-in. `onEnd` runs whatever the answer was.
    func connects(_ source: Binding<SourceKind?>, onEnd: @escaping () -> Void = {}) -> some View {
        modifier(Connecting(source: source, onEnd: onEnd))
    }
}

private struct Connecting: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var source: SourceKind?
    let onEnd: () -> Void
    @State private var isPicking = false
    @State private var account: SourceKind?
    @State private var settingUp: SourceKind?

    func body(content: Content) -> some View {
        content
            .onChange(of: source) { _, new in
                guard let new else { return }
                source = nil
                if new.isLive { account = new }
                else if model.connector(new)?.setup != nil { settingUp = new }
                else if model.connector(new)?.isPicked == true { isPicking = true }
                else {
                    Task {
                        await model.requestAccess(to: new)
                        onEnd()
                    }
                }
            }
            .fileImporter(isPresented: $isPicking, allowedContentTypes: [.folder], allowsMultipleSelection: true) { result in
                do { for url in try result.get() { model.addFolder(.success(url)) } } catch { model.addFolder(.failure(error)) }
                onEnd()
            } onCancellation: { onEnd() }
            .sheet(item: $settingUp, onDismiss: onEnd) { model.connector($0)?.setup?.page() }
            .sheet(item: $account, onDismiss: onEnd) { GoogleConnectView(offered: [$0]) }
    }
}

extension SourceKind: @retroactive Identifiable {
    public var id: Self { self }
}

extension SourceAuthorization {
    var label: String {
        switch self {
        case .notRequested: "Not asked yet"
        case .granted: "Allowed"
        case .limited: "Selected items"
        case .insufficient: "Add only"
        case .denied: "Not allowed"
        case .restricted: "Restricted"
        case .unavailable: "Unavailable"
        }
    }

    /// What stands in the way, and what to do about it. Nil if nothing does.
    var problem: String? {
        switch self {
        case .granted, .notRequested: nil
        case .limited: "Only the items you selected can be used."
        case .insufficient: "It can add events but can’t read them. Allow full access in Settings."
        case .denied: "Access is turned off. You can allow it in Settings."
        case .restricted: "Screen Time or a device profile is blocking access."
        case .unavailable: "This can’t be reached right now."
        }
    }
}

extension ThingStatus {
    var problem: String? {
        switch self {
        case .off, .ready: nil
        case .needsAccess: "Needs access"
        case .blocked: "Access is turned off in Settings"
        case .partial: "Can use only part of it"
        }
    }
}
