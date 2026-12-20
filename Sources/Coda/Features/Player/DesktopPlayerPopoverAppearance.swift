#if os(macOS)
import AppKit
import SwiftUI

private struct DesktopPlayerPopoverColorSchemeKey: EnvironmentKey {
    static let defaultValue: ColorScheme? = nil
}

extension EnvironmentValues {
    /// Immersive player forces white controls for artwork. Native
    /// presentations instead follow the real window's appearance.
    var desktopPlayerPopoverColorScheme: ColorScheme? {
        get { self[DesktopPlayerPopoverColorSchemeKey.self] }
        set { self[DesktopPlayerPopoverColorSchemeKey.self] = newValue }
    }
}

private struct DesktopReadablePlayerPopover: ViewModifier {
    @Environment(\.colorScheme) private var inheritedScheme
    @Environment(\.desktopPlayerPopoverColorScheme) private var windowScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let scheme = windowScheme ?? inheritedScheme
        // Keep the native popover's material, arrow and focus behavior. A
        // small neutral backing limits artwork interference without painting
        // a second custom glass surface. Increased Contrast has more backing.
        let backing = scheme == .light ? Color.white : Color.black
        content
            .foregroundStyle(.primary)
            .tint(Theme.accent)
            .background(backing.opacity(reduceTransparency ? 1 : contrast == .increased ? 0.72 : 0.24))
            .environment(\.colorScheme, scheme)
            .preferredColorScheme(scheme)
    }
}

extension View {
    func desktopReadablePlayerPopover() -> some View {
        modifier(DesktopReadablePlayerPopover())
    }
}
/// Keep the binding inside the native presentation's own SwiftUI graph. The
/// ellipsis remains its anchor when the menu switches to sound effects.
struct DesktopNowPlayingPopoverContent<MenuContent: View>: View {
    @Binding var panel: NowPlayingMorePanel?
    @ViewBuilder let menu: () -> MenuContent

    var body: some View {
        Group {
            if panel == .soundEffects {
                NowPlayingSoundEffectsPopover { panel = nil }
                    .frame(width: NowPlayingMorePanel.soundEffects.preferredSize.width,
                           height: NowPlayingMorePanel.soundEffects.preferredSize.height)
            } else {
                menu()
                    .frame(width: NowPlayingMorePanel.menu.preferredSize.width)
            }
        }
        .desktopReadablePlayerPopover()
    }
}
#endif
