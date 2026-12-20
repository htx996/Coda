import Foundation
import Testing
@testable import CodaCore

@Suite struct SoundEffectTests {
    @Test func catalogContainsTwentyEQAndFourConvolutionPresets() {
        #expect(CodaSoundEffectPreset.equalizers.count == 20)
        #expect(CodaSoundEffectPreset.convolutions.count == 4)
        #expect(CodaSoundEffectPreset.all.count == 26)
        #expect(Set(CodaSoundEffectPreset.all.map(\.id)).count == 26)
        #expect(CodaSoundEffectPreset.resolve("missing").id == "original")
        for preset in CodaSoundEffectPreset.equalizers {
            #expect(preset.gains.count == 10)
            #expect(preset.gains.allSatisfy { $0.isFinite && (-12...12).contains($0) })
            #expect(preset.gains.contains { $0 != 0 })
        }
        #expect(Set(CodaSoundEffectPreset.equalizers.map(\.gains)).count == 20)
    }

    @Test func originalPreservesPCMExactly() {
        let store = CodaSoundEffectParameterStore()
        let processor = CodaSoundEffectProcessor(sampleRate: 44_100, channels: 2, store: store)
        let input: [Float] = [0, 0.1, -0.3, 0.8, -1, 1, 1.2, -1.1]
        var rendered = input
        rendered.withUnsafeMutableBufferPointer { processor.process($0.baseAddress!, frames: $0.count / 2) }
        #expect(rendered == input)
    }

    @Test func everyPresetProcessesFiniteDistinctPCM() {
        let frames = 4096
        let sampleRate = 48_000.0
        let source = (0..<frames).flatMap { i -> [Float] in
            let t = Double(i) / sampleRate
            let x = Float(0.22 * sin(t * 2 * .pi * 62) + 0.2 * sin(t * 2 * .pi * 997) + 0.14 * sin(t * 2 * .pi * 7500))
            return [x, -x]
        }
        var unique = Set<[Float]>()
        for preset in CodaSoundEffectPreset.equalizers + CodaSoundEffectPreset.convolutions {
            let store = CodaSoundEffectParameterStore(initial: .init(preset: preset))
            let processor = CodaSoundEffectProcessor(sampleRate: sampleRate, channels: 2, store: store)
            var rendered = source
            rendered.withUnsafeMutableBufferPointer { processor.process($0.baseAddress!, frames: frames) }
            #expect(rendered != source, "Preset did not change audio: \(preset.id)")
            #expect(rendered.allSatisfy { $0.isFinite && abs($0) <= 1 })
            unique.insert(rendered)
        }
        #expect(unique.count == 24)
    }

    @Test func presetsSupportMonoAndHighSampleRates() {
        for rate in [8_000.0, 44_100, 48_000, 96_000, 192_000] {
            for preset in CodaSoundEffectPreset.convolutions + [CodaSoundEffectPreset.equalizers[0]] {
                let store = CodaSoundEffectParameterStore(initial: .init(preset: preset))
                let processor = CodaSoundEffectProcessor(sampleRate: rate, channels: 1, store: store)
                var buffer = Array(repeating: Float(0), count: 512)
                buffer[0] = 0.5
                buffer.withUnsafeMutableBufferPointer { processor.process($0.baseAddress!, frames: $0.count) }
                #expect(buffer.allSatisfy { $0.isFinite })
                #expect(buffer.contains { abs($0) > 1e-5 })
            }
        }
    }

    @Test func sharedSettingsApplyToBothDecksAndBypassRestoresInput() {
        let store = CodaSoundEffectParameterStore()
        let first = CodaSoundEffectProcessor(sampleRate: 48_000, channels: 2, store: store)
        let second = CodaSoundEffectProcessor(sampleRate: 48_000, channels: 2, store: store)
        let original = Array(repeating: Float(0.25), count: 9_600)
        store.publish(.init(preset: CodaSoundEffectPreset.equalizers[0]))
        var a = original, b = original
        a.withUnsafeMutableBufferPointer { first.process($0.baseAddress!, frames: $0.count/2) }
        b.withUnsafeMutableBufferPointer { second.process($0.baseAddress!, frames: $0.count/2) }
        #expect(a == b)
        #expect(a != original)
        for preset in CodaSoundEffectPreset.convolutions {
            store.publish(.init(preset: preset))
            a = original
            a.withUnsafeMutableBufferPointer { first.process($0.baseAddress!, frames: $0.count/2) }
            #expect(a.allSatisfy { $0.isFinite })
        }
        store.publish(.init())
        a = original
        a.withUnsafeMutableBufferPointer { first.process($0.baseAddress!, frames: $0.count/2) }
        a = original
        a.withUnsafeMutableBufferPointer { first.process($0.baseAddress!, frames: $0.count/2) }
        #expect(a == original)
    }

    @Test func convolutionHistoryDoesNotLeakAcrossDiscontinuity() {
        let store = CodaSoundEffectParameterStore(initial: .init(preset: CodaSoundEffectPreset.convolutions[0]))
        let processor = CodaSoundEffectProcessor(sampleRate: 48_000, channels: 2, store: store)
        var impulse: [Float] = [0.8, 0]
        impulse.withUnsafeMutableBufferPointer { processor.process($0.baseAddress!, frames: 1) }
        processor.resetForDiscontinuity()
        var silence = Array(repeating: Float(0), count: 8192)
        silence.withUnsafeMutableBufferPointer { processor.process($0.baseAddress!, frames: $0.count/2) }
        #expect(silence.allSatisfy { $0 == 0 })
    }

