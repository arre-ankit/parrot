import CTinyASR
import Foundation

public struct EngineError: LocalizedError {
    public let errorDescription: String?
    init(_ s: String) { errorDescription = s }
}

/// TinyASR on one serial queue. Everything runs on this Mac; nothing here touches the network.
public final class SpeechEngine: @unchecked Sendable {
    public struct Result: Sendable { public let text: String; public let code: String }
    /// A language to listen for and the uncompressed model file that knows it.
    public struct Choice: Equatable, Sendable {
        public let code: String, model: URL
        public init(code: String, model: URL) { self.code = code; self.model = model }
    }

    private let queue = DispatchQueue(label: "parrot.engine", qos: .userInteractive)
    private let support: URL
    private let threads: UInt32
    private var loaded: [(path: String, models: OpaquePointer)] = []   // most recent last
    private var lid: OpaquePointer?

    // Live preview
    private var session: OpaquePointer?
    private var liveChoices: [Choice] = [], liveCode = "", dictionary = ""
    private var heard: [Float] = [], languageSettled = false
    private var committed: [Word] = [], onPartial: ((String) -> Void)?

    /// `support` holds silero_vad.onnx, tinypar.tpar and tinylid.bin.
    public init(support: URL) {
        self.support = support
        var n: Int32 = 0, size = MemoryLayout<Int32>.size
        sysctlbyname("hw.perflevel0.physicalcpu", &n, &size, nil, 0)
        threads = UInt32(max(1, min(4, n)))
    }

    /// Loads a model ahead of the first word, so the first dictation is as quick as the rest.
    public func warmUp(_ choices: [Choice]) {
        queue.async { [self] in
            if let first = choices.first { _ = try? models(first.model) }
            if choices.count > 1 { _ = detector() }
        }
    }

    // MARK: Live preview

    public func beginLive(_ choices: [Choice], dictionary: String, onPartial: @escaping (String) -> Void) {
        queue.async { [self] in
            endSession()
            liveChoices = choices; self.dictionary = dictionary; self.onPartial = onPartial
            heard = []; languageSettled = choices.count < 2
            if let first = choices.first { startSession(first) }
        }
    }

    public func feed(_ samples: [Float]) {
        queue.async { [self] in
            guard session != nil else { return }
            if !languageSettled {
                heard += samples
                // Two seconds is enough to tell languages apart; replay it if the first guess was wrong.
                if heard.count >= 32_000 {
                    languageSettled = true
                    let pick = detect(heard, liveChoices)
                    if pick.code != liveCode {
                        endSession(); startSession(pick)
                        push(heard); heard = []
                        return
                    }
                    heard = []
                }
            }
            push(samples)
        }
    }

    public func cancelLive() { queue.async { [self] in endSession(); onPartial = nil } }

    private func startSession(_ c: Choice) {
        guard let m = try? models(c.model) else { return }
        committed = []; liveCode = c.code
        session = tinyasr_session_new(m, c.code, nil, 1, 0, nil, 0)
        if !dictionary.isEmpty { tinyasr_session_set_context(session, dictionary, nil, nil, 0) }
    }

    private func endSession() { tinyasr_session_free(session); session = nil }

    private struct Event: Decodable { let type: String; let words, open, tail: [Word]? }

    private func push(_ samples: [Float]) {
        guard let session, let json = tinyasr_session_push(session, samples, samples.count),
              let events = try? JSONDecoder().decode([Event].self, from: Data(String(cString: json).utf8)), !events.isEmpty
        else { return }
        var open: [Word]?
        for e in events {
            switch e.type {
            case "commit": committed += e.words ?? []; open = open ?? []
            case "partial": open = (e.open ?? []) + (e.tail ?? [])
            default: break
            }
        }
        if let open { onPartial?(Transcript.text(committed + open)) }
    }

    // MARK: Final pass

    /// The accurate pass over the whole recording. Text is empty when nobody spoke.
    public func transcribe(_ samples: [Float], _ choices: [Choice], dictionary: String,
                           completion: @escaping (Swift.Result<Result, Error>) -> Void) {
        queue.async { [self] in
            endSession(); onPartial = nil
            completion(Swift.Result { try run(samples, choices, dictionary) })
        }
    }

    private func run(_ samples: [Float], _ choices: [Choice], _ dictionary: String) throws -> Result {
        guard !choices.isEmpty else { throw EngineError("Pick a language in Settings first") }
        let pick = choices.count > 1 ? detect(samples, choices) : choices[0]
        let m = try models(pick.model)
        var err = [CChar](repeating: 0, count: 512)
        guard let f = tinyasr_file_new(m, pick.code, 0, &err, err.count) else { throw EngineError(String(cString: err)) }
        defer { tinyasr_file_free(f) }
        if !dictionary.isEmpty { tinyasr_file_set_context(f, dictionary, nil, nil, 0) }

        var words: [Word] = []
        func drain() throws {
            while let json = tinyasr_file_next(f) {
                words += try JSONDecoder().decode([Word].self, from: Data(String(cString: json).utf8))
            }
        }
        samples.withUnsafeBufferPointer { p in
            var i = 0
            while i < p.count {
                let n = min(160_000, p.count - i)
                tinyasr_file_push(f, p.baseAddress! + i, n)
                try? drain()
                i += n
            }
        }
        tinyasr_file_finish(f)
        try drain()
        return Result(text: Transcript.text(words), code: pick.code)
    }

    // MARK: Models

    private func detect(_ samples: [Float], _ choices: [Choice]) -> Choice {
        guard let lid = detector() else { return choices[0] }
        var out = [CChar](repeating: 0, count: 64)
        var p: Float = 0
        let list = choices.map(\.code).joined(separator: ",")
        guard tinylid_detect(lid, samples, samples.count, list, &out, out.count, &p) == 1, p > 0.55 else { return choices[0] }
        let code = String(cString: out)
        return choices.first { $0.code.caseInsensitiveCompare(code) == .orderedSame } ?? choices[0]
    }

    private func detector() -> OpaquePointer? {
        if lid == nil, let d = try? Data(contentsOf: support.appending(path: "tinylid.bin")),
           let v = try? Data(contentsOf: support.appending(path: "silero_vad.onnx")) {
            lid = d.withUnsafeBytes { tinylid_load($0.bindMemory(to: UInt8.self).baseAddress, d.count) }
            _ = v.withUnsafeBytes { tinylid_set_vad(lid, $0.bindMemory(to: UInt8.self).baseAddress, v.count) }
            tinylid_set_threads(lid, threads)
        }
        return lid
    }

    /// Keeps the two most recent models; each takes about 120 MB of memory.
    private func models(_ url: URL) throws -> OpaquePointer {
        if let i = loaded.firstIndex(where: { $0.path == url.path }) {
            loaded.append(loaded.remove(at: i))
            return loaded.last!.models
        }
        var err = [CChar](repeating: 0, count: 512)
        guard let m = tinyasr_load_file(url.path, support.appending(path: "silero_vad.onnx").path, &err, err.count)
        else { throw EngineError(String(cString: err)) }
        tinyasr_set_threads(m, threads)
        tinyasr_set_para_file(m, support.appending(path: "tinypar.tpar").path, nil, 0)
        if loaded.count >= 2 { tinyasr_free(loaded.removeFirst().models) }
        loaded.append((url.path, m))
        return m
    }
}

public func gunzip(_ from: URL, to: URL) throws {
    guard parrot_gunzip(from.path, to.path) == 0 else { throw EngineError("The download could not be unpacked") }
}
