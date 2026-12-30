import Foundation

/// One word as TinyASR returns it.
public struct Word: Decodable, Equatable, Sendable {
    public var text: String
    public var join: Bool?
    public init(_ text: String, join: Bool? = nil) { self.text = text; self.join = join }
}

public enum Transcript {
    /// Writes words out as text: no space before a `join` word or around line breaks.
    public static func text(_ words: [Word]) -> String {
        var out = ""
        for w in words {
            let glued = w.join == true || out.isEmpty || out.hasSuffix("\n") || w.text.hasPrefix("\n")
            out += glued ? w.text : " " + w.text
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Drops "um", "uh" and friends, then repairs the punctuation and capital they leave behind.
    public static func removingFillers(_ s: String) -> String {
        let filler = #"(?i)(?<![\p{L}\p{N}'’-])(?:u+m+|u+h+|uhm+|erm+)(?![\p{L}\p{N}'’-])"#
        guard s.range(of: filler, options: .regularExpression) != nil else { return s }
        var t = s
        // A filler that is a whole sentence goes with its full stop.
        t = t.replacingOccurrences(of: #"(^|[.!?…]\s+|\n)"# + filler + #"[,.!?…]+\s*"#, with: "$1", options: .regularExpression)
        t = t.replacingOccurrences(of: #",?\s*"# + filler + #"(?=[.!?…])"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: filler + #",?[^\S\n]*"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"[^\S\n]{2,}"#, with: " ", options: .regularExpression)
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        // Capitalise sentence starts only where the original began with a capital.
        guard s.first?.isUppercase == true else { return t }
        var out = "", start = true, ended = false
        for c in t {
            if c == "\n" || (c.isWhitespace && ended) { start = true }
            if start, c.isLetter || c.isNumber { out += c.uppercased(); start = false } else { out.append(c) }
            ended = ".!?".contains(c)
        }
        return out
    }

    /// Words a correction introduced, in order, without surrounding punctuation.
    public static func newWords(from old: String, to new: String) -> [String] {
        func tokens(_ s: String) -> [String] {
            s.split(whereSeparator: \.isWhitespace)
                .map { $0.trimmingCharacters(in: .punctuationCharacters) }.filter { $0.contains(where: \.isLetter) }
        }
        var seen = Set(tokens(old))
        let known = Set(seen.map { $0.lowercased() })
        // A change of case alone matters inside a word ("github" to "GitHub"), not at its start.
        return tokens(new).filter { w in
            let onlyCapital = known.contains(w.lowercased()) && !w.dropFirst().contains(where: \.isUppercase)
            return !onlyCapital && seen.insert(w).inserted
        }
    }

    /// Scripts that put no space between sentences need none after a dictation either.
    public static func needsTrailingSpace(_ code: String) -> Bool {
        !["zh", "yue", "ja", "th", "lo", "km", "my"].contains(String(code.prefix { $0 != "-" && $0 != "_" }))
    }

    public static func wordCount(_ s: String) -> Int {
        var n = 0
        s.enumerateSubstrings(in: s.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in n += 1 }
        return n
    }
}
