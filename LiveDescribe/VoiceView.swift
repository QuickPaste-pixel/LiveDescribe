import AVFoundation
import SwiftUI

struct VoiceChoice: Identifiable, Equatable {
    let id: String
    let name: String

    /// The English voices on this iPhone, best quality first, without the joke voices.
    static func installed() -> [VoiceChoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .sorted { ($1.quality.rawValue, $0.name, $0.language) < ($0.quality.rawValue, $1.name, $1.language) }
            .map { VoiceChoice(id: $0.identifier, name: name($0)) }
    }

    private static func name(_ voice: AVSpeechSynthesisVoice) -> String {
        let region = Locale(identifier: "en_US").localizedString(forRegionCode: String(voice.language.suffix(2)))
        var parts = [voice.name, region ?? voice.language]
        // Some names already end with the quality.
        let quality = voice.quality == .premium ? "Premium" : voice.quality == .enhanced ? "Enhanced" : nil
        if let quality, !voice.name.contains(quality) { parts.append(quality) }
        return parts.joined(separator: ", ")
    }
}

struct VoiceView: View {
    @ObservedObject var settings: AppSettings
    let services: Services
    @State private var voices: [VoiceChoice] = []

    private var percent: String { "\(Int((settings.speechRate * 100).rounded())) percent" }

    var body: some View {
        Form {
            Section {
                Text("Speed: \(percent)").accessibilityHidden(true)
                Slider(value: $settings.speechRate, in: AppSettings.speechRates, step: 0.05)
                    .accessibilityLabel("Speed")
                    .accessibilityValue(percent)
                    .accessibilityAdjustableAction { direction in
                        let step = direction == .increment ? 0.05 : -0.05
                        let range = AppSettings.speechRates
                        settings.speechRate = min(max(settings.speechRate + step, range.lowerBound), range.upperBound)
                    }
                Button("Play a sample") { Task { await services.playSample() } }
                    .foregroundStyle(Color.primary)
            }
            Section {
                Picker("Voice", selection: $settings.voice) {
                    Text("Standard").tag("")
                    ForEach(voices) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("Voice").font(.headline).foregroundStyle(Color.primary).textCase(nil)
            }
        }
        .navigationTitle("Voice and speed")
        .task {
            await load()
            // Voices can be downloaded or deleted in the iPhone's own settings meanwhile.
            for await _ in NotificationCenter.default.notifications(named: AVSpeechSynthesizer.availableVoicesDidChangeNotification) {
                await load()
            }
        }
    }

    private func load() async {
        // Listing the voices can take a moment, so keep the screen responsive.
        voices = await Task.detached { VoiceChoice.installed() }.value
    }
}
