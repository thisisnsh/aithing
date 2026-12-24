import AIThingCore
import SwiftUI

/// Everything the Things can do, for one of the user's own.
struct FeaturePicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let add: (ThingFeature) -> Void

    var body: some View {
        SheetPage(title: "Add a feature", detail: "It becomes a part of your Thing, with your own items.") {
            ForEach(Array(Things.registry.modules.enumerated()), id: \.element.id) { _, module in
                let thing = module.contract
                Text(thing.name).font(.subheadline.weight(.semibold)).padding(.top, 14).padding(.bottom, 8).accessibilityAddTraits(.isHeader)
                CardGroup {
                    ForEach(module.features.filter(\.isPickable)) { feature in
                        Button {
                            add(feature)
                            dismiss()
                        } label: { LinkRow(title: feature.name, value: problem(thing, feature), symbol: feature.symbol, hasChevron: false) }
                            .buttonStyle(.row)
                    }
                }
            }
        }
    }

    private func problem(_ thing: ThingContract, _ feature: ThingFeature) -> String? {
        if !model.isEnabled(thing) { return "Off" }
        return feature.sources.isDisjoint(with: model.scope.readableSources) ? "Needs access" : nil
    }
}

/// A picked feature in the editor: only the settings it needs, and what it finds with them.
struct FeatureCard: View {
    @Environment(Services.self) private var services
    @Binding var picked: CustomThing.Feature
    let isFirst: Bool
    let isLast: Bool
    let move: (Int) -> Void
    let remove: () -> Void
    @State private var found: Found?

    /// What the settings found, and for which of them.
    private struct Found {
        let picked: CustomThing.Feature
        /// Nil if it's only looked up when the Thing runs.
        let items: [ResourceReference]?
        let failure: String?
    }

    var body: some View {
        let known = Things.registry.feature(picked.feature)
        VStack(alignment: .leading, spacing: 0) {
            CardGroup {
                ItemRow(
                    title: known?.feature.name ?? "Not available", detail: known?.thing.name ?? "This version of AI Thing doesn’t have it. It’s kept for later.",
                    leading: IconTile(symbol: known?.feature.symbol ?? "questionmark")
                ) { options }
                if let known {
                    ForEach(known.feature.settings, id: \.self) { setting($0, known.feature) }
                    if known.feature.sources.count > 1 { sources(known.feature) }
                }
            }
            if known != nil { preview.padding(.top, 10) }
        }
        .task(id: picked) {
            guard known != nil else { return }
            // While words are being typed, only the last ones count.
            if found != nil { guard (try? await Task.sleep(for: .milliseconds(500))) != nil else { return } }
            let wanted = picked
            var next = Found(picked: wanted, items: nil, failure: nil)
            do { next = Found(picked: wanted, items: try await services.preview(wanted), failure: nil) }
            catch { next = Found(picked: wanted, items: [], failure: error.localizedDescription) }
            if !Task.isCancelled { found = next }
        }
    }

    private var options: some View {
        Menu("Options", systemImage: "ellipsis") {
            if !isFirst { Button("Move Up", systemImage: "arrow.up") { move(-1) } }
            if !isLast { Button("Move Down", systemImage: "arrow.down") { move(1) } }
            Button("Remove", systemImage: "trash", role: .destructive, action: remove)
        }
        .labelStyle(.iconOnly).foregroundStyle(.ink).frame(minWidth: 44, minHeight: 44).contentShape(.rect)
    }

    @ViewBuilder private func setting(_ setting: ThingFeature.Setting, _ feature: ThingFeature) -> some View {
        switch setting {
        case .words(let isOptional):
            TextField(isOptional ? "Words, if you like" : "Words to look for", text: $picked.words, prompt: Text(isOptional ? "Words, if you like" : "Words to look for").foregroundStyle(.secondaryText))
                .frame(minHeight: 52)
        case .period:
            let isAhead = picked.sources(of: feature).contains(where: \.isCalendar)
            choice("Period", value: name(picked.days, isAhead)) {
                Picker("Period", selection: $picked.days) {
                    ForEach([nil] + Engine.thingPeriods.map(Optional.some), id: \.self) { Text(name($0, isAhead)).tag($0) }
                }
            }
        case .choice(let name, let choices):
            choice(name, value: choices.first { $0.id == picked.choice }?.name ?? "All") {
                Picker(name, selection: $picked.choice) {
                    Text("All").tag(String?.none)
                    ForEach(choices) { Text($0.name).tag(Optional($0.id)) }
                }
            }
        }
    }

    private func sources(_ feature: ThingFeature) -> some View {
        let chosen = picked.sources(of: feature)
        return choice("Looks in", value: chosen.isEmpty ? "Nothing" : chosen.map(\.name).sorted().formatted(.list(type: .and))) {
            ForEach(SourceKind.allCases.filter(feature.sources.contains), id: \.self) { source in
                Toggle(source.name, systemImage: source.symbol, isOn: Binding(
                    get: { chosen.contains(source) }, set: { picked.choose($0 ? chosen.union([source]) : chosen.subtracting([source]), of: feature) }))
            }
        }
    }

    private func choice(_ title: String, value: String, @ViewBuilder content: () -> some View) -> some View {
        Menu { content() } label: {
            HStack(spacing: 8) {
                Text(title).frame(maxWidth: .infinity, alignment: .leading)
                Text(value).foregroundStyle(.secondaryText).multilineTextAlignment(.trailing)
                Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(.secondaryText).accessibilityHidden(true)
            }
            .foregroundStyle(.ink).frame(minHeight: 52).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityLabel(title).accessibilityValue(value)
    }

    private func name(_ days: Int?, _ isAhead: Bool) -> String {
        guard let days else { return "Any time" }
        return days == 1 ? (isAhead ? "Next day" : "Last day") : "\(isAhead ? "Next" : "Last") \(days) days"
    }

    @ViewBuilder private var preview: some View {
        if let known = Things.registry.feature(picked.feature), known.feature.needsWords(picked), picked.words.allSatisfy(\.isWhitespace) {
            Text("Type a few words to see what it finds.").font(.footnote).foregroundStyle(.secondaryText)
        } else if let found {
            if let items = found.items { FeatureResult(picked: found.picked, items: items, failure: found.failure) }
            else { Text("Google is only searched when you run it.").font(.footnote).foregroundStyle(.secondaryText) }
        } else { LoadingRow("Looking") }
    }
}

#Preview("Picker") { FeaturePicker { _ in }.previewed() }
#Preview("Picker, dark") { FeaturePicker { _ in }.previewed().preferredColorScheme(.dark) }
#Preview("Cards") {
    @Previewable @State var thing = PreviewData.receipts
    Page(title: "Features") {
        VStack(spacing: 22) { ForEach($thing.features) { FeatureCard(picked: $0, isFirst: false, isLast: false, move: { _ in }, remove: {}) } }
    }
    .previewed()
}
