import AVFoundation
import ParrotCore

/// Records the default microphone as 16 kHz mono, handing out audio and loudness as it arrives.
final class Recorder: @unchecked Sendable {
    private let queue = DispatchQueue(label: "parrot.recorder", qos: .userInteractive)
    private var engine: AVAudioEngine?
    private var samples: [Float] = []

    func start(onAudio: @escaping ([Float]) -> Void, onLevels: @escaping ([Float]) -> Void,
               onFailure: @escaping (String) -> Void) {
        queue.async { [self] in
            stopEngine()
            samples = []
            let engine = AVAudioEngine()
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard let resampler = Resampler(from: format) else { return onFailure("No microphone found") }
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buf, _ in
                let chunk = resampler.convert(buf)
                guard let self, !chunk.isEmpty else { return }
                self.queue.async {
                    guard self.engine === engine else { return }
                    self.samples += chunk
                    onAudio(chunk)
                    onLevels(stride(from: 0, to: chunk.count, by: 640).map { Wave.level(chunk[$0..<min($0 + 640, chunk.count)]) })
                }
            }
            engine.prepare()
            do { try engine.start(); self.engine = engine }
            catch { input.removeTap(onBus: 0); onFailure("The microphone would not start") }
        }
    }

    /// Stops after a short tail, so the last word is not clipped.
    func stop(tail: TimeInterval = 0.15, done: @escaping ([Float]) -> Void) {
        queue.asyncAfter(deadline: .now() + tail) { [self] in
            stopEngine()
            let s = samples
            samples = []
            done(s)
        }
    }

    private func stopEngine() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }
}
