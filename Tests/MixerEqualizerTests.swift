import CoreAudio
import Foundation

/// The mixer's equalizer: the bands' math, the curves' storage, when a curve
/// asks for a tap, and the realtime filter itself.
enum MixerEqualizerTests {
    static func run(_ suite: TestSuite) {
        bandResponse(suite)
        curveModel(suite)
        storage(suite)
        tapRule(suite)
        filter(suite)
    }

    /// Each band lifts its own frequency by what its slider says, and the
    /// drawn curve is the one the filter plays.
    private static func bandResponse(_ suite: TestSuite) {
        for band in EqualizerBand.allCases {
            var gains = [Double](repeating: 0, count: 5)
            gains[band.rawValue] = 6
            let frequency = EqualizerGraphAnchor.anchors[band.rawValue]
            let response = EqualizerSupport.response(gains: gains, at: frequency)
            suite.expect(abs(response - 6) < 0.5, "\(band) lifts its own column by about 6 dB, got \(response)")
            let far = EqualizerSupport.response(gains: gains, at: band == .treble ? 40 : 16_000)
            suite.expect(abs(far) < 0.6, "\(band) leaves the far end alone, got \(far)")
        }
        suite.expect(EqualizerSupport.coefficients(for: .mid, gain: 0, sampleRate: 48_000) == .identity,
                     "a band at 0 dB is no filter at all")
        let narrow = EqualizerSupport.coefficients(for: .treble, gain: 6, sampleRate: 16_000)
        suite.expect([narrow.b0, narrow.b1, narrow.b2, narrow.a1, narrow.a2].allSatisfy(\.isFinite),
                     "the treble shelf stays inside Nyquist on a 16 kHz headset")
        suite.expect(EqualizerSupport.peakResponse(gains: [0, 6, 6, 0, 0]) > 6,
                     "overlapping lifts add up past either band's own value")
    }

    private static func curveModel(_ suite: TestSuite) {
        let stored = EqualizerCurve(gains: [30, -30, .nan, 2.26])
        suite.expect(stored.gains == [12, -12, 0, 2.5, 0],
                     "gains are clamped, stepped to half a decibel and padded to five bands")
        suite.expect(!EqualizerCurve.flat.isActive && EqualizerCurve(gains: [3, 0, 0, 0, 0]).isActive,
                     "only a curve that changes the sound is active")
        suite.expect(!EqualizerCurve(enabled: false, gains: [3, 0, 0, 0, 0]).isActive,
                     "a curve turned off keeps its bands but changes nothing")
        let boosted = EqualizerCurve(gains: EqualizerPreset.bassBoost.gains)
        suite.expect(abs(boosted.effectivePreamp + 6) < 0.1,
                     "the automatic preamp cuts as much as the curve lifts")
        suite.expect(EqualizerCurve(gains: EqualizerPreset.bassReducer.gains).effectivePreamp == 0,
                     "a curve that only cuts needs no preamp")
        suite.expect(EqualizerCurve(gains: [6, 0, 0, 0, 0], preamp: -2).effectivePreamp == -2,
                     "a preamp of the user's own is kept")
        let edited = EqualizerSupport.applying(EqualizerPreset.vocal.gains,
                                               presetID: EqualizerPreset.vocal.selectionID,
                                               to: EqualizerCurve(enabled: false))
            .with(gain: 1, for: .bass)
        suite.expect(edited.enabled && edited.presetID == nil && edited.gains[0] == 1,
                     "choosing a preset turns the curve on, and moving a band makes it custom")
        suite.expect(EqualizerPreset.allCases.allSatisfy { $0.gains.count == EqualizerBand.allCases.count },
                     "every preset sets all five bands")
        suite.expect(EqualizerStrings.localized(.enUS).presets.count == EqualizerPreset.allCases.count,
                     "every preset has a name")
    }

