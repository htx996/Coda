import Accelerate
import Foundation

/// Four original, sample-rate-aware FIR responses. The old recorded/extracted
/// IR files are intentionally not redistributed. No asset load, resampling or
/// allocation occurs in the render callback. Short room/stage kernels use
/// sparse taps; tonal kernels use Accelerate's vector convolution.
final class CodaConvolutionDSP {
    private struct Kernel {
        let reversed: [Float]
        let sparse: [(delay: Int, gain: Float)]?
        init(_ taps: [Float]) {
            let scale = max(1, taps.reduce(0) { $0 + abs($1) })
            let normalized = taps.map { $0 / scale }
            reversed = Array(normalized.reversed())
            let nonzero = normalized.enumerated().compactMap { (i, x) in abs(x) > 1e-8 ? (delay: i, gain: x) : nil }
            sparse = nonzero.count <= 16 ? nonzero : nil
        }
    }
    private final class Scratch {
        let input: UnsafeMutablePointer<Float>
        let first: UnsafeMutablePointer<Float>
        let second: UnsafeMutablePointer<Float>
        let count: Int
        init(history: Int, block: Int) {
            count = history + block + 4
            input = .allocate(capacity: count)
            input.initialize(repeating: 0, count: count)
            first = .allocate(capacity: block)
            second = .allocate(capacity: block)
        }
        deinit { input.deallocate(); first.deallocate(); second.deallocate() }
        func reset() { input.update(repeating: 0, count: count) }
    }
    private static let block = 256
    private let kernels: [[Kernel]]
    private let scratch: [Scratch]
    private let history: Int
    private let fadeLength: Int
    private var current: CodaConvolutionPreset?
    private var next: CodaConvolutionPreset?
    private var target: CodaConvolutionPreset?
    private var remaining = 0

    init(sampleRate: Double, channels: Int) {
        let sr = max(8_000, min(sampleRate, 192_000))
        fadeLength = max(1, Int(sr * 0.025))
        let prepared = CodaConvolutionPreset.allCases.map { preset in
            (0..<channels).map { channel in Kernel(Self.response(preset, sampleRate: sr, channel: channel, channels: channels)) }
        }
        kernels = prepared
        let h = prepared.flatMap { $0 }.map { $0.reversed.count - 1 }.max() ?? 0
        history = h
        scratch = (0..<channels).map { _ in Scratch(history: h, block: Self.block) }
    }
    func select(_ preset: CodaConvolutionPreset?, immediately: Bool = false) {
        target = preset
        if immediately { current = target; next = nil; remaining = 0 }
    }
    func reset() {
        for s in scratch { s.reset() }
        current = target; next = nil; remaining = 0
    }
    func begin() -> Bool {
        if remaining == 0 && current != target { next = target; remaining = fadeLength }
        return current != nil || remaining > 0
    }
    func finish(_ frames: Int) {
        guard remaining > 0 else { return }
        remaining = max(0, remaining - frames)
        if remaining == 0 {
            current = next; next = nil
            if current == nil { for s in scratch { s.reset() } }
        }
    }
    func process(_ data: UnsafeMutablePointer<Float>, frames: Int, stride: Int, channel: Int) {
        let s = scratch[channel]
        let a = current.map { kernels[$0.rawValue - 1][channel] }
        let b = next.map { kernels[$0.rawValue - 1][channel] }
        let source = s.input.advanced(by: history)
        let fading = remaining > 0
        var offset = 0
        while offset < frames {
            let count = min(Self.block, frames - offset)
            for i in 0..<count { source[i] = data[(offset + i) * stride] }
            if let a { apply(a, s, output: s.first, count: count) }
            if fading, let b { apply(b, s, output: s.second, count: count) }
            for i in 0..<count {
                let old = a == nil ? source[i] : s.first[i]
                if fading {
                    let new = b == nil ? source[i] : s.second[i]
                    let mix = Float(min(fadeLength, fadeLength - remaining + offset + i + 1)) / Float(fadeLength)
                    data[(offset+i)*stride] = old + (new - old) * mix
                } else { data[(offset+i)*stride] = old }
            }
            memmove(s.input, s.input.advanced(by: count), history * MemoryLayout<Float>.stride)
            offset += count
        }
    }
    private func apply(_ kernel: Kernel, _ s: Scratch, output: UnsafeMutablePointer<Float>, count: Int) {
        if let sparse = kernel.sparse {
            output.update(repeating: 0, count: count)
            for tap in sparse {
                let input = s.input.advanced(by: history - tap.delay)
                for i in 0..<count { output[i] += input[i] * tap.gain }
            }
        } else {
            kernel.reversed.withUnsafeBufferPointer { taps in
                vDSP_conv(s.input.advanced(by: history + 1 - taps.count), 1, taps.baseAddress!, 1,
                          output, 1, vDSP_Length(count), vDSP_Length(taps.count))
            }
        }
    }
    // Windowed sinc: the compact, normalized IR is synthesized at the actual
    // output sample rate rather than reproducing proprietary recordings.
    static func response(_ preset: CodaConvolutionPreset, sampleRate: Double, channel: Int, channels: Int) -> [Float] {
        func reflections(_ values: [(Double, Float)]) -> [Float] {
            let positions = values.map { (Int(($0.0 * sampleRate / 1000).rounded()), $0.1) }
            var taps = Array(repeating: Float.zero, count: (positions.map(\.0).max() ?? 0) + 1)
            for (index, gain) in positions { taps[index] += gain }
            return taps
        }
        func lowpass(_ cutoff: Double, length: Int) -> [Float] {
            let f = min(cutoff / sampleRate, 0.45)
            let middle = length / 2
            let taps = (0..<length).map { i -> Float in
                let n = Double(i - middle)
                let sinc = n == 0 ? 2*f : sin(2 * .pi * f * n) / (.pi * n)
                let window = 0.5 - 0.5 * cos(2 * .pi * Double(i) / Double(length - 1))
                return Float(sinc * window)
            }
            let sum = taps.reduce(0, +)
            return taps.map { $0 / sum }
        }
        switch preset {
        case .studioRoom:
            return reflections([(0,0.73),(channel == 0 ? 7:10,0.10),(16,0.07),(25,-0.045),(39,0.04)])
        case .wideStage:
            if channels == 1 { return reflections([(0,0.85),(11,0.08),(22,-0.04)]) }
            return channel == 0 ? reflections([(0,0.78),(5,0.12),(16,-0.07)]) : reflections([(0,0.78),(9,0.12),(21,-0.07)])
        case .vintageRadio:
            let n = min(513, max(65, Int(sampleRate * 0.005) | 1))
            return zip(lowpass(3_600, length: n), lowpass(280, length: n)).map { $0.0 - $0.1 }
        case .tubeWarmth:
            let n = min(257, max(33, Int(sampleRate * 0.002) | 1))
            var taps = lowpass(3_800, length: n).map { $0 * 0.32 }
            taps[n/2] += 0.68
            return taps
        }
    }
}
