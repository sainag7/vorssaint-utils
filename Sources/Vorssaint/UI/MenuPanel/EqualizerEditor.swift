// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Which of an app's two curves the editor shapes.
enum EqualizerScope: Hashable {
    case app, output
}

/// The equalizer's editor, shared by the island's mixer page (`dark`) and
/// the panel's popover: which curve, its preset and switch, the five bands
/// over the curve they draw, and the preamp.
///
/// With an app it edits that app's own curve or, switched over, the curve of
/// the output the app plays on; the one not being edited shows dashed, since
/// both play. Without an app it edits an output's curve alone.
struct EqualizerEditor: View {
    let app: MixerApp?
    let outputUID: String?
    var dark = false
    @State private var scope: EqualizerScope
    @State private var naming = false
    @State private var presetName = ""
    @FocusState private var nameFocused: Bool
    @ObservedObject private var mixer = AppVolumeMixer.shared
    @ObservedObject private var l10n = L10n.shared

    init(app: MixerApp?, outputUID: String?, scope: EqualizerScope = .app, dark: Bool = false) {
        self.app = app
        self.outputUID = outputUID
        self.dark = dark
        _scope = State(initialValue: scope)
    }

    private var strings: EqualizerStrings { .localized(l10n.language) }
    private var onAirPlay: Bool { outputUID.map(MixerRoutingSupport.isAirPlaySentinel) ?? false }
    private var editableOutputUID: String? { onAirPlay ? nil : outputUID }
    private var editing: EqualizerScope {
        guard app != nil else { return .output }
        return scope == .output && editableOutputUID != nil ? .output : .app
    }
    private var outputName: String {
        mixer.outputDevices.first(where: { $0.uid == outputUID })?.name ?? l10n.s.mixerOutputUnavailable
    }

    private var curve: EqualizerCurve {
        _ = mixer.equalizerRevision
        switch editing {
        case .app: return app.map(mixer.equalizerCurve(for:)) ?? .flat
        case .output: return editableOutputUID.map(mixer.outputEqualizerCurve(forDeviceUID:)) ?? .flat
        }
    }

    /// The curve that plays alongside the one being edited.
    private var otherCurve: EqualizerCurve? {
        _ = mixer.equalizerRevision
        guard let app else { return nil }
        let other = editing == .app
            ? editableOutputUID.map(mixer.outputEqualizerCurve(forDeviceUID:))
            : mixer.equalizerCurve(for: app)
        return other?.isActive == true ? other : nil
    }

    private func set(_ curve: EqualizerCurve) {
        switch editing {
        case .app: if let app { mixer.setEqualizerCurve(curve, for: app) }
        case .output: if let uid = editableOutputUID { mixer.setOutputEqualizerCurve(curve, forDeviceUID: uid) }
        }
    }

