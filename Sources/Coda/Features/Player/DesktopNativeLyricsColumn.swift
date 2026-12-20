#if os(macOS)
import AppKit
import Combine
import CoreImage
import CoreText
import SwiftUI

/// Native document geometry; only rows near the viewport get AppKit views.
/// During a drag, use width buckets so one-point changes don't re-typeset all
/// wrapped lyrics. The final mouse-up always installs the exact width.
struct DesktopLyricDocumentLayout: Equatable {
    let frames: [CGRect]
    let height: CGFloat

    static func textWidth(viewport: CGFloat, padding: CGFloat, resizing: Bool) -> CGFloat {
        let available = max(1, viewport - 2 * padding)
        return resizing && available >= 16 ? floor(available / 16) * 16 : available
    }

    init(heights: [CGFloat], width: CGFloat, padding: CGFloat, viewportHeight: CGFloat, gap: CGFloat) {
        var top = max(0, viewportHeight) * 0.36
        frames = heights.map { height in
            let frame = CGRect(x: padding, y: top, width: width, height: max(1, height))
            top = frame.maxY + gap
            return frame
        }
        height = max(viewportHeight, top + viewportHeight * 0.64)
    }

    func mountedRange(offset: CGFloat, viewportHeight: CGFloat, overscan: CGFloat = 200) -> Range<Int> {
        let low = offset - overscan, high = offset + viewportHeight + overscan
        func firstIndex(where predicate: (CGRect) -> Bool) -> Int {
            var l = 0, r = frames.count
            while l < r {
                let m = (l + r) / 2
                if predicate(frames[m]) { r = m } else { l = m + 1 }
            }
            return l
        }
        let first = firstIndex { $0.maxY >= low }
        let last = firstIndex { $0.minY > high }
        return min(first, last)..<last
    }

    func targetOffset(index: Int?, viewportHeight: CGFloat) -> CGFloat {
        guard let index, frames.indices.contains(index) else { return 0 }
        let row = frames[index]
        return min(max(0, row.minY - max(0, viewportHeight - row.height) * 0.36),
                   max(0, height - viewportHeight))
    }
}

/// Critically damped motion with an exact finishing value. The scroll
/// offset advances in the native clip view, never in model SwiftUI state.
struct DesktopLyricScrollMotion {
    let from: CGFloat
    let to: CGFloat
    let started: CFTimeInterval
    let duration: CFTimeInterval

    func position(at time: CFTimeInterval) -> CGFloat {
        guard duration > 0 else { return to }
        let t = min(1, max(0, (time - started) / duration))
        let rate = 8.0
        func spring(_ x: Double) -> Double { 1 - (1 + rate * x) * exp(-rate * x) }
        let progress = spring(t) / spring(1)
        return from + (to - from) * progress
    }
}

struct DesktopNativeLyricsColumn: NSViewRepresentable {
    let lyrics: ParsedLyrics
    @EnvironmentObject private var settings: SettingsManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.nowPlayingFlushPanelEdges) private var flush
    @Environment(\.nowPlayingLyricsPresented) private var presented

    func makeNSView(context: Context) -> DesktopNowPlayingLyricsNativeSurface { DesktopNowPlayingLyricsNativeSurface(frame: .zero) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DesktopNowPlayingLyricsNativeSurface, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
    func updateNSView(_ view: DesktopNowPlayingLyricsNativeSurface, context: Context) {
        view.configure(lyrics: lyrics, style: .init(annotation: settings.lyricsAnnotation,
            translation: settings.showLyricsTranslation, verbatim: settings.verbatimLyrics,
            reduceMotion: reduceMotion, contrast: contrast == .increased, padding: flush ? 0 : 28,
            presented: presented))
    }
}

struct DesktopLyricsStyle: Equatable {
    let annotation: LyricsAnnotation
    let translation: Bool
    let verbatim: Bool
    let reduceMotion: Bool
    let contrast: Bool
    let padding: CGFloat
    let presented: Bool
}

@MainActor
final class DesktopNowPlayingLyricsNativeSurface: NSView {
    private final class Document: NSView { override var isFlipped: Bool { true } }
    private final class ReaderScroll: NSScrollView {
        var onWheel: (() -> Void)?
        override func scrollWheel(with event: NSEvent) { onWheel?(); super.scrollWheel(with: event) }
    }

