// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// The spatial mixer setup follows Spacify (https://github.com/Aryagm/spacify),
// MIT License, Copyright (c) 2026 Arya Manjaramkar.

import Accelerate
import AudioToolbox
import AudioUnit
import CoreAudio

/// Which render a spatialized engine was built for. Changing it rebuilds the
/// app's tap; head tracking is not part of it, since it switches live.
struct SpatialAudioRender: Equatable {
    var outputKind: MixerRoutingSupport.SpatialOutputKind
    var roomAmbience: Bool
}

/// How the user wants a spatialized app to sound, read when an engine is made.
struct SpatialAudioSettings: Equatable {
    var outputKind: MixerRoutingSupport.SpatialOutputKind
    var headTracking: Bool
    var roomAmbience: Bool

    var render: SpatialAudioRender { SpatialAudioRender(outputKind: outputKind, roomAmbience: roomAmbience) }
}

/// Re-renders one tapped app's stereo stream through Apple's own spatial
/// mixer (`AUSpatialMixer`), with AirPods head tracking when asked.
///
/// macOS offers no way to turn Spatial Audio on inside another app, and its
/// Spatialize Stereo does not engage for most apps that are not Apple's. The
/// mixer already holds a muted tap on every app it adjusts, so the spatial
/// render sits inside that same audio path: the tap's interleaved stereo goes
/// in, interleaved stereo comes out, and gain, level compensation and the
/// boost limiter apply to the result as they would to the dry stream.
///
/// Two renders. The dry one hands the stereo pair to the mixer as an ambience
/// bed: Apple's spatializer, wide and centered, and nothing else. The mixer
/// gives a bed no room at all, so room ambience instead plays the two
/// channels as two speakers in front of the listener, left and right, inside
/// the mixer's own room model.
///
/// `process` runs on the realtime audio thread: no allocation, no locks. Head
/// tracking may be switched from the main thread while it renders; it is a
/// property Apple's unit takes live.
final class SpatialAudioRenderer {
    /// The most frames one callback can hand over. Device buffers are far
    /// smaller; a larger one is played dry rather than cut short.
    static let maximumFrames = 8192

    /// Where the two speakers of the room render stand: the classic stereo
    /// triangle, at the mixer's reference distance, so turning the room on
    /// changes the sound without turning it down.
    private static let speakerAzimuth: Float = 30
    private static let speakerDistance: Float = 1
    /// How much of the room is heard against the speakers themselves.
    private static let roomReverbBlend: Float = 30

    private let maximumFrames: Int
    private let roomAmbience: Bool
    private var unit: AudioUnit?
    /// The tap's channels split apart, the layout the spatial mixer reads.
    private let inputLeft: UnsafeMutablePointer<Float>
    private let inputRight: UnsafeMutablePointer<Float>
    /// What the spatial mixer renders, before it is interleaved again.
    private let outputLeft: UnsafeMutablePointer<Float>
    private let outputRight: UnsafeMutablePointer<Float>
    /// The interleaved result handed back to the mixer's own render.
    private let interleaved: UnsafeMutablePointer<Float>
    private let outputList: UnsafeMutableAudioBufferListPointer
    /// Frames waiting in the input buffers for the unit's pull.
    private var pendingFrames = 0
    private var sampleTime: Float64 = 0

    init?(sampleRate: Double, settings: SpatialAudioSettings,
          maximumFrames: Int = SpatialAudioRenderer.maximumFrames) {
        guard sampleRate.isFinite, sampleRate > 0, maximumFrames > 0 else { return nil }
        self.maximumFrames = maximumFrames
        roomAmbience = settings.roomAmbience
        inputLeft = .allocate(capacity: maximumFrames)
        inputRight = .allocate(capacity: maximumFrames)
        outputLeft = .allocate(capacity: maximumFrames)
        outputRight = .allocate(capacity: maximumFrames)
        interleaved = .allocate(capacity: maximumFrames * 2)
        outputList = AudioBufferList.allocate(maximumBuffers: 2)
        inputLeft.initialize(repeating: 0, count: maximumFrames)
        inputRight.initialize(repeating: 0, count: maximumFrames)
        guard configure(sampleRate: sampleRate, settings: settings) else {
            dispose()
            return nil
        }
    }

