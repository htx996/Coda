import Foundation

struct CodaEqualizerPreset: Hashable, Sendable {
    let id: String
    let name: String
    let description: String
    let systemImage: String
    let gains: [Float]

    // Numeric EQ curves from the existing Kumone 24FX configuration.
    // Reference: AllenHeartcore/audioeffect-ncm at 0df0eacb (GPL-3.0).
    static let catalog: [Self] = [
        .init(id: "eq.anime-bright", name: String(localized: "动漫明亮"),
              description: String(localized: "提升低频与中高频，突出旋律细节"),
              systemImage: "music.note", gains: [4, 6.19, 1.5, -0.5, -0.8, 2, 5.19, 1, -1.5, 4]),
        .init(id: "eq.deep-low", name: String(localized: "极重低音"),
              description: String(localized: "着重提升最前四段低频"),
              systemImage: "hifispeaker.2.fill", gains: [6, 4.5, 3.2, 2.09, 0, 0, 0, 0, 0, 0]),
        .init(id: "eq.guitar-focus", name: String(localized: "电吉他焦点"),
              description: String(localized: "收住超低频，带出吉他和鼓的轮廓"),
              systemImage: "guitars.fill", gains: [-5.7, 0, 1.5, -3.81, -0.2, -1.1, 0.6, 1.5, 1.91, 1.91]),
        .init(id: "eq.synth-pulse", name: String(localized: "合成器律动"),
              description: String(localized: "强化低频和亮度，突出合成器的层次"),
              systemImage: "waveform.path.ecg.rectangle.fill", gains: [5, 6.09, 2.2, 0, -1.6, 1.5, 0, 1, 2.57, 3.77]),
        .init(id: "eq.dance-beat", name: String(localized: "舞池节拍"),
              description: String(localized: "同时抬升低频与高频，突出舞曲节奏"),
              systemImage: "music.note.list", gains: [4, 4, 3, 1, -1, -2, -1, 2, 4, 4]),
        .init(id: "eq.hip-hop-drums", name: String(localized: "说唱鼓点"),
              description: String(localized: "强调低频冲击，增加鼓点的节拍感"),
              systemImage: "music.mic", gains: [5.6, 5.09, 2, 0.5, -2, 1.2, 3.79, 0.5, 1.5, 4]),
        .init(id: "eq.acoustic-strings", name: String(localized: "木弦民谣"),
              description: String(localized: "提亮中高频，带出演奏细节"),
              systemImage: "guitars.fill", gains: [0, 3, 0, -0.8, 1.5, 4.8, 5.8, 3.2, -0.5, 2]),
        .init(id: "eq.classical-strings", name: String(localized: "古典弦音"),
              description: String(localized: "强调低频与中高频，凸显弦乐张力"),
              systemImage: "music.quarternote.3", gains: [4, 2, 0, -0.5, -1, 3.5, 4.5, 1, -1, 3]),
        .init(id: "eq.voice-forward", name: String(localized: "人声靠前"),
              description: String(localized: "收紧低频，抬升人声所在频段"),
              systemImage: "mic.fill", gains: [-1.5, -1, 0, 1.79, 4, 3.79, 1.79, 0.5, -1, 1]),
        .init(id: "eq.voice-bright", name: String(localized: "明亮声线"),
              description: String(localized: "轻收低频，提亮声线细节"),
              systemImage: "mic.fill", gains: [-0.4, -0.4, -0.2, -0.2, -0.4, 1, 1.6, 2, 2, 0.2]),
        .init(id: "eq.bass-full", name: String(localized: "超重重低音"),
              description: String(localized: "强化最低两个频段，让鼓点更饱满"),
              systemImage: "hifispeaker.2.fill", gains: [5.6, 5.8, 0.6, 0, 0, 0, 0, 0, 0, 0]),
        .init(id: "eq.stage-band", name: String(localized: "舞台乐队"),
              description: String(localized: "增加低频与高频，带出乐队层次"),
              systemImage: "music.quarternote.3", gains: [5.59, 5, 3, 0, -1, 0, 3.09, 4.5, 4, 5]),
        .init(id: "eq.night-beat", name: String(localized: "夜场节奏"),
              description: String(localized: "压低中高频，让节奏重心偏向低音"),
              systemImage: "music.note.list", gains: [-6, -6.5, -3.7, -9.93, -12, -12, -12, -12, -12, -12]),
        .init(id: "eq.cassette-warm", name: String(localized: "磁带暖色"),
              description: String(localized: "减弱极低频，突出温暖的中频"),
              systemImage: "record.circle", gains: [-3, -1, 0, 0, 0, 1, 2, 1, -1, 0]),
        .init(id: "eq.vinyl-natural", name: String(localized: "黑胶原味"),
              description: String(localized: "细调低频与中频，保留自然听感"),
              systemImage: "record.circle", gains: [-0.4, -0.4, -0.4, 0.2, -0.6, 0.6, 1.2, -0.1, 0, -0.8]),
        .init(id: "eq.vinyl-soft", name: String(localized: "黑胶柔调"),
              description: String(localized: "轻收低频，略抬升人声附近频段"),
              systemImage: "record.circle", gains: [0, -0.4, -0.4, 0.2, -0.6, 0.6, 1, -0.3, -0.2, 0]),
        .init(id: "eq.vinyl-bright", name: String(localized: "黑胶微亮"),
              description: String(localized: "轻抬高频，增加一点明亮感"),
              systemImage: "record.circle", gains: [0, 0, 0, 0, 0, 0, 0, 0, 0.5, 0]),
        .init(id: "eq.pop-soft", name: String(localized: "柔和流行"),
              description: String(localized: "柔化中低频，营造舒缓的听感"),
              systemImage: "sparkles", gains: [-1, -1, -2, -3, -2, -2, -1, -1, -1, -1]),
        .init(id: "eq.voice-warm", name: String(localized: "温暖男声"),
              description: String(localized: "收住两端频率，突出温暖声线"),
              systemImage: "mic.fill", gains: [-5, -4, -2, -0.5, 1.5, 2.5, 0, -3, -5, -5]),
        .init(id: "eq.rap-vocals", name: String(localized: "说唱人声"),
              description: String(localized: "收紧低中频，增加说唱声线的清晰度"),
              systemImage: "music.mic", gains: [0, 0, -1, -1, -2, 1, 2, 2, 0, 0]),
    ]
}

