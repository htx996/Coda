import SwiftUI

/// A second-level settings page. Pushed as `Destination.settings(_:)` on every
/// platform: the main column's stack on Mac and iPad, the sheet's own on iPhone.
enum SettingsPage: Hashable {
    /// Theme and device behavior on iOS; theme and desktop lyrics on Mac.
    case general
    #if os(macOS)
    case shortcuts
    #endif
    case autoMix
    case soundEffects
    case customSources
    case plugins
    case storage
    case sync
    case runLog
    case about
    case licenses
}

/// The settings root: account management in place, everything else one level down.
struct SettingsView: View {
    @StateObject private var accountsPresentation = MusicAccountsPresentation()
    #if os(iOS)
    /// Edit mode for the Form, read by the account cards.
    @State private var editMode: EditMode = .inactive
    #endif

    var body: some View {
        // The login sheet hangs off this plain container, not the Form: a sheet on
        // the Form is rebuilt when iOS snapshots the app on the way to the
        // background, which reset a QR login the user was scanning elsewhere.
        VStack(spacing: 0) {
            settingsForm
                .accessibilityIdentifier("settingsForm")
        }
        .modifier(MusicAccountsPresenter(presentation: accountsPresentation))
    }

    private var settingsForm: some View {
        SettingsPageForm {
            MusicAccountsSection(presentation: accountsPresentation)

            Section {
                #if os(macOS)
                SettingsPageLink(page: .general, title: "外观", systemImage: "paintbrush")
                SettingsPageLink(page: .shortcuts, title: "快捷键", systemImage: "keyboard")
                #else
                SettingsPageLink(page: .general, title: "通用", systemImage: "gearshape")
                #endif
                AutoMixSettingsLink()
                SoundEffectsSettingsLink()
            }

            Section {
                SettingsPageLink(page: .customSources, title: "自定义源管理", systemImage: "waveform.badge.plus")
                PluginsSettingsLink()
            }

            Section {
                SettingsPageLink(page: .storage, title: "存储空间", systemImage: "internaldrive")
                SyncSettingsLink()
            }

            Section {
                SettingsPageLink(page: .runLog, title: "运行日志", systemImage: "list.bullet.rectangle")
                SettingsPageLink(page: .about, title: "关于", systemImage: "info.circle")
            }
        }
        #if os(iOS)
        .environment(\.editMode, $editMode)
        #endif
        // Leaving settings ends any reordering.
        .onDisappear { SettingsReordering.shared.target = nil }
    }
}

/// The page behind `Destination.settings(_:)`.
struct SettingsPageView: View {
    let page: SettingsPage

    var body: some View {
        switch page {
        case .general: GeneralSettingsPage()
        #if os(macOS)
        case .shortcuts: ShortcutSettingsView()
        #endif
        case .autoMix: AutoMixSettingsPage()
        case .soundEffects: SoundEffectsSettingsPage()
        case .customSources: CustomSourcesSettingsPage()
        case .plugins: PluginsView()
        case .storage: StorageSettingsPage()
        case .sync: SyncSettingsPage()
        case .runLog: RunLogView()
        case .about: AboutSettingsPage()
        case .licenses: OpenSourceLicensesView()
        }
    }
}

// MARK: - Root rows

/// A root row that opens a settings page, with an optional state on the trailing side.
struct SettingsPageLink<Status: View>: View {
    let page: SettingsPage
    let title: LocalizedStringKey
    let systemImage: String
    @ViewBuilder var status: Status

    var body: some View {
        NavigationLink(value: Destination.settings(page)) {
            HStack {
                Label(title, systemImage: systemImage)
                Spacer()
                status.foregroundStyle(.secondary)
            }
        }
        .pageFormNavigationRow()
    }
}

extension SettingsPageLink where Status == EmptyView {
    init(page: SettingsPage, title: LocalizedStringKey, systemImage: String) {
        self.init(page: page, title: title, systemImage: systemImage) { EmptyView() }
    }
}

