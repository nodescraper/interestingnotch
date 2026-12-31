//
//  ClipboardHistoryWidgetPageView.swift
//  InterestingNotch
//
//  Created by Codex on 2026-07-13.
//  Redesigned content-forward (Paste / Raycast style): the clip's content is the
//  hero, type is shown by a quiet icon + meaningful metadata — never a "Text" label.
//

import SwiftUI
import AppKit

struct ClipboardHistoryWidgetPageView: View {
    let widget: Widget

    @ObservedObject var model: ClipboardHistoryWidgetModel
    @ObservedObject private var favicons = ClipFaviconLoader.shared
    @State private var hoveredItemID: String?
    @State private var copiedValue: String?

    // Horizontal scroll state (manual, so click-drag works without a trackpad).
    @State private var scrollOffset: CGFloat = 0
    @State private var liveDragOffset: CGFloat?
    @State private var dragStartOffset: CGFloat?

    // Memoized content detection so hover-driven re-renders don't re-parse every
    // card (hex/URL parsing per card per frame was the main cost).
    @State private var detailCache: [String: ClipDetail] = [:]

    private let accent = Color.effectiveAccent
    private let cardSpacing: CGFloat = NotchMetrics.gap
    // Cards fill the full height of the drop area; width = height × 1.56
    // (was 1.2, bumped 30% wider so the content has room to breathe).
    private let cardAspect: CGFloat = 1.56

    /// Detail for an item, computed once and reused. Keyed by id (content is
    /// immutable per item, so id is a stable key).
    private func detail(for item: ClipboardHistoryItem) -> ClipDetail {
        if let cached = detailCache[item.id] { return cached }
        let computed = ClipDetail(item: item)
        // Mutating @State during body isn't allowed; schedule the write.
        DispatchQueue.main.async {
            detailCache[item.id] = computed
            // Prune entries for items no longer present (bounded memory).
            if detailCache.count > model.items.count {
                let live = Set(model.items.map(\.id))
                detailCache = detailCache.filter { live.contains($0.key) }
            }
        }
        return computed
    }

    var body: some View {
        if model.items.isEmpty {
            emptyState
        } else {
            GeometryReader { geo in
                // Card fills the full height of the drop area; width is 120%
                // of the height (1:1.2 → width = height × 1.2).
                let cardHeight = geo.size.height
                let cardWidth = cardHeight * cardAspect

                let viewportWidth = geo.size.width
                let contentWidth = totalContentWidth(cardWidth: cardWidth)
                // How far the row can scroll (0 when everything fits).
                let maxOffset = max(0, contentWidth - viewportWidth)

                // Only the cards in view (plus one either side) are built,
                // placed at their real x. A LazyHStack moved with .offset only
                // ever built the cards that started on screen, so scrolling
                // revealed blank space.
                let offset = currentOffset(maxOffset: maxOffset)
                let stride = cardWidth + cardSpacing
                let first = max(0, Int(offset / stride) - 1)
                let last = min(model.items.count, Int((offset + viewportWidth) / stride) + 2)
                HStack(spacing: cardSpacing) {
                    ForEach(model.items[first..<max(first, last)]) { item in
                        historyCard(for: item, cardWidth: cardWidth, cardHeight: cardHeight)
                    }
                }
                .frame(height: cardHeight, alignment: .topLeading)
                .offset(x: CGFloat(first) * stride - offset)
                .frame(width: viewportWidth, height: cardHeight, alignment: .topLeading)
                // Clip a touch wider than the cards so a hovered card's border
                // on the top & bottom edges isn't shaved off by the viewport.
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous).inset(by: -3))
                // Trackpad two-finger scroll / mouse wheel, behind the cards so
                // it catches scroll but never steals clicks from the buttons.
                .background(
                    ScrollCatcher { deltaX, deltaY in
                        let raw = abs(deltaX) > abs(deltaY) ? deltaX : deltaY
                        scrollOffset = min(max(scrollOffset - raw, 0), maxOffset)
                    } onEnded: {}
                )
                // Click-and-drag to scroll. simultaneousGesture (not gesture) so
                // card buttons still receive plain taps; higher threshold so a
                // click isn't mistaken for a drag.
                .simultaneousGesture(
                    DragGesture(minimumDistance: 8)
                        .onChanged { value in
                            if dragStartOffset == nil { dragStartOffset = scrollOffset }
                            let base = dragStartOffset ?? scrollOffset
                            liveDragOffset = min(max(base - value.translation.width, 0), maxOffset)
                        }
                        .onEnded { _ in
                            if let live = liveDragOffset { scrollOffset = live }
                            liveDragOffset = nil
                            dragStartOffset = nil
                        }
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// Total width of all cards + spacing, for a given card width.
    private func totalContentWidth(cardWidth: CGFloat) -> CGFloat {
        let count = CGFloat(model.items.count)
        guard count > 0 else { return 0 }
        return count * cardWidth + (count - 1) * cardSpacing
    }

    /// Live drag offset takes precedence while dragging; else the settled offset.
    private func currentOffset(maxOffset: CGFloat) -> CGFloat {
        let value = liveDragOffset ?? scrollOffset
        return min(max(value, 0), maxOffset)
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(accent)
                .padding(.bottom, 2)

            Text("Nothing copied yet")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)

            Text("Text, links, code, colors, images and files you copy show up here.")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.5))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    // MARK: - Card

