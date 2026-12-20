import Foundation
import Testing
@testable import CodaCore

@Suite struct NowPlayingPanelPlacementTests {
    @Test func activeEffectButtonTogglesFromItsOwnAnchor() {
        let opened = NowPlayingMorePanel.toggled(nil, from: .activeEffect)
        #expect(opened == .activeSoundEffect)
        #expect(opened?.isSoundEffects == true)
        #expect(opened?.anchor == .activeEffect)
        #expect(NowPlayingMorePanel.toggled(opened, from: .activeEffect) == nil)
        #expect(NowPlayingMorePanel.toggled(nil, from: .activeEffect) == opened)
    }

    @Test func ellipsisKeepsItsAnchorWhenSwitchingToSoundEffects() {
        #expect(NowPlayingMorePanel.toggled(nil, from: .more) == .menu)
        #expect(NowPlayingMorePanel.soundEffects.anchor == .more)
        #expect(NowPlayingMorePanel.toggled(.soundEffects, from: .more) == nil)
        #expect(NowPlayingMorePanel.toggled(.soundEffects, from: .activeEffect) == .activeSoundEffect)
        #expect(NowPlayingMorePanel.toggled(.activeSoundEffect, from: .more) == .menu)
    }

    @Test func staleDismissalCannotCloseTheOtherAnchor() {
        #expect(NowPlayingMorePanel.dismissed(.activeSoundEffect, from: .more) == .activeSoundEffect)
        #expect(NowPlayingMorePanel.dismissed(.soundEffects, from: .activeEffect) == .soundEffects)
        #expect(NowPlayingMorePanel.dismissed(.activeSoundEffect, from: .activeEffect) == nil)
        #expect(NowPlayingMorePanel.dismissed(.soundEffects, from: .more) == nil)
        #expect(NowPlayingMorePanel.dismissed(nil, from: .activeEffect) == nil)
    }

    @Test func menuUsesAvailableSpaceAboveInsteadOfCrossingBottom() {
        let size = CGSize(width: 1200, height: 680)
        let anchor = CGRect(x: 440, y: 468, width: 40, height: 40)
        let frame = NowPlayingPanelPlacement.frame(in: size, anchor: anchor,
                                                   preferred: NowPlayingMorePanel.menu.preferredSize)
        #expect(frame.maxY == anchor.minY - 8)
        #expect(frame.minY >= 12)
    }

    @Test func soundEffectsMovesInsideWhenNeitherSideFits() {
        let size = CGSize(width: 1200, height: 640)
        let anchor = CGRect(x: 440, y: 350, width: 40, height: 40)
        let frame = NowPlayingPanelPlacement.frame(in: size, anchor: anchor,
                                                   preferred: NowPlayingMorePanel.soundEffects.preferredSize)
        #expect(frame.height == 520)
        #expect(frame.minY >= 12)
        #expect(frame.maxY <= size.height - 12)
    }

    @Test func shortNarrowWindowsResizeBothPanelsAndClampAllEdges() {
        let sizes = [CGSize(width: 320, height: 280), CGSize(width: 480, height: 390),
                     CGSize(width: 1200, height: 520), CGSize(width: 1800, height: 1000)]
        for size in sizes {
            for panel in [NowPlayingMorePanel.menu, .soundEffects] {
                let anchors = [
                    CGRect(x: 0, y: 0, width: 40, height: 40),
                    CGRect(x: size.width - 40, y: size.height - 40, width: 40, height: 40),
                    CGRect(x: size.width / 2, y: size.height / 2, width: 40, height: 40),
                    nil
                ]
                for anchor in anchors {
                    let frame = NowPlayingPanelPlacement.frame(in: size, anchor: anchor,
                                                               preferred: panel.preferredSize)
                    #expect(frame.minX >= 12 && frame.minY >= 12)
                    #expect(frame.maxX <= size.width - 12 && frame.maxY <= size.height - 12)
                    #expect(frame.width <= panel.preferredSize.width)
                    #expect(frame.height <= panel.preferredSize.height)
                }
            }
        }
    }
}
