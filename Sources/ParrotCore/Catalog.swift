import Foundation

public struct Pack: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let size: Int
    public let sha256: String
    public let langs: [String]
}

/// A language in the form you pick it, tied to the pack that recognises it.
public struct Language: Identifiable, Hashable, Sendable {
    public let code: String
    public let pack: Pack
    public var id: String { code }
    public var name: String { Catalog.name(code) }
}

public struct Catalog: Codable, Sendable {
    public let repo: String
    public let revision: String
    public let packs: [Pack]

    public static let bundledPack = "en-es-it-pt"

    public init(contentsOf url: URL) throws {
        self = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: url))
    }

    public func url(for pack: Pack) -> URL {
        URL(string: "https://huggingface.co/\(repo)/resolve/\(revision)/models/\(pack.id).tzf.gz")!
    }

    /// Every language once. Some appear in several packs: the bundled one wins, then the most specialised.
    public var languages: [Language] {
        var best: [String: Pack] = [:]
        for pack in packs {
            for code in pack.langs {
                guard let have = best[code] else { best[code] = pack; continue }
                if have.id == Self.bundledPack { continue }
                if pack.id == Self.bundledPack || pack.langs.count < have.langs.count { best[code] = pack }
            }
        }
        return best.map { Language(code: $0.key, pack: $0.value) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public static func name(_ code: String) -> String {
        if let special = specialNames[code] { return special }
        let base = String(code.prefix { $0 != "-" && $0 != "_" })
        let name = Locale(identifier: "en").localizedString(forLanguageCode: base) ?? base
        guard base != code else { return name }
        return "\(name) (\(code.dropFirst(base.count + 1)))"
    }

    private static let specialNames = [
        "ar-EG": "Arabic (Egypt)", "ar-IQ": "Arabic (Iraq)", "ar-MA": "Arabic (Morocco)", "ar-DZ": "Arabic (Algeria)",
        "ar-TN": "Arabic (Tunisia)", "ar-LY": "Arabic (Libya)", "ar-SD": "Arabic (Sudan)",
        "hi-Deva": "Hindi (Devanagari)", "mr-Deva": "Marathi (Devanagari)",
        "ja-Hira": "Japanese (Hiragana)", "ja-Kana": "Japanese (Katakana)", "sr_latn": "Serbian (Latin)",
        "uz-Latn": "Uzbek (Latin)", "uz-Cyrl": "Uzbek (Cyrillic)", "uz-Latin-Russian": "Uzbek (mixed with Russian)",
        "zh-Hans": "Chinese (Simplified)", "zh-Hant": "Chinese (Traditional)", "yue": "Cantonese",
    ]
}
