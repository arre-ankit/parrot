import AVFoundation

public enum Wave {
    public static let rate = 16_000.0

    /// Any audio file as 16 kHz mono samples.
    public static func read(_ url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        guard let conv = Resampler(from: file.processingFormat),
              let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
        else { throw CocoaError(.fileReadCorruptFile) }
        try file.read(into: buf)
        return conv.convert(buf) + conv.flush()
    }

    /// Saves samples as a 16-bit WAV file.
    public static func write(_ samples: [Float], to url: URL) throws {
        let bytes = UInt32(samples.count * 2)
        var d = Data(capacity: 44 + Int(bytes))
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: "RIFF".utf8); u32(36 + bytes); d.append(contentsOf: "WAVEfmt ".utf8)
        u32(16); u16(1); u16(1); u32(16_000); u32(32_000); u16(2); u16(16)
        d.append(contentsOf: "data".utf8); u32(bytes)
        let pcm = samples.map { Int16(max(-1, min(1, $0)) * 32_767).littleEndian }
        pcm.withUnsafeBytes { d.append(contentsOf: $0) }
        try d.write(to: url, options: .atomic)
    }

    /// Loudness from 0 (room noise) to 1 (close, clear speech).
    public static func level(_ s: ArraySlice<Float>) -> Float {
        guard !s.isEmpty else { return 0 }
        let rms = (s.reduce(0) { $0 + $1 * $1 } / Float(s.count)).squareRoot()
        return max(0, min(1, (20 * log10(max(rms, 1e-7)) + 52) / 40))
    }

    /// The shape of a recording in `count` bars, for its bubble.
    public static func bars(_ s: [Float], count: Int) -> [Float] {
        guard s.count >= count else { return Array(repeating: 0, count: count) }
        let raw = (0..<count).map { level(s[($0 * s.count / count)..<(($0 + 1) * s.count / count)]) }
        // Stretch the range so a steady voice still has a readable shape.
        let top = max(raw.max() ?? 0, 0.2)
        return raw.map { pow($0 / top, 2.4) }
    }
}

/// Streams audio of any format to 16 kHz mono.
public final class Resampler {
    private let converter: AVAudioConverter
    private let out = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Wave.rate, channels: 1, interleaved: false)!

    public init?(from format: AVAudioFormat) {
        guard format.sampleRate > 0, format.channelCount > 0,
              let c = AVAudioConverter(from: format, to: out) else { return nil }
        converter = c
    }

    public func convert(_ buf: AVAudioPCMBuffer) -> [Float] { run(buf, end: false) }
    public func flush() -> [Float] { run(nil, end: true) }

    private func run(_ input: AVAudioPCMBuffer?, end: Bool) -> [Float] {
        let ratio = Wave.rate / converter.inputFormat.sampleRate
        let cap = AVAudioFrameCount(Double(input?.frameLength ?? 0) * ratio) + 1024
        guard let o = AVAudioPCMBuffer(pcmFormat: out, frameCapacity: cap) else { return [] }
        var given = false
        converter.convert(to: o, error: nil) { _, status in
            if let input, !given { given = true; status.pointee = .haveData; return input }
            status.pointee = end ? .endOfStream : .noDataNow
            return nil
        }
        return Array(UnsafeBufferPointer(start: o.floatChannelData![0], count: Int(o.frameLength)))
    }
}
