import Foundation
import Combine
import Testing
@testable import CodaCore

@MainActor
@Suite struct ResizePerformanceTests {
    @Test func interactiveResizeDefersAllIntermediateDrawableReallocations() {
        let current = CGSize(width: 960, height: 540)
        for width in 600...900 {
            #expect(FluidBackgroundDrawableSizing.requestedSize(
                bounds: CGSize(width: width, height: 520), limit: 960,
                current: current, resizing: true) == nil)
        }
        let final = CGSize(width: 1200, height: 600)
        #expect(FluidBackgroundDrawableSizing.requestedSize(
            bounds: final, limit: 960, current: current, resizing: false)
            == CGSize(width: 960, height: 480))
        #expect(FluidBackgroundDrawableSizing.requestedSize(
            bounds: final, limit: 960, current: CGSize(width: 960, height: 480),
            resizing: false) == nil)
    }

    @Test func drawableSizingHonorsPowerLimitAndRejectsEmptyBounds() {
        #expect(FluidBackgroundDrawableSizing.requestedSize(
            bounds: CGSize(width: 960, height: 1200), limit: 640,
            current: .zero, resizing: false) == CGSize(width: 512, height: 640))
        #expect(FluidBackgroundDrawableSizing.requestedSize(
            bounds: .zero, limit: 960, current: .zero, resizing: false) == nil)
    }

    #if os(macOS)
    @Test func desktopResizeKeepsHiddenTabLayoutsAndUsesExactVisibleFrame() {
        let cache = DesktopTabViewportCache()
        let initial = CGSize(width: 1200, height: 820)
        let home = cache.resolve(.home, viewport: initial, visible: true, compact: false, resizing: false)
        let search = cache.resolve(.search, viewport: initial, visible: false, compact: false, resizing: false)
        let library = cache.resolve(.library, viewport: initial, visible: false, compact: false, resizing: false)
        #expect(home.size == initial)
        var contentWidths = Set<CGFloat>()
        for width in 695...1300 {
            let viewport = CGSize(width: width, height: 800)
            let active = cache.resolve(.home, viewport: viewport, visible: true,
                                       compact: width < 760, resizing: true)
            #expect(active.size == viewport)
            #expect(active.contentWidth <= viewport.width)
            #expect(viewport.width - active.contentWidth < 24)
            #expect((active.contentWidth >= 700) == (viewport.width >= 700))
            contentWidths.insert(active.contentWidth)
            #expect(cache.resolve(.search, viewport: viewport, visible: false, compact: width < 760, resizing: true) == search)
            #expect(cache.resolve(.library, viewport: viewport, visible: false, compact: width < 760, resizing: true) == library)
        }
        #expect(contentWidths.count < 30)
        let final = CGSize(width: 1137, height: 765)
        #expect(cache.resolve(.home, viewport: final, visible: true, compact: false, resizing: false).contentWidth == final.width)
        let selected = cache.resolve(.search, viewport: final, visible: true, compact: false, resizing: false)
        #expect(selected.size == final && selected.contentWidth == final.width)
    }

    @Test func liveResizeStateOnlyPublishesOnTransitionsAndPreservesVisibility() {
        let state = MainWindowVisibility()
        var changes: [Bool] = []
        let observation = state.$isLiveResizing.dropFirst().sink { changes.append($0) }
        defer { observation.cancel() }
        state.setLiveResizing(true)
        state.setLiveResizing(true)
        #expect(state.isLiveResizing)
        #expect(state.isVisible && state.isOnScreen && state.isActive)
        state.setLiveResizing(false)
        state.setLiveResizing(false)
        #expect(!state.isLiveResizing)
        #expect(changes == [true, false])
    }
    #endif
}
