import Foundation

/// Each popover is presented from its own native button, not a remote
/// anchor. Native dismissal callbacks must only clear their own presentation.
enum NowPlayingPopoverAnchor: Equatable {
    case more
    case activeEffect
}

enum NowPlayingMorePanel: Equatable {
    case menu
    case soundEffects
    case activeSoundEffect

    var anchor: NowPlayingPopoverAnchor {
        self == .activeSoundEffect ? .activeEffect : .more
    }

    var isSoundEffects: Bool { self != .menu }

    static func toggled(_ panel: Self?, from anchor: NowPlayingPopoverAnchor) -> Self? {
        if panel?.anchor == anchor { return nil }
        return anchor == .more ? .menu : .activeSoundEffect
    }

    static func dismissed(_ panel: Self?, from anchor: NowPlayingPopoverAnchor) -> Self? {
        panel?.anchor == anchor ? nil : panel
    }

    var preferredSize: CGSize {
        switch self {
        case .menu: return CGSize(width: 286, height: 360)
        case .soundEffects, .activeSoundEffect: return CGSize(width: 420, height: 520)
        }
    }
}

/// In-window placement, in the immersive player's local coordinates, not the
/// display's coordinate space. Prefer an adjacent edge when there is room,
/// otherwise slide the panel inside the viewport, shrinking it if necessary.
enum NowPlayingPanelPlacement {
    static func frame(in viewport: CGSize, anchor: CGRect?, preferred: CGSize,
                      margin: CGFloat = 12, gap: CGFloat = 8) -> CGRect {
        let viewportWidth = max(0, viewport.width)
        let viewportHeight = max(0, viewport.height)
        let insetX = min(margin, viewportWidth / 2)
        let insetY = min(margin, viewportHeight / 2)
        let bounds = CGRect(x: insetX, y: insetY,
                            width: max(0, viewportWidth - 2 * insetX),
                            height: max(0, viewportHeight - 2 * insetY))
        let width = min(max(0, preferred.width), bounds.width)
        let height = min(max(0, preferred.height), bounds.height)
        let validAnchor = anchor.flatMap { $0.intersects(bounds) ? $0 : nil }
        let proposedX = (validAnchor?.midX ?? bounds.midX) - width / 2
        let proposedY: CGFloat
        if let anchor = validAnchor {
            let below = anchor.maxY + gap
            let above = anchor.minY - gap - height
            if below + height <= bounds.maxY {
                proposedY = below
            } else if above >= bounds.minY {
                proposedY = above
            } else {
                // If neither side fits, retain the full available panel and
                // slide it within the window rather than crossing its edge.
                let spaceAbove = anchor.minY - gap - bounds.minY
                let spaceBelow = bounds.maxY - anchor.maxY - gap
                proposedY = spaceAbove >= spaceBelow ? above : below
            }
        } else {
            proposedY = bounds.midY - height / 2
        }
        return CGRect(x: min(max(proposedX, bounds.minX), bounds.maxX - width),
                      y: min(max(proposedY, bounds.minY), bounds.maxY - height),
                      width: width, height: height)
    }
}
