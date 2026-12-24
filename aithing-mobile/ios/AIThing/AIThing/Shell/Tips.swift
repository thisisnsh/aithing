import AIThingCore
import SwiftUI

/// Where the controls are, on whatever screen. UIKit markers also find buttons in a navigation
/// bar, which lies outside the SwiftUI layout that holds the tip.
@MainActor @Observable
final class TipTargets {
    private let markers = NSHashTable<TipMarkerView>.weakObjects()

    fileprivate func register(_ marker: TipMarkerView) { markers.add(marker) }

    /// The visible part of a control, in the coordinates of the screen's own view.
    fileprivate func frame(of spot: TipSpot, in canvas: UIView?) -> CGRect? {
        guard let canvas, let window = canvas.window else { return nil }
        var top: CGRect?
        for marker in markers.allObjects where marker.spot == spot && marker.window === window {
            guard let visible = marker.visibleFrame(in: window) else { continue }
            var frame = canvas.convert(visible, from: window).intersection(canvas.bounds)
            guard !frame.isNull, frame.width > 4, frame.height > 4 else { continue }
            // Points at the top of something large, such as a grid of photos.
            frame.size.height = min(frame.height, 160)
            if top.map({ frame.minY < $0.minY }) ?? true { top = frame }
        }
        return top
    }

    fileprivate func visible(in canvas: UIView?) -> Set<TipSpot> { Set(TipSpot.allCases.filter { frame(of: $0, in: canvas) != nil }) }
}

extension View {
    /// Marks the control that a tip points at.
    func tipSpot(_ spot: TipSpot) -> some View { modifier(TipSpotModifier(spot: spot)) }

    /// Shows this screen's tips once each. Set `isAvailable` to false while something covers it.
    func tips(_ page: TipPage, isAvailable: Bool = true) -> some View {
        modifier(TipsModifier(page: page, isAvailable: isAvailable))
    }
}

private struct TipSpotModifier: ViewModifier {
    @Environment(TipTargets.self) private var targets: TipTargets?
    let spot: TipSpot

    func body(content: Content) -> some View {
        content.background {
            if let targets {
                TipMarker(spot: spot, targets: targets).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
}

private struct TipMarker: UIViewRepresentable {
    let spot: TipSpot
    let targets: TipTargets

    func makeUIView(context: Context) -> TipMarkerView {
        let view = TipMarkerView()
        view.isUserInteractionEnabled = false
        targets.register(view)
        return view
    }

    func updateUIView(_ view: TipMarkerView, context: Context) { view.spot = spot }
}

private final class TipMarkerView: UIView {
    var spot: TipSpot?

    func visibleFrame(in window: UIWindow) -> CGRect? {
        guard !bounds.isEmpty else { return nil }
        var frame = convert(bounds, to: window).intersection(window.bounds)
        for view in sequence(first: self as UIView, next: \.superview) {
            if view.isHidden || view.alpha < 0.05 { return nil }
            if view.clipsToBounds { frame = frame.intersection(view.convert(view.bounds, to: window)) }
        }
        return frame.isNull ? nil : frame
    }
}

/// Covers the same area as the tips, to convert positions into their coordinates.
private struct TipCanvas: UIViewRepresentable {
    @MainActor final class Holder { weak var view: UIView? }

    let holder: Holder

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        holder.view = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}
}

private struct TipsModifier: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    let page: TipPage
    let isAvailable: Bool
    @Environment(TipTargets.self) private var targets: TipTargets?
    @State private var canvas = TipCanvas.Holder()
    @State private var queue: TipQueue?
    @State private var visit = 0

    private var canShow: Bool { isAvailable }

    private struct Trigger: Equatable {
        let canShow: Bool
        /// Replaying clears what was seen, which starts the tips again.
        let isFresh: Bool
        let visit: Int
    }

    func body(content: Content) -> some View {
        content
            .overlay {
                ZStack {
                    TipCanvas(holder: canvas).allowsHitTesting(false).accessibilityHidden(true)
                    if let queue, let targets, canShow {
                        GeometryReader { geometry in
                            TipOverlay(queue: $queue, tip: queue.current, targets: targets, canvas: canvas, room: geometry.size)
                        }
                        .task(id: queue.current.id) {
                            Usage.log(.tipSeen(page.usage))
                            model.update { $0.seenTips.insert(queue.current.key) }
                        }
                    }
                }
                // Controls in the bar count too.
                .ignoresSafeArea(.container)
            }
            .task(id: Trigger(canShow: canShow && scenePhase == .active, isFresh: model.settings.seenTips.isEmpty, visit: visit)) {
                guard canShow, scenePhase == .active, queue == nil else { return }
                // Lets a transition, the keyboard or a closing sheet finish.
                try? await Task.sleep(for: .milliseconds(650))
                guard !Task.isCancelled, queue == nil else { return }
                queue = TipQueue(page, seen: model.settings.seenTips, visible: targets?.visible(in: canvas.view) ?? [])
            }
            .onAppear { visit += 1 }
            .onDisappear { queue = nil }
    }
}

/// Puts the card above or below the control, wherever there is more room.
private struct TipPlacement: Layout {
    static let arrow: CGFloat = 10
    private static let inset: CGFloat = 20
    /// To the tip of the arrow, which is part of the card.
    private static let gap: CGFloat = 4

