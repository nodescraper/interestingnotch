//
//  TabSelectionView.swift
//  InterestingNotch
//
//  Created by Hugo Persson on 2024-08-25.
//

import Defaults
import SwiftUI

struct TabModel: Identifiable {
    let label: String
    let icon: String
    let view: NotchViews

    var id: String { view.stableID }
}

@MainActor
enum TabSelectionModelBuilder {
    static func primaryTabs() -> [TabModel] {
        [
            TabModel(label: "Home", icon: "music.note", view: .home),
        ]
    }

    /// Shelf and pinned widgets, in the user's saved tab order.
    static func secondaryTabs(
        interestingShelf: Bool,
        pinnedWidgetIDs: [String],
        availableWidgets: [Widget],
        tabOrder: [String] = Defaults[.tabOrder]
    ) -> [TabModel] {
        TabOrdering.apply(
            defaultOrderSecondaryTabs(
                interestingShelf: interestingShelf,
                pinnedWidgetIDs: pinnedWidgetIDs,
                availableWidgets: availableWidgets
            ),
            order: tabOrder,
            id: \.id
        )
    }

    private static func defaultOrderSecondaryTabs(
        interestingShelf: Bool,
        pinnedWidgetIDs: [String],
        availableWidgets: [Widget]
    ) -> [TabModel] {
        var tabs: [TabModel] = []

        if interestingShelf {
            tabs.append(TabModel(label: "Shelf", icon: "tray.fill", view: .shelf))
        }

        let widgetTabs = WidgetTabResolver
            .descriptors(
                pinnedWidgetIDs: pinnedWidgetIDs,
                availableWidgets: WidgetTabResolver.sources(from: availableWidgets)
            )
            .map { descriptor in
                TabModel(
                    label: descriptor.title,
                    icon: descriptor.view == .widget(id: "github") ? "mdi:github" : descriptor.icon,
                    view: descriptor.view
                )
            }

        tabs.append(contentsOf: widgetTabs)
        return tabs
    }

    static func allTabs(
        interestingShelf: Bool,
        pinnedWidgetIDs: [String],
        availableWidgets: [Widget]
    ) -> [TabModel] {
        primaryTabs() + secondaryTabs(
            interestingShelf: interestingShelf,
            pinnedWidgetIDs: pinnedWidgetIDs,
            availableWidgets: availableWidgets
        )
    }
}

enum TabOrdering {
    /// Sorts `items` by their position in `order`. Items not in `order` keep
    /// their original relative order and go after the ordered ones.
    static func apply<T>(_ items: [T], order: [String], id: (T) -> String) -> [T] {
        guard !order.isEmpty else { return items }
        let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return items.enumerated()
            .sorted { lhs, rhs in
                let l = rank[id(lhs.element)] ?? (order.count + lhs.offset)
                let r = rank[id(rhs.element)] ?? (order.count + rhs.offset)
                return l < r
            }
            .map(\.element)
    }
}

private enum WidgetTabStripItem: Identifiable {
    case tab(TabModel)
    case previousPage
    case nextPage

    var id: String {
        switch self {
        case .tab(let model):
            return model.id
        case .previousPage:
            return "widget-page-previous"
        case .nextPage:
            return "widget-page-next"
        }
    }
}

struct TabSelectionView: View {
    @ObservedObject var coordinator = InterestingViewCoordinator.shared
    @ObservedObject var widgetEngine = WidgetEngine.shared
    @Default(.pinnedWidgetIDs) var pinnedWidgetIDs
    @Default(.interestingShelf) var interestingShelf
    @Default(.tabOrder) var tabOrder
    @State private var widgetPageIndex = 0
    @Namespace var animation
    /// Used inside the Liquid Glass tab pill: lighter selection bubble.
    var glassStyle = false

    private var selectionFill: Color {
        glassStyle ? Color.white.opacity(0.18) : Color(nsColor: .secondarySystemFill)
    }

    /// Home is always present; keep up to four additional tabs visible before paging.
    private let maxWidgetTabsBeforePaging = 4

    private var primaryTabs: [TabModel] {
        TabSelectionModelBuilder.primaryTabs()
    }

    private var secondaryTabs: [TabModel] {
        TabSelectionModelBuilder.secondaryTabs(
            interestingShelf: interestingShelf,
            pinnedWidgetIDs: pinnedWidgetIDs,
            availableWidgets: widgetEngine.widgets,
            tabOrder: tabOrder
        )
    }

    private var widgetPageCount: Int {
        widgetPageStartIndices.count
    }

    private var normalizedWidgetPageIndex: Int {
        min(widgetPageIndex, max(0, widgetPageCount - 1))
    }

    private var widgetPageStartIndices: [Int] {
        guard !secondaryTabs.isEmpty else { return [0] }
        guard secondaryTabs.count > maxWidgetTabsBeforePaging else { return [0] }

        var starts = [0]
        var currentIndex = 3

        while currentIndex < secondaryTabs.count {
            starts.append(currentIndex)

            let remainingAfterThisPage = secondaryTabs.count - currentIndex
            currentIndex += remainingAfterThisPage > 3 ? 2 : 3
        }

        return starts
    }

    private var visibleWidgetItems: [WidgetTabStripItem] {
        guard !secondaryTabs.isEmpty else { return [] }
        // The glass pill floats outside the notch and has room for every tab.
        guard !glassStyle, secondaryTabs.count > maxWidgetTabsBeforePaging else {
            return secondaryTabs.map(WidgetTabStripItem.tab)
        }

        let pageIndex = normalizedWidgetPageIndex
        let isFirstPage = pageIndex == 0
        let isLastPage = pageIndex == widgetPageCount - 1
        let startIndex = widgetPageStartIndices[pageIndex]
        let visibleCount = isFirstPage || isLastPage ? 3 : 2
        let endIndex = min(startIndex + visibleCount, secondaryTabs.count)

        var items: [WidgetTabStripItem] = []

        if !isFirstPage {
            items.append(.previousPage)
        }

        items.append(contentsOf: secondaryTabs[startIndex..<endIndex].map(WidgetTabStripItem.tab))

        if !isLastPage {
            items.append(.nextPage)
        }

        return items
    }

