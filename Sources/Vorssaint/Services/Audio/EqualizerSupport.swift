// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Accelerate
import CoreAudio
import Darwin
import Foundation

/// The five bands of the mixer's equalizer, low to high. Bass and treble are
/// shelves, so they lift or cut everything past their corner; the three in
/// between are bells.
enum EqualizerBand: Int, CaseIterable, Identifiable {
    case bass, lowMid, mid, highMid, treble

    var id: Int { rawValue }

    /// The corner of a shelf, the center of a bell.
    var frequency: Double {
        switch self {
        case .bass: 100
        case .lowMid: 300
        case .mid: 1000
        case .highMid: 3000
        case .treble: 8000
        }
    }

    /// What the band's label shows under its slider.
    var frequencyLabel: String {
        frequency >= 1000 ? "\(Int(frequency / 1000)) kHz" : "\(Int(frequency)) Hz"
    }
}

/// The presets every app and output can start from.
enum EqualizerPreset: String, CaseIterable, Identifiable {
    case flat, bassBoost, bassReducer, trebleBoost, vocal, loudness, lateNight, podcast

    var id: String { rawValue }

    var gains: [Double] {
        switch self {
        case .flat: [0, 0, 0, 0, 0]
        case .bassBoost: [6, 3, 0, 0, 0]
        case .bassReducer: [-6, -3, 0, 0, 0]
        case .trebleBoost: [0, 0, 0, 3, 6]
        case .vocal: [-3, 1, 4, 3, 0]
        case .loudness: [5, 1, -1, 1, 5]
        case .lateNight: [-4, 0, 2, 1, -3]
        case .podcast: [-5, 0, 3, 4, -1]
        }
    }

    /// How a curve names the preset it was set from.
    var selectionID: String { "builtin:" + rawValue }
}

/// A preset the user saved under a name of their own, offered to every app
/// and output.
struct EqualizerUserPreset: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var gains: [Double]

    var selectionID: String { "user:" + id }
}

/// One equalizer curve: an app's own, or one output's, which every app
/// playing there gets underneath its own.
struct EqualizerCurve: Codable, Equatable {
    static let gainRange: ClosedRange<Double> = -12...12
    static let preampRange: ClosedRange<Double> = -12...0
    static let flat = EqualizerCurve()

    /// Off keeps the bands, so turning it on again brings them back.
    var enabled = true
    /// Decibels per band, `EqualizerBand` order.
    var gains = [Double](repeating: 0, count: EqualizerBand.allCases.count)
    /// Decibels; nil follows the curve's highest lift so a boost has room.
    var preamp: Double?
    /// The preset the bands came from, until one of them is moved.
    var presetID: String?

    init(enabled: Bool = true, gains: [Double] = [Double](repeating: 0, count: EqualizerBand.allCases.count),
         preamp: Double? = nil, presetID: String? = nil) {
        self.enabled = enabled
        self.gains = Self.normalizedGains(gains)
        self.preamp = preamp.map { min(max($0, Self.preampRange.lowerBound), Self.preampRange.upperBound) }
        self.presetID = presetID
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(enabled: try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true,
                  gains: try container.decodeIfPresent([Double].self, forKey: .gains) ?? [],
                  preamp: try container.decodeIfPresent(Double.self, forKey: .preamp),
                  presetID: try container.decodeIfPresent(String.self, forKey: .presetID))
    }

    /// Five finite values inside the range, whatever was stored.
    static func normalizedGains(_ gains: [Double]) -> [Double] {
        EqualizerBand.allCases.indices.map { index in
            guard gains.indices.contains(index), gains[index].isFinite else { return 0 }
            // Half a decibel is the finest step a slider gives.
            let stepped = (gains[index] * 2).rounded() / 2
            return min(max(stepped, gainRange.lowerBound), gainRange.upperBound)
        }
    }

    var isFlat: Bool { gains.allSatisfy { $0 == 0 } && (preamp ?? 0) == 0 }

    /// Whether the curve changes the sound at all.
    var isActive: Bool { enabled && !isFlat }

    /// The level in front of the bands: the user's own, or as much cut as the
    /// curve's highest lift, so a boosted band never reaches the limiter.
    var effectivePreamp: Double {
        if let preamp { return preamp }
        return -max(0, EqualizerSupport.peakResponse(gains: gains))
    }

    func with(gain: Double, for band: EqualizerBand) -> EqualizerCurve {
        var gains = gains
        gains[band.rawValue] = gain
        return EqualizerCurve(enabled: enabled, gains: gains, preamp: preamp)
    }
}

