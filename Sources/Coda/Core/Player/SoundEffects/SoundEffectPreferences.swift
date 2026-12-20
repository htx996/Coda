import Combine
import Foundation

/// Value-only snapshot: no arrays, ARC objects or allocations when the render
/// thread copies it. The only writer is the UI; audio uses try-lock and may
/// safely retain its previous configuration for one callback.
struct CodaSoundEffectParameters: Equatable, Sendable {
    var gains = SIMD16<Float>(repeating: 0)
    var preampDB: Float = 0
    var convolution: CodaConvolutionPreset?

    init(preset: CodaSoundEffectPreset = .original, custom: CodaEqualizerConfiguration = .flat) {
        let curve = preset.id == CodaSoundEffectPreset.custom.id ? custom.gains : preset.gains
        for i in 0..<CodaEqualizerConfiguration.bandCount { gains[i] = curve[i] }
        preampDB = EqualizerMath.automaticPreampDB(gains: curve, sampleRate: 48_000)
        convolution = preset.convolution
    }
}

final class CodaSoundEffectParameterStore: @unchecked Sendable {
    static let presetKey = "settings.soundEffectPreset"
    static let customKey = "settings.soundEffectCustomGains"
    static let lastPresetKey = "settings.soundEffectLastPreset"
    static let shared = CodaSoundEffectParameterStore(initial: load(from: .standard))
    private let lock = NSLock()
    private var parameters: CodaSoundEffectParameters
    init(initial: CodaSoundEffectParameters = .init()) { parameters = initial }

    static func custom(from defaults: UserDefaults) -> CodaEqualizerConfiguration {
        let array = defaults.array(forKey: customKey) ?? []
        let gains = array.compactMap { ($0 as? NSNumber)?.floatValue }
        return CodaEqualizerConfiguration(gains: gains.count == array.count ? gains : [])
    }
    static func load(from defaults: UserDefaults) -> CodaSoundEffectParameters {
        .init(preset: .resolve(defaults.string(forKey: presetKey)), custom: custom(from: defaults))
    }
    func publish(_ value: CodaSoundEffectParameters) {
        lock.lock(); parameters = value; lock.unlock()
    }
    func snapshot() -> CodaSoundEffectParameters? {
        guard lock.try() else { return nil }
        defer { lock.unlock() }
        return parameters
    }
}

@MainActor
final class CodaSoundEffects: ObservableObject {
    static let shared = CodaSoundEffects()
    @Published private(set) var selected: CodaSoundEffectPreset
    @Published private(set) var custom: CodaEqualizerConfiguration
    private let defaults: UserDefaults
    private let store: CodaSoundEffectParameterStore

    init(defaults: UserDefaults = .standard, store: CodaSoundEffectParameterStore = .shared) {
        self.defaults = defaults
        self.store = store
        selected = .resolve(defaults.string(forKey: CodaSoundEffectParameterStore.presetKey))
        custom = CodaSoundEffectParameterStore.custom(from: defaults)
        store.publish(.init(preset: selected, custom: custom))
    }

    /// Keep the existing persisted selection as the effective DSP selection:
    /// original means bypass, and the last enabled preset is stored separately.
    var isEnabled: Bool { selected.id != CodaSoundEffectPreset.original.id }
    var activeEffectName: String? { isEnabled ? selected.name : nil }

    func isActive(_ preset: CodaSoundEffectPreset) -> Bool {
        isEnabled && selected.id == preset.id
    }

    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        if enabled {
            let previous = CodaSoundEffectPreset.resolve(
                defaults.string(forKey: CodaSoundEffectParameterStore.lastPresetKey))
            // On first use, activate the first available preset.
            select(previous.id == CodaSoundEffectPreset.original.id
                   ? CodaSoundEffectPreset.equalizers[0] : previous)
        } else {
            select(.original)
        }
    }

    var displayedGains: [Float] { selected.id == CodaSoundEffectPreset.custom.id ? custom.gains : selected.gains }

    func select(_ preset: CodaSoundEffectPreset) {
        // Remember the active preset before bypassing, including a selection
        // saved by an older app version before lastPresetKey existed.
        if isEnabled {
            defaults.set(selected.id, forKey: CodaSoundEffectParameterStore.lastPresetKey)
        }
        selected = .resolve(preset.id)
        save()
    }
    func setGain(_ gain: Float, at index: Int) {
        guard displayedGains.indices.contains(index), gain.isFinite else { return }
        var values = displayedGains
        values[index] = gain
        custom = .init(gains: values)
        selected = .custom
        save()
    }
    func resetCustom() {
        custom = .flat
        selected = .custom
        save()
    }
    private func save() {
        if isEnabled {
            defaults.set(selected.id, forKey: CodaSoundEffectParameterStore.lastPresetKey)
        }
        defaults.set(selected.id, forKey: CodaSoundEffectParameterStore.presetKey)
        defaults.set(custom.gains.map(Double.init), forKey: CodaSoundEffectParameterStore.customKey)
        store.publish(.init(preset: selected, custom: custom))
    }
}