    deinit { dispose() }

    private func dispose() {
        if let unit {
            AudioUnitUninitialize(unit)
            AudioComponentInstanceDispose(unit)
            self.unit = nil
        }
        inputLeft.deallocate()
        inputRight.deallocate()
        outputLeft.deallocate()
        outputRight.deallocate()
        interleaved.deallocate()
        outputList.unsafeMutablePointer.deallocate()
    }

    /// Apple's head tracking starts and stops on the running unit, so the
    /// music keeps playing while AirPods open or close their motion channel.
    func setHeadTracking(_ enabled: Bool) {
        guard let unit else { return }
        var value: UInt32 = enabled ? 1 : 0
        AudioUnitSetProperty(unit, kAudioUnitProperty_SpatialMixerEnableHeadTracking,
                             kAudioUnitScope_Global, 0, &value, UInt32(MemoryLayout<UInt32>.size))
    }

    // MARK: Render (audio thread)

    /// Renders one interleaved stereo buffer and answers the spatialized
    /// copy, or the source itself when it cannot: another channel count, a
    /// buffer longer than the scratch space, or a unit that refused to render.
    /// The answer stays valid until the next call.
    func process(_ source: AudioBuffer) -> AudioBuffer {
        guard let unit, source.mNumberChannels == 2,
              let samples = source.mData?.assumingMemoryBound(to: Float.self) else { return source }
        let frames = MixerRender.frames(bytes: source.mDataByteSize, channels: 2)
        guard frames > 0, frames <= maximumFrames else { return source }

        // Interleaved pairs read as complex numbers split straight into the
        // two channels, in one pass.
        var split = DSPSplitComplex(realp: inputLeft, imagp: inputRight)
        samples.withMemoryRebound(to: DSPComplex.self, capacity: frames) {
            vDSP_ctoz($0, 2, &split, 1, vDSP_Length(frames))
        }
        pendingFrames = frames

        let bytes = UInt32(frames * MemoryLayout<Float>.size)
        outputList[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: bytes, mData: outputLeft)
        outputList[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: bytes, mData: outputRight)
        var timeStamp = AudioTimeStamp()
        timeStamp.mSampleTime = sampleTime
        timeStamp.mFlags = .sampleTimeValid
        sampleTime += Float64(frames)
        var flags = AudioUnitRenderActionFlags()
        let status = AudioUnitRender(unit, &flags, &timeStamp, 0, UInt32(frames), outputList.unsafeMutablePointer)
        pendingFrames = 0
        guard status == noErr else { return source }

        var rendered = DSPSplitComplex(realp: outputLeft, imagp: outputRight)
        interleaved.withMemoryRebound(to: DSPComplex.self, capacity: frames) {
            vDSP_ztoc(&rendered, 1, $0, 2, vDSP_Length(frames))
        }
        return AudioBuffer(mNumberChannels: 2, mDataByteSize: bytes * 2, mData: interleaved)
    }