private struct AutoMixSettingsLink: View {
    @EnvironmentObject private var settings: SettingsManager

    var body: some View {
        SettingsPageLink(page: .autoMix, title: "AutoMix", systemImage: "point.topleft.down.to.point.bottomright.curvepath") {
            Text(settings.automixEnabled ? "已开启" : "已关闭")
        }
    }
}

/// Flags a sync problem, or plugins waiting for approval, that only the page itself can resolve.
private struct SyncSettingsLink: View {
    @ObservedObject private var sync = SyncService.shared
    @ObservedObject private var plugins = PluginManager.shared

    var body: some View {
        SettingsPageLink(page: .sync, title: "iCloud 同步", systemImage: "icloud") {
            if sync.errorMessage != nil || (sync.connected && !plugins.pluginsAwaitingApproval.isEmpty) {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("需要处理")
            }
            Text(sync.enabled ? "已开启" : "已关闭")
        }
    }
}

// MARK: - Pages

/// The grouped form shared by the settings root and its pages.
private struct SettingsPageForm<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        Form {
            Group { content }
                .pageFormRows()
        }
        .pageFormStyle()
        .nativeTabBarScrolling()
    }
}

/// Names a page above its first section on Mac, where the window hides the
/// navigation title; iOS already shows it in the navigation bar.
struct SettingsPageHeader: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        #if os(macOS)
        Text(title)
        #endif
    }
}

private extension View {
    func settingsPageTitle(_ title: LocalizedStringKey) -> some View {
        navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
    }
}

private struct GeneralSettingsPage: View {
    @EnvironmentObject private var settings: SettingsManager

    var body: some View {
        #if os(macOS)
        SettingsPageForm {
            Section("外观") {
                themePicker
            }
            Section {
                Toggle("桌面歌词", isOn: $settings.showDesktopLyrics)
                if settings.showDesktopLyrics {
                    Toggle("桌面歌词水平居中", isOn: $settings.desktopLyricsCentered)
                }
            } footer: {
                Text("在屏幕上悬浮显示当前歌词，可拖动调整位置")
            }
        }
        .settingsPageTitle("外观")
        #else
        SettingsPageForm {
            Section { themePicker }
            Section {
                toggle("播放页常亮", detail: "停留在播放页时屏幕不会自动锁定", isOn: $settings.keepNowPlayingAwake)
                toggle("允许与其他应用同时播放", detail: "锁屏、控制中心与车载将不显示播放的歌曲", isOn: $settings.mixWithOtherApps)
                if UIDevice.current.userInterfaceIdiom == .phone {
                    toggle("摇一摇切换横竖屏", detail: "开启系统竖排方向锁定时也可切换", isOn: $settings.shakeToRotate)
                }
            }
            if UIDevice.current.userInterfaceIdiom == .phone {
                Section {
                    toggle("动态封面", detail: "用歌名、歌手与专辑名在 Apple Music 网页匹配动态封面，在播放页大封面中全屏显示", isOn: $settings.motionCoverEnabled)
                } header: {
                    Text("实验性功能")
                } footer: {
                    Text("每张专辑的视频约 10 MB，仅下载一次，低数据模式下不下载。匹配不到时显示静态封面。")
                }
            }
        }
        .settingsPageTitle("通用")
        #endif
    }

    private var themePicker: some View {
        Picker("主题", selection: $settings.appearance) {
            ForEach(AppAppearance.allCases) { appearance in
                Text(appearance.displayName).tag(appearance)
            }
        }
    }

    #if os(iOS)
    private func toggle(_ title: LocalizedStringKey, detail: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                Text(title)
                Text(detail)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityLabel(title)
        .accessibilityHint(detail)
    }
    #endif
}

private struct AutoMixSettingsPage: View {
    var body: some View {
        SettingsPageForm { AutoMixSettingsSection() }
            .settingsPageTitle("AutoMix")
    }
}

