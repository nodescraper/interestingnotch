//
//  ContentView.swift
//  InterestingNotchApp
//
//  Created by Harsh Vardhan Goswami  on 02/08/24
//  Modified by Richard Kunkli on 24/08/2024.
//

import AVFoundation
import Combine
import Defaults
import KeyboardShortcuts
import SwiftUI
import SwiftUIIntrospect

private enum CompactActivityKind: String {
    case recorder
    case timer
    case openChamberStatus
    case sports
    case bluetooth
    case caffeine
    case customPeek
    case music
    case openCodeLimits
    case bambuddy
    case github
    /// Two activities at once, one per side of the notch.
    case pair
}

@MainActor
struct ContentView: View {
    @EnvironmentObject var vm: InterestingViewModel
    @ObservedObject var webcamManager = WebcamManager.shared

    @ObservedObject var coordinator = InterestingViewCoordinator.shared
    @ObservedObject var widgetEngine = WidgetEngine.shared
    @ObservedObject var customPeekWatcher = CustomPeekWatcher.shared
    @ObservedObject var bluetoothDeviceMonitor = BluetoothDeviceMonitor.shared
    @ObservedObject var caffeineManager = CaffeineManager.shared
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var batteryModel = BatteryStatusViewModel.shared
    @ObservedObject var brightnessManager = BrightnessManager.shared
    @ObservedObject var volumeManager = VolumeManager.shared
    @State private var hoverTask: Task<Void, Never>?
    @State private var isHovering: Bool = false
    /// Set by a tab switch: only close once the pointer leaves the notch window.
    @State private var holdOpenAfterTabSwitch = false
    @State private var anyDropDebounceTask: Task<Void, Never>?
    @State private var gestureProgress: CGFloat = .zero
    @State private var horizontalMediaGestureTriggered = false
    @State private var horizontalMediaGestureFeedback: CGFloat = .zero
    @State private var isHoveringMusicArea = false
    @State private var bluetoothStartupTask: Task<Void, Never>?
    @State private var currentAccentColor: Color = .effectiveAccent
    @State private var lastCustomPeek: CustomPeek?
    @State private var lastCompactTimerModel: TimerWidgetModel?
    @State private var lastCompactRecorderModel: VoiceRecorderWidgetModel?
    @State private var lastCompactSportsGame: GameSnapshot?
    @State private var lastCompactOpenCodeModel: OpenCodeLimitsWidgetModel?
    @State private var lastCompactOpenChamberSnapshot: OpenChamberStatusSnapshot?
    @State private var lastCompactBambuddySnapshot: BambuddySnapshot?
    @State private var lastCompactGitHubRuns: [GHRun] = []
    @State private var lastBluetoothConnectionEvent: BluetoothConnectionEvent?
    @State private var lastCompactActivityKind: CompactActivityKind?
    /// Last two-activity layout, so it can fade out after one activity ends.
    @State private var lastCompactPair: [CompactActivityKind] = []

    @State private var haptics: Bool = false

    @Namespace var albumArtNamespace
    @Namespace private var widgetNamespace
    private var widgetAccent: Color { currentAccentColor }

    @Default(.showNotHumanFace) var showNotHumanFace
    @Default(.liquidGlassNotch) var liquidGlassNotch
    /// Rendered height of the notch panel. Some pages draw taller than the
    /// nominal open height, so the glass tab pill is placed below this.
    @State private var renderedPanelHeight: CGFloat = 0

    private var useLiquidGlass: Bool {
        liquidGlassNotch && LiquidGlass.isSupported
    }
    @AppStorage("customWidgetsEnabled") private var customWidgetsEnabled = false

    // Use standardized animations from StandardAnimations enum
    private let animationSpring = StandardAnimations.interactive

    private let extendedHoverPadding: CGFloat = 30
    private let zeroHeightHoverPadding: CGFloat = 10

    // MARK: - Corner Radius Scaling
    private var cornerRadiusScaleFactor: CGFloat? {
        guard Defaults[.cornerRadiusScaling] else { return nil }
        let effectiveHeight = displayClosedNotchHeight
        guard effectiveHeight > 0 else { return nil }
        return effectiveHeight / 38.0
    }
    
    private var topCornerRadius: CGFloat {
        // If the notch is open, return the opened radius.
        if vm.notchState == .open {
            return cornerRadiusInsets.opened.top
        }

        // For the closed notch, scale if enabled
        let baseClosedTop = cornerRadiusInsets.closed.top
        guard let scaleFactor = cornerRadiusScaleFactor else {
            return displayClosedNotchHeight > 0 ? baseClosedTop : 0
        }
        return max(0, baseClosedTop * scaleFactor)
    }

    private var currentNotchShape: NotchShape {
        // Scale bottom corner radius for closed notch shape when scaling is enabled.
        let baseClosedBottom = cornerRadiusInsets.closed.bottom
        let bottomCorner: CGFloat

        if vm.notchState == .open {
            bottomCorner = cornerRadiusInsets.opened.bottom
        } else if let scaleFactor = cornerRadiusScaleFactor {
            bottomCorner = max(0, baseClosedBottom * scaleFactor)
        } else {
            bottomCorner = displayClosedNotchHeight > 0 ? baseClosedBottom : 0
        }

        return NotchShape(
            topCornerRadius: topCornerRadius,
            bottomCornerRadius: bottomCorner
        )
    }

    private var computedChinWidth: CGFloat {
        var chinWidth: CGFloat = vm.closedNotchSize.width

        if coordinator.expandingView.type == .battery && coordinator.expandingView.show
            && vm.notchState == .closed && Defaults[.showPowerStatusNotifications]
        {
            chinWidth = 640
        } else if let compactExtraWidth = expandedCompactActivityExtraWidth {
            chinWidth += compactExtraWidth
        } else if !coordinator.expandingView.show && vm.notchState == .closed
            && (!musicManager.isPlaying && musicManager.isPlayerIdle) && Defaults[.showNotHumanFace]
            && !vm.hideOnClosed
        {
            chinWidth += (2 * max(0, displayClosedNotchHeight - 12) + 20)
        }

        return chinWidth
    }

    // If the closed notch height is 0 (any display/setting), display a 10pt nearly-invisible notch
    // instead of fully hiding it. This preserves layout while avoiding visual artifacts.
    private var isNotchHeightZero: Bool { vm.effectiveClosedNotchHeight == 0 }

    private var displayClosedNotchHeight: CGFloat { isNotchHeightZero ? 10 : vm.effectiveClosedNotchHeight }

    private var colorPickerCompactSideSize: CGFloat {
        max(0, displayClosedNotchHeight - 12)
    }

    private var colorPickerCompactCodeWidth: CGFloat {
        // The built-in Mac notch needs a little more room for the full hex value;
        // keep external displays compact so their wings do not become oversized.
        vm.hasNotch ? 104 : 76
    }

    private var compactColorPickerWidth: CGFloat {
        vm.closedNotchSize.width - 4
            + (2 * liveActivityEdgeMargin)
            + colorPickerCompactSideSize
            + colorPickerCompactCodeWidth
    }

    private var timerCompactRingSize: CGFloat {
        max(0, displayClosedNotchHeight - 14)
    }

    private var timerCompactTextWidth: CGFloat {
        vm.hasNotch ? 92 : 82
    }

    private var compactTimerWidth: CGFloat {
        vm.closedNotchSize.width - 4
            + (2 * liveActivityEdgeMargin)
            + timerCompactRingSize
            + timerCompactTextWidth
    }

    private var nativeTimerVisualSize: CGFloat {
        max(0, displayClosedNotchHeight - 12)
    }

    private var compactTimerBadgeSize: CGFloat {
        max(0, nativeTimerVisualSize - 4)
    }

    private var nativeTimerTimeWidth: CGFloat {
        vm.hasNotch ? 58 : 54
    }

    private var nativeTimerCompactExtraWidth: CGFloat {
        nativeTimerVisualSize + nativeTimerTimeWidth + 10
    }

    private var nativeRecorderTimeWidth: CGFloat {
        vm.hasNotch ? 58 : 54
    }

    private var nativeRecorderCompactExtraWidth: CGFloat {
        nativeTimerVisualSize + nativeRecorderTimeWidth + 10
    }

    private var nativeRecorderCompactWidth: CGFloat {
        vm.closedNotchSize.width - 4
            + (2 * liveActivityEdgeMargin)
            + nativeRecorderCompactExtraWidth
    }

    private var nativeTimerCompactWidth: CGFloat {
        vm.closedNotchSize.width - 4
            + (2 * liveActivityEdgeMargin)
            + nativeTimerCompactExtraWidth
    }

    private func compactSportsLeadingWidth(for game: GameSnapshot) -> CGFloat {
        switch game.leagueDefinition.format {
        case .sets:
            return vm.hasNotch ? 60 : 54
        case .leaderboard:
            return vm.hasNotch ? 68 : 60
        case .teamScore, .innings:
            return vm.hasNotch ? 46 : 42
        }
    }

    private func compactSportsTrailingWidth(for game: GameSnapshot) -> CGFloat {
        switch game.leagueDefinition.format {
        case .sets:
            return vm.hasNotch ? 60 : 54
        case .leaderboard:
            return vm.hasNotch ? 76 : 66
        case .teamScore, .innings:
            return vm.hasNotch ? 56 : 50
        }
    }

    private func compactSportsWidth(for game: GameSnapshot) -> CGFloat {
        vm.closedNotchSize.width - 4
            + (2 * liveActivityEdgeMargin)
            + compactSportsLeadingWidth(for: game)
            + compactSportsTrailingWidth(for: game)
    }

    // MARK: OpenCode Go usage — compact width

    /// Width of the leading (left) visual that hugs the notch: a small gauge.
    private var openCodeLimitsLeadingWidth: CGFloat {
        nativeTimerVisualSize + 4
    }

    /// Width of the trailing (right) text that shows window usage.
    private var openCodeLimitsTrailingWidth: CGFloat {
        vm.hasNotch ? 150 : 132
    }

    private var openCodeLimitsCompactWidth: CGFloat {
        vm.closedNotchSize.width - 4
            + (2 * liveActivityEdgeMargin)
            + openCodeLimitsLeadingWidth
            + openCodeLimitsTrailingWidth
    }

    private var hasCompactTimerActivity: Bool {
        compactTimerLiveModel != nil
            && !vm.hideOnClosed
            && (!coordinator.expandingView.show || coordinator.expandingView.type == .music)
    }

    private var hasCompactSportsActivity: Bool {
        compactSportsGame != nil
            && !vm.hideOnClosed
            && (!coordinator.expandingView.show || coordinator.expandingView.type == .music)
    }

    private var hasCompactOpenCodeActivity: Bool {
        Defaults[.openCodeLimitsShowInClosedNotch]
            && compactOpenCodeLiveModel != nil
            && !vm.hideOnClosed
            && (!coordinator.expandingView.show || coordinator.expandingView.type == .music)
    }

    // MARK: OpenChamber status — compact width
    // Same proportions as the timer / recorder activities: one small visual
    // on the leading side, a short readout on the trailing side.

    /// Sized like the music activity (one icon each side), widening only
    /// as much as the elapsed-time readout actually needs.
    private var openChamberTrailingWidth: CGFloat {
        let snapshot = compactOpenChamberLiveSnapshot ?? lastCompactOpenChamberSnapshot
        switch snapshot?.headline {
        case .thinking?, .tool?, .waiting?:
            guard let since = snapshot?.runningSince else { return nativeTimerVisualSize }
            return Date().timeIntervalSince(since) >= 3600 ? 50 : 36
        default:
            return nativeTimerVisualSize
        }
    }

    private var openChamberCompactWidth: CGFloat {
        vm.closedNotchSize.width - 4
            + (2 * liveActivityEdgeMargin)
            + openChamberLeadingWidth + openChamberTrailingWidth
    }

    /// A little wider than the icon so the status glyph can be drawn large.
    private var openChamberLeadingWidth: CGFloat {
        nativeTimerVisualSize + 6
    }

