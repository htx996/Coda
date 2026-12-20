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

    @Test func desktopFiniteHomeShelvesFillNewViewportWithoutStretchingSmallSets() {
        let inset: CGFloat = 20
        // Seven editorial cards and five song columns, as in the wide-window report.
        for (count, spacing, preferred) in [(7, CGFloat(12), CGFloat(250)), (5, CGFloat(24), CGFloat(357))] {
            let width = DesktopHomeShelfLayout.fittedWidth(viewport: 2130, inset: inset,
                columns: count, spacing: spacing, preferred: preferred)
            #expect(width > preferred)
            #expect(abs(width * CGFloat(count) + spacing * CGFloat(count - 1) + 2 * inset - 2130) < 0.001)
            let narrowed = DesktopHomeShelfLayout.fittedWidth(viewport: 900, inset: inset,
                columns: count, spacing: spacing, preferred: preferred)
            #expect(narrowed == preferred) // Narrower shelves retain horizontal scrolling.
        }
        #expect(DesktopHomeShelfLayout.fittedWidth(viewport: 2130, inset: 20,
            columns: 1, spacing: 12, preferred: 250) == 375)
        #expect(DesktopHomeShelfLayout.fittedWidth(viewport: .infinity, inset: 20,
            columns: 7, spacing: 12, preferred: 250) == 250)
    }

    @Test func desktopListeningModesReflowAcrossWindowWidths() {
        let narrow = DesktopHomeShelfLayout.listeningModes(viewport: 900, inset: 20, itemCount: 48,
            spacing: 10, preferredSide: 104)
        #expect(narrow.rows == 4 && narrow.columns == 12 && narrow.side == 104)
        let medium = DesktopHomeShelfLayout.listeningModes(viewport: 1450, inset: 20, itemCount: 48,
            spacing: 10, preferredSide: 104)
        #expect(medium.rows == 4 && medium.columns == 12)
        let wide = DesktopHomeShelfLayout.listeningModes(viewport: 2130, inset: 20, itemCount: 48,
            spacing: 10, preferredSide: 104)
        #expect(wide.rows == 3 && wide.columns == 16)
        #expect(wide.side > 104)
        #expect(abs(wide.side * CGFloat(wide.columns) + 10 * CGFloat(wide.columns - 1) + 40 - 2130) < 0.001)
        for width in stride(from: 360, through: 4000, by: 24) {
            let plan = DesktopHomeShelfLayout.listeningModes(viewport: CGFloat(width), inset: 20,
                itemCount: 47, spacing: 10, preferredSide: 104)
            #expect((1...4).contains(plan.rows))
            #expect(plan.rows * plan.columns >= 47)
            #expect((plan.columns - 1) * plan.rows < 47)
            #expect(plan.side >= 104 && plan.side <= 104 * 1.4)
        }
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
