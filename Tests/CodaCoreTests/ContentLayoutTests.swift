#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CodaCore

@Suite("Shared content layout")
@MainActor
struct ContentLayoutTests {
    @Test(arguments: ["一张专辑", "很长的歌单名称，用来确认两行标题和副标题不会被横向栏目的固定高度截断"])
    func coverCardFitsItsShelf(title: String) {
        let card = CoverCard(coverURL: nil, title: title,
                             subtitle: "歌手与专辑的辅助信息", onOpen: {})
        let host = NSHostingView(rootView: card)
        let size = host.fittingSize
        #expect(size.width == Theme.Layout.cardSize)
        #expect(size.height > Theme.Layout.cardSize)
        #expect(size.height <= Theme.Layout.coverShelfHeight)
    }

    @Test func errorMessageWrapsWithinANarrowContentColumn() {
        let host = NSHostingView(rootView:
            ErrorStateView(message: String(repeating: "暂时无法连接音乐服务，请稍后重试。", count: 5), retry: {})
                .frame(width: 320))
        let size = host.fittingSize
        #expect(size.width == 320)
        #expect(size.height.isFinite)
        #expect(size.height > 160)
    }
}
#endif

#if os(macOS)
/// Exercises the actual retained AppKit section and horizontal scroll layout,
/// not just the responsive-width arithmetic. A stale inherited width must not
/// keep the home shelf at its original size when the outer viewport grows.
@MainActor
@Suite("Native home viewport layout")
struct DesktopHomeViewportLayoutTests {
    @Test func featuredShelfFillsActualWindowAfterResize() {
        let slots: [AggregateFeatureSlot] = (0..<7).map { .placeholder(id: "\($0)") }
        let window = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: 1200, height: 720),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let host = NSHostingView(rootView:
            DesktopHomeViewport { width in
                ScrollView {
                    PageSectionStack(spacing: 24) {
                        AggregateFeaturedRow(slots: slots, resetKey: "test", viewportWidth: width)
                            .equatable()
                            .pageSection(kind: "test-responsive-featured", estimatedHeight: 380)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .environment(\.musicLibraryContentWidth, 1200)
        )
        window.contentView = host
        func measure(width: CGFloat) -> (viewport: CGFloat, content: CGFloat)? {
            window.setContentSize(NSSize(width: width, height: 720))
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.25))
            host.layoutSubtreeIfNeeded()
            return horizontalScroll(in: host).map { ($0.contentView.bounds.width, $0.documentView?.bounds.width ?? 0) }
        }
        let initial = measure(width: 1200)
        #expect(initial != nil)
        let wide = measure(width: 2400)
        print("actual featured shelf: initial=\(String(describing: initial)) wide=\(String(describing: wide))")
        #expect(wide != nil)
        if let wide {
            #expect(abs(wide.viewport - 2400) < 4)
            #expect(abs(wide.content - wide.viewport) < 4)
        }
        let narrowAgain = measure(width: 1200)
        #expect(narrowAgain != nil)
        if let narrowAgain, let initial {
            #expect(abs(narrowAgain.content - initial.content) < 4)
        }
        let wider = measure(width: 2560)
        if let wider {
            #expect(abs(wider.content - wider.viewport) < 4)
        } else {
            Issue.record("The featured shelf was not retained through a second resize")
        }
    }

    private func horizontalScroll(in view: NSView) -> NSScrollView? {
        if let scroll = view as? NSScrollView,
           scroll.documentView?.bounds.height ?? 0 <= 550,
           scroll.contentView.bounds.width >= 1000,
           scroll.documentView?.bounds.width ?? 0 > 1000,
           scroll.enclosingScrollView != nil {
            return scroll
        }
        for subview in view.subviews {
            if let scroll = horizontalScroll(in: subview) { return scroll }
        }
        return nil
    }
}
#endif

#if os(macOS)
@MainActor
@Suite("Native player popover appearance")
struct DesktopPlayerPopoverLayoutTests {
    private final class SchemeRecorder {
        var value: ColorScheme?
    }

    private struct SchemeProbe: NSViewRepresentable {
        let recorder: SchemeRecorder
        @Environment(\.colorScheme) private var scheme
        func makeNSView(context: Context) -> NSView { NSView() }
        func updateNSView(_ nsView: NSView, context: Context) { recorder.value = scheme }
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func popoverUsesWindowAppearanceInsteadOfWhiteArtworkControls(scheme: ColorScheme) {
        let recorder = SchemeRecorder()
        let host = NSHostingView(rootView:
            DesktopNowPlayingPopoverContent(panel: .constant(.menu)) {
                SchemeProbe(recorder: recorder).frame(height: 32)
            }
            .environment(\.colorScheme, .dark)
            .environment(\.desktopPlayerPopoverColorScheme, scheme)
        )
        host.frame = NSRect(x: 0, y: 0, width: 286, height: 32)
        _ = host.fittingSize
        host.layoutSubtreeIfNeeded()
        #expect(recorder.value == scheme)
    }

    @Test func nativePresentationBindingsAreMutuallyExclusive() {
        var panel: NowPlayingMorePanel? = nil
        let selection = Binding(get: { panel }, set: { panel = $0 })
        let badge = selection.presentation(at: .activeEffect)
        let more = selection.presentation(at: .more)

        panel = NowPlayingMorePanel.toggled(panel, from: .activeEffect)
        #expect(badge.wrappedValue && !more.wrappedValue)
        panel = NowPlayingMorePanel.toggled(panel, from: .activeEffect)
        #expect(!badge.wrappedValue && !more.wrappedValue)
        panel = NowPlayingMorePanel.toggled(panel, from: .activeEffect)
        panel = NowPlayingMorePanel.toggled(panel, from: .more)
        #expect(!badge.wrappedValue && more.wrappedValue)
        badge.wrappedValue = false
        #expect(panel == .menu)
        panel = .soundEffects
        #expect(more.wrappedValue)
        more.wrappedValue = false
        #expect(panel == nil)
    }

    @Test func activeEffectContentFitsNativePopover() {
        let host = NSHostingView(rootView:
            DesktopSoundEffectsPopoverContent(onClose: {})
                .environment(\.desktopPlayerPopoverColorScheme, .light)
        )
        #expect(host.fittingSize == NowPlayingMorePanel.activeSoundEffect.preferredSize)
    }

    @Test func soundEffectsContentFitsNativePopover() {
        let host = NSHostingView(rootView:
            DesktopNowPlayingPopoverContent(panel: .constant(.soundEffects)) { Text("更多操作") }
                .environment(\.desktopPlayerPopoverColorScheme, .light)
        )
        let size = host.fittingSize
        #expect(size == NowPlayingMorePanel.soundEffects.preferredSize)
    }
}
#endif