    private static func storage(_ suite: TestSuite) {
        let curves = ["com.spotify.client": EqualizerCurve(gains: [6, 3, 0, 0, 0], presetID: "builtin:bassBoost"),
                      "flat.app": .flat,
                      "off.app": EqualizerCurve(enabled: false, gains: [2, 0, 0, 0, 0])]
        let decoded = EqualizerSupport.decodeCurves(EqualizerSupport.encodeCurves(curves))
        suite.expect(decoded["com.spotify.client"] == curves["com.spotify.client"]
                     && decoded["off.app"] == curves["off.app"] && decoded["flat.app"] == nil,
                     "curves round-trip, and a flat curve that is on is not kept")
        suite.expect(EqualizerSupport.encodeCurves(["a": .flat]) == nil,
                     "nothing to keep removes the preference")
        suite.expect(EqualizerSupport.decodeCurves(#"{"a":{"gains":[40]}}"#)["a"]?.gains == [12, 0, 0, 0, 0],
                     "a stored curve is normalized when read")
        suite.expect(EqualizerSupport.decodeCurves("not json").isEmpty, "a damaged preference reads as no curves")
        let presets = [EqualizerUserPreset(id: "1", name: "Desk", gains: [1, 2, 3, 4, 5])]
        suite.expect(EqualizerSupport.decodeUserPresets(EqualizerSupport.encodeUserPresets(presets)) == presets,
                     "saved presets round-trip")
        suite.expect(EqualizerSupport.presetName("  ") == nil && EqualizerSupport.presetName(" Desk ") == "Desk",
                     "a preset needs a name, trimmed")
    }

    private static func tapRule(_ suite: TestSuite) {
        suite.expect(MixerRoutingSupport.equalizerNeedsTap(appCurveIsActive: true, outputCurveIsActive: false,
                                                           isPlaying: false, isTapped: false),
                     "an app's own curve taps it even while it is quiet")
        suite.expect(!MixerRoutingSupport.equalizerNeedsTap(appCurveIsActive: false, outputCurveIsActive: true,
                                                            isPlaying: false, isTapped: false),
                     "an output's curve leaves an app that only sits in the list alone")
        suite.expect(MixerRoutingSupport.equalizerNeedsTap(appCurveIsActive: false, outputCurveIsActive: true,
                                                           isPlaying: true, isTapped: false)
                     && MixerRoutingSupport.equalizerNeedsTap(appCurveIsActive: false, outputCurveIsActive: true,
                                                              isPlaying: false, isTapped: true),
                     "an output's curve taps an app that plays, and keeps it tapped through a pause")
        suite.expect(MixerRoutingSupport.requiresEngine(volume: 1, selectedOutputDeviceUID: nil,
                                                        targetOutputDeviceUID: "speakers",
                                                        defaultOutputDeviceUID: "speakers", equalizer: true)
                     && !MixerRoutingSupport.requiresEngine(volume: 1, selectedOutputDeviceUID: nil,
                                                            targetOutputDeviceUID: AirPlayRouteManager.airPlaySentinelUID,
                                                            defaultOutputDeviceUID: "speakers", equalizer: true),
                     "a curve needs an engine at 100 percent, except on AirPlay")
        suite.expect(MixerRoutingSupport.rowMayBeTapped(savedVolume: nil, savedRouteUID: nil,
                                                        defaultOutputDeviceUID: "speakers", equalizer: true),
                     "a curve lets the row be tapped")
    }

    private static func filter(_ suite: TestSuite) {
        let frames = 4800
        func sine(_ frequency: Double) -> [Float] {
            (0..<frames).flatMap { index -> [Float] in
                let value = Float(0.25 * sin(2 * .pi * frequency * Double(index) / 48_000))
                return [value, value]
            }
        }
        func level(_ samples: ArraySlice<Float>) -> Double {
            sqrt(samples.reduce(0) { $0 + Double($1 * $1) } / Double(max(1, samples.count)))
        }
        func render(_ filter: EqualizerFilter, _ input: [Float]) -> (output: [Float], sameBuffer: Bool) {
            var input = input
            var output: [Float] = []
            var sameBuffer = true
            var offset = 0
            while offset < input.count {
                let count = min(512 * 2, input.count - offset)
                input.withUnsafeMutableBufferPointer { pointer in
                    let source = AudioBuffer(mNumberChannels: 2, mDataByteSize: UInt32(count * 4),
                                             mData: UnsafeMutableRawPointer(pointer.baseAddress! + offset))
                    let result = filter.process(source)
                    sameBuffer = sameBuffer && result.mData == source.mData
                    output.append(contentsOf: UnsafeBufferPointer(
                        start: result.mData!.assumingMemoryBound(to: Float.self), count: count))
                }
                offset += count
            }
            return (output, sameBuffer)
        }

        guard let flat = EqualizerFilter(sampleRate: 48_000, channels: 2, curves: EqualizerCurves()) else {
            suite.expect(false, "the filter is made")
            return
        }
        suite.expect(render(flat, sine(1000)).sameBuffer, "with no curve the tap's own buffer plays")

        let lift = EqualizerCurve(gains: [0, 0, 12, 0, 0], preamp: 0)
        flat.update(EqualizerCurves(output: nil, app: lift))
        let input = sine(1000)
        let lifted = render(flat, input).output
        let gain = 20 * log10(level(lifted[4800...]) / level(input[4800...]))
        suite.expect(abs(gain - 12) < 0.2, "a curve set live lifts the running audio, got \(gain) dB")
        var largestStep: Float = 0
        for index in stride(from: 2, to: lifted.count, by: 2) {
            largestStep = max(largestStep, abs(lifted[index] - lifted[index - 2]))
        }
        suite.expect(largestStep < 0.14, "the new curve glides in without a click, step \(largestStep)")

        let both = EqualizerCurves(output: EqualizerCurve(gains: [0, 0, 6, 0, 0], preamp: 0),
                                   app: EqualizerCurve(gains: [0, 0, 3, 0, 0], preamp: 0))
        flat.update(both)
        let stacked = render(flat, input).output
        let stackedGain = 20 * log10(level(stacked[4800...]) / level(input[4800...]))
        suite.expect(abs(stackedGain - 9) < 0.3, "the output's curve and the app's both play, got \(stackedGain) dB")

        flat.update(EqualizerCurves(output: nil, app: EqualizerCurve(enabled: false, gains: [0, 0, 12, 0, 0])))
        let off = render(flat, input).output
        let offGain = 20 * log10(level(off[4800...]) / level(input[4800...]))
        suite.expect(abs(offGain) < 0.1, "a curve turned off glides back to the dry sound, got \(offGain) dB")

        let wide = EqualizerFilter(sampleRate: 48_000, channels: 2, curves: EqualizerCurves(app: lift))
        let mono = AudioBuffer(mNumberChannels: 1, mDataByteSize: 4, mData: nil)
        suite.expect(wide?.process(mono).mNumberChannels == 1, "a buffer of another shape plays as it came")
    }
}

/// The editor's columns, copied here so the bands are measured where they
/// are drawn: the shelves where they have nearly reached their full lift.
private enum EqualizerGraphAnchor {
    static let anchors: [Double] = [40, 300, 1000, 3000, 16_000]
}