/// The two curves one app plays through: its output's, then its own.
struct EqualizerCurves: Equatable {
    var output: EqualizerCurve?
    var app: EqualizerCurve?

    var isActive: Bool { output?.isActive == true || app?.isActive == true }
}

/// One second-order section, normalized so a0 is 1, in the order vDSP reads.
struct BiquadCoefficients: Equatable {
    var b0: Double, b1: Double, b2: Double, a1: Double, a2: Double

    static let identity = BiquadCoefficients(b0: 1, b1: 0, b2: 0, a1: 0, a2: 0)

    func scaled(by gain: Double) -> BiquadCoefficients {
        BiquadCoefficients(b0: b0 * gain, b1: b1 * gain, b2: b2 * gain, a1: a1, a2: a2)
    }

    /// Decibels this section adds at `frequency`.
    func response(at frequency: Double, sampleRate: Double) -> Double {
        let w = 2 * Double.pi * frequency / sampleRate
        let (c1, s1, c2, s2) = (cos(w), sin(w), cos(2 * w), sin(2 * w))
        let numeratorReal = b0 + b1 * c1 + b2 * c2, numeratorImaginary = -(b1 * s1 + b2 * s2)
        let denominatorReal = 1 + a1 * c1 + a2 * c2, denominatorImaginary = -(a1 * s1 + a2 * s2)
        let numerator = numeratorReal * numeratorReal + numeratorImaginary * numeratorImaginary
        let denominator = denominatorReal * denominatorReal + denominatorImaginary * denominatorImaginary
        guard numerator > 0, denominator > 0 else { return -120 }
        return 10 * log10(numerator / denominator)
    }
}

enum EqualizerSupport {
    /// How wide each bell is: a bit under two octaves, so neighbors blend.
    static let bellQ = 0.9
    /// The rate curves are drawn and measured at.
    static let referenceSampleRate = 48_000.0
    static let sectionsPerCurve = EqualizerBand.allCases.count

    /// The Audio EQ Cookbook's shelves and bell (Robert Bristow-Johnson).
    static func coefficients(for band: EqualizerBand, gain: Double, sampleRate: Double) -> BiquadCoefficients {
        guard gain != 0, sampleRate.isFinite, sampleRate > 0 else { return .identity }
        // A narrow output (a headset in a call runs at 16 kHz) puts the
        // treble corner past Nyquist; keep it just inside.
        let frequency = min(band.frequency, sampleRate * 0.45)
        let a = pow(10, gain / 40)
        let w0 = 2 * Double.pi * frequency / sampleRate
        let (cosW, sinW) = (cos(w0), sin(w0))
        let raw: (b0: Double, b1: Double, b2: Double, a0: Double, a1: Double, a2: Double)
        switch band {
        case .bass, .treble:
            // Shelf slope 1: the steepest without a bump at the corner.
            let alpha = sinW / 2 * 2.0.squareRoot()
            let root = 2 * a.squareRoot() * alpha
            if band == .bass {
                raw = (a * ((a + 1) - (a - 1) * cosW + root),
                       2 * a * ((a - 1) - (a + 1) * cosW),
                       a * ((a + 1) - (a - 1) * cosW - root),
                       (a + 1) + (a - 1) * cosW + root,
                       -2 * ((a - 1) + (a + 1) * cosW),
                       (a + 1) + (a - 1) * cosW - root)
            } else {
                raw = (a * ((a + 1) + (a - 1) * cosW + root),
                       -2 * a * ((a - 1) + (a + 1) * cosW),
                       a * ((a + 1) + (a - 1) * cosW - root),
                       (a + 1) - (a - 1) * cosW + root,
                       2 * ((a - 1) - (a + 1) * cosW),
                       (a + 1) - (a - 1) * cosW - root)
            }
        case .lowMid, .mid, .highMid:
            let alpha = sinW / (2 * bellQ)
            raw = (1 + alpha * a, -2 * cosW, 1 - alpha * a, 1 + alpha / a, -2 * cosW, 1 - alpha / a)
        }
        return BiquadCoefficients(b0: raw.b0 / raw.a0, b1: raw.b1 / raw.a0, b2: raw.b2 / raw.a0,
                                  a1: raw.a1 / raw.a0, a2: raw.a2 / raw.a0)
    }

