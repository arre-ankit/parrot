import AVFoundation
import ParrotCore

/// Records the microphone as 16 kHz mono, handing out audio and loudness as it arrives.
final class Recorder: @unchecked Sendable {
    private let queue = DispatchQueue(label: "parrot.recorder", qos: .userInteractive)
    private var mic: Microphone?
    private var samples: [Float] = []

    func start(onAudio: @escaping ([Float]) -> Void, onLevels: @escaping ([Float]) -> Void,
               onFailure: @escaping (String) -> Void) {
        queue.async { [self] in
            stopMic()
            samples = []
            let found = Microphone.candidates()
            for m in found {
                guard let format = AVAudioFormat(standardFormatWithSampleRate: m.rate, channels: 1),
                      let resampler = Resampler(from: format) else { continue }
                mic = m
                let started = m.start { [weak self, weak m] raw in
                    self?.queue.async {
                        guard let self, let m, self.mic === m, let buf = Self.buffer(raw, format) else { return }
                        let chunk = resampler.convert(buf)
                        guard !chunk.isEmpty else { return }
                        self.samples += chunk
                        onAudio(chunk)
                        onLevels(stride(from: 0, to: chunk.count, by: 640).map { Wave.level(chunk[$0..<min($0 + 640, chunk.count)]) })
                    }
                }
                if started { return }
                mic = nil
            }
            onFailure(found.isEmpty ? "No microphone found" : "The microphone would not start")
        }
    }

    private static func buffer(_ raw: [Float], _ format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard !raw.isEmpty, let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(raw.count)) else { return nil }
        b.frameLength = b.frameCapacity
        b.floatChannelData![0].update(from: raw, count: raw.count)
        return b
    }

    /// Stops after a short tail, so the last word is not clipped.
    func stop(tail: TimeInterval = 0.15, done: @escaping ([Float]) -> Void) {
        queue.asyncAfter(deadline: .now() + tail) { [self] in
            stopMic()
            let s = samples
            samples = []
            done(s)
        }
    }

    private func stopMic() {
        mic?.stop()
        mic = nil
    }
}
