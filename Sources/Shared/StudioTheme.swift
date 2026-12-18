import SwiftUI

enum StudioTheme {
    static let darkCanvas = Color(red: 0.055, green: 0.055, blue: 0.060)
    static let darkSurface = Color(red: 0.105, green: 0.105, blue: 0.112)
    static let darkElevated = Color(red: 0.145, green: 0.145, blue: 0.152)
    static let lightCanvas = Color(red: 0.955, green: 0.947, blue: 0.925)
    static let lightSurface = Color(red: 0.985, green: 0.980, blue: 0.965)
    static let lightElevated = Color(red: 0.925, green: 0.915, blue: 0.890)
    static let accent = Color(red: 0.72, green: 0.48, blue: 0.29)

    static func canvas(for scheme: ColorScheme) -> Color {
        scheme == .dark ? darkCanvas : lightCanvas
    }

    static func surface(for scheme: ColorScheme) -> Color {
        scheme == .dark ? darkSurface : lightSurface
    }

    static func elevated(for scheme: ColorScheme) -> Color {
        scheme == .dark ? darkElevated : lightElevated
    }

    static func primaryText(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.94) : Color(red: 0.12, green: 0.12, blue: 0.12)
    }

    static func secondaryText(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.58) : Color.black.opacity(0.56)
    }
}

struct StudioCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(16)
            .background(StudioTheme.surface(for: colorScheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(StudioTheme.primaryText(for: colorScheme).opacity(0.06), lineWidth: 1)
            }
    }
}
