import Foundation

struct BiquadCoefficients: Equatable, Sendable {
    let b0: Float
    let b1: Float
    let b2: Float
    let a1: Float
    let a2: Float

    static let identity = BiquadCoefficients(b0: 1, b1: 0, b2: 0, a1: 0, a2: 0)
}

struct BiquadState {
    var z1: Float
    var z2: Float

    static let zero = BiquadState(z1: 0, z2: 0)
}

enum EqualizerMath {
    static let q = 1.4

    static func peakingCoefficients(frequency: Double, gainDB: Double,
                                    sampleRate: Double) -> BiquadCoefficients {
        guard gainDB.isFinite, abs(gainDB) > 0.000_001,
              frequency > 0, frequency < sampleRate * 0.5 else { return .identity }
        let amplitude = pow(10, gainDB / 40)
        let omega = 2 * Double.pi * frequency / sampleRate
        let alpha = sin(omega) / (2 * q)
        let a0 = 1 + alpha / amplitude
        return BiquadCoefficients(
            b0: Float((1 + alpha * amplitude) / a0),
            b1: Float((-2 * cos(omega)) / a0),
            b2: Float((1 - alpha * amplitude) / a0),
            a1: Float((-2 * cos(omega)) / a0),
            a2: Float((1 - alpha / amplitude) / a0)
        )
    }

    static func automaticPreampDB(gains: [Float], sampleRate: Double) -> Float {
        guard gains.count == CodaEqualizerConfiguration.bandCount,
              gains.contains(where: { $0 > 0 }) else { return 0 }
        let minimumFrequency = 20.0
        let maximumFrequency = min(20_000, sampleRate * 0.45)
        let ratio = maximumFrequency / minimumFrequency
        var peakDB = 0.0
        for point in 0..<256 {
            let fraction = Double(point) / 255
            let frequency = minimumFrequency * pow(ratio, fraction)
            peakDB = max(
                peakDB,
                responseDB(gains: gains, frequency: frequency, sampleRate: sampleRate)
            )
        }
        return peakDB > 0 ? Float(-(peakDB + 0.5)) : 0
    }

    static func responseDB(gains: [Float], frequency: Double, sampleRate: Double) -> Double {
        guard gains.count == CodaEqualizerConfiguration.bandCount,
              frequency > 0, frequency < sampleRate * 0.5 else { return 0 }
        let omega = 2 * Double.pi * frequency / sampleRate
        var response = 0.0
        for index in gains.indices {
            let center = Double(CodaEqualizerConfiguration.frequencies[index])
            guard center < sampleRate * 0.45 else { continue }
            let coefficients = peakingCoefficients(
                frequency: center, gainDB: Double(gains[index]), sampleRate: sampleRate)
            response += magnitudeDB(coefficients, omega: omega)
        }
        return response
    }

    private static func magnitudeDB(_ coefficients: BiquadCoefficients, omega: Double) -> Double {
        let cos1 = cos(omega)
        let sin1 = sin(omega)
        let cos2 = cos(2 * omega)
        let sin2 = sin(2 * omega)
        let numeratorReal = Double(coefficients.b0)
            + Double(coefficients.b1) * cos1 + Double(coefficients.b2) * cos2
        let numeratorImaginary = -Double(coefficients.b1) * sin1
            - Double(coefficients.b2) * sin2
        let denominatorReal = 1 + Double(coefficients.a1) * cos1
            + Double(coefficients.a2) * cos2
        let denominatorImaginary = -Double(coefficients.a1) * sin1
            - Double(coefficients.a2) * sin2
        let numerator = hypot(numeratorReal, numeratorImaginary)
        let denominator = max(hypot(denominatorReal, denominatorImaginary), 1e-12)
        return 20 * log10(max(numerator / denominator, 1e-12))
    }
}