    private var tabs: [WidgetTabStripItem] {
        primaryTabs.map(WidgetTabStripItem.tab) + visibleWidgetItems
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs) { tab in
                switch tab {
                case .tab(let model):
                    TabButton(label: model.label, icon: model.icon, selected: coordinator.currentView == model.view) {
                        withAnimation(.smooth) {
                            coordinator.currentView = model.view
                        }
                    }
                    .frame(height: 26)
                    .foregroundStyle(model.view == coordinator.currentView ? .white : .gray)
                    .background {
                        if model.view == coordinator.currentView {
                            Capsule()
                                .fill(coordinator.currentView == model.view ? selectionFill : Color.clear)
                                .matchedGeometryEffect(id: "capsule", in: animation)
                        } else {
                            Capsule()
                                .fill(coordinator.currentView == model.view ? selectionFill : Color.clear)
                                .matchedGeometryEffect(id: "capsule", in: animation)
                                .hidden()
                        }
                    }
                case .previousPage:
                    pagerButton(icon: "chevron.left") {
                        withAnimation(.smooth) {
                            widgetPageIndex = max(0, normalizedWidgetPageIndex - 1)
                        }
                    }
                case .nextPage:
                    pagerButton(icon: "chevron.right") {
                        withAnimation(.smooth) {
                            widgetPageIndex = min(widgetPageCount - 1, normalizedWidgetPageIndex + 1)
                        }
                    }
                }
            }
        }
        .clipShape(Capsule())
        .onAppear {
            syncWidgetPageToSelection()
        }
        .onChange(of: pinnedWidgetIDs) { _, _ in
            widgetPageIndex = min(widgetPageIndex, max(0, widgetPageCount - 1))
            syncWidgetPageToSelection()
        }
        .onChange(of: coordinator.currentView) { _, _ in
            syncWidgetPageToSelection()
        }
    }

    private func pagerButton(icon: String, action: @escaping () -> Void) -> some View {
        TabButton(label: "", icon: icon, selected: false, onClick: action)
            .frame(height: 26)
            .foregroundStyle(.gray)
    }

    private func syncWidgetPageToSelection() {
        guard let selectedTabIndex = secondaryTabs.firstIndex(where: { $0.view == coordinator.currentView }) else { return }
        guard secondaryTabs.count > maxWidgetTabsBeforePaging else { return }

        let resolvedPage = widgetPageStartIndices.lastIndex(where: { $0 <= selectedTabIndex }) ?? 0
        widgetPageIndex = min(resolvedPage, max(0, widgetPageCount - 1))
    }
}

#Preview {
    InterestingHeader().environmentObject(InterestingViewModel())
}

// MARK: - Three-finger swipe between tabs

/// Switches notch tabs with a horizontal three-finger trackpad swipe while the
/// pointer is over the open notch. Needs Trackpad → "Swipe between pages" set
/// to three fingers, so macOS delivers the swipe to apps (AppKit `.swipe`
/// events) instead of switching desktops.
@MainActor
final class TabSwipeMonitor {
    static let shared = TabSwipeMonitor()
    private var monitor: Any?
    private var globalMonitor: Any?

    func start() {
        guard monitor == nil else { return }
        // Swipes delivered to the notch window itself.
        monitor = NSEvent.addLocalMonitorForEvents(matching: .swipe) { event in
            guard event.window is InterestingNotchSkyLightWindow, TabSwipeMonitor.handle(event) else { return event }
            return nil
        }
        // The notch window never becomes key, so macOS may hand the swipe to
        // the app in front instead; catch it there when the pointer is over
        // the open notch.
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .swipe) { event in
            MainActor.assumeIsolated {
                guard TabSwipeMonitor.pointerIsOverOpenNotch else { return }
                _ = TabSwipeMonitor.handle(event)
            }
        }
    }

    private static var pointerIsOverOpenNotch: Bool {
        let point = NSEvent.mouseLocation
        return NSApp.windows.contains { window in
            guard let notch = window as? InterestingNotchSkyLightWindow, notch.isVisible,
                  notch.frame.contains(point)
            else { return false }
            return true
        }
    }

    /// Returns true when the swipe switched (or tried to switch) tabs.
    private static func handle(_ event: NSEvent) -> Bool {
        guard abs(event.deltaX) > abs(event.deltaY), event.deltaX != 0 else { return false }
        // Fingers moving right (deltaX > 0) go back, like Safari.
        step(event.deltaX > 0 ? -1 : 1)
        return true
    }

    private static func step(_ offset: Int) {
        let coordinator = InterestingViewCoordinator.shared
        let tabs = TabSelectionModelBuilder.primaryTabs() + TabSelectionModelBuilder.secondaryTabs(
            interestingShelf: Defaults[.interestingShelf],
            pinnedWidgetIDs: Defaults[.pinnedWidgetIDs],
            availableWidgets: WidgetEngine.shared.widgets
        )
        guard let index = tabs.firstIndex(where: { $0.view == coordinator.currentView }) else { return }
        let target = index + offset
        guard tabs.indices.contains(target) else { return }
        withAnimation(.smooth(duration: 0.35)) {
            coordinator.currentView = tabs[target].view
        }
    }
}