struct CodaEqualizerConfiguration: Equatable, Sendable {
    static let frequencies: [Float] = [31, 62, 125, 250, 500, 1_000, 2_000, 4_000, 8_000, 16_000]
    static let bandCount = 10
    static let gainRange: ClosedRange<Float> = -12...12
    static let flat = Self(gains: Array(repeating: 0, count: bandCount))
    let gains: [Float]

    init(gains: [Float]) {
        guard gains.count == Self.bandCount, gains.allSatisfy(\.isFinite) else {
            self.gains = Array(repeating: 0, count: Self.bandCount)
            return
        }
        self.gains = gains.map { min(max($0, Self.gainRange.lowerBound), Self.gainRange.upperBound) }
    }
}

enum CodaConvolutionPreset: Int, CaseIterable, Sendable {
    case studioRoom = 1, vintageRadio, tubeWarmth, wideStage

    var id: String {
        switch self {
        case .studioRoom: return "effect.studio-room"
        case .vintageRadio: return "effect.vintage-radio"
        case .tubeWarmth: return "effect.tube-warmth"
        case .wideStage: return "effect.wide-stage"
        }
    }
    var name: String {
        switch self {
        case .studioRoom: return String(localized: "录音室声场")
        case .vintageRadio: return String(localized: "老式广播")
        case .tubeWarmth: return String(localized: "暖管音色")
        case .wideStage: return String(localized: "宽幅舞台")
        }
    }
    var description: String {
        switch self {
        case .studioRoom: return String(localized: "短反射与空间层次")
        case .vintageRadio: return String(localized: "收窄频带，突出广播式中频")
        case .tubeWarmth: return String(localized: "柔化高频，营造温暖的音色")
        case .wideStage: return String(localized: "左右声道的差异化短反射")
        }
    }
}

struct CodaSoundEffectPreset: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let description: String
    let gains: [Float]
    let convolution: CodaConvolutionPreset?
    static let original = Self(id: "original", name: String(localized: "原声"), description: String(localized: "关闭音效处理"), gains: CodaEqualizerConfiguration.flat.gains, convolution: nil)
    static let custom = Self(id: "custom", name: String(localized: "自定义"), description: String(localized: "手动调整十段均衡器"), gains: CodaEqualizerConfiguration.flat.gains, convolution: nil)
    static let equalizers = CodaEqualizerPreset.catalog.map { Self(id: $0.id, name: $0.name, description: $0.description, gains: $0.gains, convolution: nil) }
    static let convolutions = CodaConvolutionPreset.allCases.map { Self(id: $0.id, name: $0.name, description: $0.description, gains: CodaEqualizerConfiguration.flat.gains, convolution: $0) }
    static let all = [original] + equalizers + convolutions + [custom]
    static func resolve(_ id: String?) -> Self { all.first { $0.id == id } ?? original }
}
