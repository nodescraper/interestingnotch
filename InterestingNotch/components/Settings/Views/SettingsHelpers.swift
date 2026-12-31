//
//  SettingsHelpers.swift
//  InterestingNotch
//
//  Created by Richard Kunkli on 07/08/2024.
//

import SwiftUI

func proFeatureBadge() -> some View {
    Text("Upgrade to Pro")
        .foregroundStyle(Color(red: 0.545, green: 0.196, blue: 0.98))
        .font(.footnote.bold())
        .padding(.vertical, 3)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 4).stroke(
                Color(red: 0.545, green: 0.196, blue: 0.98), lineWidth: 1))
}

func comingSoonBadge() -> some View {
    Text("Coming soon")
        .foregroundStyle(.secondary)
        .font(.footnote.bold())
        .padding(.vertical, 3)
        .padding(.horizontal, 6)
        .background(Color(nsColor: .secondarySystemFill))
        .clipShape(.capsule)
}

func customBadge(text: String) -> some View {
    Text(text)
        .foregroundStyle(.secondary)
        .font(.footnote.bold())
        .padding(.vertical, 3)
        .padding(.horizontal, 6)
        .background(Color(nsColor: .secondarySystemFill))
        .clipShape(.capsule)
}

func warningBadge(_ text: String, _ description: String) -> some View {
    Section {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 22))
                .foregroundStyle(.yellow)
            VStack(alignment: .leading) {
                Text(text)
                    .font(.headline)
                Text(description)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}


func HelpText(_ text: String) -> some View {
    Text(text)
        .font(.caption)
        .foregroundStyle(.secondary)
}

// MARK: - Settings design system
//
// Rules every settings page follows (modeled on macOS System Settings):
// - The page starts with `SettingsHeaderSection`: icon, title, one-line summary.
// - A feature that can be switched off has its master switch in that header;
//   the rest of the page is hidden while it is off.
// - Section headers and labels use sentence case ("Show lyrics", not "Show Lyrics").
// - Explanations go in section footers, not in extra rows.
// - Page names, icons, colors and search keywords live in `SettingsPageInfo`.

/// White SF Symbol on a colored rounded square. The glyph is resized to fit,
/// so it never spills past the square whatever size the container asks for.
struct SettingsIconTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 20

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            .fill(color.gradient)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: symbol)
                    .resizable()
                    .scaledToFit()
                    .fontWeight(.semibold)
                    .foregroundStyle(.white)
                    .frame(width: size * 0.62, height: size * 0.62)
            }
            .accessibilityHidden(true)
    }
}

/// Name, icon, color, summary and search keywords of a settings page.
struct SettingsPageInfo {
    let title: String
    let symbol: String
    let color: Color
    let summary: String
    var keywords: String = ""

    func matches(_ query: String) -> Bool {
        query.isEmpty
            || title.localizedCaseInsensitiveContains(query)
            || summary.localizedCaseInsensitiveContains(query)
            || keywords.localizedCaseInsensitiveContains(query)
    }
}

/// First section of every settings page: large icon, title and summary, with
/// an optional master switch on the trailing side.
struct SettingsHeaderSection: View {
    let info: SettingsPageInfo
    var isOn: Binding<Bool>? = nil
    var isSwitchDisabled = false

    var body: some View {
        Section {
            HStack(spacing: 14) {
                SettingsIconTile(symbol: info.symbol, color: info.color, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(info.title)
                        .font(.title3.weight(.semibold))
                    Text(info.summary)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                if let isOn {
                    Toggle(info.title, isOn: isOn)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .disabled(isSwitchDisabled)
                }
            }
            .padding(.vertical, 6)
        }
    }
}

/// Shown instead of a page's settings while its master switch is off.
struct SettingsOffNote: View {
    let text: String

    var body: some View {
        Section {
            Text(text)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 8)
        }
    }
}