    /// A curve's five sections, its preamp folded into the first so it
    /// glides with the bands. An inactive curve passes the sound untouched.
    static func sections(for curve: EqualizerCurve?, sampleRate: Double) -> [BiquadCoefficients] {
        guard let curve, curve.isActive else {
            return Array(repeating: .identity, count: sectionsPerCurve)
        }
        var sections = EqualizerBand.allCases.map {
            coefficients(for: $0, gain: curve.gains[$0.rawValue], sampleRate: sampleRate)
        }
        sections[0] = sections[0].scaled(by: pow(10, curve.effectivePreamp / 20))
        return sections
    }

    /// The output's sections, then the app's.
    static func sections(for curves: EqualizerCurves, sampleRate: Double) -> [BiquadCoefficients] {
        sections(for: curves.output, sampleRate: sampleRate) + sections(for: curves.app, sampleRate: sampleRate)
    }

    /// Decibels the bands add at `frequency`, without the preamp.
    static func response(gains: [Double], at frequency: Double,
                         sampleRate: Double = referenceSampleRate) -> Double {
        let gains = EqualizerCurve.normalizedGains(gains)
        return EqualizerBand.allCases.reduce(0) { total, band in
            total + coefficients(for: band, gain: gains[band.rawValue], sampleRate: sampleRate)
                .response(at: frequency, sampleRate: sampleRate)
        }
    }

    /// Frequencies across the audible range, evenly spaced on a log scale.
    static func frequencies(count: Int, from low: Double = 20, to high: Double = 20_000) -> [Double] {
        guard count > 1 else { return [low] }
        let ratio = log(high / low)
        return (0..<count).map { low * exp(ratio * Double($0) / Double(count - 1)) }
    }

    /// The highest lift the bands reach anywhere audible: overlapping lifts
    /// add up past either band's own value.
    static func peakResponse(gains: [Double]) -> Double {
        let gains = EqualizerCurve.normalizedGains(gains)
        guard gains.contains(where: { $0 > 0 }) else { return gains.max() ?? 0 }
        return frequencies(count: 96).map { response(gains: gains, at: $0) }.max() ?? 0
    }

    /// The curve a preset or saved preset sets, keeping the curve's switch.
    static func applying(_ gains: [Double], presetID: String, to curve: EqualizerCurve) -> EqualizerCurve {
        EqualizerCurve(enabled: true, gains: gains, preamp: curve.preamp, presetID: presetID)
    }

    // MARK: - Storage

    /// Curves keyed by an app's persistence id or an output's UID.
    static func decodeCurves(_ raw: String?) -> [String: EqualizerCurve] {
        guard let raw, let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String: EqualizerCurve].self, from: data) else { return [:] }
        return decoded
    }

    static func encodeCurves(_ curves: [String: EqualizerCurve]) -> String? {
        // A flat curve that is on is the same as none, so it is not kept.
        let kept = curves.filter { !($0.value.enabled && $0.value.isFlat) }
        guard !kept.isEmpty else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(kept)).flatMap { String(data: $0, encoding: .utf8) }
    }

    static func decodeUserPresets(_ raw: String?) -> [EqualizerUserPreset] {
        guard let raw, let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([EqualizerUserPreset].self, from: data) else { return [] }
        return decoded.map {
            EqualizerUserPreset(id: $0.id, name: $0.name, gains: EqualizerCurve.normalizedGains($0.gains))
        }
    }

    static func encodeUserPresets(_ presets: [EqualizerUserPreset]) -> String? {
        guard !presets.isEmpty else { return nil }
        return (try? JSONEncoder().encode(presets)).flatMap { String(data: $0, encoding: .utf8) }
    }

    /// A saved name, trimmed; empty means the save is refused.
    static func presetName(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(40))
    }
}

/// Runs a tapped app's audio through its output's curve and its own, inside
/// the mixer's audio callback.
///
/// Ten second-order sections over every channel of the interleaved stream,
/// with vDSP's multichannel biquad. A new curve is handed over as targets the
/// filter glides to, so dragging a band never clicks and never rebuilds the
/// tap. The main thread leaves the targets behind a lock that the audio
/// thread only ever tries: if the main thread holds it, the change is picked
/// up on the next callback instead of waiting.
///
/// Until a curve first changes the sound, `process` hands the source back
/// untouched. After that it keeps filtering, so a curve turned off glides
/// back to flat rather than stopping mid-wave.
final class EqualizerFilter {
    static let maximumFrames = 8192
    static let sectionCount = EqualizerSupport.sectionsPerCurve * 2
    /// The share of the way to a new curve covered each sample: about ten
    /// milliseconds to settle at 48 kHz.
    static let glideRate: Float = 0.005
    static let glideThreshold: Float = 0.00001

