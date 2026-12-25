import SwiftUI

enum FamilyTheme {
    static let orange = Color(red: 249/255, green: 115/255, blue: 22/255)
    static let green = Color(red: 34/255, green: 197/255, blue: 94/255)
    static let charcoal = Color(red: 16/255, green: 20/255, blue: 24/255)
    static let panel = Color(red: 25/255, green: 31/255, blue: 38/255)
    static let border = Color(red: 45/255, green: 55/255, blue: 66/255)
}

enum Appearance: String, CaseIterable, Identifiable {
    case dark, light, system
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var scheme: ColorScheme? {
        switch self { case .dark: return .dark; case .light: return .light; case .system: return nil }
    }
}

struct CapsuleMark: View {
    var body: some View {
        ZStack {
            Capsule().fill(FamilyTheme.charcoal)
            Capsule().fill(FamilyTheme.orange).mask(alignment: .bottom) { Rectangle().frame(height: 31) }
            Capsule().strokeBorder(FamilyTheme.green, lineWidth: 3.5)
            Rectangle().fill(FamilyTheme.green).frame(height: 3)
        }
        .frame(width: 33, height: 66)
        .rotationEffect(.degrees(39))
        .accessibilityHidden(true)
    }
}
struct Brand: View {
    var body: some View {
        VStack(spacing: 9) {
            CapsuleMark().padding(.vertical, 9)
            (Text("Family").foregroundStyle(FamilyTheme.orange) + Text("Rx").foregroundStyle(FamilyTheme.green))
                .font(.system(size: 36, weight: .bold, design: .rounded))
            Text("Your family’s health. Organized.").font(.subheadline).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
struct Panel<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder let content: Content
    var body: some View {
        content.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(scheme == .dark ? FamilyTheme.panel : Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(scheme == .dark ? FamilyTheme.border : Color.secondary.opacity(0.15)))
    }
}
