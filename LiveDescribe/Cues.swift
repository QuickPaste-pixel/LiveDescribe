import AVFoundation

enum Cue: CaseIterable {
    /// The phone turned to a new view.
    case turned
    /// The microphone is on, or off again.
    case listening, heard

    /// Notes in hertz, played one after the other.
    var notes: [Double] {
        switch self {
        case .turned: return [520, 780]
        case .listening: return [880]
        case .heard: return [660, 440]
        }
    }
}

protocol CuePlayer: AnyObject {
    @MainActor func play(_ cue: Cue)
}

/// Short sounds, made here so that the app needs no sound files.
@MainActor
final class Cues: CuePlayer {
    private var players: [Cue: AVAudioPlayer] = [:]

    func play(_ cue: Cue) {
        if players[cue] == nil {
            players[cue] = try? AVAudioPlayer(data: Self.wav(cue.notes))
            players[cue]?.volume = 0.6
        }
        players[cue]?.currentTime = 0
        players[cue]?.play()
    }

    /// A small WAV file with one 0.08 second tone per note.
    nonisolated static func wav(_ notes: [Double]) -> Data {
        let rate = 22_050
        let length = rate * 8 / 100
        var samples: [Int16] = []
        for note in notes {
            for i in 0..<length {
                // Fading in and out avoids clicks.
                let fade = min(1, Double(min(i, length - i)) / 200)
                samples.append(Int16(sin(2 * .pi * note * Double(i) / Double(rate)) * fade * 20_000))
            }
        }
        var data = Data()
        func add<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        let bytes = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); add(36 + bytes); data.append(contentsOf: Array("WAVEfmt ".utf8))
        add(UInt32(16)); add(UInt16(1)); add(UInt16(1)); add(UInt32(rate)); add(UInt32(rate * 2)); add(UInt16(2)); add(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); add(bytes)
        samples.forEach { add($0) }
        return data
    }
}
