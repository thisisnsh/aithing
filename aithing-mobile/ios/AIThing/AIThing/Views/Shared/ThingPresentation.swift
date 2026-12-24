import AIThingCore
import SwiftUI

extension ThingContract {
    var symbol: String {
        switch id {
        case .photos: "photo.on.rectangle"
        case .files: "folder"
        case .calendar: "calendar"
        case .mail: "envelope"
        default: "square.dashed"
        }
    }
}

extension ThingStatus {
    var label: String {
        switch self {
        case .off: "Off"
        case .needsAccess: "Needs access"
        case .blocked: "No access"
        case .partial: "Partial access"
        case .ready: "Access allowed"
        }
    }

    /// Paired with the label everywhere, so color never carries meaning alone.
    var tint: Color {
        switch self {
        case .off: .secondary
        case .needsAccess, .blocked, .partial: .orange
        case .ready: .green
        }
    }
}

extension SourceKind {
    var name: String {
        switch self {
        case .photos: "Photo Library"
        case .files: "Folders"
        case .nativeCalendar: "iPhone Calendars"
        case .gmail: "Gmail"
        case .googleCalendar: "Google Calendar"
        }
    }
}

struct ThingRow: View {
    let thing: ThingContract
    let status: ThingStatus

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(thing.name)
                Text(status.label)
                    .font(.subheadline)
                    .foregroundStyle(status.tint)
            }
        } icon: {
            Image(systemName: thing.symbol)
                .foregroundStyle(.tint)
        }
        .accessibilityElement(children: .combine)
    }
}