    let channels: Int
    let sampleRate: Double
    private let maximumFrames: Int
    private let setup: vDSP_biquadm_Setup
    private let output: UnsafeMutablePointer<Float>
    private let inputs: UnsafeMutablePointer<UnsafePointer<Float>>
    private let outputs: UnsafeMutablePointer<UnsafeMutablePointer<Float>>
    private let lock: UnsafeMutablePointer<os_unfair_lock>
    /// Targets waiting for the audio thread, under `lock`.
    private let pending: UnsafeMutablePointer<Double>
    private var pendingIsNew = false
    private var pendingIsActive = false
    /// Audio thread only once running.
    private var engaged: Bool
    private(set) var curves: EqualizerCurves

    init?(sampleRate: Double, channels: Int, curves: EqualizerCurves,
          maximumFrames: Int = EqualizerFilter.maximumFrames) {
        guard sampleRate.isFinite, sampleRate > 0, channels > 0, maximumFrames > 0 else { return nil }
        let coefficients = Self.flattened(EqualizerSupport.sections(for: curves, sampleRate: sampleRate),
                                          channels: channels)
        guard let setup = vDSP_biquadm_CreateSetup(coefficients, vDSP_Length(Self.sectionCount),
                                                   vDSP_Length(channels)) else { return nil }
        self.setup = setup
        self.channels = channels
        self.sampleRate = sampleRate
        self.maximumFrames = maximumFrames
        self.curves = curves
        engaged = curves.isActive
        output = .allocate(capacity: maximumFrames * channels)
        output.initialize(repeating: 0, count: maximumFrames * channels)
        inputs = .allocate(capacity: channels)
        outputs = .allocate(capacity: channels)
        for channel in 0..<channels {
            (outputs + channel).initialize(to: output + channel)
            (inputs + channel).initialize(to: UnsafePointer(output + channel))
        }
        lock = .allocate(capacity: 1)
        lock.initialize(to: os_unfair_lock())
        pending = .allocate(capacity: coefficients.count)
        pending.initialize(from: coefficients, count: coefficients.count)
    }

    deinit {
        vDSP_biquadm_DestroySetup(setup)
        output.deallocate()
        inputs.deallocate()
        outputs.deallocate()
        lock.deallocate()
        pending.deallocate()
    }

    /// The same sections for every channel, in the order vDSP reads them.
    static func flattened(_ sections: [BiquadCoefficients], channels: Int) -> [Double] {
        sections.flatMap { section in
            (0..<channels).flatMap { _ in [section.b0, section.b1, section.b2, section.a1, section.a2] }
        }
    }

    /// Hands a new pair of curves to the running filter. Main thread.
    func update(_ curves: EqualizerCurves) {
        guard curves != self.curves else { return }
        self.curves = curves
        let coefficients = Self.flattened(EqualizerSupport.sections(for: curves, sampleRate: sampleRate),
                                          channels: channels)
        os_unfair_lock_lock(lock)
        coefficients.withUnsafeBufferPointer { pending.update(from: $0.baseAddress!, count: $0.count) }
        pendingIsNew = true
        pendingIsActive = curves.isActive
        os_unfair_lock_unlock(lock)
    }

    /// Filters one interleaved buffer and returns the filtered copy, or the
    /// source itself while no curve has changed anything or when the buffer
    /// has a shape the filter was not made for. Audio thread.
    func process(_ source: AudioBuffer) -> AudioBuffer {
        if os_unfair_lock_trylock(lock) {
            if pendingIsNew {
                vDSP_biquadm_SetTargetsDouble(setup, pending, Self.glideRate, Self.glideThreshold,
                                              0, 0, vDSP_Length(Self.sectionCount), vDSP_Length(channels))
                pendingIsNew = false
                if pendingIsActive { engaged = true }
            }
            os_unfair_lock_unlock(lock)
        }
        guard engaged, let data = source.mData, Int(source.mNumberChannels) == channels else { return source }
        let frames = Int(source.mDataByteSize) / (MemoryLayout<Float>.size * channels)
        guard frames > 0, frames <= maximumFrames else { return source }
        let samples = data.assumingMemoryBound(to: Float.self)
        for channel in 0..<channels {
            inputs[channel] = UnsafePointer(samples + channel)
        }
        vDSP_biquadm(setup, inputs, vDSP_Stride(channels), outputs, vDSP_Stride(channels), vDSP_Length(frames))
        return AudioBuffer(mNumberChannels: source.mNumberChannels,
                           mDataByteSize: UInt32(frames * channels * MemoryLayout<Float>.size),
                           mData: UnsafeMutableRawPointer(output))
    }
}
