import Foundation

/// What your dictations say about how you talk. Every number is counted from the text; nothing is guessed.
public struct Insights: Equatable, Sendable {
    /// When most of the words come, named after what parrots do at that hour.
    public enum Hours: Equatable, Sendable { case dawn, morning, midday, dusk, night }

    public var total = 0
    public var byDay: [Date: Int] = [:]             // keyed by start of day
    public var byHour = [Int](repeating: 0, count: 24)
    public var streak = 0                           // days in a row, up to today or yesterday
    public var best: (day: Date, words: Int)?
    public var favourite: (word: String, count: Int)?

    public static func == (a: Insights, b: Insights) -> Bool {
        a.total == b.total && a.byDay == b.byDay && a.byHour == b.byHour && a.favourite?.word == b.favourite?.word
    }

    public init(_ items: [(date: Date, text: String)], now: Date = Date(), calendar cal: Calendar = .current) {
        var counts: [String: Int] = [:], shown: [String: String] = [:]
        for item in items {
            var n = 0
            item.text.enumerateSubstrings(in: item.text.startIndex..., options: .byWords) { w, _, _, _ in
                guard let w else { return }
                n += 1
                let key = w.lowercased()
                counts[key, default: 0] += 1
                if shown[key] == nil || w == key { shown[key] = w }
            }
            total += n
            byDay[cal.startOfDay(for: item.date), default: 0] += n
            byHour[cal.component(.hour, from: item.date)] += n
        }
        if let top = byDay.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }), top.value > 0 { best = (top.key, top.value) }
        favourite = counts.filter { $0.value > 1 && $0.key.count > 3 && !Self.common.contains($0.key.replacingOccurrences(of: "’", with: "'")) }
            .max { ($0.value, $1.key) < ($1.value, $0.key) }.map { (shown[$0.key]!, $0.value) }

        var day = cal.startOfDay(for: now)
        if byDay[day] == nil { day = cal.date(byAdding: .day, value: -1, to: day)! }   // today is not over yet
        while byDay[day] != nil { streak += 1; day = cal.date(byAdding: .day, value: -1, to: day)! }
    }

    public var hours: Hours? {
        guard let peak = byHour.max(), peak > 0 else { return nil }
        return switch byHour.firstIndex(of: peak)! {
        case 5..<9: .dawn
        case 9..<12: .morning
        case 12..<17: .midday
        case 17..<22: .dusk
        default: .night
        }
    }

    /// 0 for a quiet day, then 1 to 4 against the busiest day.
    public func warmth(_ day: Date) -> Int {
        guard let n = byDay[day], n > 0, let best else { return 0 }
        return max(1, Int((Double(n) / Double(best.words) * 4).rounded(.up)))
    }

    /// Words everyone repeats, so they say nothing about you.
    private static let common = Set("""
    about above actually after again also always another anything because been before being below between both cannot could didn't does \
    doesn't doing don't down during each even every everything from further going gonna good have having here hers into isn't it's itself \
    just know less let's like look made make many maybe mean more most much must need never okay only other ours over please pretty quite \
    rather really right same shall should since some something still such sure take than thank thanks that that's their them then there \
    there's these they they're thing things think this those through today told under until upon very want wanted wants wasn't well went \
    were we're what what's when where which while will with without won't would yeah you're your yours para pero como esta este porque
    """.split(separator: " ").map(String.init))
}
