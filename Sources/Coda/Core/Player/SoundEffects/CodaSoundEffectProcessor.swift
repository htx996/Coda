import Foundation

/// Deck-local filter history, shared settings. Only called by the deck's audio
/// render thread. The graph, clocks, AutoMix EQ and output volume are untouched.
final class CodaSoundEffectProcessor {
    private let rate: Double
    private let channels: Int
    private let store: CodaSoundEffectParameterStore
    private let convolution: CodaConvolutionDSP
    private var current = CodaSoundEffectParameters()
    private var target = CodaSoundEffectParameters()
    private var coefficients = Array(repeating: BiquadCoefficients.identity, count: 10)
    private var states: [BiquadState]
    private var remaining = 0
    private var activeHistory = false
    private var entry: ObjectIdentifier?

    init(sampleRate: Double, channels: Int, store: CodaSoundEffectParameterStore = .shared) {
        rate = sampleRate.isFinite && (8_000...192_000).contains(sampleRate) ? sampleRate : 44_100
        self.channels = max(1, channels)
        self.store = store
        convolution = CodaConvolutionDSP(sampleRate: rate, channels: self.channels)
        states = Array(repeating: .zero, count: self.channels * 10)
        if let p = store.snapshot() { target = p; current = p }
        convolution.select(target.convolution, immediately: true)
        rebuild()
    }
    func resetForDiscontinuity() {
        guard activeHistory else { return }
        for i in states.indices { states[i] = .zero }
        convolution.reset()
        activeHistory = false
    }
    func process(_ samples: UnsafeMutablePointer<Float>, frames: Int, entry newEntry: ObjectIdentifier? = nil) {
        guard frames > 0 else { return }
        if entry != newEntry { resetForDiscontinuity(); entry = newEntry }
        if let p = store.snapshot(), p != target {
            target = p
            remaining = max(1, Int(rate * 0.08))
            convolution.select(p.convolution)
        }
        let useEQ = remaining > 0 || current.preampDB != 0 || current.gains != SIMD16<Float>(repeating: 0)
        let useFIR = convolution.begin()
        if !useEQ && !useFIR { resetForDiscontinuity(); return }
        activeHistory = true
        if useEQ {
            var start = 0
            while start < frames {
                let n = min(64, frames - start)
                if remaining > 0 {
                    let step = min(n, remaining)
                    let blend = Float(step) / Float(remaining)
                    current.gains += (target.gains - current.gains) * blend
                    current.preampDB += (target.preampDB - current.preampDB) * blend
                    remaining -= step
                    if remaining == 0 { current = target }
                    rebuild()
                }
                let preamp = powf(10, current.preampDB / 20)
                for frame in start..<(start+n) {
                    for channel in 0..<channels {
                        let index = frame * channels + channel
                        var x = samples[index] * preamp
                        for band in 0..<10 {
                            let i = channel * 10 + band
                            let c = coefficients[band]
                            let y = c.b0 * x + states[i].z1
                            states[i].z1 = c.b1 * x - c.a1 * y + states[i].z2
                            states[i].z2 = c.b2 * x - c.a2 * y
                            x = y
                        }
                        samples[index] = x
                    }
                }
                start += n
            }
        }
        if useFIR {
            for channel in 0..<channels { convolution.process(samples.advanced(by: channel), frames: frames, stride: channels, channel: channel) }
            convolution.finish(frames)
        }
        // Safety net for transients and time-varying filters. No limiter or
        // clamp is applied to the original/bypassed audio path.
        for i in 0..<(frames * channels) { let x = samples[i]; samples[i] = x.isFinite ? min(1, max(-1, x)) : 0 }
    }
    private func rebuild() {
        for i in coefficients.indices {
            let f = Double(CodaEqualizerConfiguration.frequencies[i])
            coefficients[i] = f < rate * 0.45 ? EqualizerMath.peakingCoefficients(frequency: f, gainDB: Double(current.gains[i]), sampleRate: rate) : .identity
        }
    }
}
