#if os(macOS)
import Foundation
import AppKit
import SwiftUI
import Testing
@testable import CodaCore

@MainActor
@Suite struct DesktopNativePlayerTests {
    @Test func layoutBreakpointDoesNotOscillateWhileDragging() {
        #expect(DesktopPlayerLayoutMode.compact(width: 1179, current: nil))
        #expect(!DesktopPlayerLayoutMode.compact(width: 1180, current: nil))
        #expect(DesktopPlayerLayoutMode.compact(width: 1185, current: true))
        #expect(!DesktopPlayerLayoutMode.compact(width: 1175, current: false))
        #expect(!DesktopPlayerLayoutMode.compact(width: 1192, current: true))
        #expect(DesktopPlayerLayoutMode.compact(width: 1167, current: false))
    }

    @Test func nativeSurfaceRetainsControlHostsAcrossSizeChanges() {
        let surface = DesktopSplitPlayerNativeView(frame: CGRect(x: 0, y: 0, width: 1440, height: 900))
        let revision = DesktopSplitPlayerSurface.Revision(page: .lyrics, track: nil, lyrics: nil,
            annotation: .off, translation: false, reduceMotion: false, metadataHeight: 56)
        var builds = 0
        func install() {
            surface.update(revision: revision, contrast: false) {
                builds += 1
                return (0..<7).map { _ in AnyView(Color.clear) }
            }
        }
        install()
        let original = surface.subviews.map(ObjectIdentifier.init)
        for width in stride(from: 1200, through: 1600, by: 20) {
            surface.frame.size = CGSize(width: width, height: 880)
            surface.layout()
            install()
            #expect(surface.subviews.map(ObjectIdentifier.init) == original)
        }
        #expect(builds == 1)
        #expect(surface.subviews.count == 8) // Cover and seven small foreground hosts.
        // The clipped layout must remain transparent and must not own a
        // second Metal surface; the sibling backdrop covers the titlebar.
        #expect(surface.layer?.backgroundColor?.alpha == 0)
        #expect(!surface.subviews.contains { $0 is FluidBackgroundNativeView })
        var compact = revision
        compact.compact = true
        surface.update(revision: compact, contrast: false) { (0..<7).map { _ in AnyView(Color.clear) } }
        surface.frame.size = CGSize(width: 640, height: 700)
        surface.layout()
        #expect(surface.subviews.map(ObjectIdentifier.init) == original)
    }

    @Test func nativeFramesMatchExistingSplitPlan() {
        for size in [CGSize(width: 1180, height: 520), CGSize(width: 1440, height: 900),
                     CGSize(width: 1920, height: 1080), CGSize(width: 2560, height: 1080)] {
            let frames = DesktopSplitPlayerFrames(size: size)
            let plan = NowPlayingSplitColumnPlan(size: size, allowsHidingVolume: true)
            #expect(frames.artwork.width == plan.coverSize)
            #expect(frames.artwork.height == frames.artwork.width)
            #expect(frames.showsVolume == plan.showsVolume)
            #expect(frames.artwork.maxY <= frames.metadata.minY)
            #expect(frames.metadata.maxY <= frames.progress.minY)
            #expect(frames.progress.maxY <= frames.transport.minY)
            #expect(frames.content.maxY <= frames.rightFooter.minY)
            #expect(frames.leftFooter.maxY <= size.height)
            #expect(frames.metadata.contains(frames.moreAnchor))
            #expect(frames.content.maxX <= size.width)
            #expect(frames.leftFooter.maxY == frames.rightFooter.maxY)
            if frames.showsVolume {
                #expect(frames.transport.maxY <= frames.volume.minY)
                #expect(frames.volume.maxY <= frames.leftFooter.minY)
            }
        }
    }

    @Test func compactNativeFramesKeepControlsAndPanelsInsideWindow() {
        for size in [CGSize(width: 360, height: 640), CGSize(width: 800, height: 720), CGSize(width: 1170, height: 900)] {
            for showsContent in [false, true] {
                let layout = DesktopSplitPlayerFrames(size: size, compact: true, compactContent: showsContent)
                #expect(layout.showsContent == showsContent)
                #expect(layout.showsArtwork == !showsContent)
                #expect(!layout.showsRightFooter)
                #expect(layout.metadata.maxY <= layout.progress.minY)
                #expect(layout.progress.maxY <= layout.transport.minY)
                #expect(layout.transport.maxY <= layout.volume.minY)
                #expect(layout.volume.maxY <= layout.leftFooter.minY)
                #expect(layout.leftFooter.maxY <= size.height)
                if showsContent { #expect(layout.content.maxY <= layout.progress.minY) }
                else { #expect(layout.artwork.maxY <= layout.metadata.minY) }
            }
        }
    }

    @Test func nativePanelUsesSameBoundedPlacementWhenAnchorLivesInIsland() {
        let size = CGSize(width: 1200, height: 520)
        let anchor = DesktopSplitPlayerFrames(size: size).moreAnchor
        for panel in [NowPlayingMorePanel.menu, .soundEffects] {
            let frame = NowPlayingPanelPlacement.frame(in: size, anchor: anchor, preferred: panel.preferredSize)
            #expect(frame.minX >= 12 && frame.minY >= 12)
            #expect(frame.maxX <= size.width - 12 && frame.maxY <= size.height - 12)
        }
    }

    @Test func nativeFollowMotionIsMonotonicAndSettlesExactly() {
        let forward = DesktopLyricScrollMotion(from: 300, to: 1200, started: 10, duration: 0.36)
        let backwards = DesktopLyricScrollMotion(from: 1200, to: 300, started: 10, duration: 0.36)
        var previous = forward.position(at: 10)
        for step in 1...36 {
            let current = forward.position(at: 10 + Double(step) / 100)
            #expect(current >= previous && current <= 1200)
            previous = current
        }
        #expect(forward.position(at: 11) == 1200)
        #expect(backwards.position(at: 11) == 300)
        #expect(backwards.position(at: 9) == 1200)
    }

    @Test func nativeLyricsMountOnlyVisibleRowsEvenInLongSongs() {
        let layout = DesktopLyricDocumentLayout(heights: Array(repeating: 55, count: 2000),
            width: 400, padding: 28, viewportHeight: 580, gap: 25)
        for index in [0, 42, 999, 1999] {
            let offset = layout.targetOffset(index: index, viewportHeight: 580)
            let range = layout.mountedRange(offset: offset, viewportHeight: 580)
            #expect(range.contains(index))
            #expect(range.count <= 15)
            #expect(offset >= 0 && offset <= layout.height - 580)
        }
    }

    @Test func resizingBucketsWrapWidthAndFinalReleaseUsesExactWidth() {
        let widths = (401...415).map { DesktopLyricDocumentLayout.textWidth(viewport: CGFloat($0), padding: 0, resizing: true) }
        #expect(Set(widths) == [400])
        #expect(DesktopLyricDocumentLayout.textWidth(viewport: 415, padding: 0, resizing: false) == 415)
        #expect(DesktopLyricDocumentLayout.textWidth(viewport: 0, padding: 28, resizing: true) == 1)
    }
}
#endif