private struct CustomSourcesSettingsPage: View {
    @StateObject private var presentation = CustomSourcesPresentation()
    @StateObject private var fileImporter = FilePicker()

    var body: some View {
        // Alerts hang off the container, not the Form, so they survive List updates.
        VStack(spacing: 0) {
            SettingsPageForm { CustomSourcesSection(presentation: presentation) }
                .filePickerHost(fileImporter)
        }
        .modifier(CustomSourcesPresenter(presentation: presentation))
        .settingsPageTitle("自定义源管理")
    }
}

private struct StorageSettingsPage: View {
    @StateObject private var model = StorageSpaceModel()
    @State private var pendingDeletion: StorageItem?
    @State private var automaticLimitMB: Int?
    @Environment(\.openDestination) private var openDestination

    var body: some View {
        SettingsPageForm {
            // On iPhone the sheet's openDestination closes settings first.
            StorageSpaceSections(model: model, pendingDeletion: $pendingDeletion,
                                 automaticLimitMB: automaticLimitMB) {
                openDestination(.downloaded)
            }
        }
        .storageSpaceHost(model: model, pendingDeletion: $pendingDeletion, automaticLimitMB: $automaticLimitMB)
        .settingsPageTitle("存储空间")
    }
}

private struct SyncSettingsPage: View {
    @StateObject private var fileImporter = FilePicker()

    var body: some View {
        SettingsPageForm { SyncSettingsSection() }
            .filePickerHost(fileImporter)
            .settingsPageTitle("iCloud 同步")
    }
}

private struct AboutSettingsPage: View {
    @State private var showsDisclaimer = false

    var body: some View {
        SettingsPageForm { AboutSections(showsDisclaimer: $showsDisclaimer) }
            .sheet(isPresented: $showsDisclaimer) { DisclaimerView() }
            .settingsPageTitle("关于")
    }
}


private struct SoundEffectsSettingsLink: View {
    @ObservedObject private var effects = CodaSoundEffects.shared
    var body: some View {
        SettingsPageLink(page: .soundEffects, title: "音效与均衡器", systemImage: "slider.horizontal.3") {
            Text(effects.selected.name)
                .lineLimit(1)
        }
    }
}

private struct SoundEffectsSettingsPage: View {
    @ObservedObject private var effects = CodaSoundEffects.shared

    var body: some View {
        let content = SoundEffectsFormContent(effects: effects)
        SettingsPageForm {
            content.current
            content.equalizer
            content.presets
        }
        .settingsPageTitle("音效与均衡器")
    }
}

/// Reuses the same settings and actions as the Settings page, inside a native
/// SwiftUI popover. Switching tabs never changes the active preset.
#if os(macOS)
struct NowPlayingSoundEffectsPopover: View {
    @ObservedObject private var effects = CodaSoundEffects.shared
    @State private var tab: Tab = .presets
    let onClose: () -> Void

    private enum Tab: Hashable { case presets, equalizer }

