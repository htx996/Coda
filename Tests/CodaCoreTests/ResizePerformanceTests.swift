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
