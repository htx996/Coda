#if os(macOS)
import AppKit
import Combine
import SwiftUI
import QuartzCore

/// Switching layouts changes native frames, not the backing surface.
enum DesktopPlayerLayoutMode {
    /// Crossing the breakpoint once changes layout; small cursor jitters
    /// should not repeatedly tear down the cover, controls and lyric list.
    static func compact(width: CGFloat, current: Bool?) -> Bool {
        let threshold = WindowLayout.singleColumnPlayerWidth
        guard width.isFinite, width > 0 else { return current ?? true }
        guard let current else { return width < threshold }
        let hysteresis: CGFloat = 12
        return width < threshold + (current ? hysteresis : -hysteresis)
    }
}

/// Existing wide and compact visual plans in flipped AppKit coordinates;
/// none of these frames depends on SwiftUI fitting.
struct DesktopSplitPlayerFrames: Equatable {
    let artwork, metadata, progress, transport, volume, leftFooter, content, rightFooter: CGRect
    let showsVolume: Bool
    let showsArtwork: Bool
    let showsContent: Bool
    let showsRightFooter: Bool

    init(size: CGSize, metadataHeight: CGFloat = NowPlayingSplitColumnPlan.baseMetadataHeight,
         compact: Bool = false, compactContent: Bool = false) {
        if compact {
            let width = max(0, min(size.width - 64, 420))
            let x = (size.width - width) / 2
            let scale = min(1.15, max(0.95, width / 356))
            let gap = Theme.Spacing.small
            let footerHeight: CGFloat = 44
            let bottom = max(0, size.height - 16)
            leftFooter = CGRect(x: x, y: max(0, bottom - footerHeight), width: width, height: footerHeight)
            let volumeHeight = 32 * scale
            volume = CGRect(x: x, y: leftFooter.minY - gap - volumeHeight, width: width, height: volumeHeight)
            transport = CGRect(x: x, y: volume.minY - gap - 64, width: width, height: 64)
            let progressHeight = 52 * scale
            progress = CGRect(x: x, y: transport.minY - gap - progressHeight, width: width, height: progressHeight)
            let top: CGFloat = 34
            let header = compactContent ? max(72, metadataHeight) : metadataHeight
            if compactContent {
                metadata = CGRect(x: x, y: top, width: width, height: header)
                let upper = metadata.maxY + gap
                content = CGRect(x: x, y: upper, width: width, height: max(0, progress.minY - gap - upper))
                artwork = .zero
            } else {
                metadata = CGRect(x: x, y: progress.minY - gap - header, width: width, height: header)
                let areaHeight = max(0, metadata.minY - gap - top)
                let dimension = max(0, min(width, size.height - 420, areaHeight))
                artwork = CGRect(x: (size.width - dimension) / 2,
                                 y: top + (areaHeight - dimension) / 2, width: dimension, height: dimension)
                content = .zero
            }
            rightFooter = .zero
            showsVolume = true
            showsArtwork = !compactContent
            showsContent = compactContent
            showsRightFooter = false
            return
        }
        let plan = NowPlayingSplitColumnPlan(size: size, metadataHeight: metadataHeight, allowsHidingVolume: true)
        let geometry = plan.geometry
        let x = (geometry.halfWidth - plan.controlsWidth) / 2
        var y = geometry.top + plan.topPadding
        artwork = CGRect(x: x, y: y, width: plan.coverSize, height: plan.coverSize)
        y += plan.coverSize + plan.artworkGap
        metadata = CGRect(x: x, y: y, width: plan.controlsWidth, height: plan.metadataHeight)
        y += plan.metadataHeight + plan.metadataGap
        progress = CGRect(x: x, y: y, width: plan.controlsWidth, height: plan.progressHeight)
        y += plan.progressHeight + plan.progressGap
        transport = CGRect(x: x, y: y, width: plan.controlsWidth, height: plan.transportHeight)
        volume = CGRect(x: x, y: transport.maxY + plan.transportGap, width: plan.controlsWidth, height: plan.volumeHeight)
        showsVolume = plan.showsVolume
        showsArtwork = true
        showsContent = true
        showsRightFooter = true
        let footerY = geometry.top + max(0, geometry.contentHeight - plan.footerHeight)
        leftFooter = CGRect(x: x, y: footerY, width: plan.controlsWidth, height: plan.footerHeight)
        content = CGRect(x: geometry.halfWidth, y: geometry.top, width: geometry.panelWidth,
                         height: max(0, footerY - geometry.top - Theme.Spacing.small))
        rightFooter = CGRect(x: geometry.halfWidth, y: footerY, width: geometry.panelWidth, height: plan.footerHeight)
    }