    var body: some View {
        let content = SoundEffectsFormContent(effects: effects)
        VStack(spacing: 12) {
            HStack {
                Text("音效").font(.headline)
                Spacer()
                Button("完成", action: onClose)
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.bordered)
            }
            Picker("音效与均衡器", selection: $tab) {
                Text("音效").tag(Tab.presets)
                Text("均衡器").tag(Tab.equalizer)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            // A single switch controls the effective DSP state on both tabs.
            // Keep it visible as the preset list scrolls.
            HStack {
                Text("启用音效").fontWeight(.medium)
                Spacer()
                Toggle("启用音效", isOn: Binding(
                    get: { effects.isEnabled },
                    set: { effects.setEnabled($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .accessibilityIdentifier("soundEffectsEnabled")
            }

            Divider()

            // Grouped Form inserts its own rounded cards even with a clear
            // scroll background. Use a flat scroll view instead, preserving
            // the native popover material and lightweight separators.
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if tab == .presets {
                        content.flatPresets
                    } else {
                        content.flatEqualizer
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(.primary)
            .accessibilityIdentifier("nowPlayingSoundEffectsForm")
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("nowPlayingSoundEffectsPopover")
    }
}
#endif

/// One way of determining selection and editing the EQ for both entry points.
@MainActor
private struct SoundEffectsFormContent {
    let effects: CodaSoundEffects

    var current: some View {
        Section("当前音效") {
            HStack {
                Text(effects.selected.name).fontWeight(.medium)
                Spacer()
                Button("原声") { effects.select(.original) }
                    .disabled(effects.selected.id == CodaSoundEffectPreset.original.id)
                    .accessibilityIdentifier("soundEffectsOriginal")
            }
            Text(effects.selected.description).font(.caption).foregroundStyle(.secondary)
        }
    }

    var equalizer: some View {
        Section("均衡器（10 段）") {
            equalizerSliders
            Button("重置均衡器") { effects.resetCustom() }
            presetButton(.custom)
        }
    }

    private var equalizerSliders: some View {
        ForEach(0..<CodaEqualizerConfiguration.bandCount, id: \.self) { index in
            HStack(spacing: 12) {
                Text(frequencyLabel(index)).font(.caption.monospacedDigit()).frame(width: 48, alignment: .leading)
                Slider(value: Binding(get: { Double(effects.displayedGains[index]) },
                                      set: { effects.setGain(Float($0), at: index) }),
                       in: -12...12, step: 0.5)
                    .accessibilityLabel(frequencyLabel(index))
                Text(String(format: "%+.1f dB", effects.displayedGains[index]))
                    .font(.caption.monospacedDigit()).frame(width: 68, alignment: .trailing)
            }
        }
    }

    /// Plain rows for the desktop popover: no tint, rounded background or
    /// duplicate current-selection section. The active preset has a text label.
    var flatPresets: some View {
        VStack(alignment: .leading, spacing: 0) {
            flatPresetSection("EQ 预设", presets: CodaSoundEffectPreset.equalizers)
            flatPresetSection("空间与音色", presets: CodaSoundEffectPreset.convolutions)
            Divider()
            presetButton(.custom, usesTextStatus: true)
        }
    }

    private func flatPresetSection(_ title: LocalizedStringKey, presets: [CodaSoundEffectPreset]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.top, 10)
                .padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            ForEach(presets) { preset in
                if preset.id != presets.first?.id { Divider() }
                presetButton(preset, usesTextStatus: true)
            }
        }
        .padding(.bottom, 8)
    }

    var flatEqualizer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("均衡器（10 段）")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            equalizerSliders
            Divider()
            Button("重置均衡器") { effects.resetCustom() }
            presetButton(.custom, usesTextStatus: true)
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder var presets: some View {
        Section("EQ 预设") {
            ForEach(CodaSoundEffectPreset.equalizers) { preset in
                presetButton(preset)
            }
        }
        Section("空间与音色") {
            ForEach(CodaSoundEffectPreset.convolutions) { preset in
                presetButton(preset)
            }
        }
    }

    private func frequencyLabel(_ index: Int) -> String {
        let f = Int(CodaEqualizerConfiguration.frequencies[index])
        return f >= 1000 ? "\(f / 1000) kHz" : "\(f) Hz"
    }

    private func presetButton(_ preset: CodaSoundEffectPreset, usesTextStatus: Bool = false) -> some View {
        Button { effects.select(preset) } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(preset.name).foregroundStyle(.primary)
                    Text(preset.description).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if effects.isActive(preset) {
                    if usesTextStatus {
                        Text("使用中")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .fixedSize()
                    } else {
                        Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                    }
                }
            }
            .padding(.vertical, usesTextStatus ? 9 : 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityAddTraits(effects.isActive(preset) ? .isSelected : [])
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("soundEffect.\(preset.id)")
    }
}
