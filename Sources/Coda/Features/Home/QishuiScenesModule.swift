import Combine
import SwiftUI
#if os(macOS)
import CoreGraphics
#endif

/// Qishui's listening modes: four rows of cards that scroll sideways.
struct QishuiScenesModule: View {
    let scenes: [QishuiListeningScene]
    let isLoading: Bool
    let viewportWidth: CGFloat
    #if os(macOS)
    @State private var modeIcons: [String: CGImage] = ListeningModeIcons.cachedThumbnails ?? [:]
    #endif

    var body: some View {
        let shown = scenes.isEmpty ? QishuiListeningScene.preferences : scenes
        #if os(macOS)
        QishuiSceneShelf(scenes: shown, isLoading: isLoading, viewportWidth: viewportWidth, modeIcons: modeIcons)
            .task {
                guard modeIcons.isEmpty else { return }
                let icons = await ListeningModeIcons.loadThumbnails()
                if !Task.isCancelled { modeIcons = icons }
            }
        #else
        QishuiSceneShelf(scenes: shown, isLoading: isLoading)
        #endif
    }
}

/// The listening-mode cards. Kept apart from the page so playback state
/// changes re-render only this shelf, and only when the shown scene actually
/// changes — not on every PlayerService publish.
private struct QishuiSceneShelf: View {
    private static let rows = 4
    private static let spacing: CGFloat = 10

    let scenes: [QishuiListeningScene]
    let isLoading: Bool
    #if os(macOS)
    let viewportWidth: CGFloat
    let modeIcons: [String: CGImage]
    #endif
    @State private var playback = Playback()
    @ScaledMetric(relativeTo: .subheadline) private var scale: CGFloat = 1
    private let player = PlayerService.shared

    private struct Playback: Equatable {
        var mode: String?
        var isPending = false
        var isPlaying = false
    }

    private struct ShelfPlan {
        let rows: Int
        let columns: Int
        let side: CGFloat
        var height: CGFloat {
            CGFloat(rows) * side + CGFloat(max(0, rows - 1)) * QishuiSceneShelf.spacing
        }
    }

    private var baseSide: CGFloat { ListeningModeCard.side * scale }

    private var layout: ShelfPlan {
        #if os(macOS)
        let count = isLoading ? max(40, scenes.count) : scenes.count
        let plan = DesktopHomeShelfLayout.listeningModes(
            viewport: viewportWidth, inset: Theme.Layout.contentInset, itemCount: count,
            spacing: Self.spacing, preferredSide: baseSide)
        return .init(rows: plan.rows, columns: plan.columns, side: plan.side)
        #else
        let rows = isLoading ? Self.rows : max(1, min(scenes.count, Self.rows))
        return .init(rows: rows, columns: isLoading ? 10 : (scenes.count + rows - 1) / rows, side: baseSide)
        #endif
    }

    var body: some View {
        let plan = layout
        Group {
            // A container of its own: placeholders sharing the lazy stack of the
            // cards were kept in the places of columns that had arrived.
            if isLoading { loadingShelf(plan) } else { shelf(plan) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("qishuiListeningModes")
        .onReceive(player.$pendingQishuiScene.combineLatest(player.$source, player.$isPlaying)
            .map { pending, source, isPlaying in Self.playback(pending: pending, source: source, isPlaying: isPlaying) }
            .removeDuplicates()) { playback = $0 }
    }

    private func shelf(_ plan: ShelfPlan) -> some View {
        HorizontalPagingScrollView(itemCount: plan.columns, resetKey: scenes.first?.id, pageSize: 10,
                                   horizontalInset: Theme.Layout.contentInset,
                                   spacing: Self.spacing, paginatesLocally: false) { visibleCount in
            LazyHStack(alignment: .top, spacing: Self.spacing) {
                ForEach(0..<visibleCount, id: \.self) { column in
                    VStack(spacing: Self.spacing) {
                        ForEach(scenes.dropFirst(column * plan.rows).prefix(plan.rows)) { scene in card(scene, side: plan.side) }
                    }
                }
            }
            .frame(height: plan.height, alignment: .top)
        } placeholder: {
            EmptyView()
        }
        .compatScrollClipDisabled()
    }

    private func loadingShelf(_ plan: ShelfPlan) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: Self.spacing) {
                VStack(spacing: Self.spacing) {
                    ForEach(scenes.prefix(plan.rows)) { scene in card(scene, side: plan.side) }
                    ForEach(0..<max(0, plan.rows - scenes.count), id: \.self) { _ in skeleton(side: plan.side) }
                }
                ForEach(0..<max(0, plan.columns - 1), id: \.self) { _ in
                    VStack(spacing: Self.spacing) {
                        ForEach(0..<plan.rows, id: \.self) { _ in skeleton(side: plan.side) }
                    }
                }
            }
            .frame(height: plan.height, alignment: .top)
            .padding(.horizontal, Theme.Layout.contentInset)
        }
        .compatScrollClipDisabled()
    }

    private func card(_ scene: QishuiListeningScene, side: CGFloat) -> some View {
        ListeningModeCard(title: scene.title, mode: scene.mode, icon: modeIcon(for: scene.mode),
                          status: status(of: scene)) {
            player.playQishuiScene(scene)
        }
        .equatable()
        #if os(macOS)
        // Keep the existing rasterized face and icon; resizing the outer
        // frame/transform avoids rendering 48 drawing groups per width step.
        .scaleEffect(side / max(1, baseSide))
        .frame(width: side, height: side)
        #endif
    }

    private func skeleton(side: CGFloat) -> some View {
        SkeletonView(cornerRadius: ListeningModeCard.cornerRadius)
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }

    private func status(of scene: QishuiListeningScene) -> ListeningModeCard.Status {
        guard scene.mode == playback.mode else { return .idle }
        return playback.isPending ? .loading : .current(isPlaying: playback.isPlaying)
    }

    private static func playback(pending: QishuiListeningScene?, source: PlaySource, isPlaying: Bool) -> Playback {
        if let pending { return .init(mode: pending.mode, isPending: true) }
        guard let feed = source.qishuiFeed, case .scene(let scene) = feed.kind else { return .init() }
        return .init(mode: scene.mode, isPlaying: isPlaying)
    }

    private func modeIcon(for mode: String) -> Image {
        #if os(macOS)
        ListeningModeIcons.image(for: mode, in: modeIcons)
        #else
        ListeningModeIcons.image(for: mode)
        #endif
    }
}