    /// The same trailing ellipsis as the metadata row (40 points).
    var moreAnchor: CGRect {
        CGRect(x: max(metadata.minX, metadata.maxX - 40), y: metadata.midY - 20,
               width: min(40, metadata.width), height: 40)
    }
}

/// The native surface owns geometry and the retained artwork renderer. Keep
/// complex existing controls in small independent hosting islands so menus,
/// focus, accessibility and sound-effect bindings are not reimplemented.
struct DesktopSplitPlayerSurface: NSViewRepresentable {
    struct Revision: Equatable {
        let page: NowPlayingContentPage
        let track: Track?
        let lyrics: ParsedLyrics?
        let annotation: LyricsAnnotation
        let translation: Bool
        let reduceMotion: Bool
        let metadataHeight: CGFloat
        var compact = false
        var compactContent = false
    }

    let revision: Revision
    let artwork: NSImage?
    let artworkKey: String?
    let artworkColors: ArtworkColors
    let playing: Bool
    let darkBackground: Bool
    let albumName: String?
    let openAlbum: (() -> Void)?
    /// The order matches the native frame list.
    let islands: () -> [AnyView]

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var visibility = MainWindowVisibility.shared

    func makeNSView(context: Context) -> DesktopSplitPlayerNativeView {
        DesktopSplitPlayerNativeView()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DesktopSplitPlayerNativeView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }

    func updateNSView(_ view: DesktopSplitPlayerNativeView, context: Context) {
        view.update(revision: revision, contrast: contrast == .increased) {
            islands().map { AnyView($0.environment(\.self, context.environment)) }
        }
        view.updateArtwork(image: artwork, key: artworkKey, colors: artworkColors,
                           playing: playing, running: playing && visibility.isVisible && scenePhase != .background && !reduceMotion,
                           dark: darkBackground, contrast: contrast == .increased, reduceMotion: reduceMotion,
                           albumName: albumName, openAlbum: openAlbum)
    }
}

@MainActor
final class DesktopSplitPlayerNativeView: NSView {
    private let background = FluidBackgroundNativeView(frame: .zero)
    private let cover = DesktopPlayerArtworkView(frame: .zero)
    private var hosts: [NSHostingView<AnyView>] = []
    private var revision: DesktopSplitPlayerSurface.Revision?
    private var contrast = false
    private var resizeLink: CADisplayLink?
    private let resizeTarget = ResizeTickTarget()

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        addSubview(background)
        addSubview(cover)
        cover.setAccessibilityIdentifier("splitPlayerArtwork")
        resizeTarget.owner = self
    }

    convenience init() { self.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func update(revision: DesktopSplitPlayerSurface.Revision, contrast: Bool, makeIslands: () -> [AnyView]) {
        guard revision != self.revision || contrast != self.contrast else { return }
        self.revision = revision
        self.contrast = contrast
        let content = makeIslands()
        if hosts.isEmpty {
            for item in content {
                let host = NSHostingView(rootView: item)
                host.sizingOptions = []
                host.safeAreaRegions = []
                host.wantsLayer = true
                addSubview(host)
                hosts.append(host)
            }
        } else {
            for (host, item) in zip(hosts, content) { host.rootView = item }
        }
        needsLayout = true
    }

    func updateArtwork(image: NSImage?, key: String?, colors: ArtworkColors,
                       playing: Bool, running: Bool, dark: Bool, contrast: Bool, reduceMotion: Bool,
                       albumName: String?, openAlbum: (() -> Void)?) {
        cover.openAlbum = openAlbum
        cover.setAccessibilityLabel(albumName.map { "打开专辑：" + $0 } ?? "专辑封面")
        cover.setAccessibilityRole(openAlbum == nil ? .image : .button)
        cover.update(image: image, playing: playing, reduceMotion: reduceMotion)
        background.update(artwork: image, artworkKey: key, colors: colors, running: running,
                          dark: dark, increasedContrast: contrast, reduceMotion: reduceMotion)
    }

    override func layout() {
        super.layout()
        guard bounds.width > 0, bounds.height > 0 else { return }
        let frames = DesktopSplitPlayerFrames(size: bounds.size, metadataHeight: revision?.metadataHeight ?? 56,
                                              compact: revision?.compact ?? false,
                                              compactContent: revision?.compactContent ?? false)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        setFrame(background, bounds)
        if cover.isHidden == frames.showsArtwork { cover.isHidden = !frames.showsArtwork }
        setFrame(cover, frames.artwork)
        let areas = [frames.metadata, frames.progress, frames.transport, frames.volume,
                     frames.leftFooter, frames.content, frames.rightFooter]
        for (index, pair) in zip(hosts, areas).enumerated() {
            let (host, area) = pair
            let hidden = (index == 3 && !frames.showsVolume) ||
                         (index == 5 && !frames.showsContent) ||
                         (index == 6 && !frames.showsRightFooter)
            if host.isHidden != hidden { host.isHidden = hidden }
            setFrame(host, area)
        }
        CATransaction.commit()
    }

    private func setFrame(_ view: NSView, _ frame: CGRect) {
        if view.frame != frame { view.frame = frame }
    }

    override func viewWillStartLiveResize() {
        super.viewWillStartLiveResize()
        startResizeMeter()
    }

    private func startResizeMeter() {
        guard resizeLink == nil, window != nil else { return }
        let link = displayLink(target: resizeTarget, selector: #selector(ResizeTickTarget.tick(_:)))
        link.add(to: .main, forMode: .common)
        resizeLink = link
    }

    override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        stopResizeMeter()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stopResizeMeter() }
        else if window?.inLiveResize == true { startResizeMeter() }
    }

    private func stopResizeMeter() {
        if let link = resizeLink {
            FrameMeter.forget(link)
            link.invalidate()
            resizeLink = nil
        }
    }

    deinit { resizeLink?.invalidate() }

    @MainActor
    private final class ResizeTickTarget: NSObject {
        weak var owner: DesktopSplitPlayerNativeView?
        @objc func tick(_ link: CADisplayLink) {
            guard owner != nil else { link.invalidate(); return }
            FrameMeter.record("窗口缩放", link: link)
        }
    }
}