    /// The unit's pull for one input: the split channels of the current call,
    /// handed over without a copy, or silence outside one. The bed takes both
    /// channels on its one input; each room speaker takes its own.
    fileprivate func provideInput(bus: UInt32, frames: UInt32,
                                  into data: UnsafeMutablePointer<AudioBufferList>?) -> OSStatus {
        guard let data else { return noErr }
        let buffers = UnsafeMutableAudioBufferListPointer(data)
        let count = Int(frames)
        let bytes = UInt32(count * MemoryLayout<Float>.size)
        let expected = roomAmbience ? 1 : 2
        guard count <= pendingFrames, buffers.count == expected, bus < (roomAmbience ? 2 : 1) else {
            for buffer in buffers {
                if let pointer = buffer.mData { memset(pointer, 0, Int(buffer.mDataByteSize)) }
            }
            return noErr
        }
        if roomAmbience {
            buffers[0].mData = UnsafeMutableRawPointer(bus == 0 ? inputLeft : inputRight)
            buffers[0].mDataByteSize = bytes
        } else {
            buffers[0].mData = UnsafeMutableRawPointer(inputLeft)
            buffers[1].mData = UnsafeMutableRawPointer(inputRight)
            buffers[0].mDataByteSize = bytes
            buffers[1].mDataByteSize = bytes
        }
        return noErr
    }

    // MARK: Setup