    let room: CGSize
    let anchor: CGRect

    private var above: CGFloat { anchor.minY - Self.gap }
    private var below: CGFloat { anchor.maxY + Self.gap }
    var pointsDown: Bool { above > room.height - below }
    private var maxHeight: CGFloat { max(0, (pointsDown ? above : room.height - below) - Self.inset) }
    private var width: CGFloat { max(0, min(310, room.width - 2 * Self.inset)) }
    private var leading: CGFloat { min(max(Self.inset, anchor.midX - width / 2), max(Self.inset, room.width - width - Self.inset)) }
    var arrowX: CGFloat { min(max(20, anchor.midX - leading), max(20, width - 20)) }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { room }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let card = subviews.first else { return }
        let height = min(card.sizeThatFits(ProposedViewSize(width: width, height: nil)).height, maxHeight)
        card.place(
            at: CGPoint(x: bounds.minX + leading, y: bounds.minY + (pointsDown ? above - height : below)), anchor: .topLeading,
            proposal: ProposedViewSize(width: width, height: height))
    }
}

/// The card with its arrow, both within the frame.
private struct TipBubble: Shape {
    let arrowX: CGFloat
    let pointsDown: Bool

    func path(in frame: CGRect) -> Path {
        var rect = frame
        rect.size.height -= TipPlacement.arrow
        if !pointsDown { rect.origin.y += TipPlacement.arrow }
        let edge = pointsDown ? rect.maxY : rect.minY, direction: CGFloat = pointsDown ? 1 : -1
        var arrow = Path()
        // Starts a point inside the body, so no line shows between them.
        arrow.move(to: CGPoint(x: arrowX - 10, y: edge - direction))
        arrow.addLine(to: CGPoint(x: arrowX, y: edge + direction * TipPlacement.arrow))
        arrow.addLine(to: CGPoint(x: arrowX + 10, y: edge - direction))
        arrow.closeSubpath()
        return RoundedRectangle(cornerRadius: 28).path(in: rect).union(arrow)
    }
}

private struct TipOverlay: View {
    @Binding var queue: TipQueue?
    let tip: Tip
    let targets: TipTargets
    let canvas: TipCanvas.Holder
    let room: CGSize
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme
    @State private var anchor: CGRect?
    @AccessibilityFocusState private var isFocused: Bool

    var body: some View {
        ZStack {
            if let anchor {
                let placement = TipPlacement(room: room, anchor: anchor)
                placement {
                    card
                        .padding(placement.pointsDown ? .bottom : .top, TipPlacement.arrow)
                        .glassEffect(.regular.tint(theme.palette(scheme).background.color.opacity(0.6)), in: TipBubble(arrowX: placement.arrowX, pointsDown: placement.pointsDown))
                        .foregroundStyle(.ink)
                        .transition(.opacity)
                }
            }
        }
        // Follows its control while the screen scrolls, and leaves with it.
        .task(id: tip.id) {
            var misses = 0
            while !Task.isCancelled {
                let frame = targets.frame(of: tip.spot, in: canvas.view)
                if frame != anchor { anchor = frame }
                misses = frame == nil ? misses + 1 : 0
                if misses > 5 { return queue = nil }
                if misses == 0, !isFocused, UIAccessibility.isVoiceOverRunning, anchor != nil, !hasFocused {
                    isFocused = true
                    hasFocused = true
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        .onChange(of: tip.id) { hasFocused = false }
    }

    @State private var hasFocused = false

    private var card: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tip.title).font(.headline).accessibilityAddTraits(.isHeader)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.trailing, 32)
                .accessibilityFocused($isFocused)
            ViewThatFits(in: .vertical) {
                detail
                ScrollView { detail }
            }
            if let queue, queue.count > 1 {
                HStack(spacing: 0) {
                    Text("\(queue.number) of \(queue.count)").font(.footnote).monospacedDigit().foregroundStyle(.secondaryText)
                        .accessibilityLabel("Tip \(queue.number) of \(queue.count)")
                    Spacer()
                    arrow("Previous Tip", "chevron.left", isOn: queue.hasPrevious) { self.queue?.previous() }
                    arrow("Next Tip", "chevron.right", isOn: queue.hasNext) { self.queue?.next() }
                }
                .padding(.trailing, -10).padding(.bottom, -8)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            Button("Close Tips", systemImage: "xmark") {
                Usage.tap("close_tips", on: "tips")
                queue = nil
            }
                .labelStyle(.iconOnly).font(.footnote.weight(.semibold)).foregroundStyle(.secondaryText)
                .frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { queue = nil }
    }

    private var detail: some View {
        Text(tip.detail).font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Both arrows stay in place, dimmed at either end.
    private func arrow(_ label: LocalizedStringKey, _ symbol: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(label, systemImage: symbol, action: action)
            .labelStyle(.iconOnly).fontWeight(.semibold).foregroundStyle(.ink)
            .frame(width: 44, height: 44).contentShape(.rect)
            .disabled(!isOn).opacity(isOn ? 1 : 0.3)
    }
}