    private func historyCard(for item: ClipboardHistoryItem, cardWidth: CGFloat, cardHeight: CGFloat) -> some View {
        let hovered = hoveredItemID == item.id
        let detail = detail(for: item)

        return ZStack(alignment: .topLeading) {
            // Content is the hero — fills the card top-to-bottom.
            VStack(alignment: .leading, spacing: 0) {
                cardHero(for: item, detail: detail)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                // Compact footer: type icon + meta, quiet and out of the way.
                HStack(spacing: 5) {
                    Image(systemName: detail.symbol)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(accent)
                    Text(detail.meta)
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.45))
                        .tracking(0.4)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
            }
            .padding(NotchMetrics.cardPadding)

            // Pin overlays the top-right corner. Rendered above the card and
            // given its own tap so it never triggers the card's restore tap.
            pinButton(for: item)
                .opacity(hovered || item.pinned ? 1 : 0)
                .frame(maxWidth: .infinity, alignment: .topTrailing)
                .padding(9)
        }
        .frame(width: cardWidth, height: cardHeight, alignment: .topLeading)
        .background(cardBackground(for: item, detail: detail, hovered: hovered))
        .clipShape(RoundedRectangle(cornerRadius: NotchMetrics.cardRadius, style: .continuous))
        // ONE hover/border layer, inset just inside the clipped bounds so it
        // reads as an even outline on all four sides.
        .overlay(
            RoundedRectangle(cornerRadius: NotchMetrics.cardRadius, style: .continuous)
                .inset(by: 0.5)
                .strokeBorder(.white.opacity(hovered ? 0.22 : 0.07), lineWidth: 1)
        )
        .animation(.easeOut(duration: 0.15), value: hovered)
        .contentShape(RoundedRectangle(cornerRadius: NotchMetrics.cardRadius, style: .continuous))
        .onTapGesture {
            model.restoreHistoryItem(item)
        }
        .onHover { isHovering in
            hoveredItemID = isHovering ? item.id : (hoveredItemID == item.id ? nil : hoveredItemID)
        }
    }

    // MARK: - Hero content per type

    @ViewBuilder
    private func cardHero(for item: ClipboardHistoryItem, detail: ClipDetail) -> some View {
        switch detail.style {
        case .color(let color):
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(color.color)
                        .frame(width: 38, height: 38)
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(.white.opacity(0.18), lineWidth: 1))
                    Text((item.content ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                // The same color in the other formats; click one to copy it.
                ForEach(color.conversions, id: \.label) { conversion in
                    Button { copyDerived(conversion.value) } label: {
                        HStack(spacing: 6) {
                            Text(conversion.label)
                                .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.4))
                                .frame(width: 24, alignment: .leading)
                            Text(copiedValue == conversion.value ? "Copied" : conversion.value)
                                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(copiedValue == conversion.value ? 1 : 0.75))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Spacer(minLength: 0)
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.35))
                        }
                        .padding(.horizontal, 7)
                        .frame(height: 20)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Copy \(conversion.value)")
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        case .link(let link):
            if favicons.youTubeThumbnail(for: link) != nil {
                // The video thumbnail is the background; keep the title readable at the bottom.
                VStack(alignment: .leading, spacing: 3) {
                    Spacer(minLength: 0)
                    siteRow(link)
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    siteRow(link)
                    if !link.detail.isEmpty {
                        Text(link.detail)
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.55))
                            .lineLimit(3)
                            .truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

        case .image:
            // Background renders the thumbnail; keep the hero empty so the
            // image reads full-bleed behind the footer.
            Color.clear

        case .file(let url):
            HStack(alignment: .top, spacing: 10) {
                Image(nsImage: ClipFileIcon.icon(for: url))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(url.lastPathComponent)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .truncationMode(.middle)
                    Text(Self.displayFolder(of: url))
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(2)
                        .truncationMode(.head)
                }
                Spacer(minLength: 0)
            }

        case .code:
            Text(item.content ?? "")
                .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(7)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))

        case .token(let symbol):
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(accent)
                Text(item.content ?? "")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(3)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        case .text:
            Text(item.previewTitle)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(5)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// Site icon + name, e.g. [▶] YouTube · youtube.com
    private func siteRow(_ link: ClipLink) -> some View {
        HStack(spacing: 8) {
            siteIcon(link)
            VStack(alignment: .leading, spacing: 0) {
                Text(link.site?.name ?? link.host)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if link.site != nil || link.isLocal {
                    Text(link.isLocal ? "Local server" : link.host)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                }
            }
        }
    }

    @ViewBuilder
    private func siteIcon(_ link: ClipLink) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        Group {
            if let icon = favicons.siteIcon(for: link) {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .clipShape(shape)
            } else {
                // Brand color + initial until the real icon arrives (or if it never does).
                shape.fill((link.site?.color ?? .white).opacity(0.22))
                    .overlay {
                        if link.isLocal {
                            Image(systemName: "server.rack")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.8))
                        } else {
                            Text(String((link.site?.name ?? link.host).prefix(1)).uppercased())
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(link.site?.color ?? .white)
                        }
                    }
            }
        }
        .frame(width: 26, height: 26)
    }

    private static func displayFolder(of url: URL) -> String {
        let folder = url.deletingLastPathComponent().path
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if let range = folder.range(of: "/Users/[^/]+", options: .regularExpression), !home.isEmpty {
            return "~" + folder[range.upperBound...]
        }
        return folder
    }

    private func copyDerived(_ value: String) {
        model.copyText(value)
        copiedValue = value
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if copiedValue == value { copiedValue = nil }
        }
    }

    // MARK: - Background per type

    @ViewBuilder
    private func cardBackground(for item: ClipboardHistoryItem, detail: ClipDetail, hovered: Bool) -> some View {
        switch detail.style {
        case .image:
            if let image = item.thumbnailImage {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .overlay(
                        LinearGradient(
                            colors: [.black.opacity(0.15), .black.opacity(hovered ? 0.45 : 0.55)],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
            } else {
                frosted(hovered: hovered)
            }
        case .link(let link):
            if let thumbnail = favicons.youTubeThumbnail(for: link) {
                Image(nsImage: thumbnail)
                    .resizable()
                    .scaledToFill()
                    .overlay(
                        LinearGradient(
                            colors: [.black.opacity(0.1), .black.opacity(hovered ? 0.6 : 0.72)],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
            } else {
                ZStack {
                    frosted(hovered: hovered)
                    if let site = link.site {
                        LinearGradient(colors: [site.color.opacity(0.14), .clear],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                }
            }
        case .color(let color):
            // Faint wash of the color itself behind the card.
            ZStack {
                frosted(hovered: hovered)
                LinearGradient(
                    colors: [color.color.opacity(hovered ? 0.28 : 0.22), color.color.opacity(0.05)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            }
        default:
            frosted(hovered: hovered)
        }
    }

    /// The shared frosted card, brightened a little on hover.
    private func frosted(hovered: Bool) -> some View {
        ZStack {
            WidgetCardBackground()
            Color.white.opacity(hovered ? 0.05 : 0)
        }
    }

    private func pinButton(for item: ClipboardHistoryItem) -> some View {
        Button {
            model.togglePin(for: item.id)
        } label: {
            Image(systemName: item.pinned ? "pin.fill" : "pin")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(item.pinned ? accent : .white.opacity(0.5))
                .rotationEffect(.degrees(item.pinned ? 0 : 45))
        }
        .buttonStyle(.plain)
        .help(item.pinned ? "Unpin" : "Keep")
    }
}

// MARK: - Scroll capture

/// Captures trackpad two-finger scroll / mouse-wheel anywhere inside the widget,
/// even when the cursor is over a card button. Uses a local NSEvent monitor so it
/// doesn't need to be the frontmost view (which would block card clicks).
private struct ScrollCatcher: NSViewRepresentable {
    let onScroll: (_ deltaX: CGFloat, _ deltaY: CGFloat) -> Void
    let onEnded: () -> Void

    func makeNSView(context: Context) -> ScrollCatcherView {
        let view = ScrollCatcherView()
        view.onScroll = onScroll
        view.onEnded = onEnded
        return view
    }

    func updateNSView(_ nsView: ScrollCatcherView, context: Context) {
        nsView.onScroll = onScroll
        nsView.onEnded = onEnded
    }

    static func dismantleNSView(_ nsView: ScrollCatcherView, coordinator: ()) {
        nsView.teardownMonitor()
    }

    final class ScrollCatcherView: NSView {
        var onScroll: ((CGFloat, CGFloat) -> Void)?
        var onEnded: (() -> Void)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil { installMonitor() } else { teardownMonitor() }
        }

        private func installMonitor() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self, let window = self.window,
                      event.window == window else { return event }

                // Only handle scroll when the cursor is within this widget's bounds.
                let pointInView = self.convert(event.locationInWindow, from: nil)
                guard self.bounds.contains(pointInView) else { return event }

                // Mouse wheels report lines, not points; scale to feel normal.
                let scale: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 12
                self.onScroll?(event.scrollingDeltaX * scale, event.scrollingDeltaY * scale)
                if event.phase == .ended || event.momentumPhase == .ended {
                    self.onEnded?()
                }
                // Swallow so the underlying scroll view doesn't also react.
                return nil
            }
        }

        func teardownMonitor() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        // Transparent to mouse clicks so card buttons receive taps.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

#Preview("Clipboard History Widget") {
    ClipboardHistoryWidgetPreview()
        .frame(width: 440, height: 170)
        .background(.black)
}

private struct ClipboardHistoryWidgetPreview: View {
    @MainActor
    private let model = ClipboardHistoryWidgetModel(
        widgetID: "clipboard-preview",
        items: [
            ClipboardHistoryItem(
                kind: .text,
                content: "Design tokens for the new notch spacing pass.",
                fingerprint: "text-preview"
            ),
            ClipboardHistoryItem(
                kind: .text,
                content: "#5CAAF2",
                fingerprint: "color-preview"
            ),
            ClipboardHistoryItem(
                kind: .link,
                content: "https://github.com/nodescraper/interestingnotch",
                fingerprint: "link-preview",
                pinned: true
            ),
        ]
    )

    var body: some View {
        if let widget = previewWidget {
            ClipboardHistoryWidgetPageView(widget: widget, model: model)
        }
    }

    @MainActor
    private var previewWidget: Widget? {
        try? Widget(
            manifest: WidgetManifest(
                schema: 1,
                kind: .interactive,
                id: "clipboard-history",
                name: "Clipboard History",
                author: "Preview",
                source: nil,
                extract: nil,
                render: .init(
                    template: .iconLabel,
                    slots: [
                        "icon": .string("document.on.clipboard"),
                        "label": .string("Recent clips"),
                        "color": .string("accent"),
                    ]
                ),
                onTap: nil,
                permissions: ["clipboard"],
                interactive: .init(type: .clipboardHistory)
            ),
            interactiveRuntime: model,
            status: .ok
        )
    }
}