    private let scroll = ReaderScroll()
    private let document = Document()
    private let fade = CAGradientLayer()
    private var lines: [LyricLine] = []
    private var parsed: ParsedLyrics?
    private var style: DesktopLyricsStyle?
    private var rowContent: [DesktopLyricRowContent] = []
    private var layoutModel = DesktopLyricDocumentLayout(heights: [], width: 0, padding: 0, viewportHeight: 0, gap: 0)
    private var rows: [Int: DesktopNativeLyricRow] = [:]
    private var spare: [DesktopNativeLyricRow] = []
    private var measuredWidth: CGFloat = 0
    private var fontSize: CGFloat = 36
    private var lastViewport = CGSize.zero
    private var active: Int?
    private var activeIndices: Set<Int> = []
    private var revision: UInt = 0
    private var playing = false
    private var visible = true
    private var resizing = false
    private var browsing = false
    private var browseReturn: DispatchWorkItem?
    private var observers = Set<AnyCancellable>()
    private var scrollObserver: NSObjectProtocol?
    private var arranging = false
    private var mountedRange: Range<Int> = 0..<0
    private var motion: DesktopLyricScrollMotion?
    private var scrollLink: CADisplayLink?
    private let scrollTarget = ScrollTickTarget()
    private var player: PlayerService { .shared }

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        scroll.wantsLayer = true
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = false
        scroll.hasHorizontalScroller = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets()
        scroll.horizontalScrollElasticity = .none
        scroll.verticalScrollElasticity = .allowed
        scroll.documentView = document
        scroll.contentView.postsBoundsChangedNotifications = true
        scroll.setAccessibilityIdentifier("syncedLyricsScroll")
        addSubview(scroll)
        fade.colors = [NSColor.clear.cgColor, NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
        fade.locations = [0, 0.10, 0.90, 1]
        fade.startPoint = CGPoint(x: 0.5, y: 0)
        fade.endPoint = CGPoint(x: 0.5, y: 1)
        scroll.layer?.mask = fade
        scroll.onWheel = { [weak self] in self?.beginBrowsing() }
        scrollTarget.owner = self
        scrollObserver = NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification,
            object: scroll.contentView, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scrollDidChange() }
        }
        observePlayback()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    deinit {
        if let scrollObserver { NotificationCenter.default.removeObserver(scrollObserver) }
        browseReturn?.cancel()
        scrollLink?.invalidate()
    }

    private func observePlayback() {
        let cursor = player.lyricsCursor
        cursor.$activeIndex.removeDuplicates().sink { [weak self] index in
            guard let self else { return }
            self.active = index
            self.updateMountedRows()
            if !self.browsing && !self.resizing { self.follow(animated: true) }
        }.store(in: &observers)
        cursor.$activeIndices.removeDuplicates().sink { [weak self] indices in
            self?.activeIndices = indices
            self?.updateMountedRows()
        }.store(in: &observers)
        cursor.$seekRevision.removeDuplicates().sink { [weak self] value in
            guard let self else { return }
            self.revision = value
            self.updateMountedRows()
            if !self.browsing && !self.resizing { self.follow(animated: false) }
        }.store(in: &observers)
        player.$isPlaying.removeDuplicates().sink { [weak self] value in
            self?.playing = value
            self?.updateMountedRows()
        }.store(in: &observers)
        MainWindowVisibility.shared.$isVisible.removeDuplicates().sink { [weak self] value in
            guard let self else { return }
            self.visible = value
            if !value { self.cancelScroll() }
            else if !self.browsing && !self.resizing { self.follow(animated: false) }
            self.updateMountedRows()
        }.store(in: &observers)
        MainWindowVisibility.shared.$isLiveResizing.removeDuplicates().sink { [weak self] value in
            self?.setResizing(value)
        }.store(in: &observers)
    }

    func configure(lyrics: ParsedLyrics, style: DesktopLyricsStyle) {
        let songChanged = lyrics != parsed
        let previous = self.style
        guard songChanged || style != previous else { return }
        self.style = style
        if songChanged {
            parsed = lyrics
            lines = lyrics.lines
            // Keep the cursor as the single source of truth. It may already
            // have advanced while a new lyric source was being loaded.
            active = player.lyricsCursor.activeIndex
            activeIndices = player.lyricsCursor.activeIndices
            browsing = false
            browseReturn?.cancel()
            cancelScroll()
        }
        if songChanged || previous?.annotation != style.annotation || previous?.translation != style.translation {
            clearRows()
            rowContent = []
            measuredWidth = 0
            lastViewport = .zero
            needsLayout = true
        } else {
            if previous?.padding != style.padding { needsLayout = true }
            updateMountedRows()
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            setResizing(window?.inLiveResize ?? false)
            needsLayout = true
        } else { cancelScroll() }
        updateMountedRows()
    }

    override func viewWillStartLiveResize() { super.viewWillStartLiveResize(); setResizing(true) }
    override func viewDidEndLiveResize() { super.viewDidEndLiveResize(); setResizing(false) }

    private func setResizing(_ value: Bool) {
        guard resizing != value else { return }
        resizing = value
        if value { cancelScroll() }
        updateMountedRows()
        needsLayout = true
        if !value && !browsing { follow(animated: false) }
    }

    override func layout() {
        super.layout()
        guard !arranging, let style, bounds.width > 0, bounds.height > 0 else { return }
        arranging = true
        defer { arranging = false; updateMountedRows() }
        if scroll.frame != bounds { scroll.frame = bounds }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade.frame = scroll.bounds
        CATransaction.commit()
        let viewport = scroll.contentView.bounds.size
        let width = DesktopLyricDocumentLayout.textWidth(viewport: viewport.width, padding: style.padding, resizing: resizing)
        // Font changes rebuild every attributed line, unlike width changes
        // which reuse their natural measurements. Keep the existing font
        // through the drag and settle to the exact responsive size on release.
        let responsiveSize = min(48, max(36, 36 + (viewport.width - 600) * 0.035)).rounded()
        let size = resizing && !rowContent.isEmpty ? fontSize : responsiveSize
        if rowContent.count != lines.count || size != fontSize {
            fontSize = size
            rowContent = lines.map { DesktopLyricRowContent(line: $0, size: size, style: style) }
            measuredWidth = 0
        }
        if width != measuredWidth || viewport != lastViewport {
            measuredWidth = width
            lastViewport = viewport
            let heights = rowContent.map { $0.height(width: width) }
            layoutModel = DesktopLyricDocumentLayout(heights: heights, width: width, padding: style.padding,
                viewportHeight: viewport.height, gap: 25 * fontSize / 36)
            let frame = CGRect(origin: .zero, size: CGSize(width: viewport.width, height: layoutModel.height))
            if document.frame != frame { document.frame = frame }
            if !browsing { follow(animated: false) }
            else { scrollTo(min(scroll.contentView.bounds.minY, max(0, layoutModel.height - viewport.height))) }
        }
    }

    private func clearRows() {
        for row in rows.values { row.detach(); row.removeFromSuperview() }
        rows.removeAll()
        spare.removeAll()
        mountedRange = 0..<0
    }

    private func scrollDidChange() {
        guard !arranging else { return }
        let next = layoutModel.mountedRange(offset: scroll.contentView.bounds.minY,
                                             viewportHeight: scroll.contentView.bounds.height)
        if next != mountedRange { updateMountedRows() }
    }

    private func updateMountedRows() {
        guard !arranging, let style, layoutModel.frames.count == rowContent.count, rowContent.count == lines.count else { return }
        let range = layoutModel.mountedRange(offset: scroll.contentView.bounds.minY,
                                            viewportHeight: scroll.contentView.bounds.height)
        mountedRange = range
        for index in Array(rows.keys) where !range.contains(index) {
            guard let row = rows.removeValue(forKey: index) else { continue }
            row.detach()
            row.removeFromSuperview()
            if spare.count < 20 { spare.append(row) }
        }
        let animateWipe = window != nil && playing && visible && style.presented && !resizing
        for index in range {
            let row: DesktopNativeLyricRow
            if let existing = rows[index] { row = existing }
            else {
                row = spare.popLast() ?? DesktopNativeLyricRow(frame: .zero)
                rows[index] = row
                document.addSubview(row)
            }
            let frame = layoutModel.frames[index]
            if row.frame != frame { row.frame = frame }
            row.configure(content: rowContent[index], width: frame.width,
                active: activeIndices.contains(index), distance: index - (active ?? 0),
                browsing: browsing, resizing: resizing, contrast: style.contrast,
                verbatim: style.verbatim, playing: animateWipe, revision: revision,
                index: index, onSeek: { [weak self] in self?.seek(index) })
        }
    }

    private func beginBrowsing() {
        cancelScroll()
        if !browsing { browsing = true; updateMountedRows() }
        browseReturn?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.browsing = false
            self.updateMountedRows()
            if !self.resizing { self.follow(animated: true) }
        }
        browseReturn = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: item)
    }

    private func seek(_ index: Int) {
        guard lines.indices.contains(index) else { return }
        browseReturn?.cancel()
        browsing = false
        player.seek(to: lines[index].time - player.lyricsTimeOffset)
        active = index
        activeIndices = [index]
        updateMountedRows()
        follow(animated: !resizing)
    }

    private func follow(animated: Bool) {
        guard layoutModel.frames.count == lines.count else { return }
        let target = layoutModel.targetOffset(index: active, viewportHeight: scroll.contentView.bounds.height)
        let current = scroll.contentView.bounds.minY
        let distance = abs(current - target)
        if distance <= 0.5 {
            cancelScroll()
            return
        }
        if animated && style?.reduceMotion == false && style?.presented == true &&
            !resizing && visible && window != nil && distance <= scroll.contentView.bounds.height * 2 {
            // Retarget an in-flight follow from the actually visible offset.
            motion = DesktopLyricScrollMotion(from: current, to: target, started: CACurrentMediaTime(), duration: 0.36)
            if scrollLink == nil {
                let link = displayLink(target: scrollTarget, selector: #selector(ScrollTickTarget.step(_:)))
                link.add(to: .main, forMode: .common)
                scrollLink = link
            }
        } else {
            cancelScroll()
            scrollTo(target)
        }
    }

    private func cancelScroll() {
        motion = nil
        if let link = scrollLink {
            FrameMeter.forget(link)
            link.invalidate()
            scrollLink = nil
        }
    }

    private func tick(_ link: CADisplayLink) {
        guard let motion, window != nil, !resizing, !browsing else { cancelScroll(); return }
        FrameMeter.record("原生歌词滚动", link: link)
        let now = CACurrentMediaTime()
        scrollTo(motion.position(at: now))
        if now >= motion.started + motion.duration { cancelScroll() }
    }

    @MainActor
    private final class ScrollTickTarget: NSObject {
        weak var owner: DesktopNowPlayingLyricsNativeSurface?
        @objc func step(_ link: CADisplayLink) {
            guard let owner else { link.invalidate(); return }
            owner.tick(link)
        }
    }

    private func scrollTo(_ y: CGFloat) {
        let origin = CGPoint(x: 0, y: max(0, y))
        if scroll.contentView.bounds.origin != origin {
            scroll.contentView.scroll(to: origin)
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    }
}

/// Core Text shape cache independent of the row/view lifecycle.
@MainActor
private final class DesktopLyricRowContent {
    struct Part {
        let text: NSAttributedString
        let natural: CGSize
        let gap: CGFloat
        let karaoke: LyricLine?
        let size: CGFloat
        let weight: Font.Weight
    }
    let line: LyricLine
    let parts: [Part]
    private var cachedWidth: CGFloat = 0
    private var cachedRects: [CGRect] = []

    init(line: LyricLine, size: CGFloat, style: DesktopLyricsStyle) {
        self.line = line
        var result: [Part] = []
        func append(_ segments: [RubySegment], size: CGFloat, weight: NSFont.Weight, opacity: CGFloat,
                    gap: CGFloat = 0, karaoke: LyricLine? = nil, karaokeWeight: Font.Weight = .bold) {
            let color = NSColor.white.withAlphaComponent(opacity)
            let text = RubyAttributedString.make(segments, style: .init(size: size, weight: weight, color: color,
                rubyColor: color.withAlphaComponent(opacity * 0.72), rubyScale: 0.5, alignment: .left, rounded: false))
            let natural = RubyAttributedString.fittedSize(text, width: 100_000)
            result.append(Part(text: text, natural: natural, gap: gap, karaoke: karaoke, size: size, weight: karaokeWeight))
        }
        if style.annotation == .romaji, let romaji = line.romaji {
            append([RubySegment(romaji)], size: 16, weight: .bold, opacity: 0.76)
        }
        let plain = [RubySegment(line.text.isEmpty ? "♪" : line.text)]
        let segments = style.annotation == .furigana ? (line.furigana ?? plain) : plain
        append(segments, size: size, weight: .bold, opacity: 1,
               gap: result.isEmpty ? 0 : 5, karaoke: line)
        let annotationSize: CGFloat = style.annotation == .romaji && line.romaji != nil ? 16 : 20
        if style.translation, let translation = line.translation {
            append([RubySegment(translation)], size: annotationSize, weight: .bold, opacity: 0.76, gap: 6)
        }
        if let background = line.background {
            let vocal = background.line(id: line.id, time: line.time)
            append([RubySegment(vocal.text)], size: size * 0.62, weight: .semibold, opacity: 0.78,
                   gap: 8, karaoke: vocal, karaokeWeight: .semibold)
            if style.translation, let translation = background.translation {
                append([RubySegment(translation)], size: annotationSize, weight: .bold, opacity: 0.76, gap: 4)
            }
        }
        parts = result
    }

    func rects(width: CGFloat) -> [CGRect] {
        if width == cachedWidth { return cachedRects }
        var top: CGFloat = 0
        cachedRects = parts.map { part in
            top += part.gap
            let size = part.natural.width <= width ? part.natural : RubyAttributedString.fittedSize(part.text, width: width)
            let box = CGRect(x: 0, y: top, width: width, height: max(1, ceil(size.height)))
            top = box.maxY
            return box
        }
        cachedWidth = width
        return cachedRects
    }

    func height(width: CGFloat) -> CGFloat { rects(width: width).last?.maxY ?? 1 }
}

@MainActor
private final class DesktopNativeLyricRow: NSView {
    private var content: DesktopLyricRowContent?
    private var width: CGFloat = 0
    private var active = false
    private var showKaraoke = false
    private var karaoke: [Int: KaraokeLineView] = [:]
    private var blurRadius: CGFloat = 0
    private var lastPlayback: Bool?
    private var lastRevision: UInt?
    private var onSeek: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(content: DesktopLyricRowContent, width: CGFloat, active: Bool, distance: Int,
                   browsing: Bool, resizing: Bool, contrast: Bool, verbatim: Bool, playing: Bool,
                   revision: UInt, index: Int, onSeek: @escaping () -> Void) {
        let changed = self.content !== content || self.width != width
        let karaokeEnabled = active && verbatim && !resizing
        let visualChanged = changed || self.active != active || showKaraoke != karaokeEnabled
        self.content = content
        self.width = width
        self.active = active
        self.showKaraoke = karaokeEnabled
        self.onSeek = onSeek
        if changed {
            setAccessibilityLabel(content.line.text.isEmpty ? "♪" : content.line.text)
            setAccessibilityIdentifier("syncedLyricLine-\(index)")
        }
        if visualChanged || lastPlayback != playing || lastRevision != revision {
            let boxes = content.rects(width: width)
            for (partIndex, part) in content.parts.enumerated() {
                if karaokeEnabled, let line = part.karaoke, let words = line.words, !words.isEmpty {
                    let view: KaraokeLineView
                    if let existing = karaoke[partIndex] { view = existing }
                    else {
                        view = KaraokeLineView(frame: .zero)
                        karaoke[partIndex] = view
                        addSubview(view)
                    }
                    let box = boxes[partIndex]
                    view.frame = CGRect(x: box.minX - 8, y: bounds.height - box.maxY - 8,
                                        width: box.width + 16, height: box.height + 16)
                    view.update(line: line, words: words, size: part.size, weight: part.weight,
                                color: .white, alignment: .left, rounded: false, revision: revision, playing: playing)
                } else if let view = karaoke.removeValue(forKey: partIndex) { view.removeFromSuperview() }
            }
            lastPlayback = playing
            lastRevision = revision
            needsDisplay = true
        }
        let opacity: CGFloat = active ? 1 : (browsing || contrast ? 0.72 : (distance < 0 ? 0.30 : max(0.30, 0.58 - CGFloat(abs(distance)) * 0.055)))
        if alphaValue != opacity { alphaValue = opacity }
        let radius = active || browsing || resizing || contrast ? 0 : min(3.5, CGFloat(abs(distance)) * 0.65)
        if radius != blurRadius {
            blurRadius = radius
            if radius > 0, let filter = CIFilter(name: "CIGaussianBlur") {
                filter.setValue(radius, forKey: kCIInputRadiusKey)
                layer?.filters = [filter]
            } else { layer?.filters = nil }
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let content, let context = NSGraphicsContext.current?.cgContext else { return }
        for (index, pair) in zip(content.parts, content.rects(width: width)).enumerated() {
            guard karaoke[index] == nil else { continue }
            let (part, topRect) = pair
            let rect = CGRect(x: topRect.minX, y: bounds.height - topRect.maxY, width: topRect.width, height: topRect.height)
            RubyAttributedString.draw(part.text, in: rect, context: context)
        }
    }

    func detach() {
        for view in karaoke.values { view.removeFromSuperview() }
        karaoke.removeAll()
        content = nil
        onSeek = nil
        lastPlayback = nil
        lastRevision = nil
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let parent = superview, bounds.contains(convert(point, from: parent)) else { return nil }
        return self
    }
    override func mouseDown(with event: NSEvent) { /* Retain the click until mouseUp. */ }
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onSeek?() }
    }
    override func accessibilityPerformPress() -> Bool { onSeek?(); return onSeek != nil }
}
#endif
