//
//  MDIIcon.swift
//  InterestingNotch
//
//  Material Design Icons (https://pictogrammers.com, Apache 2.0, see
//  materialdesignicons-LICENSE.txt), the icon set Home Assistant uses.
//  Icons are drawn from the bundled font by name ("mdi:lightbulb").
//

import CoreText
import SwiftUI

enum MDI {
    /// PostScript name of the bundled font, once registered.
    private static let fontName: String? = {
        guard let url = Bundle.main.url(forResource: "materialdesignicons", withExtension: "ttf") else { return nil }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
              let first = descriptors.first
        else { return nil }
        return CTFontDescriptorCopyAttribute(first, kCTFontNameAttribute) as? String
    }()

    /// Icon name → code point, from mdi-codepoints.json.
    private static let codepoints: [String: UInt32] = {
        guard let url = Bundle.main.url(forResource: "mdi-codepoints", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let map = try? JSONDecoder().decode([String: UInt32].self, from: data)
        else { return [:] }
        return map
    }()

    /// The glyph for "mdi:name" or "name"; nil for unknown icons.
    static func glyph(_ name: String) -> String? {
        let key = name.hasPrefix("mdi:") ? String(name.dropFirst(4)) : name
        guard let code = codepoints[key], let scalar = Unicode.Scalar(code) else { return nil }
        return String(Character(scalar))
    }

    static func font(size: CGFloat) -> Font {
        fontName.map { Font.custom($0, fixedSize: size) } ?? .system(size: size)
    }
}

/// A Home Assistant style icon. Falls back to a generic SF Symbol when the
/// name isn't a known Material Design icon.
struct MDIIcon: View {
    let name: String
    var size: CGFloat = 18

    var body: some View {
        if let glyph = MDI.glyph(name) {
            Text(glyph)
                .font(MDI.font(size: size))
                .frame(width: size, height: size)
        } else {
            Image(systemName: "questionmark.square.dashed")
                .font(.system(size: size * 0.8))
                .frame(width: size, height: size)
        }
    }
}