    // MARK: Bambuddy printers — compact width

    private var bambuddyLeadingWidth: CGFloat { nativeTimerVisualSize + 6 }
    private var bambuddyTrailingWidth: CGFloat { 40 }

    private var bambuddyCompactWidth: CGFloat {
        vm.closedNotchSize.width - 4
            + (2 * liveActivityEdgeMargin)
            + bambuddyLeadingWidth + bambuddyTrailingWidth
    }

    // MARK: GitHub CI — compact width

    private var githubLeadingWidth: CGFloat { nativeTimerVisualSize + 6 }
    private var githubTrailingWidth: CGFloat { 44 }

    private var githubCompactWidth: CGFloat {
        vm.closedNotchSize.width - 4
            + (2 * liveActivityEdgeMargin)
            + githubLeadingWidth + githubTrailingWidth
    }

    /// A Bambuddy alert (print finished, failed…) shown like a custom peek.
    private var activePeek: CustomPeek? {
        if let alert = compactGitHubModel?.alert {
            return CustomPeek(
                id: "github-\(alert.id)", title: alert.title, message: alert.message,
                icon: alert.symbol, accent: alert.color, side: .split, duration: nil
            )
        }
        if let alert = compactHomeAssistantModel?.alert {
            return CustomPeek(
                id: "ha-\(alert.id)", title: alert.title, message: alert.message,
                icon: alert.icon, accent: alert.color, side: .split, duration: nil
            )
        }
        if let alert = compactBambuddyModel?.alert {
            return CustomPeek(
                id: "bambuddy-\(alert.id)", title: alert.title, message: alert.message,
                icon: alert.symbol, accent: alert.color, side: .split, duration: nil
            )
        }
        return customPeekWatcher.currentPeek
    }

    private var hasCompactOpenChamberActivity: Bool {
        compactOpenChamberLiveSnapshot != nil
            && !vm.hideOnClosed
            && (!coordinator.expandingView.show || coordinator.expandingView.type == .music)
    }

    private var hasCompactRecorderActivity: Bool {
        compactRecorderLiveModel != nil
            && !vm.hideOnClosed
            && (!coordinator.expandingView.show || coordinator.expandingView.type == .music)
    }

    private var hasCompactCustomPeekActivity: Bool {
        activePeek != nil
            && !vm.hideOnClosed
            && (!coordinator.expandingView.show || coordinator.expandingView.type == .music)
    }

    private var hasBluetoothConnectionActivity: Bool {
        bluetoothDeviceMonitor.currentEvent != nil
            && !vm.hideOnClosed
            && (!coordinator.expandingView.show || coordinator.expandingView.type == .music)
    }

    private var hasCaffeineCompactActivity: Bool {
        caffeineManager.compactPeekVisible
            && !vm.hideOnClosed
            && (!coordinator.expandingView.show || coordinator.expandingView.type == .music)
    }

    private var hasCompactMusicActivity: Bool {
        coordinator.musicLiveActivityEnabled
            && (musicManager.isPlaying || !musicManager.isPlayerIdle)
            && !vm.hideOnClosed
            && (!coordinator.expandingView.show || coordinator.expandingView.type == .music)
    }

    private var activeCompactActivityKind: CompactActivityKind? {
        // Short alerts take the whole notch for a moment, then hand it back.
        if hasBluetoothConnectionActivity { return .bluetooth }
        if hasCaffeineCompactActivity { return .caffeine }
        if hasCompactCustomPeekActivity { return .customPeek }

        if compactActivityPair != nil { return .pair }
        return rankedCompactActivityKinds.first
    }

    /// Ongoing activities, most important first: needs you (agent waiting or
    /// failed, recording) → ongoing (agent working, timer, music) →
    /// background (sports, usage limits). Ties keep this listing order.
    private var rankedCompactActivityKinds: [CompactActivityKind] {
        var ranked: [(kind: CompactActivityKind, rank: Int)] = []
        if hasCompactOpenChamberActivity {
            let headline = compactOpenChamberLiveSnapshot?.headline
            ranked.append((.openChamberStatus, headline == .waiting || headline == .error ? 3 : 2))
        }
        if hasCompactRecorderActivity { ranked.append((.recorder, 3)) }
        if hasCompactTimerActivity { ranked.append((.timer, 2)) }
        if hasCompactMusicActivity { ranked.append((.music, 2)) }
        if hasCompactSportsActivity { ranked.append((.sports, 1)) }
        if hasCompactOpenCodeActivity { ranked.append((.openCodeLimits, 1)) }
        if !compactGitHubLiveRuns.isEmpty { ranked.append((.github, 1)) }
        if let snapshot = compactBambuddyLiveSnapshot {
            ranked.append((.bambuddy, snapshot.active.contains(where: \.needsAttention) ? 3 : 2))
        }
        return ranked.enumerated()
            .sorted { $0.element.rank != $1.element.rank ? $0.element.rank > $1.element.rank : $0.offset < $1.offset }
            .map(\.element.kind)
    }

    /// The two most important activities, shown one per side. Nil when only
    /// one is running, or when it's the timer/recorder with music, which
    /// already show the album art next to their time.
    private var compactActivityPair: [CompactActivityKind]? {
        let ranked = rankedCompactActivityKinds
        guard ranked.count >= 2 else { return nil }
        let pair = Array(ranked.prefix(2))
        if pair.contains(.music), pair.contains(where: { $0 == .timer || $0 == .recorder }) { return nil }
        // Album art always sits on the left, where it is when music plays alone.
        if pair.last == .music { return pair.reversed() }
        return pair
    }

    /// How far closed-notch activities extend into the panel's side padding.
    /// The one-glyph-per-side layout has the most room around its glyphs.
    private var compactSideOverlap: CGFloat {
        renderedCompactActivityKind == .pair ? 8 : 4
    }

    private var pairSideWidth: CGFloat {
        nativeTimerVisualSize + 12
    }

    private var pairCompactWidth: CGFloat {
        vm.closedNotchSize.width - 4 + (2 * liveActivityEdgeMargin) + (2 * pairSideWidth)
    }

    private var renderedCompactActivityKind: CompactActivityKind? {
        guard vm.notchState == .closed,
              coordinator.shouldRenderCompactSneakPeek(on: vm.screenUUID)
        else { return nil }

        if let activityID = coordinator.renderedCompactSneakPeekActivityID(on: vm.screenUUID),
           let renderedKind = CompactActivityKind(rawValue: activityID)
        {
            return renderedKind
        }
        return activeCompactActivityKind ?? lastCompactActivityKind
    }

    private var expandedCompactActivityExtraWidth: CGFloat? {
        guard vm.notchState == .closed,
              coordinator.shouldRevealCompactSneakPeek(on: vm.screenUUID),
              let kind = activeCompactActivityKind ?? lastCompactActivityKind
        else { return nil }

        switch kind {
        case .recorder:
            return nativeRecorderCompactExtraWidth
        case .timer:
            return nativeTimerCompactExtraWidth
        case .sports:
            if let game = compactSportsGame ?? lastCompactSportsGame {
                return max(0, compactSportsWidth(for: game) - vm.closedNotchSize.width)
            }
            return nativeTimerCompactExtraWidth
        case .openChamberStatus:
            return max(0, openChamberCompactWidth - vm.closedNotchSize.width)
        case .bambuddy:
            return max(0, bambuddyCompactWidth - vm.closedNotchSize.width)
        case .github:
            return max(0, githubCompactWidth - vm.closedNotchSize.width)
        case .openCodeLimits:
            return max(0, openCodeLimitsCompactWidth - vm.closedNotchSize.width)
        case .bluetooth:
            return max(0, bluetoothCompactWidth - vm.closedNotchSize.width)
        case .caffeine:
            return max(0, caffeineCompactWidth - vm.closedNotchSize.width)
        case .customPeek:
            return max(0, customPeekCompactWidth - vm.closedNotchSize.width)
        case .music:
            return max(0, musicCompactWidth - vm.closedNotchSize.width)
        case .pair:
            return max(0, pairCompactWidth - vm.closedNotchSize.width)
        }
    }

    private var compactActivityCenterWidth: CGFloat {
        // Match the exact intrinsic width of the normal closed-state placeholder.
        // The surrounding NotchLayout applies its own horizontal corner padding.
        max(0, vm.closedNotchSize.width - 20)
    }

    private var renderedCompactActivityWidth: CGFloat {
        guard coordinator.shouldRevealCompactSneakPeek(on: vm.screenUUID),
              let kind = renderedCompactActivityKind
        else { return compactActivityCenterWidth }

        switch kind {
        case .recorder:
            return nativeRecorderCompactWidth
        case .timer:
            return nativeTimerCompactWidth
        case .sports:
            if let game = compactSportsGame ?? lastCompactSportsGame {
                return compactSportsWidth(for: game)
            }
            return nativeTimerCompactWidth
        case .openChamberStatus:
            return openChamberCompactWidth
        case .bambuddy:
            return bambuddyCompactWidth
        case .github:
            return githubCompactWidth
        case .openCodeLimits:
            return openCodeLimitsCompactWidth
        case .bluetooth:
            return bluetoothCompactWidth
        case .caffeine:
            return caffeineCompactWidth
        case .customPeek:
            return customPeekCompactWidth
        case .music:
            return musicCompactWidth
        case .pair:
            return pairCompactWidth
        }
    }

    private func customPeekContentWidth(_ peek: CustomPeek, left: Bool) -> CGFloat {
        let text = left ? peek.title : (peek.message ?? "")
        return min(150, max(34, CGFloat(text.count * 7 + (left && peek.icon != nil ? 24 : 0) + 12)))
    }

    private var customPeekCompactWidth: CGFloat {
        guard let peek = activePeek ?? lastCustomPeek else { return vm.closedNotchSize.width }
        let left = peek.side == .right ? 0 : customPeekContentWidth(peek, left: true)
        let right = peek.side == .left ? 0 : customPeekContentWidth(peek, left: false)
        return vm.closedNotchSize.width - 4 + (2 * liveActivityEdgeMargin) + left + right
    }

    private var bluetoothDeviceNameWidth: CGFloat {
        guard let event = bluetoothDeviceMonitor.currentEvent ?? lastBluetoothConnectionEvent else { return 0 }
        return min(190, max(86, CGFloat(event.device.name.count * 7 + 36)))
    }

    private var bluetoothStatusWidth: CGFloat { 106 }

    private var bluetoothCompactWidth: CGFloat {
        vm.closedNotchSize.width - 4
            + (2 * liveActivityEdgeMargin)
            + bluetoothDeviceNameWidth
            + bluetoothStatusWidth
    }

    private var caffeineCompactVisualWidth: CGFloat {
        nativeTimerVisualSize + 6
    }

    private var caffeineCompactTextWidth: CGFloat {
        max(nativeTimerTimeWidth, caffeineCompactLabelWidth)
    }

    private var caffeineCompactWidth: CGFloat {
        vm.closedNotchSize.width - 4
            + (2 * liveActivityEdgeMargin)
            + caffeineCompactVisualWidth
            + caffeineCompactTextWidth
            + 10
    }

    private var caffeineCompactLabelWidth: CGFloat {
        if let message = caffeineManager.compactPeekMessage {
            return min(140, max(86, CGFloat(message.count * 7 + 12)))
        }
        return 72
    }

    private var musicCompactArtworkSize: CGFloat {
        if let scale = cornerRadiusScaleFactor {
            return max(0, displayClosedNotchHeight - 12 * scale)
        }
        return max(0, displayClosedNotchHeight - 12)
    }

    private var musicCompactSpectrumWidth: CGFloat {
        max(0, displayClosedNotchHeight - 12)
    }

    private var musicCompactWidth: CGFloat {
        musicCompactArtworkSize
            + (vm.closedNotchSize.width - 4 + 2 * liveActivityEdgeMargin)
            + musicCompactSpectrumWidth
    }