    @Test func userEQProvidesHeadroomAndKeepsChannelsIndependent() {
        let preset = CodaSoundEffectPreset.equalizers[0]
        let p = CodaSoundEffectParameters(preset: preset)
        #expect(p.preampDB < 0)
        let peak = (1..<200).map { EqualizerMath.responseDB(gains: preset.gains, frequency: 20 * pow(1000, Double($0) / 200), sampleRate: 48_000) }.max() ?? 0
        #expect(Double(p.preampDB) + peak < 0.1)
        let store = CodaSoundEffectParameterStore(initial: p)
        let dsp = CodaSoundEffectProcessor(sampleRate: 48_000, channels: 2, store: store)
        var pcm = Array(repeating: Float(0), count: 8192)
        pcm[0] = 0.5
        pcm.withUnsafeMutableBufferPointer { dsp.process($0.baseAddress!, frames: $0.count / 2) }
        #expect(stride(from: 1, to: pcm.count, by: 2).allSatisfy { pcm[$0] == 0 })
    }

    @Test @MainActor func activeEffectNameTracksSelectionAndSavedBassIDs() throws {
        let suite = "CodaSoundEffectTests.activeName.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = CodaSoundEffectParameterStore()
        let effects = CodaSoundEffects(defaults: defaults, store: store)
        #expect(effects.activeEffectName == nil)
        for id in ["eq.bass-full", "eq.deep-low"] {
            let preset = CodaSoundEffectPreset.resolve(id)
            #expect(preset.id == id)
            #expect(preset.gains.contains { $0 > 0 })
            effects.select(preset)
            #expect(effects.activeEffectName == preset.name)
            #expect(CodaSoundEffects(defaults: defaults, store: store).activeEffectName == preset.name)
        }
        effects.setGain(3, at: 2)
        #expect(effects.activeEffectName == CodaSoundEffectPreset.custom.name)
        effects.select(.original)
        #expect(effects.activeEffectName == nil)
    }

    @Test @MainActor func preferencesValidateAndPersistAcrossInstances() throws {
        let suite = "CodaSoundEffectTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = CodaSoundEffectParameterStore()
        let effects = CodaSoundEffects(defaults: defaults, store: store)
        effects.select(CodaSoundEffectPreset.equalizers[3])
        effects.setGain(99, at: 0)
        #expect(effects.selected.id == "custom")
        #expect(effects.custom.gains[0] == 12)
        #expect(CodaSoundEffects(defaults: defaults, store: store).custom == effects.custom)
        effects.select(.original)
        #expect(store.snapshot() == CodaSoundEffectParameters())
        #expect(CodaEqualizerConfiguration(gains: [.nan]).gains == CodaEqualizerConfiguration.flat.gains)
    }

    @Test @MainActor func switchBypassesAndRestoresLastSelectionAcrossLaunches() throws {
        let suite = "CodaSoundEffectTests.switch.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = CodaSoundEffectParameterStore()
        let effects = CodaSoundEffects(defaults: defaults, store: store)
        let bass = CodaSoundEffectPreset.resolve("eq.bass-full")
        let space = CodaSoundEffectPreset.convolutions[0]

        #expect(!effects.isEnabled)
        #expect(effects.activeEffectName == nil)
        effects.select(bass)
        #expect(effects.isEnabled)
        #expect(effects.isActive(bass))
        #expect(store.snapshot() == CodaSoundEffectParameters(preset: bass))

        effects.select(space)
        #expect(effects.isActive(space))
        #expect(!effects.isActive(bass))
        effects.setEnabled(false)
        #expect(!effects.isEnabled)
        #expect(effects.activeEffectName == nil)
        #expect(CodaSoundEffectPreset.all.allSatisfy { !effects.isActive($0) })
        #expect(store.snapshot() == CodaSoundEffectParameters())
        #expect(CodaSoundEffectParameterStore.load(from: defaults) == CodaSoundEffectParameters())

        let relaunched = CodaSoundEffects(defaults: defaults, store: store)
        #expect(!relaunched.isEnabled)
        relaunched.setEnabled(true)
        #expect(relaunched.isActive(space))
        #expect(store.snapshot() == CodaSoundEffectParameters(preset: space))
        relaunched.setEnabled(false)
        relaunched.select(bass)
        #expect(relaunched.isActive(bass))
        #expect(relaunched.isEnabled)
    }

    @Test @MainActor func switchHandlesFirstUseLegacyPreferencesAndCustomEQ() throws {
        let suite = "CodaSoundEffectTests.switchMigration.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = CodaSoundEffectParameterStore()
        let first = CodaSoundEffects(defaults: defaults, store: store)
        first.setEnabled(true)
        #expect(first.isActive(CodaSoundEffectPreset.equalizers[0]))

        let legacy = CodaSoundEffectPreset.resolve("eq.deep-low")
        defaults.removeObject(forKey: CodaSoundEffectParameterStore.lastPresetKey)
        defaults.set(legacy.id, forKey: CodaSoundEffectParameterStore.presetKey)
        let effects = CodaSoundEffects(defaults: defaults, store: store)
        #expect(effects.isActive(legacy))
        effects.setEnabled(false)
        effects.setEnabled(true)
        #expect(effects.isActive(legacy))

        effects.setEnabled(false)
        effects.setGain(4.5, at: 3)
        #expect(effects.isActive(.custom))
        let custom = effects.custom
        effects.setEnabled(false)
        #expect(effects.displayedGains == CodaEqualizerConfiguration.flat.gains)
        #expect(effects.custom == custom)
        let relaunched = CodaSoundEffects(defaults: defaults, store: store)
        relaunched.setEnabled(true)
        #expect(relaunched.isActive(.custom))
        #expect(relaunched.displayedGains == custom.gains)
        #expect(store.snapshot() == CodaSoundEffectParameters(preset: .custom, custom: custom))
    }

}