/// Cached cover contents, a fixed rounded shadow path and a layer transform
/// for the play/pause breath. Resizing the window never decodes the cover.
@MainActor
private final class DesktopPlayerArtworkView: NSView {
    private let stage = CALayer()
    private let clipping = CALayer()
    private let picture = CALayer()
    private let placeholder = NSImageView()
    private var image: NSImage?
    private var playing = true
    var openAlbum: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.addSublayer(stage)
        stage.addSublayer(clipping)
        clipping.addSublayer(picture)
        stage.shadowColor = NSColor.black.cgColor
        stage.shadowOpacity = 0.45
        stage.shadowRadius = 36
        stage.shadowOffset = CGSize(width: 0, height: -18)
        clipping.masksToBounds = true
        clipping.cornerCurve = .continuous
        clipping.backgroundColor = NSColor.white.withAlphaComponent(0.06).cgColor
        picture.contentsGravity = .resizeAspectFill
        placeholder.image = NSImage(systemSymbolName: "music.note", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 48, weight: .light))
        placeholder.contentTintColor = .white.withAlphaComponent(0.3)
        placeholder.imageScaling = .scaleNone
        addSubview(placeholder)
        setAccessibilityElement(true)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stage.bounds = CGRect(origin: .zero, size: bounds.size)
        stage.position = CGPoint(x: bounds.midX, y: bounds.midY)
        clipping.frame = stage.bounds
        picture.frame = clipping.bounds
        picture.contentsScale = window?.backingScaleFactor ?? 2
        let radius = min(18, max(6, bounds.width * 18 / 340))
        clipping.cornerRadius = radius
        stage.shadowPath = CGPath(roundedRect: stage.bounds, cornerWidth: radius, cornerHeight: radius, transform: nil)
        placeholder.frame = bounds
        CATransaction.commit()
    }

    func update(image: NSImage?, playing: Bool, reduceMotion: Bool) {
        if image !== self.image {
            self.image = image
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            picture.contents = image?.cgImageRef
            placeholder.isHidden = image != nil
            CATransaction.commit()
        }
        if self.playing != playing {
            self.playing = playing
            let target = playing ? 1.0 : 0.95
            let start = stage.presentation()?.value(forKeyPath: "transform.scale")
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            stage.setValue(target, forKeyPath: "transform.scale")
            CATransaction.commit()
            if !reduceMotion && !inLiveResize {
                let spring = CASpringAnimation(keyPath: "transform.scale")
                spring.fromValue = start
                spring.toValue = target
                spring.stiffness = 246
                spring.damping = 19
                spring.duration = spring.settlingDuration
                stage.add(spring, forKey: "playbackBreath")
            }
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard openAlbum != nil, let parent = superview,
              bounds.contains(convert(point, from: parent)) else { return nil }
        return self
    }

    override func mouseDown(with event: NSEvent) { /* Retain the click until mouseUp. */ }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { openAlbum?() }
    }

    override func accessibilityPerformPress() -> Bool {
        guard let openAlbum else { return false }
        openAlbum()
        return true
    }
}
#endif
