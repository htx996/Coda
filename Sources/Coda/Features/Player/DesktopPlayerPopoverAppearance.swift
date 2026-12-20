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
    func body(content: Content) -> some View {
        // Let the native presentation own the material, tint, stroke,
        // vibrancy, shadow and accessibility transparency settings.
        // Only the foreground's semantic appearance needs to escape the
        // immersive player's deliberately dark SwiftUI environment.
        content
            .foregroundStyle(.primary)
            .tint(Theme.accent)
            .environment(\.colorScheme, windowScheme ?? inheritedScheme)
    }
}

extension View {
    func desktopReadablePlayerPopover() -> some View {
        modifier(DesktopReadablePlayerPopover())
    }
}
extension Binding where Value == NowPlayingMorePanel? {
    /// A delayed system dismissal of the other popover must not close this one.
    func presentation(at anchor: NowPlayingPopoverAnchor) -> Binding<Bool> {
        Binding<Bool>(get: { wrappedValue?.anchor == anchor },
                set: { presented in
                    if !presented {
                        wrappedValue = NowPlayingMorePanel.dismissed(wrappedValue, from: anchor)
                    }
                })
    }
}

struct DesktopSoundEffectsPopoverContent: View {
    let onClose: () -> Void

    var body: some View {
        NowPlayingSoundEffectsPopover(onClose: onClose)
            .frame(width: NowPlayingMorePanel.soundEffects.preferredSize.width,
                   height: NowPlayingMorePanel.soundEffects.preferredSize.height)
            .desktopReadablePlayerPopover()
    }
}

/// The ellipsis remains the anchor when its menu switches to sound effects.
struct DesktopNowPlayingPopoverContent<MenuContent: View>: View {
    @Binding var panel: NowPlayingMorePanel?
    @ViewBuilder let menu: () -> MenuContent

    var body: some View {
        Group {
            if panel == .soundEffects {
                DesktopSoundEffectsPopoverContent {
                    panel = NowPlayingMorePanel.dismissed(panel, from: .more)
                }
            } else {
                menu()
                    .frame(width: NowPlayingMorePanel.menu.preferredSize.width)
                    .desktopReadablePlayerPopover()
            }
        }
    }
}
#endif
