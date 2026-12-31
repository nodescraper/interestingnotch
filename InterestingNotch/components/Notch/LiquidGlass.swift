//
//  LiquidGlass.swift
//  InterestingNotch
//
//  Optional macOS 26 Liquid Glass look: a dark glass notch panel and a
//  floating glass tab pill under the open notch. Falls back to the solid
//  black notch on older systems or when the setting is off.
//

import Defaults
import SwiftUI

enum LiquidGlass {
    static var isSupported: Bool {
        if #available(macOS 26, *) { return true }
        return false
    }

    /// Black tint over the glass panel and tab bar: dark enough to read white
    /// text over any window, with the glass still showing.
    static let darkness: Double = 0.7

    @MainActor
    static var isEnabled: Bool {
        isSupported && Defaults[.liquidGlassNotch]
    }
}

/// Background for the notch panel: dark-tinted clear Liquid Glass, like
/// Droplet. The dark tint stops the milky frosted look over light content and
/// keeps white text readable; the glass refraction shows at the edges. A thin
/// band at the top is faded to black to blend into the hardware notch.
struct NotchPanelBackground<S: Shape>: View {
    let shape: S
    let useGlass: Bool

    /// Height of the black band that hides the seam with the hardware notch.
    private let notchBlendHeight: CGFloat = 44

    var body: some View {
        if useGlass, #available(macOS 26, *) {
            // Real clear Liquid Glass over the whole panel, like Control Center.
            Color.clear
                .glassEffect(.clear.tint(.black.opacity(LiquidGlass.darkness)), in: shape)
                .overlay(alignment: .top) {
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0),
                            .init(color: .black, location: 0.55),
                            .init(color: .black.opacity(0), location: 1),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: notchBlendHeight)
                    .allowsHitTesting(false)
                }
                .clipShape(shape)
                // The notch panel never becomes key, so without this the glass
                // falls back to the frosted inactive look when another app is in front.
                .environment(\.appearsActive, true)
        } else {
            // Clipped here too: when the notch closes this appears at the
            // closed size while the panel's outer clip is still the large
            // open shape, so it would otherwise flash with square corners.
            Color.black.clipShape(shape)
        }
    }
}

/// Tab bar shown as a floating glass pill below the open notch.
struct GlassTabPill: View {
    @ObservedObject var coordinator = InterestingViewCoordinator.shared
    @StateObject var tvm = ShelfStateViewModel.shared
    @Default(.pinnedWidgetIDs) private var pinnedWidgetIDs

    static var shouldShow: Bool {
        (!ShelfStateViewModel.shared.isEmpty && Defaults[.interestingShelf])
            || !Defaults[.pinnedWidgetIDs].isEmpty
            || InterestingViewCoordinator.shared.alwaysShowTabs
    }

    var body: some View {
        if #available(macOS 26, *), Self.shouldShow {
            GlassEffectContainer {
                TabSelectionView(glassStyle: true)
                    .padding(4)
                    // Real clear glass, like the Control Center buttons.
                    .glassEffect(.clear.tint(.black.opacity(LiquidGlass.darkness)).interactive(), in: Capsule())
            }
            .environment(\.appearsActive, true)
        }
    }
}


// MARK: - Widget cards

/// Spacing shared by every notch page, so all tabs line up.
enum NotchMetrics {
    /// Corner radius of a content card.
    static let cardRadius: CGFloat = 16
    /// Padding inside a content card.
    static let cardPadding: CGFloat = 12
    /// Gap between cards, and between a page's header row and its cards.
    static let gap: CGFloat = 10
}

/// Frosted glass card for page content. The notch panel itself is clear
/// glass; content sits on these frosted cards (regular Liquid Glass, which
/// blurs what's behind it). Falls back to a light fill without glass.
struct WidgetCardBackground: View {
    var radius: CGFloat = NotchMetrics.cardRadius
    var tint: Color? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if LiquidGlass.isEnabled, #available(macOS 26, *) {
            Color.clear
                .glassEffect(.regular.tint((tint ?? .white).opacity(tint == nil ? 0.04 : 0.18)), in: shape)
                .environment(\.appearsActive, true)
        } else {
            shape.fill((tint ?? .white).opacity(0.07))
        }
    }
}

extension View {
    /// Puts the view on a frosted card with the shared padding.
    func widgetCard(padding: CGFloat = NotchMetrics.cardPadding, radius: CGFloat = NotchMetrics.cardRadius, tint: Color? = nil) -> some View {
        self.padding(padding)
            .background(WidgetCardBackground(radius: radius, tint: tint))
    }

    /// Only the frosted card background, for views that manage their own padding
    /// (images, buttons) and clip to the same shape.
    func widgetCardBackground(radius: CGFloat = NotchMetrics.cardRadius, tint: Color? = nil) -> some View {
        background(WidgetCardBackground(radius: radius, tint: tint))
    }
}