    private var primary: Color { dark ? .white : .primary }
    private var secondary: Color { dark ? .white.opacity(0.5) : .secondary }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if naming { nameRow } else { header }
            HStack(alignment: .top, spacing: 8) {
                scale
                VStack(spacing: 4) {
                    graph.frame(minHeight: 48, maxHeight: .infinity)
                    labels
                }
                preampColumn
            }
            .frame(maxHeight: .infinity)
            .opacity(curve.enabled ? 1 : 0.45)
            if onAirPlay {
                Label(strings.airPlayNote, systemImage: "airplayaudio")
                    .font(.system(size: 9.5))
                    .foregroundStyle(secondary)
            } else if otherCurve != nil {
                Text(strings.otherCurveHint)
                    .font(.system(size: 9.5))
                    .foregroundStyle(secondary)
                    .lineLimit(1)
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            if let app, editableOutputUID != nil {
                Picker(strings.title, selection: $scope) {
                    Text(app.name).tag(EqualizerScope.app)
                    Text(outputName).tag(EqualizerScope.output)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()
            } else {
                Text(app?.name ?? outputName)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(primary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            presetMenu
            Toggle(strings.title, isOn: Binding(get: { curve.enabled }, set: { enabled in
                var updated = curve
                updated.enabled = enabled
                set(updated)
            }))
            .toggleStyle(.switch)
            .controlSize(.mini)
            .labelsHidden()
            .help(strings.title)
        }
        .frame(height: 22)
    }

    private var presetTitle: String {
        guard let id = curve.presetID else { return curve.isFlat ? strings.preset(.flat) : strings.custom }
        if let preset = EqualizerPreset.allCases.first(where: { $0.selectionID == id }) {
            return strings.preset(preset)
        }
        return mixer.equalizerUserPresets.first(where: { $0.selectionID == id })?.name ?? strings.custom
    }

    private var presetMenu: some View {
        Menu {
            ForEach(EqualizerPreset.allCases) { preset in
                Button(strings.preset(preset)) {
                    set(EqualizerSupport.applying(preset.gains, presetID: preset.selectionID, to: curve))
                }
            }
            let saved = mixer.equalizerUserPresets
            if !saved.isEmpty {
                Divider()
                Section(strings.yourPresets) {
                    ForEach(saved) { preset in
                        Button(preset.name) {
                            set(EqualizerSupport.applying(preset.gains, presetID: preset.selectionID, to: curve))
                        }
                    }
                }
            }
            Divider()
            Button(strings.savePreset) {
                presetName = ""
                naming = true
            }
            if let id = curve.presetID, let preset = saved.first(where: { $0.selectionID == id }) {
                Button(strings.deletePreset, role: .destructive) { mixer.deleteEqualizerPreset(id: preset.id) }
            }
            Button(strings.resetFlat) {
                set(EqualizerCurve(enabled: curve.enabled, presetID: EqualizerPreset.flat.selectionID))
            }
        } label: {
            Text(presetTitle)
                .font(.system(size: 11))
                .lineLimit(1)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .foregroundStyle(primary)
        .padding(.horizontal, 6)
        .frame(height: 22)
        .background(dark ? Color.white.opacity(0.1) : Color.secondary.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .help(strings.title)
    }

    private var nameRow: some View {
        HStack(spacing: 6) {
            TextField(strings.presetName, text: $presetName)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .focused($nameFocused)
                .onSubmit(savePreset)
                .onExitCommand { naming = false }
            Button(strings.cancel) { naming = false }
                .controlSize(.small)
            Button(strings.save, action: savePreset)
                .controlSize(.small)
                .keyboardShortcut(.defaultAction)
                .disabled(EqualizerSupport.presetName(presetName) == nil)
        }
        .frame(height: 22)
        .onAppear { nameFocused = true }
    }

    private func savePreset() {
        guard let preset = mixer.saveEqualizerPreset(named: presetName, gains: curve.gains) else { return }
        var updated = curve
        updated.presetID = preset.selectionID
        set(updated)
        naming = false
    }

    // MARK: Bands

    private var scale: some View {
        VStack(spacing: 4) {
            GeometryReader { proxy in
                ForEach([12.0, 0, -12], id: \.self) { decibels in
                    Text(decibels > 0 ? "+12" : decibels < 0 ? "−12" : "0")
                        .frame(width: proxy.size.width, alignment: .trailing)
                        .position(x: proxy.size.width / 2,
                                  y: EqualizerGraphLayout.y(for: decibels, height: proxy.size.height))
                }
            }
            .frame(minHeight: 48, maxHeight: .infinity)
            Color.clear.frame(height: EqualizerGraphLayout.labelsHeight)
        }
        .font(.system(size: 9).monospacedDigit())
        .foregroundStyle(secondary)
        .frame(width: 24)
        .accessibilityHidden(true)
    }

    private var graph: some View {
        ZStack {
            EqualizerCurveShape(gains: curve.gains, filled: true)
                .fill(primary.opacity(dark ? 0.08 : 0.07))
            if let otherCurve {
                EqualizerCurveShape(gains: otherCurve.gains)
                    .stroke(primary.opacity(0.35), style: StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
            }
            EqualizerCurveShape(gains: curve.gains)
                .stroke(dark ? Color.white : Color.accentColor, lineWidth: 1.8)
            HStack(spacing: 0) {
                ForEach(EqualizerBand.allCases) { band in
                    EqualizerBandSlider(value: curve.gains[band.rawValue],
                                        range: EqualizerCurve.gainRange,
                                        label: strings.band(band),
                                        dark: dark) { value in
                        set(curve.with(gain: value, for: band))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .background {
            GeometryReader { proxy in
                Path { path in
                    let mid = proxy.size.height / 2
                    path.move(to: CGPoint(x: 0, y: mid))
                    path.addLine(to: CGPoint(x: proxy.size.width, y: mid))
                }
                .stroke(primary.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
            }
        }
    }

    private var labels: some View {
        HStack(spacing: 0) {
            ForEach(EqualizerBand.allCases) { band in
                let gain = curve.gains[band.rawValue]
                VStack(spacing: 0) {
                    Text(strings.band(band))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(primary)
                    Text(gain == 0 ? band.frequencyLabel : EqualizerEditor.decibels(gain))
                        .font(.system(size: 9).monospacedDigit())
                        .foregroundStyle(gain == 0 ? secondary : primary.opacity(0.8))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: EqualizerGraphLayout.labelsHeight)
    }

    private var preampColumn: some View {
        VStack(spacing: 4) {
            EqualizerBandSlider(value: curve.effectivePreamp, range: EqualizerCurve.preampRange,
                                label: strings.preamp, dark: dark) { value in
                var updated = curve
                updated.preamp = min(max(value, EqualizerCurve.preampRange.lowerBound), 0)
                set(updated)
            }
            .frame(maxHeight: .infinity)
            VStack(spacing: 0) {
                Text(strings.preamp)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(primary)
                // Clicked, a preamp of the user's own goes back to following
                // the curve.
                Button {
                    var updated = curve
                    updated.preamp = nil
                    set(updated)
                } label: {
                    Text(curve.preamp == nil ? strings.auto : EqualizerEditor.decibels(curve.effectivePreamp))
                        .font(.system(size: 9).monospacedDigit())
                        .foregroundStyle(secondary)
                }
                .buttonStyle(.plain)
                .disabled(curve.preamp == nil)
                .help(strings.auto)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(height: EqualizerGraphLayout.labelsHeight)
        }
        .frame(width: 52)
    }

    static func decibels(_ value: Double) -> String {
        let rounded = (value * 2).rounded() / 2
        let magnitude = abs(rounded)
        let number = magnitude == magnitude.rounded() ? String(Int(magnitude)) : String(format: "%.1f", locale: MetricFormat.locale, magnitude)
        return rounded > 0 ? "+\(number) dB" : rounded < 0 ? "−\(number) dB" : "0 dB"
    }
}

enum EqualizerGraphLayout {
    /// Room above +12 and below −12 for the thumbs.
    static let inset: CGFloat = 8
    static let labelsHeight: CGFloat = 26
    /// Where each band's column sits on the frequency axis: the shelves at a
    /// point they have nearly reached their full lift, so a thumb sits on
    /// the curve it draws.
    static let anchors: [Double] = [40, 300, 1000, 3000, 16_000]

    /// 0...1 across the graph for a frequency, the bands' columns evenly
    /// spaced and log-frequency in between.
    static func position(of frequency: Double) -> Double {
        let count = Double(anchors.count)
        if frequency <= anchors[0] {
            return max(0, 0.5 / count * (1 + log(frequency / anchors[0]) / log(anchors[0] / 20)))
        }
        if frequency >= anchors[anchors.count - 1] {
            let last = anchors[anchors.count - 1]
            return min(1, (count - 0.5) / count + 0.5 / count * log(frequency / last) / log(20_000 / last))
        }
        let index = anchors.lastIndex(where: { $0 <= frequency }) ?? 0
        let fraction = log(frequency / anchors[index]) / log(anchors[index + 1] / anchors[index])
        return (Double(index) + 0.5 + fraction) / count
    }

    static func y(for decibels: Double, height: CGFloat, range: ClosedRange<Double> = EqualizerCurve.gainRange) -> CGFloat {
        let clamped = min(max(decibels, range.lowerBound), range.upperBound)
        let fraction = (clamped - range.lowerBound) / (range.upperBound - range.lowerBound)
        return inset + (height - inset * 2) * CGFloat(1 - fraction)
    }
}

/// The sound the bands make across the audible range.
struct EqualizerCurveShape: Shape {
    let gains: [Double]
    var filled = false

    func path(in rect: CGRect) -> Path {
        let frequencies = EqualizerSupport.frequencies(count: 72)
        let points = frequencies.map { frequency in
            CGPoint(x: rect.minX + rect.width * EqualizerGraphLayout.position(of: frequency),
                    y: rect.minY + EqualizerGraphLayout.y(for: EqualizerSupport.response(gains: gains, at: frequency),
                                                          height: rect.height))
        }
        var path = Path()
        guard let first = points.first, let last = points.last else { return path }
        let zero = rect.minY + EqualizerGraphLayout.y(for: 0, height: rect.height)
        if filled {
            path.move(to: CGPoint(x: first.x, y: zero))
            path.addLine(to: first)
        } else {
            path.move(to: first)
        }
        for point in points.dropFirst() { path.addLine(to: point) }
        if filled {
            path.addLine(to: CGPoint(x: last.x, y: zero))
            path.closeSubpath()
        }
        return path
    }
}

/// One band's vertical fader: drag anywhere in its column, half a decibel at
/// a time; arrow keys and VoiceOver step it a decibel.
struct EqualizerBandSlider: View {
    let value: Double
    let range: ClosedRange<Double>
    let label: String
    var dark = false
    let onChange: (Double) -> Void
    @State private var dragging = false

    private var tint: Color { dark ? .white : .accentColor }

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            let thumb = EqualizerGraphLayout.y(for: value, height: height, range: range)
            let zero = EqualizerGraphLayout.y(for: min(max(0, range.lowerBound), range.upperBound),
                                              height: height, range: range)
            ZStack(alignment: .top) {
                Capsule()
                    .fill(dark ? Color.white.opacity(0.14) : Color.secondary.opacity(0.22))
                    .frame(width: 4)
                    .padding(.vertical, EqualizerGraphLayout.inset)
                Capsule()
                    .fill(tint.opacity(0.75))
                    .frame(width: 4, height: abs(zero - thumb))
                    .offset(y: min(zero, thumb))
                Circle()
                    .fill(dark ? Color.white : Color(nsColor: .controlColor))
                    .overlay(Circle().stroke(dark ? Color.clear : Color.secondary.opacity(0.4), lineWidth: 0.5))
                    .shadow(color: .black.opacity(dark ? 0 : 0.2), radius: 1, y: 0.5)
                    .frame(width: dragging ? 15 : 13, height: dragging ? 15 : 13)
                    .offset(y: thumb - (dragging ? 7.5 : 6.5))
            }
            .frame(width: proxy.size.width, height: height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    dragging = true
                    onChange(Self.value(at: drag.location.y, height: height, range: range))
                }
                .onEnded { _ in dragging = false })
        }
        .help("\(label): \(EqualizerEditor.decibels(value))")
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(EqualizerEditor.decibels(value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(min(value + 1, range.upperBound))
            case .decrement: onChange(max(value - 1, range.lowerBound))
            @unknown default: break
            }
        }
    }

    static func value(at y: CGFloat, height: CGFloat, range: ClosedRange<Double>) -> Double {
        let usable = max(1, height - EqualizerGraphLayout.inset * 2)
        let fraction = 1 - Double((y - EqualizerGraphLayout.inset) / usable)
        let raw = range.lowerBound + (range.upperBound - range.lowerBound) * min(max(fraction, 0), 1)
        return (raw * 2).rounded() / 2
    }
}
