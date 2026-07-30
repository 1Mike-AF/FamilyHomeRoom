import SwiftUI

// ============================================================================
// "Kitchen Table" theme — warm, calm, paper-adjacent. Deliberately distinct
// from TCC's cool Cyber Neon and the vault's amber terminal (Zone-Color Rule).
// Hero accent: terracotta clay. Status colors are load-bearing only.
// Printed reports use NONE of this — clean black-on-white (see ReportsView).
// ============================================================================

extension Color {
    /// Cross-platform dynamic color.
    init(light: Color, dark: Color) {
        #if canImport(UIKit)
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
        #else
        self.init(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(dark) : NSColor(light)
        })
        #endif
    }

    init(hex: String) {
        var value: UInt64 = 0
        var hexString = hex
        if hexString.hasPrefix("#") { hexString.removeFirst() }
        Scanner(string: hexString).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255
        let g = Double((value >> 8) & 0xFF) / 255
        let b = Double(value & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}

enum HRTheme {
    /// Hero accent — terracotta clay.
    static let accent = Color(light: Color(hex: "#B96A3C"), dark: Color(hex: "#D98B5F"))
    /// Page background — warm paper, never stark white; warm near-black in dark.
    static let page = Color(light: Color(hex: "#F7F2E9"), dark: Color(hex: "#1B1713"))
    /// Card surface.
    static let card = Color(light: Color(hex: "#FFFDF8"), dark: Color(hex: "#262019"))
    /// Hairline borders.
    static let line = Color(light: Color(hex: "#E3D9C8"), dark: Color(hex: "#3D342A"))
    /// Primary ink.
    static let ink = Color(light: Color(hex: "#2E251C"), dark: Color(hex: "#F0E8DA"))
    /// Secondary ink.
    static let inkSecondary = Color(light: Color(hex: "#7A6C58"), dark: Color(hex: "#B3A48E"))
    /// Status — load-bearing only, never decorative.
    static let ok = Color(light: Color(hex: "#4C8A4C"), dark: Color(hex: "#6FBF6F"))
    static let warn = Color(light: Color(hex: "#B98A2E"), dark: Color(hex: "#D9AC52"))
    static let alert = Color(light: Color(hex: "#B8483E"), dark: Color(hex: "#D9695F"))
    /// Branch coverage ring states.
    static let ringCovered = ok
    static let ringInProgress = warn
    static let ringNotStarted = Color(light: Color(hex: "#D8CDBA"), dark: Color(hex: "#443A2E"))
}

/// Card container used across the dashboard.
struct HRCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .background(HRTheme.card, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(HRTheme.line, lineWidth: 1))
    }
}

/// The mandatory companion to any rendered MetricGoal target.
struct GoalDisclaimer: View {
    var body: some View {
        Label("Your goals — not an Illinois legal requirement",
              systemImage: "info.circle")
            .font(.caption)
            .foregroundStyle(HRTheme.inkSecondary)
    }
}
