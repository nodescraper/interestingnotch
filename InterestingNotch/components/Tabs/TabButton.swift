//
//  TabButton.swift
//  InterestingNotch
//
//  Created by Hugo Persson on 2024-08-24.
//

import SwiftUI

struct TabButton: View {
    let label: String
    let icon: String
    let selected: Bool
    let onClick: () -> Void
    
    var body: some View {
        Button(action: onClick) {
            Group {
                // "mdi:…" icons come from the bundled Material Design Icons (e.g. the GitHub logo).
                if icon.hasPrefix("mdi:") {
                    MDIIcon(name: icon, size: 17)
                } else {
                    Image(systemName: icon)
                }
            }
                .padding(.horizontal, 11)
                .contentShape(Capsule())
        }
        .buttonStyle(PlainButtonStyle())
    }
}

#Preview {
    TabButton(label: "Home", icon: "tray.fill", selected: true) {
        print("Tapped")
    }
}