    private var tabSwitchTransition: AnyTransition {
        .asymmetric(
            insertion: .scale(scale: 0.94, anchor: .center)
                .combined(with: .opacity),
            removal: .scale(scale: 0.94, anchor: .center)
                .combined(with: .opacity)
        )
    }

    var body: some View {
        // Calculate scale based on gesture progress only
        let gestureScale: CGFloat = {
            guard gestureProgress != 0 else { return 1.0 }
            let scaleFactor = 1.0 + gestureProgress * 0.01
            return max(0.6, scaleFactor)
        }()
        
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                let mainLayout = NotchLayout()
                    .frame(alignment: .top)
                    .padding(
                        .horizontal,
                        vm.notchState == .open ? cornerRadiusInsets.opened.top : cornerRadiusInsets.closed.bottom
                    )
                    .padding([.horizontal, .bottom], vm.notchState == .open ? 12 : 0)
                    .background {
                        NotchPanelBackground(
                            shape: currentNotchShape,
                            useGlass: useLiquidGlass && vm.notchState == .open
                        )
                    }
                    .clipShape(currentNotchShape)
                          .overlay(alignment: .top) {
                              displayClosedNotchHeight.isZero && vm.notchState == .closed ? nil
                        : Rectangle()
                            .fill(.black)
                            .frame(height: 1)
                            .padding(.horizontal, topCornerRadius)
                    }
                    .shadow(
                        color: ((vm.notchState == .open || isHovering) && Defaults[.enableShadow])
                            ? .black.opacity(0.7) : .clear, radius: 6
                    )
                    // Removed conditional bottom padding when using custom 0 notch to keep layout stable
                    .opacity((isNotchHeightZero && vm.notchState == .closed) ? 0.01 : 1)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { height in
                        renderedPanelHeight = height
                    }
                
                mainLayout
                    // Track the notch at its intrinsic rendered size. Some widget
                    // pages intentionally draw below the nominal openNotchSize
                    // into the window's reserved shadow area; attaching hover
                    // after the fixed frame makes that visible content behave as
                    // though the pointer already left the notch.
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        handleHover(hovering)
                    }
                    .frame(height: vm.notchState == .open ? vm.notchSize.height : nil, alignment: .top)
                    .conditionalModifier(true) { view in
                        return view
                            .animation(vm.notchState == .open ? StandardAnimations.open : StandardAnimations.close, value: vm.notchState)
                            .animation(StandardAnimations.close, value: computedChinWidth)
                            .animation(.smooth, value: gestureProgress)
                    }
                    .onTapGesture {
                        doOpen()
                    }
                    .conditionalModifier(Defaults[.enableGestures]) { view in
                        view
                            .panGesture(direction: .down) { translation, phase in
                                handleDownGesture(translation: translation, phase: phase)
                            }
                    }
                    .conditionalModifier(Defaults[.enableHorizontalMediaGestures] && Defaults[.enableGestures]) { view in
                        view
                            .panGesture(direction: .left) { translation, phase in
                                handleNextTrackGesture(translation: translation, phase: phase)
                            }
                            .panGesture(direction: .right) { translation, phase in
                                handlePreviousTrackGesture(translation: translation, phase: phase)
                            }
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .sharingDidFinish)) { _ in
                        if vm.notchState == .open && !isHovering && !vm.isBatteryPopoverActive && !coordinator.shouldKeepNotchOpenWithoutHover {
                            hoverTask?.cancel()
                            hoverTask = Task {
                                try? await Task.sleep(for: .milliseconds(100))
                                guard !Task.isCancelled else { return }
                                await MainActor.run {
                                    if self.vm.notchState == .open && !self.isHovering && !self.vm.isBatteryPopoverActive && !SharingStateManager.shared.preventNotchClose && !self.coordinator.shouldKeepNotchOpenWithoutHover {
                                        self.vm.close()
                                    }
                                }
                            }
                        }
                    }
                    .onChange(of: vm.notchState) { _, newState in
                        if newState == .closed && isHovering {
                            withAnimation {
                                isHovering = false
                            }
                        }

                        syncCompactSneakPeekLifecycle()
                    }
                    .onChange(of: vm.isBatteryPopoverActive) {
                        if !vm.isBatteryPopoverActive && !isHovering && vm.notchState == .open && !SharingStateManager.shared.preventNotchClose && !coordinator.shouldKeepNotchOpenWithoutHover {
                            hoverTask?.cancel()
                            hoverTask = Task {
                                try? await Task.sleep(for: .milliseconds(100))
                                guard !Task.isCancelled else { return }
                                await MainActor.run {
                                    if !self.vm.isBatteryPopoverActive && !self.isHovering && self.vm.notchState == .open && !SharingStateManager.shared.preventNotchClose && !self.coordinator.shouldKeepNotchOpenWithoutHover {
                                        self.vm.close()
                                    }
                                }
                            }
                        }
                    }
                    .onChange(of: coordinator.temporaryOpenContext) { _, context in
                        guard context != nil else { return }
                        doOpen()
                    }
                    .onReceive(widgetEngine.objectWillChange) { _ in
                        DispatchQueue.main.async {
                            syncCompactSneakPeekLifecycle()
                        }
                    }
                    .onReceive(compactSportsModelPublisher) { _ in
                        DispatchQueue.main.async {
                            if let sportsGame = compactSportsGame {
                                lastCompactSportsGame = sportsGame
                            }
                            syncCompactSneakPeekLifecycle()
                        }
                    }
                    .onReceive(compactOpenChamberModelPublisher) { _ in
                        DispatchQueue.main.async {
                            if let snapshot = compactOpenChamberLiveSnapshot {
                                lastCompactOpenChamberSnapshot = snapshot
                            }
                            syncCompactSneakPeekLifecycle()
                        }
                    }
                    #if DEBUG
                    // Debug builds only: `notifyutil`-style hook to open a tab
                    // for screenshots (object = widget id, "home" or "shelf").
                    .onReceive(DistributedNotificationCenter.default().publisher(
                        for: Notification.Name("com.nodescraper.interestingnotch.debug.showTab")
                    )) { note in
                        guard let id = note.object as? String else { return }
                        if id == "close" { vm.close(); return }
                        switch id {
                        case "home": coordinator.currentView = .home
                        case "shelf": coordinator.currentView = .shelf
                        default: coordinator.currentView = .widget(id: id)
                        }
                        _ = doOpen()
                    }
                    #endif
                    .onReceive(compactHomeAssistantModelPublisher) { _ in
                        DispatchQueue.main.async {
                            if let peek = activePeek {
                                lastCustomPeek = peek
                            }
                            syncCompactSneakPeekLifecycle()
                        }
                    }
                    .onReceive(compactGitHubModelPublisher) { _ in
                        DispatchQueue.main.async {
                            if !compactGitHubLiveRuns.isEmpty {
                                lastCompactGitHubRuns = compactGitHubLiveRuns
                            }
                            if let peek = activePeek {
                                lastCustomPeek = peek
                            }
                            syncCompactSneakPeekLifecycle()
                        }
                    }
                    .onReceive(compactBambuddyModelPublisher) { _ in
                        DispatchQueue.main.async {
                            if let snapshot = compactBambuddyLiveSnapshot {
                                lastCompactBambuddySnapshot = snapshot
                            }
                            if let peek = activePeek {
                                lastCustomPeek = peek
                            }
                            syncCompactSneakPeekLifecycle()
                        }
                    }
                    .onReceive(compactOpenCodeModelPublisher) { _ in
                        DispatchQueue.main.async {
                            if let openCodeModel = compactOpenCodeLiveModel {
                                lastCompactOpenCodeModel = openCodeModel
                            }
                            syncCompactSneakPeekLifecycle()
                        }
                    }
                    .onReceive(musicManager.objectWillChange) { _ in
                        DispatchQueue.main.async {
                            syncCompactSneakPeekLifecycle()
                        }
                    }
                    .onAppear {
                        currentAccentColor = .effectiveAccent
                        if customWidgetsEnabled { customPeekWatcher.enable() }
                        if !coordinator.firstLaunch && Defaults[.bluetoothNotificationsEnabled] {
                            bluetoothStartupTask?.cancel()
                            bluetoothStartupTask = Task { @MainActor in
                                try? await Task.sleep(for: .seconds(1.5))
                                guard !Task.isCancelled else { return }
                                bluetoothDeviceMonitor.enable()
                            }
                        }
                        syncCompactSneakPeekLifecycle()
                    }
                    .onChange(of: customWidgetsEnabled) { _, enabled in
                        if enabled { customPeekWatcher.enable() } else { customPeekWatcher.disable() }
                        syncCompactSneakPeekLifecycle()
                    }
                    .onReceive(customPeekWatcher.$currentPeek) { _ in
                        DispatchQueue.main.async {
                            if let currentPeek = activePeek {
                                lastCustomPeek = currentPeek
                            }
                            syncCompactSneakPeekLifecycle()
                        }
                    }
                    .onReceive(bluetoothDeviceMonitor.$currentEvent) { event in
                        DispatchQueue.main.async {
                            if let event {
                                lastBluetoothConnectionEvent = event
                            }
                            syncCompactSneakPeekLifecycle()
                        }
                    }
                    .onReceive(caffeineManager.objectWillChange) { _ in
                        DispatchQueue.main.async {
                            syncCompactSneakPeekLifecycle()
                        }
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .accentColorChanged)) { _ in
                        currentAccentColor = .effectiveAccent
                    }
                    .onReceive(Defaults.publisher(.useCustomAccentColor)) { _ in
                        currentAccentColor = .effectiveAccent
                    }
                    .sensoryFeedback(.alignment, trigger: haptics)
                    .contextMenu {
                        Button("Settings") {
                            DispatchQueue.main.async {
                                SettingsWindowController.shared.showWindow()
                            }
                        }
                        .keyboardShortcut(KeyEquivalent(","), modifiers: .command)
                        //                    Button("Edit") { // Doesnt work....
                        //                        let dn = DynamicNotch(content: EditPanelView())
                        //                        dn.toggle()
                        //                    }
                        //                    .keyboardShortcut("E", modifiers: .command)
                    }

                if useLiquidGlass && vm.notchState == .open {
                    GlassTabPill()
                        // 8pt below the panel's real bottom edge, even when a
                        // page draws past the nominal open height.
                        .padding(.top, 8 + max(0, renderedPanelHeight - vm.notchSize.height))
                        .animation(.smooth, value: renderedPanelHeight)
                        // Include the gap, and the full panel width beside the
                        // pill, so moving from the notch to or around the pill
                        // doesn't count as leaving and close the notch.
                        .frame(width: vm.notchSize.width + 2 * cornerRadiusInsets.opened.top)
                        .contentShape(Rectangle())
                        .onHover { hovering in
                            handleHover(hovering)
                        }
                        .transition(.scale(scale: 0.8, anchor: .top).combined(with: .opacity))
                }

                if vm.chinHeight > 0 {
                    Rectangle()
                        .fill(Color.black.opacity(0.01))
                        .frame(width: computedChinWidth, height: vm.chinHeight)
                }
            }
        }
        .padding(.bottom, 8)
        .frame(maxWidth: windowSize.width, maxHeight: windowSize.height, alignment: .top)
        .ignoresSafeArea(.all)
        .compositingGroup()
        .scaleEffect(
            x: gestureScale,
            y: gestureScale,
            anchor: .top
        )
        .animation(.smooth, value: gestureProgress)
        .background(dragDetector)
        .preferredColorScheme(.dark)
        .environmentObject(vm)
        .onChange(of: vm.anyDropZoneTargeting) { _, isTargeted in
            anyDropDebounceTask?.cancel()

            if isTargeted {
                if Defaults[.interestingShelf] && vm.notchState == .closed {
                    if doOpen() {
                        coordinator.currentView = .shelf
                    }
                }
                return
            }

            anyDropDebounceTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }

                if vm.dropEvent {
                    vm.dropEvent = false
                    return
                }

                vm.dropEvent = false
                if !SharingStateManager.shared.preventNotchClose {
                    vm.close()
                }
            }
        }
    }

    @ViewBuilder
    func NotchLayout() -> some View {
        VStack(alignment: .leading) {
            VStack(alignment: .leading) {
                if coordinator.helloAnimationRunning {
                    Spacer()
                    HelloAnimation(onFinish: {
                        vm.closeHello()
                    }).frame(
                        width: getClosedNotchSize().width,
                        height: 80
                    )
                    .padding(.top, 40)
                    Spacer()
                } else {
                    if coordinator.expandingView.type == .battery && coordinator.expandingView.show
                        && vm.notchState == .closed && Defaults[.showPowerStatusNotifications]
                    {
                        HStack(spacing: 0) {
                            HStack {
                                Text(batteryModel.statusText)
                                    .font(.subheadline)
                                    .foregroundStyle(.white)
                            }

                            Rectangle()
                                .fill(.black)
                                .frame(width: vm.closedNotchSize.width + 10)

                            HStack {
                                InterestingBatteryView(
                                    batteryWidth: 30,
                                    isCharging: batteryModel.isCharging,
                                    isInLowPowerMode: batteryModel.isInLowPowerMode,
                                    isPluggedIn: batteryModel.isPluggedIn,
                                    levelBattery: batteryModel.levelBattery,
                                    isForNotification: true
                                )
                            }
                            .frame(width: 76, alignment: .trailing)
                        }
                        .frame(height: displayClosedNotchHeight, alignment: .center)
                      } else if coordinator.shouldShowSneakPeek(on: vm.screenUUID) && Defaults[.inlineOSD] && (coordinator.sneakPeekState(for: vm.screenUUID).type != .music) && (coordinator.sneakPeekState(for: vm.screenUUID).type != .battery) && (coordinator.sneakPeekState(for: vm.screenUUID).type != .voiceRecorder) && vm.notchState == .closed {
                          InlineOSD(
                              type: coordinator.binding(for: vm.screenUUID).type,
                              value: coordinator.binding(for: vm.screenUUID).value,
                              icon: coordinator.binding(for: vm.screenUUID).icon,
                              accent: coordinator.binding(for: vm.screenUUID).accent,
                              hoverAnimation: $isHovering,
                              gestureProgress: $gestureProgress
                          )
                              .transition(.opacity)
                      } else if renderedCompactActivityKind != nil {
                          CompactActivityContent()
                              .frame(
                                  width: renderedCompactActivityWidth,
                                  height: displayClosedNotchHeight,
                                  alignment: .center
                              )
                              // Reach into the panel's corner padding so the
                              // gap at the sides matches the gap above/below.
                              .padding(.horizontal, -compactSideOverlap)
                              .opacity(
                                  coordinator.shouldRevealCompactSneakPeek(on: vm.screenUUID) ? 1 : 0
                              )
                              .animation(
                                  StandardAnimations.close,
                                  value: coordinator.shouldRevealCompactSneakPeek(on: vm.screenUUID)
                              )
                      } else if !coordinator.expandingView.show && vm.notchState == .closed && (!musicManager.isPlaying && musicManager.isPlayerIdle) && Defaults[.showNotHumanFace] && !vm.hideOnClosed  {
                          InterestingFaceAnimation()
                       } else if vm.notchState == .open {
                           InterestingHeader()
                               .frame(height: max(24, displayClosedNotchHeight))
                               .opacity(gestureProgress != 0 ? 1.0 - min(abs(gestureProgress) * 0.1, 0.3) : 1.0)
                       }
                        // Use the resolved configured height on every display type.
                       else {
                           Rectangle().fill(.clear).frame(width: vm.closedNotchSize.width - 20, height: displayClosedNotchHeight)
                       }

                      if coordinator.shouldShowSneakPeek(on: vm.screenUUID) {
                          if (coordinator.sneakPeekState(for: vm.screenUUID).type != .music) && (coordinator.sneakPeekState(for: vm.screenUUID).type != .battery) && (coordinator.sneakPeekState(for: vm.screenUUID).type != .voiceRecorder) && (coordinator.sneakPeekState(for: vm.screenUUID).type != .caffeine) && !Defaults[.inlineOSD] && vm.notchState == .closed {
                              SystemEventIndicatorModifier(
                                  eventType: coordinator.binding(for: vm.screenUUID).type,
                                  value: coordinator.binding(for: vm.screenUUID).value,
                                  icon: coordinator.binding(for: vm.screenUUID).icon,
                                  accent: coordinator.binding(for: vm.screenUUID).accent,
                                  message: coordinator.binding(for: vm.screenUUID).message,
                                  sendEventBack: { newVal in
                                      switch coordinator.sneakPeekState(for: vm.screenUUID).type {
                                      case .volume:
                                          VolumeManager.shared.setAbsolute(Float32(newVal))
                                      case .brightness:
                                          BrightnessManager.shared.setAbsolute(value: Float32(newVal))
                                      default:
                                          break
                                      }
                                  }
                              )
                              .padding(.bottom, 10)
                              .padding(.leading, 4)
                              .padding(.trailing, 8)
                          }
                      }
                  }
              }
              .conditionalModifier(coordinator.shouldShowSneakPeek(on: vm.screenUUID) && (coordinator.sneakPeekState(for: vm.screenUUID).type != .music) && (coordinator.sneakPeekState(for: vm.screenUUID).type != .timer) && (coordinator.sneakPeekState(for: vm.screenUUID).type != .systemMonitor) && (coordinator.sneakPeekState(for: vm.screenUUID).type != .voiceRecorder) && (coordinator.sneakPeekState(for: vm.screenUUID).type != .caffeine) && (vm.notchState == .closed)) { view in
                  view
                      .fixedSize()
              }
              .zIndex(1)
            if vm.notchState == .open {
                ZStack {
                    if coordinator.currentView == .home {
                        NotchHomeView(
                            albumArtNamespace: albumArtNamespace,
                            horizontalMediaGestureFeedback: horizontalMediaGestureFeedback,
                            isHoveringMusicArea: $isHoveringMusicArea
                        )
                        .transition(tabSwitchTransition)
                    }

                    if coordinator.currentView == .calendar {
                        CalendarTabPageView()
                            .transition(tabSwitchTransition)
                    }

                    if coordinator.currentView == .shelf {
                        ShelfView()
                            .transition(tabSwitchTransition)
                    }

                    if case .widget(let id) = coordinator.currentView {
                        WidgetTabPageView(widgetID: id, animationNamespace: widgetNamespace)
                            // A distinct identity per widget, so switching between two
                            // widget tabs plays the same transition as any other tab.
                            .id(id)
                            .transition(tabSwitchTransition)
                    }
                }
                .animation(.smooth(duration: 0.35), value: coordinator.currentView)
                // Switching to a shorter tab shrinks the panel and pulls the tab
                // bar out from under the pointer; don't treat that as leaving.
                .onChange(of: coordinator.currentView) { _, _ in
                    if vm.notchState == .open { holdOpenAfterTabSwitch = true }
                }
                .zIndex(1)
                .allowsHitTesting(vm.notchState == .open)
                .opacity(gestureProgress != 0 ? 1.0 - min(abs(gestureProgress) * 0.1, 0.3) : 1.0)
            }
        }
        .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], delegate: GeneralDropTargetDelegate(isTargeted: $vm.generalDropTargeting))
    }

    @ViewBuilder
    func InterestingFaceAnimation() -> some View {
        HStack {
            Rectangle()
                .fill(.black)
                .frame(width: vm.closedNotchSize.width + 20)
            let faceScale = min(1.0, displayClosedNotchHeight / 30.0)
            MinimalFaceFeatures(height: 24.0 * faceScale, width: 30.0 * faceScale)
        }.frame(
            height: displayClosedNotchHeight,
            alignment: .center
        )
    }

    @ViewBuilder
    func MusicLiveActivity() -> some View {
        HStack(spacing: 0) {
            // Closed-mode album art: scale padding and corner radius according to cornerRadiusScaleFactor
            let closedCornerRadius: CGFloat = {
                let base = MusicPlayerImageSizes.cornerRadiusInset.closed
                if let scale = cornerRadiusScaleFactor {
                    return max(0, base * scale)
                }
                return base
            }()

            Image(nsImage: musicManager.albumArt)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: closedCornerRadius)
                )
                .frame(
                    width: musicCompactArtworkSize,
                    height: musicCompactArtworkSize
                )

            Rectangle()
                .fill(.black)
                .overlay(
                    HStack(alignment: .top) {
                        if coordinator.expandingView.show
                            && coordinator.expandingView.type == .music
                        {
                            MarqueeText(
                                musicManager.songTitle,
                                color: Defaults[.coloredSpectrogram]
                                    ? Color(nsColor: musicManager.avgColor) : Color.gray,
                                delayDuration: 0.4,
                                frameWidth: 100
                            )
                            .opacity(
                                (coordinator.expandingView.show
                                    && Defaults[.sneakPeekStyles] == .inline)
                                    ? 1 : 0
                            )
                            Spacer(minLength: vm.closedNotchSize.width)
                            // Song Artist
                            Text(musicManager.artistName)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .foregroundStyle(
                                    Defaults[.coloredSpectrogram]
                                        ? Color(nsColor: musicManager.avgColor)
                                        : Color.gray
                                )
                                .opacity(
                                    (coordinator.expandingView.show
                                        && coordinator.expandingView.type == .music
                                        && Defaults[.sneakPeekStyles] == .inline)
                                        ? 1 : 0
                                )
                        }
                    }
                )
                .frame(
                    width: (coordinator.expandingView.show
                        && coordinator.expandingView.type == .music
                        && Defaults[.sneakPeekStyles] == .inline)
                        ? 380
                        : vm.closedNotchSize.width - 4 + (2 * liveActivityEdgeMargin)
                )

            HStack {
                AudioSpectrumView(
                    // Rate 0 while "playing": the song is still loading.
                    isPlaying: musicManager.isPlaying && musicManager.playbackRate > 0,
                    tintColor: Defaults[.coloredSpectrogram]
                    ? Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.5)
                    : Color.gray
                )
                .frame(width: 18, height: 12)
            }
            .frame(
                width: max(
                    0,
                    musicCompactSpectrumWidth
                        + gestureProgress / 2
                ),
                height: max(
                    0,
                    displayClosedNotchHeight - 12
                ),
                alignment: .center
            )
        }
        .frame(
            height: displayClosedNotchHeight,
            alignment: .center
        )
    }

    private func syncCompactSneakPeekLifecycle() {
        if let timer = compactTimerLiveModel {
            lastCompactTimerModel = timer
        }
        if let recorder = compactRecorderLiveModel {
            lastCompactRecorderModel = recorder
        }
        if let sportsGame = compactSportsGame {
            lastCompactSportsGame = sportsGame
        }
        if let peek = activePeek {
            lastCustomPeek = peek
        }
        if let event = bluetoothDeviceMonitor.currentEvent {
            lastBluetoothConnectionEvent = event
        }
        if let kind = activeCompactActivityKind {
            lastCompactActivityKind = kind
        }
        if let pair = compactActivityPair {
            lastCompactPair = pair
        }

        coordinator.updateCompactSneakPeekLifecycle(
            on: vm.screenUUID,
            notchState: vm.notchState,
            isActive: activeCompactActivityKind != nil,
            activityID: activeCompactActivityKind?.rawValue
        )
    }

    @ViewBuilder
    private func CompactActivityContent() -> some View {
        switch renderedCompactActivityKind {
        case .recorder:
            if let model = compactRecorderLiveModel ?? lastCompactRecorderModel {
                NativeRecorderCompactActivity(model: model)
                    .frame(width: nativeRecorderCompactWidth, height: displayClosedNotchHeight, alignment: .center)
            }
        case .timer:
            if let model = compactTimerLiveModel ?? lastCompactTimerModel {
                NativeTimerCompactActivity(model: model)
                    .frame(width: nativeTimerCompactWidth, height: displayClosedNotchHeight, alignment: .center)
            }
        case .sports:
            if let game = compactSportsGame ?? lastCompactSportsGame {
                SportsCompactActivity(game: game)
                    .frame(width: compactSportsWidth(for: game), height: displayClosedNotchHeight, alignment: .center)
            }
        case .openChamberStatus:
            if let snapshot = compactOpenChamberLiveSnapshot ?? lastCompactOpenChamberSnapshot {
                openChamberCompactActivity(snapshot: snapshot)
                    .frame(width: openChamberCompactWidth, height: displayClosedNotchHeight, alignment: .center)
            }
        case .github:
            githubCompactActivity(runs: compactGitHubLiveRuns.isEmpty ? lastCompactGitHubRuns : compactGitHubLiveRuns)
                .frame(width: githubCompactWidth, height: displayClosedNotchHeight, alignment: .center)
        case .bambuddy:
            if let snapshot = compactBambuddyLiveSnapshot ?? lastCompactBambuddySnapshot {
                bambuddyCompactActivity(snapshot: snapshot)
                    .frame(width: bambuddyCompactWidth, height: displayClosedNotchHeight, alignment: .center)
            }
        case .openCodeLimits:
            if let model = compactOpenCodeLiveModel ?? lastCompactOpenCodeModel {
                openCodeLimitsCompactActivity(model: model)
                    .frame(width: openCodeLimitsCompactWidth, height: displayClosedNotchHeight, alignment: .center)
            }
        case .bluetooth:
            if let event = bluetoothDeviceMonitor.currentEvent ?? lastBluetoothConnectionEvent {
                BluetoothConnectionCompactActivity(event: event)
                    .frame(width: bluetoothCompactWidth, height: displayClosedNotchHeight, alignment: .center)
            }
        case .caffeine:
            CaffeineCompactActivity()
                .frame(width: caffeineCompactWidth, height: displayClosedNotchHeight, alignment: .center)
        case .customPeek:
            if let peek = activePeek ?? lastCustomPeek {
                CustomPeekCompactActivity(peek: peek)
                    .frame(width: customPeekCompactWidth, height: displayClosedNotchHeight, alignment: .center)
            }
        case .music:
            MusicLiveActivity()
                .frame(width: musicCompactWidth, height: displayClosedNotchHeight, alignment: .center)
        case .pair:
            PairCompactActivity(kinds: compactActivityPair ?? lastCompactPair)
                .frame(width: pairCompactWidth, height: displayClosedNotchHeight, alignment: .center)
        case nil:
            EmptyView()
        }
    }

    // MARK: - Two activities, one per side

    @ViewBuilder
    private func PairCompactActivity(kinds: [CompactActivityKind]) -> some View {
        HStack(spacing: 0) {
            if let left = kinds.first {
                pairSide(left)
            }
            Rectangle()
                .fill(.black)
                .frame(width: vm.closedNotchSize.width - 4 + (2 * liveActivityEdgeMargin))
            if kinds.count > 1 {
                pairSide(kinds[1])
            }
        }
        .frame(width: pairCompactWidth, height: displayClosedNotchHeight, alignment: .center)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: kinds)
    }

    /// One side of the pair: the activity's glyph. Clicking it opens its tab.
    private func pairSide(_ kind: CompactActivityKind) -> some View {
        pairGlyph(kind)
            .frame(width: nativeTimerVisualSize + 2, height: nativeTimerVisualSize + 2)
            .frame(width: pairSideWidth, height: displayClosedNotchHeight)
            .contentShape(Rectangle())
            .onTapGesture { openTab(for: kind) }
            .transition(.opacity.combined(with: .scale(scale: 0.8)))
            .id(kind)
    }

    @ViewBuilder
    private func pairGlyph(_ kind: CompactActivityKind) -> some View {
        switch kind {
        case .music:
            compactClosedAlbumArt
        case .openChamberStatus:
            if let snapshot = compactOpenChamberLiveSnapshot ?? lastCompactOpenChamberSnapshot {
                OpenChamberBadgedProviderMark(
                    assetName: snapshot.leadLogoAssetName,
                    headline: snapshot.headline,
                    size: nativeTimerVisualSize + 2
                )
            }
        case .timer:
            if let model = compactTimerLiveModel ?? lastCompactTimerModel {
                TimelineView(.animation(minimumInterval: 0.5)) { _ in
                    ZStack {
                        Circle().stroke(Color.white.opacity(0.16), lineWidth: 2)
                        Circle()
                            .trim(from: 0, to: compactTimerRingProgress(for: model))
                            .stroke(compactTimerAccentColor(for: model), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .frame(width: compactTimerBadgeSize, height: compactTimerBadgeSize)
                }
            }
        case .recorder:
            if let model = compactRecorderLiveModel ?? lastCompactRecorderModel {
                TimelineView(.animation(minimumInterval: 0.08)) { _ in
                    CompactRecorderWaveformView(levels: model.levels, color: .red)
                }
            }
        case .sports:
            Image(systemName: "sportscourt.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
        case .openCodeLimits:
            if let model = compactOpenCodeLiveModel ?? lastCompactOpenCodeModel {
                let primary = openCodePrimaryWindow(openCodeLimitWindows(for: model))
                ZStack {
                    Circle().stroke(Color.white.opacity(0.16), lineWidth: 2)
                    Circle()
                        .trim(from: 0, to: openCodeRingFraction(for: primary))
                        .stroke(openCodeAccentColor(for: primary?.usagePercent ?? 0),
                                style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: compactTimerBadgeSize, height: compactTimerBadgeSize)
            }
        case .bambuddy:
            if let snapshot = compactBambuddyLiveSnapshot ?? lastCompactBambuddySnapshot {
                bambuddyRing(snapshot)
            }
        case .github:
            githubBadge(count: max(compactGitHubLiveRuns.count, lastCompactGitHubRuns.count))
        case .bluetooth, .caffeine, .customPeek, .pair:
            EmptyView()
        }
    }

    /// Opens the notch on the tab that belongs to a closed-notch activity.
    private func openTab(for kind: CompactActivityKind) {
        let widgetType: WidgetManifest.Interactive.Kind?
        switch kind {
        case .openChamberStatus: widgetType = .openChamberStatus
        case .timer: widgetType = .timer
        case .recorder: widgetType = .voiceRecorder
        case .sports: widgetType = .sports
        case .openCodeLimits: widgetType = .openCodeLimits
        case .bambuddy: widgetType = .bambuddy
        case .github: widgetType = .github
        default: widgetType = nil
        }
        if let widgetType,
           let widget = widgetEngine.widgets.first(where: {
               $0.manifest.kind == .interactive && $0.manifest.interactive?.type == widgetType
           }) {
            coordinator.currentView = .widget(id: widget.id)
        } else {
            coordinator.currentView = .home
        }
        _ = doOpen()
    }

    @ViewBuilder
    private func CaffeineCompactActivity() -> some View {
        HStack(spacing: 0) {
            ZStack {
                Circle()
                    .fill(caffeineCompactAccentColor.opacity(caffeineManager.isActive ? 0.18 : 0.12))

                Image(systemName: caffeineCompactSymbolName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(caffeineCompactAccentColor)
            }
            .frame(width: nativeTimerVisualSize, height: nativeTimerVisualSize)
            .frame(width: caffeineCompactVisualWidth, height: displayClosedNotchHeight, alignment: .leading)
            .padding(.leading, 4)

            Rectangle()
                .fill(.black)
                .frame(width: vm.closedNotchSize.width - 4 + (2 * liveActivityEdgeMargin))

            HStack(alignment: .center, spacing: 0) {
                Text(caffeineCompactPrimaryText)
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(caffeineCompactAccentColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .allowsTightening(true)
                    .contentTransition(.numericText())
            }
            .frame(width: caffeineCompactTextWidth, height: displayClosedNotchHeight, alignment: .trailing)
            .padding(.trailing, 4)
        }
        .frame(width: caffeineCompactWidth, height: displayClosedNotchHeight, alignment: .center)
        .clipped()
    }

    private var caffeineCompactPrimaryText: String {
        caffeineManager.compactPeekMessage ?? caffeineCompactTimeLabel
    }

    private var caffeineCompactAccentColor: Color {
        caffeineManager.isActive ? Color.effectiveAccent : .white.opacity(0.72)
    }

    private var caffeineCompactSymbolName: String {
        caffeineManager.isActive ? "cup.and.saucer.fill" : "cup.and.saucer"
    }

        private var caffeineCompactTimeLabel: String {
            guard let remaining = caffeineManager.remaining else { return "Until off" }
            let totalMinutes = max(1, Int(ceil(remaining / 60)))
            if totalMinutes >= 60 { return "\(totalMinutes / 60)h \(totalMinutes % 60)m" }
            return "\(totalMinutes)m"
        }

        // MARK: - GitHub CI — compact closed-notch activity

        /// Spinning arc around the code glyph, with a count when several runs go.
        private func githubBadge(count: Int) -> some View {
            ZStack {
                Circle().stroke(Color.white.opacity(0.16), lineWidth: 2)
                SpinningArc(color: .orange, lineWidth: 2.5)
                MDIIcon(name: "mdi:github", size: compactTimerBadgeSize * 0.55)
                    .foregroundStyle(.white.opacity(0.9))
            }
            .frame(width: compactTimerBadgeSize, height: compactTimerBadgeSize)
            .overlay(alignment: .topTrailing) {
                if count > 1 {
                    Text("\(count)")
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 3)
                        .frame(minWidth: 11, minHeight: 11)
                        .background(Color.white, in: Capsule())
                        .offset(x: 6, y: -5)
                }
            }
        }

        @ViewBuilder
        private func githubCompactActivity(runs: [GHRun]) -> some View {
            HStack(spacing: 0) {
                githubBadge(count: runs.count)
                    .frame(width: githubLeadingWidth, height: displayClosedNotchHeight)
                    .contentShape(Rectangle())
                    .onTapGesture { openTab(for: .github) }

                Rectangle()
                    .fill(.black)
                    .frame(width: vm.closedNotchSize.width - 4 + (2 * liveActivityEdgeMargin))

                // Elapsed time of the oldest running job.
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let seconds = max(0, Int(context.date.timeIntervalSince(runs.first?.startedAt ?? context.date)))
                    Text(String(format: "%d:%02d", seconds / 60, seconds % 60))
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(width: githubTrailingWidth, height: displayClosedNotchHeight, alignment: .center)
            }
            .frame(width: githubCompactWidth, height: displayClosedNotchHeight, alignment: .center)
        }

        // MARK: - Bambuddy printers — compact closed-notch activity

        /// Progress ring of the print that finishes first, with a count badge
        /// when several printers are busy.
        private func bambuddyRing(_ snapshot: BambuddySnapshot) -> some View {
            let lead = snapshot.lead
            let color = (lead?.needsAttention ?? false) ? (lead?.hasError == true ? Color.red : lead?.phase.color ?? .white) : BambuddyPhase.printing.color
            return ZStack {
                Circle().stroke(Color.white.opacity(0.16), lineWidth: 2)
                Circle()
                    .trim(from: 0, to: CGFloat((lead?.progress ?? 0) / 100))
                    .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: lead?.phase == .paused ? "pause.fill" : "cube.fill")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(color)
            }
            .frame(width: compactTimerBadgeSize, height: compactTimerBadgeSize)
            .overlay(alignment: .topTrailing) {
                if snapshot.active.count > 1 {
                    Text("\(snapshot.active.count)")
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 3)
                        .frame(minWidth: 11, minHeight: 11)
                        .background(Color.white, in: Capsule())
                        .offset(x: 6, y: -5)
                }
            }
        }

        @ViewBuilder
        private func bambuddyCompactActivity(snapshot: BambuddySnapshot) -> some View {
            let lead = snapshot.lead
            HStack(spacing: 0) {
                bambuddyRing(snapshot)
                    .frame(width: bambuddyLeadingWidth, height: displayClosedNotchHeight)
                    .contentShape(Rectangle())
                    .onTapGesture { openTab(for: .bambuddy) }

                Rectangle()
                    .fill(.black)
                    .frame(width: vm.closedNotchSize.width - 4 + (2 * liveActivityEdgeMargin))

                Text(lead?.remainingMinutes.map(BambuddyFormatting.compactMinutes) ?? "\(Int(lead?.progress ?? 0))%")
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(lead?.phase == .paused ? Color.yellow : BambuddyPhase.printing.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: bambuddyTrailingWidth, height: displayClosedNotchHeight, alignment: .center)
            }
            .frame(width: bambuddyCompactWidth, height: displayClosedNotchHeight, alignment: .center)
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: snapshot)
        }

        // MARK: - OpenChamber status — compact closed-notch activity

        @ViewBuilder
        private func openChamberCompactActivity(snapshot: OpenChamberStatusSnapshot) -> some View {
            HStack(spacing: 0) {
                OpenChamberBadgedProviderMark(
                    assetName: snapshot.leadLogoAssetName,
                    headline: snapshot.headline,
                    size: nativeTimerVisualSize + 2
                )
                .overlay(alignment: .topTrailing) {
                    if snapshot.activeCount > 1 {
                        Text("\(snapshot.activeCount)")
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 3)
                            .frame(minWidth: 11, minHeight: 11)
                            .background(Color.white, in: Capsule())
                            .offset(x: 5, y: -4)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(width: openChamberLeadingWidth, height: displayClosedNotchHeight)

                Rectangle()
                    .fill(.black)
                    .frame(width: vm.closedNotchSize.width - 4 + (2 * liveActivityEdgeMargin))

                OpenChamberCompactReadout(snapshot: snapshot)
                    .frame(width: openChamberTrailingWidth, height: displayClosedNotchHeight, alignment: .center)
            }
            .frame(width: openChamberCompactWidth, height: displayClosedNotchHeight, alignment: .center)
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: snapshot)
        }

        // MARK: - OpenCode Go usage — compact closed-notch activity

        @ViewBuilder
        private func openCodeLimitsCompactActivity(model: OpenCodeLimitsWidgetModel) -> some View {
            let windows = openCodeLimitWindows(for: model)
            let primary = openCodePrimaryWindow(windows)

            HStack(spacing: 0) {
                // Leading visual: a compact ring gauge for the primary window.
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.16), lineWidth: 2)

                    Circle()
                        .trim(from: 0, to: openCodeRingFraction(for: primary))
                        .stroke(
                            openCodeAccentColor(for: primary?.usagePercent ?? 0),
                            style: StrokeStyle(lineWidth: 2, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))

                    Image(systemName: "chart.bar.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .frame(width: nativeTimerVisualSize, height: nativeTimerVisualSize)
                .frame(width: openCodeLimitsLeadingWidth, height: displayClosedNotchHeight, alignment: .leading)
                .padding(.leading, 4)

                Rectangle()
                    .fill(.black)
                    .frame(width: vm.closedNotchSize.width - 4 + (2 * liveActivityEdgeMargin))

                HStack(alignment: .center, spacing: 0) {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(openCodePrimarySummary(primary))
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .contentTransition(.numericText())

                        if let secondary = openCodeSecondaryWindow(windows), secondary.key != primary?.key {
                            Text(secondary.compactSummary)
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.55))
                                .lineLimit(1)
                        }
                    }
                }
                .frame(width: openCodeLimitsTrailingWidth, height: displayClosedNotchHeight, alignment: .trailing)
                .padding(.trailing, 4)
            }
            .frame(width: openCodeLimitsCompactWidth, height: displayClosedNotchHeight, alignment: .center)
            .clipped()
        }

        /// Windows the user asked to surface (respects show-weekly / show-monthly).
        private func openCodeLimitWindows(for model: OpenCodeLimitsWidgetModel) -> [OpenCodeUsageWindow] {
            guard let snapshot = model.snapshot else { return [] }

            var windows: [OpenCodeUsageWindow] = []
            if let rolling = snapshot.rolling { windows.append(rolling) }
            if Defaults[.openCodeLimitsShowWeekly], let weekly = snapshot.weekly { windows.append(weekly) }
            if Defaults[.openCodeLimitsShowMonthly], let monthly = snapshot.monthly { windows.append(monthly) }
            return windows
        }

        private func openCodePrimaryWindow(_ windows: [OpenCodeUsageWindow]) -> OpenCodeUsageWindow? {
            windows.max(by: { $0.usagePercent < $1.usagePercent })
        }

        private func openCodeSecondaryWindow(_ windows: [OpenCodeUsageWindow]) -> OpenCodeUsageWindow? {
            let primary = openCodePrimaryWindow(windows)
            return windows.first { $0.key != primary?.key }
        }

        private func openCodeRingFraction(for window: OpenCodeUsageWindow?) -> CGFloat {
            guard let usagePercent = window?.usagePercent else { return 0 }
            return min(max(CGFloat(usagePercent) / 100.0, 0.02), 1)
        }

        private func openCodePrimarySummary(_ window: OpenCodeUsageWindow?) -> String {
            guard let window else { return "--" }
            return "\(window.label) \(window.usagePercent)%"
        }

        /// Warm amber → orange → red as a window approaches its cap.
        private func openCodeAccentColor(for percent: Int) -> Color {
            switch percent {
            case 80...: return .red
            case 50..<80:
                return Color(red: 0.96, green: 0.52, blue: 0.20)
            default:
                return Color(red: 0.98, green: 0.72, blue: 0.30)
            }
        }

    @ViewBuilder
    private func BluetoothConnectionCompactActivity(event: BluetoothConnectionEvent) -> some View {
        let statusColor: Color = event.isConnected ? .green : .red
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: event.device.symbolName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                Text(event.device.name)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 5)
            .frame(width: bluetoothDeviceNameWidth, height: displayClosedNotchHeight, alignment: .leading)

            Rectangle()
                .fill(.black)
                .frame(width: vm.closedNotchSize.width - 4 + (2 * liveActivityEdgeMargin))

            HStack(spacing: 6) {
                Image(systemName: event.isConnected ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .foregroundStyle(statusColor)
                Text(event.isConnected ? "Connected" : "Disconnected")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(event.isConnected ? statusColor : .white.opacity(0.72))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 4)
            .frame(width: bluetoothStatusWidth, height: displayClosedNotchHeight, alignment: .trailing)
        }
    }

    @ViewBuilder
    func CustomPeekCompactActivity(peek: CustomPeek) -> some View {
        let leftWidth = peek.side == .right ? 0 : customPeekContentWidth(peek, left: true)
        let rightWidth = peek.side == .left ? 0 : customPeekContentWidth(peek, left: false)
        HStack(spacing: 0) {
            if peek.side != .right {
                customPeekLabel(peek, left: true)
                    .frame(width: leftWidth, height: displayClosedNotchHeight, alignment: .leading)
            }
            Rectangle().fill(.black)
                .frame(width: vm.closedNotchSize.width - 4 + (2 * liveActivityEdgeMargin))
            if peek.side != .left {
                customPeekLabel(peek, left: false)
                    .frame(width: rightWidth, height: displayClosedNotchHeight, alignment: .trailing)
            }
        }
    }

    @ViewBuilder
    private func customPeekLabel(_ peek: CustomPeek, left: Bool) -> some View {
        let text = left ? peek.title : (peek.message ?? "")
        HStack(spacing: 5) {
            if left, let icon = peek.icon, !icon.isEmpty {
                // Home Assistant alerts use the device's own Material Design icon.
                if icon.hasPrefix("mdi:") {
                    MDIIcon(name: icon, size: 15).foregroundStyle(peek.accent)
                } else {
                    Image(systemName: icon).foregroundStyle(peek.accent)
                }
            }
            Text(text)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(left ? .white : peek.accent)
                .lineLimit(1).minimumScaleFactor(0.7).allowsTightening(true)
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    func NativeTimerCompactActivity(model: TimerWidgetModel) -> some View {
        TimelineView(.animation(minimumInterval: 0.2)) { _ in
                HStack(spacing: 0) {
                    compactTimerLeadingVisual(for: model)

                    Rectangle()
                        .fill(.black)
                        .frame(width: vm.closedNotchSize.width - 4 + (2 * liveActivityEdgeMargin))

                    HStack(alignment: .center, spacing: 0) {
                        Text(compactTimerPrimaryText(for: model))
                            .font(.system(size: 13, weight: .regular, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(compactTimerAccentColor(for: model))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .fixedSize(horizontal: true, vertical: false)
                            .transaction { transaction in
                                if model.mode == .timer {
                                    transaction.animation = nil
                                    transaction.disablesAnimations = true
                                }
                            }
                    }
                    .frame(width: nativeTimerTimeWidth, height: displayClosedNotchHeight, alignment: .trailing)
                    .padding(.trailing, 4)
                }
                .frame(width: nativeTimerCompactWidth, height: displayClosedNotchHeight, alignment: .center)
        }
    }

    @ViewBuilder
    func NativeRecorderCompactActivity(model: VoiceRecorderWidgetModel) -> some View {
        TimelineView(.animation(minimumInterval: 0.08)) { _ in
                HStack(spacing: 0) {
                    if showsCompactMusicArtwork {
                        compactClosedAlbumArt
                    } else {
                        CompactRecorderWaveformView(
                            levels: model.levels,
                            color: .red
                        )
                        .frame(width: nativeTimerVisualSize, height: displayClosedNotchHeight)
                    }

                    Rectangle()
                        .fill(.black)
                        .frame(width: vm.closedNotchSize.width - 4 + (2 * liveActivityEdgeMargin))

                    HStack(alignment: .center, spacing: 0) {
                        Text(model.displayTime)
                            .font(.system(size: 13, weight: .regular, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.red)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .allowsTightening(true)
                    }
                    .frame(width: nativeRecorderTimeWidth, height: displayClosedNotchHeight, alignment: .trailing)
                    .padding(.trailing, 4)
                }
                .frame(width: nativeRecorderCompactWidth, height: displayClosedNotchHeight, alignment: .center)
        }
    }

    @ViewBuilder
    func ColorPickerLiveActivity() -> some View {
        let resolvedColor = compactColorPickerColor?.swiftUIColor ?? Color.effectiveAccent
        let hexValue = compactColorPickerColor?.hexString ?? "Pick Color"

        HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(resolvedColor)
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(.white.opacity(0.28), lineWidth: 1)
                }
                .frame(width: colorPickerCompactSideSize, height: colorPickerCompactSideSize)

            Rectangle()
                .fill(.black)
                .frame(width: vm.closedNotchSize.width - 4 + (2 * liveActivityEdgeMargin))

            HStack(alignment: .center) {
                Text(hexValue)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
            }
            .frame(width: colorPickerCompactCodeWidth, height: displayClosedNotchHeight, alignment: .trailing)
            .padding(.trailing, 3)
        }
        .frame(width: compactColorPickerWidth, height: displayClosedNotchHeight, alignment: .center)
    }

    @ViewBuilder
    func TimerLiveActivity(animationNamespace: Namespace.ID) -> some View {
        if let model = compactTimerModel {
            let isFinished = model.countdownState.shouldShowCompletionBanner

            HStack(spacing: 0) {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.16), lineWidth: 2)

                    Circle()
                        .trim(from: 0, to: max(0.02, 1 - model.countdownState.progress))
                        .stroke(
                            Color.white,
                            style: StrokeStyle(lineWidth: 2, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: timerCompactRingSize, height: timerCompactRingSize)
                .matchedGeometryEffect(id: "timer-ring", in: animationNamespace)
                .padding(.trailing, 2)

                Rectangle()
                    .fill(.black)
                    .frame(width: vm.closedNotchSize.width - 4 + (2 * liveActivityEdgeMargin))

                HStack {
                    Text(isFinished ? "Time's up!" : model.displayTime)
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.9)
                }
                .frame(width: timerCompactTextWidth, height: displayClosedNotchHeight, alignment: .trailing)
                .padding(.trailing, 4)
            }
            .frame(width: compactTimerWidth, height: displayClosedNotchHeight, alignment: .center)
        }
    }

    @ViewBuilder
    var dragDetector: some View {
        if Defaults[.interestingShelf] && vm.notchState == .closed {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], isTargeted: $vm.dragDetectorTargeting) { providers in
            vm.dropEvent = true
            ShelfStateViewModel.shared.load(providers)
            return true
        }
        } else {
            EmptyView()
        }
    }

    @discardableResult
    private func doOpen() -> Bool {
        var didOpen = false
        withAnimation(animationSpring) {
            didOpen = vm.open()
        }
        return didOpen
    }

    // MARK: - Hover Management

    private static func pointerIsInNotchWindow() -> Bool {
        let point = NSEvent.mouseLocation
        return NSApp.windows.contains { $0 is InterestingNotchSkyLightWindow && $0.isVisible && $0.frame.contains(point) }
    }

    private func handleHover(_ hovering: Bool) {
        if coordinator.firstLaunch { return }
        hoverTask?.cancel()
        
        if hovering {
            holdOpenAfterTabSwitch = false
            withAnimation(animationSpring) {
                isHovering = true
            }
            
            if vm.notchState == .closed && Defaults[.enableHaptics] {
                haptics.toggle()
            }
            
            guard vm.notchState == .closed,
                  (!coordinator.shouldShowSneakPeek(on: vm.screenUUID) || allowsHoverDuringSneakPeek),
                  Defaults[.openNotchOnHover] else { return }
            
            hoverTask = Task {
                try? await Task.sleep(for: .seconds(Defaults[.minimumHoverDuration]))
                guard !Task.isCancelled else { return }
                
                await MainActor.run {
                    guard self.vm.notchState == .closed,
                          self.isHovering,
                          (!self.coordinator.shouldShowSneakPeek(on: self.vm.screenUUID) || self.allowsHoverDuringSneakPeek) else { return }
                    
                    self.doOpen()
                }
            }
        } else {
            hoverTask = Task {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                // Right after a tab switch, wait until the pointer actually
                // leaves the notch area (or comes back, which cancels this).
                while self.holdOpenAfterTabSwitch && Self.pointerIsInNotchWindow() {
                    try? await Task.sleep(for: .milliseconds(150))
                    guard !Task.isCancelled else { return }
                }
                self.holdOpenAfterTabSwitch = false
                
                await MainActor.run {
                    withAnimation(animationSpring) {
                        self.isHovering = false
                    }

                    // Timer completion is a temporary expanded view. Once the
                    // pointer leaves, release its keep-open context so the
                    // normal notch close animation can run.
                    if self.coordinator.temporaryOpenContext != nil {
                        self.coordinator.dismissTemporaryOpenContext()
                    }
                    
                    if self.vm.notchState == .open && !self.vm.isBatteryPopoverActive && !SharingStateManager.shared.preventNotchClose && !self.coordinator.shouldKeepNotchOpenWithoutHover {
                        self.vm.close()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func SportsCompactActivity(game: GameSnapshot) -> some View {
        TimelineView(.animation(minimumInterval: 0.2)) { _ in
            switch game.leagueDefinition.format {
            case .sets:
                compactSportsShell(game: game) {
                    HStack(spacing: 10) {
                        Text(compactTennisCode(for: game.home.name))
                            .font(.system(size: 13, weight: .regular, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)

                        Text(game.home.score)
                            .font(.system(size: 13, weight: .regular, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                } right: {
                    HStack(spacing: 10) {
                        Text(game.away.score)
                            .font(.system(size: 13, weight: .regular, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)

                        Text(compactTennisCode(for: game.away.name))
                            .font(.system(size: 13, weight: .regular, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)

                        compactSportsExtraLiveBadge
                    }
                }
            case .leaderboard:
                if game.followedTeamID != "league", game.leagueDefinition.sport == "racing", let first = game.leaderboardEntries.first {
                    compactSportsShell(game: game) {
                        HStack(spacing: 10) {
                            Text("P\(first.position)")
                                .font(.system(size: 13, weight: .regular, design: .rounded))
                                .foregroundStyle(Color.effectiveAccent)

                            Text(compactLeaderboardName(first.name))
                                .font(.system(size: 13, weight: .regular, design: .rounded))
                                .foregroundStyle(.white.opacity(0.92))
                                .lineLimit(1)
                        }
                    } right: {
                        if let second = game.leaderboardEntries.dropFirst().first {
                            HStack(spacing: 8) {
                                Text(compactLeaderboardName(second.name))
                                    .font(.system(size: 13, weight: .regular, design: .rounded))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)

                                Text(compactLeaderboardTrailing(second))
                                    .font(.system(size: 13, weight: .regular, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.7))
                                    .lineLimit(1)

                                compactSportsExtraLiveBadge
                            }
                        }
                    }
                } else {
                    compactSportsShell(game: game) {
                        HStack(spacing: 10) {
                            Text(game.leagueDefinition.name == "Formula 1" ? "F1" : game.leagueDefinition.name)
                                .font(.system(size: 13, weight: .regular, design: .rounded))
                                .foregroundStyle(Color.effectiveAccent)
                                .lineLimit(1)

                            Text(compactLeaderboardStatus(for: game))
                                .font(.system(size: 13, weight: .regular, design: .rounded))
                                .foregroundStyle(.white.opacity(0.72))
                                .lineLimit(1)
                        }
                    } right: {
                        if let leader = game.leaderboardEntries.first {
                            HStack(spacing: 10) {
                                Text("P\(leader.position)")
                                    .font(.system(size: 13, weight: .regular, design: .rounded))
                                    .foregroundStyle(Color.effectiveAccent)

                                Text(compactLeaderboardName(leader.name))
                                    .font(.system(size: 13, weight: .regular, design: .rounded))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)

                                compactSportsExtraLiveBadge
                            }
                        }
                    }
                }
            case .teamScore, .innings:
                compactSportsShell(game: game) {
                    HStack(spacing: 8) {
                        RemoteSportsLogoView(urlString: game.home.logoURL)
                            .frame(width: 18, height: 18)

                        Text(game.home.score)
                            .font(.system(size: 13, weight: .regular, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                } right: {
                    HStack(spacing: 8) {
                        Text(game.away.score)
                            .font(.system(size: 13, weight: .regular, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)

                        RemoteSportsLogoView(urlString: game.away.logoURL)
                            .frame(width: 18, height: 18)

                        if let status = compactTeamScoreStatus(for: game) {
                            Text(status)
                                .font(.system(size: 13, weight: .regular, design: .rounded))
                                .foregroundStyle(Color.effectiveAccent)
                                .lineLimit(1)
                        }

                        compactSportsExtraLiveBadge
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func compactSportsShell<Left: View, Right: View>(
        game: GameSnapshot,
        @ViewBuilder left: () -> Left,
        @ViewBuilder right: () -> Right
    ) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 0) {
                left()
            }
            .padding(.leading, 2)
            .padding(.trailing, 1)
            .frame(width: compactSportsLeadingWidth(for: game), height: displayClosedNotchHeight, alignment: .leading)

            Rectangle()
                .fill(.black)
                .frame(width: vm.closedNotchSize.width - 4 + (2 * liveActivityEdgeMargin))

            HStack(spacing: 0) {
                right()
            }
            .padding(.leading, 1)
            .padding(.trailing, 2)
            .frame(width: compactSportsTrailingWidth(for: game), height: displayClosedNotchHeight, alignment: .trailing)
        }
        .frame(width: compactSportsWidth(for: game), height: displayClosedNotchHeight, alignment: .center)
        .clipped()
    }

    @ViewBuilder
    private var compactSportsExtraLiveBadge: some View {
        let additionalCount = compactSportsModel?.compactAdditionalLiveCount ?? 0
        if additionalCount > 0 {
            Text("+\(additionalCount)")
                .font(.system(size: 11, weight: .regular, design: .rounded))
                .foregroundStyle(.white.opacity(0.68))
                .lineLimit(1)
        }
    }

    private func compactTeamScoreStatus(for game: GameSnapshot) -> String? {
        if let firstEvent = game.events.first, !firstEvent.minute.isEmpty {
            return firstEvent.minute
        }
        if !game.clock.isEmpty {
            return game.clock
        }
        if !game.statusDetail.isEmpty {
            return game.statusDetail
        }
        return nil
    }

    private func compactLeaderboardStatus(for game: GameSnapshot) -> String {
        let raw = !game.statusDetail.isEmpty ? game.statusDetail : game.clock
        guard !raw.isEmpty else { return "Live" }
        if let slashIndex = raw.firstIndex(of: "/") {
            return raw[..<slashIndex].trimmingCharacters(in: .whitespaces)
        }
        return raw
    }

    private func compactLeaderboardName(_ name: String) -> String {
        let parts = name.split(separator: " ")
        return String(parts.last ?? Substring(name))
    }

    private func compactLeaderboardTrailing(_ entry: SportsLeaderboardEntry) -> String {
        if let trailing = entry.trailingText, !trailing.isEmpty {
            return "P\(entry.position) \(trailing)"
        }
        return "P\(entry.position)"
    }

    private func compactTennisCode(for name: String) -> String {
        let parts = name.split(separator: " ")
        let source = parts.last.map(String.init) ?? name
        return String(source.prefix(3)).uppercased()
    }

	    private var allowsHoverDuringSneakPeek: Bool {
        switch coordinator.sneakPeekState(for: vm.screenUUID).type {
        case .colorPicker:
            return true
        default:
            return false
        }
    }

    // MARK: - Gesture Handling

    private func handleDownGesture(translation: CGFloat, phase: NSEvent.Phase) {
        guard vm.notchState == .closed else { return }

        if phase == .ended {
            withAnimation(animationSpring) { gestureProgress = .zero }
            return
        }

        withAnimation(animationSpring) {
            gestureProgress = (translation / Defaults[.gestureSensitivity]) * 20
        }

        if translation > Defaults[.gestureSensitivity] {
            if Defaults[.enableHaptics] {
                haptics.toggle()
            }
            withAnimation(animationSpring) {
                gestureProgress = .zero
            }
            doOpen()
        }
    }

    private func handleNextTrackGesture(translation: CGFloat, phase: NSEvent.Phase) {
        handleHorizontalMediaGesture(translation: translation, phase: phase, feedback: -1) {
            musicManager.nextTrack()
        }
    }

    private func handlePreviousTrackGesture(translation: CGFloat, phase: NSEvent.Phase) {
        handleHorizontalMediaGesture(translation: translation, phase: phase, feedback: 1) {
            musicManager.previousTrack()
        }
    }

    private func handleHorizontalMediaGesture(
        translation: CGFloat,
        phase: NSEvent.Phase,
        feedback: CGFloat,
        action: () -> Void
    ) {
        guard isHorizontalMediaGestureContext else {
            resetHorizontalMediaGesture()
            return
        }
        guard phase != .ended else {
            resetHorizontalMediaGesture()
            return
        }
        guard !horizontalMediaGestureTriggered else { return }
        guard translation > Defaults[.gestureSensitivity] else { return }

        horizontalMediaGestureTriggered = true
        triggerHorizontalMediaFeedback(feedback)
        action()

        if Defaults[.enableHaptics] {
            haptics.toggle()
        }
    }

    private func resetHorizontalMediaGesture() {
        horizontalMediaGestureTriggered = false
    }

    private func triggerHorizontalMediaFeedback(_ feedback: CGFloat) {
        withAnimation(.interactiveSpring(response: 0.18, dampingFraction: 0.62)) {
            horizontalMediaGestureFeedback = feedback
            if vm.notchState == .closed {
                gestureProgress = 2
            }
        }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(140))
            withAnimation(animationSpring) {
                horizontalMediaGestureFeedback = .zero
                if vm.notchState == .closed {
                    gestureProgress = .zero
                }
            }
        }
    }

    private var isHorizontalMediaGestureContext: Bool {
        switch vm.notchState {
        case .closed:
            guard !vm.hideOnClosed else { return false }

            if coordinator.shouldShowSneakPeek(on: vm.screenUUID) {
                return coordinator.sneakPeekState(for: vm.screenUUID).type == .music
            }

            guard !coordinator.expandingView.show || coordinator.expandingView.type == .music else {
                return false
            }

            return coordinator.musicLiveActivityEnabled && (musicManager.isPlaying || !musicManager.isPlayerIdle)

        case .open:
            return coordinator.currentView == .home && !musicManager.isPlayerIdle && isHoveringMusicArea
        }
    }

    private var compactColorPickerColor: ColorPickerHSBAColor? {
        if
            let widget = widgetEngine.widgets.first(where: {
                $0.manifest.kind == .interactive && $0.manifest.interactive?.type == .colorPicker
            }),
            let model = widget.interactiveRuntime as? ColorPickerWidgetModel
        {
            return model.color
        }

        if let entry = Defaults[.colorPickerRecentHistory].first {
            return ColorPickerHistoryStore.restore(entry)
        }

        return nil
    }

    private var compactTimerModel: TimerWidgetModel? {
        guard
            let widget = widgetEngine.widgets.first(where: {
                $0.manifest.kind == .interactive && $0.manifest.interactive?.type == .timer
            }),
            let model = widget.interactiveRuntime as? TimerWidgetModel
        else {
            return nil
        }

        return model
    }

    private var compactTimerLiveModel: TimerWidgetModel? {
        guard let model = compactTimerModel else { return nil }

        switch model.mode {
        case .timer:
            switch model.countdownState.phase {
            case .running, .paused:
                return model
            case .idle, .finished:
                return nil
            }
        case .stopwatch:
            switch model.stopwatchState.phase {
            case .running, .paused:
                return model
            case .idle, .finished:
                return nil
            }
        }
    }

    private var compactRecorderLiveModel: VoiceRecorderWidgetModel? {
        guard
            let widget = widgetEngine.widgets.first(where: {
                $0.manifest.kind == .interactive && $0.manifest.interactive?.type == .voiceRecorder
            }),
            let model = widget.interactiveRuntime as? VoiceRecorderWidgetModel,
            model.isRecording
        else {
            return nil
        }

        return model
    }

    private var compactSportsModel: SportsWidgetModel? {
        guard
            let widget = widgetEngine.widgets.first(where: {
                $0.manifest.kind == .interactive && $0.manifest.interactive?.type == .sports
            }),
            let model = widget.interactiveRuntime as? SportsWidgetModel
        else {
            return nil
        }
    
        return model
    }

    private var compactOpenChamberModel: OpenChamberStatusWidgetModel? {
        widgetEngine.widgets.first(where: {
            $0.manifest.kind == .interactive && $0.manifest.interactive?.type == .openChamberStatus
        })?.interactiveRuntime as? OpenChamberStatusWidgetModel
    }

    /// Non-nil only when the widget opts in to the closed notch and has something to show.
    private var compactOpenChamberLiveSnapshot: OpenChamberStatusSnapshot? {
        guard let model = compactOpenChamberModel, model.showsInClosedNotch else { return nil }
        return model.snapshot
    }

    private var compactBambuddyModel: BambuddyWidgetModel? {
        widgetEngine.widgets.first(where: {
            $0.manifest.kind == .interactive && $0.manifest.interactive?.type == .bambuddy
        })?.interactiveRuntime as? BambuddyWidgetModel
    }

    /// Non-nil only while something is printing and the widget opts in.
    private var compactBambuddyLiveSnapshot: BambuddySnapshot? {
        guard let model = compactBambuddyModel, model.showsInClosedNotch,
              let snapshot = model.snapshot, !snapshot.active.isEmpty,
              !vm.hideOnClosed,
              !coordinator.expandingView.show || coordinator.expandingView.type == .music
        else { return nil }
        return snapshot
    }

    private var compactGitHubModel: GitHubWidgetModel? {
        widgetEngine.widgets.first(where: {
            $0.manifest.kind == .interactive && $0.manifest.interactive?.type == .github
        })?.interactiveRuntime as? GitHubWidgetModel
    }

    /// Running CI on your branches, when the widget opts in.
    private var compactGitHubLiveRuns: [GHRun] {
        guard let model = compactGitHubModel, model.showsInClosedNotch,
              !vm.hideOnClosed,
              !coordinator.expandingView.show || coordinator.expandingView.type == .music
        else { return [] }
        return model.activeRuns
    }

    private var compactGitHubModelPublisher: AnyPublisher<Void, Never> {
        guard let model = compactGitHubModel else {
            return Empty<Void, Never>(completeImmediately: false).eraseToAnyPublisher()
        }
        return model.objectWillChange.eraseToAnyPublisher()
    }

    private var compactHomeAssistantModel: HomeAssistantWidgetModel? {
        widgetEngine.widgets.first(where: {
            $0.manifest.kind == .interactive && $0.manifest.interactive?.type == .homeAssistant
        })?.interactiveRuntime as? HomeAssistantWidgetModel
    }

    private var compactHomeAssistantModelPublisher: AnyPublisher<Void, Never> {
        guard let model = compactHomeAssistantModel else {
            return Empty<Void, Never>(completeImmediately: false).eraseToAnyPublisher()
        }
        // `$alert` replays its current value to every new subscriber, and this
        // publisher is rebuilt on each body pass. Without dropFirst that replay
        // triggers another pass, looping forever.
        return model.$alert.dropFirst().map { _ in () }.eraseToAnyPublisher()
    }

    private var compactBambuddyModelPublisher: AnyPublisher<Void, Never> {
        guard let model = compactBambuddyModel else {
            return Empty<Void, Never>(completeImmediately: false).eraseToAnyPublisher()
        }
        return model.objectWillChange.eraseToAnyPublisher()
    }

    private var compactOpenChamberModelPublisher: AnyPublisher<Void, Never> {
        guard let model = compactOpenChamberModel else {
            return Empty<Void, Never>(completeImmediately: false).eraseToAnyPublisher()
        }
        return model.objectWillChange.eraseToAnyPublisher()
    }

    private var compactOpenCodeModel: OpenCodeLimitsWidgetModel? {
        guard
            let widget = widgetEngine.widgets.first(where: {
                $0.manifest.kind == .interactive && $0.manifest.interactive?.type == .openCodeLimits
            }),
            let model = widget.interactiveRuntime as? OpenCodeLimitsWidgetModel
        else {
            return nil
        }
    
        return model
    }

    private var compactOpenCodeLiveModel: OpenCodeLimitsWidgetModel? {
        guard let model = compactOpenCodeModel, model.hasLiveData else { return nil }
        return model
    }

    private var compactOpenCodeModelPublisher: AnyPublisher<Void, Never> {
        guard let model = compactOpenCodeModel else {
            return Empty<Void, Never>(completeImmediately: false).eraseToAnyPublisher()
        }
        return model.objectWillChange.eraseToAnyPublisher()
    }

    private var compactSportsModelPublisher: AnyPublisher<Void, Never> {
        guard let model = compactSportsModel else {
            return Empty<Void, Never>(completeImmediately: false).eraseToAnyPublisher()
        }
        return model.objectWillChange.eraseToAnyPublisher()
    }

    private var compactSportsGame: GameSnapshot? {
        compactSportsModel?.compactGame
    }

    private var showsCompactMusicArtwork: Bool {
        coordinator.musicLiveActivityEnabled
            && (musicManager.isPlaying || !musicManager.isPlayerIdle)
            && !vm.hideOnClosed
    }

    private func compactTimerLeadingVisual(for model: TimerWidgetModel) -> some View {
        Group {
            if showsCompactMusicArtwork {
                compactClosedAlbumArt
            } else {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.16), lineWidth: 2)

                    Circle()
                        .trim(from: 0, to: compactTimerRingProgress(for: model))
                        .stroke(
                            compactTimerAccentColor(for: model),
                            style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: compactTimerBadgeSize, height: compactTimerBadgeSize)
            }
        }
        .frame(width: nativeTimerVisualSize + 6, height: displayClosedNotchHeight, alignment: .leading)
        .padding(.leading, 4)
    }

    private var compactClosedAlbumArt: some View {
        let baseArtSize = displayClosedNotchHeight - 12
        let scaledArtSize: CGFloat = {
            if let scale = cornerRadiusScaleFactor {
                return displayClosedNotchHeight - 12 * scale
            }
            return baseArtSize
        }()

        // Appears in place; no matched-geometry flight from the open player.
        return Image(nsImage: musicManager.albumArt)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: scaledArtSize * 0.3, style: .continuous))
            .frame(
                width: scaledArtSize,
                height: scaledArtSize
            )
    }

    private func compactTimerRingProgress(for model: TimerWidgetModel) -> CGFloat {
        guard model.mode == .timer else { return 1 }
        let progress = max(0.02, 1 - model.countdownState.progress)
        return CGFloat(min(max(progress, 0.02), 1))
    }

    private func compactTimerIconName(for model: TimerWidgetModel) -> String {
        if model.mode == .stopwatch { return "stopwatch" }
        return model.countdownState.phase == .finished ? "bell.fill" : "timer"
    }

    private func compactTimerPrimaryText(for model: TimerWidgetModel) -> String {
        return model.displayTime
    }

    private func compactTimerAccentColor(for model: TimerWidgetModel) -> Color {
        widgetAccent
    }

}

private struct CalendarTabPageView: View {
    @EnvironmentObject var vm: InterestingViewModel

    var body: some View {
        GeometryReader { geometry in
            HStack {
                let expandedCalendarWidth = max(CGFloat(215), geometry.size.width - 24)

                FullTabCalendarView()
                    .frame(width: expandedCalendarWidth, alignment: .topLeading)
                    .onHover { isHovering in
                        vm.isHoveringCalendar = isHovering
                    }
                    .environmentObject(vm)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(.leading, 12)
            .padding(.trailing, 12)
            .padding(.top, 2)
        }
    }
}

private struct CompactRecorderWaveformView: View {
    let levels: [Float]
    let color: Color

    var body: some View {
        Canvas { context, size in
            guard !levels.isEmpty else { return }

            let spacing: CGFloat = 1
            let barWidth = max(1, (size.width - spacing * CGFloat(levels.count - 1)) / CGFloat(levels.count))
            let centerY = size.height / 2
            let maxHeight = max(1, size.height * 0.42)

            for (index, level) in levels.enumerated() {
                let x = CGFloat(index) * (barWidth + spacing)
                let height = max(1.5, CGFloat(level) * maxHeight)
                let rect = CGRect(
                    x: x,
                    y: centerY - height,
                    width: barWidth,
                    height: height * 2
                )
                context.fill(
                    Path(roundedRect: rect, cornerRadius: barWidth / 2),
                    with: .color(color.opacity(0.35 + 0.65 * Double(index) / Double(max(levels.count - 1, 1))))
                )
            }
        }
        .drawingGroup()
    }
}

struct FullScreenDropDelegate: DropDelegate {
    @Binding var isTargeted: Bool
    let onDrop: () -> Void

    func dropEntered(info _: DropInfo) {
        isTargeted = true
    }

    func dropExited(info _: DropInfo) {
        isTargeted = false
    }

    func performDrop(info _: DropInfo) -> Bool {
        isTargeted = false
        onDrop()
        return true
    }

}

struct GeneralDropTargetDelegate: DropDelegate {
    @Binding var isTargeted: Bool

    func dropEntered(info: DropInfo) {
        isTargeted = true
    }

    func dropExited(info: DropInfo) {
        isTargeted = false
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        return DropProposal(operation: .cancel)
    }

    func performDrop(info: DropInfo) -> Bool {
        return false
    }
}

#Preview {
    let vm = InterestingViewModel()
    vm.open()
    return ContentView()
        .environmentObject(vm)
        .frame(width: vm.notchSize.width, height: vm.notchSize.height)
}