    private func configure(sampleRate: Double, settings: SpatialAudioSettings) -> Bool {
        var description = AudioComponentDescription(componentType: kAudioUnitType_Mixer,
                                                    componentSubType: kAudioUnitSubType_SpatialMixer,
                                                    componentManufacturer: kAudioUnitManufacturer_Apple,
                                                    componentFlags: 0, componentFlagsMask: 0)
        guard let component = AudioComponentFindNext(nil, &description) else { return false }
        var created: AudioUnit?
        guard AudioComponentInstanceNew(component, &created) == noErr, let created else { return false }
        unit = created

        func set<T: BitwiseCopyable>(_ property: AudioUnitPropertyID, _ scope: AudioUnitScope,
                                     _ element: AudioUnitElement = 0, _ value: T) -> Bool {
            withUnsafeBytes(of: value) {
                AudioUnitSetProperty(created, property, scope, element, $0.baseAddress, UInt32($0.count)) == noErr
            }
        }
        func parameter(_ id: AudioUnitParameterID, _ scope: AudioUnitScope,
                       _ element: AudioUnitElement = 0, _ value: Float) -> Bool {
            AudioUnitSetParameter(created, id, scope, element, value, 0) == noErr
        }
        func format(channels: UInt32) -> AudioStreamBasicDescription {
            AudioStreamBasicDescription(
                mSampleRate: sampleRate, mFormatID: kAudioFormatLinearPCM,
                mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked
                    | kAudioFormatFlagIsNonInterleaved | kAudioFormatFlagsNativeEndian,
                mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4,
                mChannelsPerFrame: channels, mBitsPerChannel: 32, mReserved: 0)
        }
        func layout(_ tag: AudioChannelLayoutTag) -> AudioChannelLayout {
            var layout = AudioChannelLayout()
            layout.mChannelLayoutTag = tag
            return layout
        }

        let room = settings.roomAmbience
        let inputs: UInt32 = room ? 2 : 1
        let inputChannels: UInt32 = room ? 1 : 2
        let refCon = Unmanaged.passUnretained(self).toOpaque()
        guard set(kAudioUnitProperty_ElementCount, kAudioUnitScope_Input, 0, inputs),
              set(kAudioUnitProperty_MaximumFramesPerSlice, kAudioUnitScope_Global, 0, UInt32(maximumFrames)),
              set(kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 0, format(channels: 2)),
              set(kAudioUnitProperty_AudioChannelLayout, kAudioUnitScope_Output, 0,
                  layout(kAudioChannelLayoutTag_Stereo)),
              set(kAudioUnitProperty_SpatialMixerOutputType, kAudioUnitScope_Global, 0,
                  settings.outputKind.audioUnitValue),
              set(kAudioUnitProperty_SpatialMixerEnableHeadTracking, kAudioUnitScope_Global, 0,
                  UInt32(settings.headTracking ? 1 : 0)),
              set(kAudioUnitProperty_SpatialMixerPersonalizedHRTFMode, kAudioUnitScope_Global, 0,
                  AUSpatialMixerPersonalizedHRTFMode.auto.rawValue),
              set(kAudioUnitProperty_UsesInternalReverb, kAudioUnitScope_Global, 0, UInt32(room ? 1 : 0)),
              !room || set(kAudioUnitProperty_ReverbRoomType, kAudioUnitScope_Global, 0,
                           AUReverbRoomType.reverbRoomType_MediumRoom.rawValue)
        else { return false }
        for bus in 0..<inputs {
            // A stereo bed keeps the image wide and centered on the listener;
            // a room speaker is a point the room can reflect.
            let mode = room ? AUSpatialMixerSourceMode.spatialMixerSourceMode_PointSource
                : AUSpatialMixerSourceMode.spatialMixerSourceMode_AmbienceBed
            guard set(kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, bus, format(channels: inputChannels)),
                  set(kAudioUnitProperty_AudioChannelLayout, kAudioUnitScope_Input, bus,
                      layout(room ? kAudioChannelLayoutTag_Mono : kAudioChannelLayoutTag_Stereo)),
                  set(kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, bus,
                      AURenderCallbackStruct(inputProc: spatialAudioInputCallback, inputProcRefCon: refCon)),
                  set(kAudioUnitProperty_SpatializationAlgorithm, kAudioUnitScope_Input, bus,
                      AUSpatializationAlgorithm.spatializationAlgorithm_UseOutputType.rawValue),
                  set(kAudioUnitProperty_SpatialMixerSourceMode, kAudioUnitScope_Input, bus, mode.rawValue)
            else { return false }
        }
        guard AudioUnitInitialize(created) == noErr,
              parameter(kSpatialMixerParam_GlobalReverbGain, kAudioUnitScope_Global, 0, room ? 0 : -40)
        else { return false }
        for bus in 0..<inputs {
            let azimuth: Float = room ? (bus == 0 ? -Self.speakerAzimuth : Self.speakerAzimuth) : 0
            guard parameter(kSpatialMixerParam_Azimuth, kAudioUnitScope_Input, bus, azimuth),
                  parameter(kSpatialMixerParam_Elevation, kAudioUnitScope_Input, bus, 0),
                  parameter(kSpatialMixerParam_PlaybackRate, kAudioUnitScope_Input, bus, 1),
                  parameter(kSpatialMixerParam_ReverbBlend, kAudioUnitScope_Input, bus,
                            room ? Self.roomReverbBlend : 0),
                  parameter(kSpatialMixerParam_OcclusionAttenuation, kAudioUnitScope_Input, bus, 0),
                  parameter(kSpatialMixerParam_ObstructionAttenuation, kAudioUnitScope_Input, bus, 0)
            else { return false }
            if room, !parameter(kSpatialMixerParam_Distance, kAudioUnitScope_Input, bus, Self.speakerDistance) {
                return false
            }
        }
        return true
    }
}

private extension MixerRoutingSupport.SpatialOutputKind {
    var audioUnitValue: UInt32 {
        switch self {
        case .headphones: return AUSpatialMixerOutputType.spatialMixerOutputType_Headphones.rawValue
        case .builtInSpeakers: return AUSpatialMixerOutputType.spatialMixerOutputType_BuiltInSpeakers.rawValue
        case .externalSpeakers: return AUSpatialMixerOutputType.spatialMixerOutputType_ExternalSpeakers.rawValue
        }
    }
}

private func spatialAudioInputCallback(inRefCon: UnsafeMutableRawPointer,
                                       ioActionFlags: UnsafeMutablePointer<AudioUnitRenderActionFlags>,
                                       inTimeStamp: UnsafePointer<AudioTimeStamp>,
                                       inBusNumber: UInt32,
                                       inNumberFrames: UInt32,
                                       ioData: UnsafeMutablePointer<AudioBufferList>?) -> OSStatus {
    Unmanaged<SpatialAudioRenderer>.fromOpaque(inRefCon).takeUnretainedValue()
        .provideInput(bus: inBusNumber, frames: inNumberFrames, into: ioData)
}
