import XCTest
@testable import ParrotCore

final class ShortcutTests: XCTestCase {
    func testHoldAndRelease() {
        var m = ShortcutMachine()
        XCTAssertEqual(m.triggerDown(at: 0), .start)
        XCTAssertNil(m.triggerDown(at: 0.1))
        XCTAssertEqual(m.triggerUp(at: 1), .finish)
        XCTAssertEqual(m.state, .idle)
    }
    func testSingleTapCancels() {
        var m = ShortcutMachine()
        _ = m.triggerDown(at: 0)
        XCTAssertNil(m.triggerUp(at: 0.1))
        XCTAssertNil(m.tick(at: 0.2))
        XCTAssertEqual(m.tick(at: 0.5), .cancel)
    }
    func testDoubleTapLocksUntilNextPress() {
        var m = ShortcutMachine()
        _ = m.triggerDown(at: 0); _ = m.triggerUp(at: 0.1)
        XCTAssertEqual(m.triggerDown(at: 0.25), .lock)
        XCTAssertNil(m.triggerUp(at: 0.3))
        XCTAssertNil(m.tick(at: 9))
        XCTAssertNil(m.keyDown(0).action, "typing is allowed hands-free")
        XCTAssertEqual(m.triggerDown(at: 10), .finish)
        XCTAssertNil(m.triggerUp(at: 10.1))
        XCTAssertEqual(m.state, .idle)
    }
    func testSpaceLocksAndIsSwallowed() {
        var m = ShortcutMachine()
        _ = m.triggerDown(at: 0)
        let r = m.keyDown(49)
        XCTAssertEqual(r.action, .lock); XCTAssertTrue(r.swallow)
        XCTAssertNil(m.triggerUp(at: 2))
        XCTAssertEqual(m.state, .locked)
    }
    func testChordCancelsAndPassesThrough() {
        var m = ShortcutMachine()
        _ = m.triggerDown(at: 0)
        let r = m.keyDown(8)
        XCTAssertEqual(r.action, .cancel); XCTAssertFalse(r.swallow)
        XCTAssertNil(m.triggerUp(at: 2))
    }
    func testEscapeOnlyActsWhileDictating() {
        var m = ShortcutMachine()
        XCTAssertFalse(m.keyDown(53).swallow)
        m.lock()
        let r = m.keyDown(53)
        XCTAssertEqual(r.action, .cancel); XCTAssertTrue(r.swallow)
    }
}

final class TranscriptTests: XCTestCase {
    func testJoining() {
        XCTAssertEqual(Transcript.text([Word("Hello,"), Word("world."), Word("\n\n", join: true), Word("Next")]), "Hello, world.\n\nNext")
        XCTAssertEqual(Transcript.text([Word("你"), Word("好。", join: true)]), "你好。")
    }
    func testNewWords() {
        XCTAssertEqual(Transcript.newWords(from: "Ask on kit about the depot.", to: "Ask Ankit about the DevSignal repo."), ["Ankit", "DevSignal", "repo"])
        XCTAssertEqual(Transcript.newWords(from: "push to github", to: "Push to GitHub, GitHub!"), ["GitHub"])
        XCTAssertEqual(Transcript.newWords(from: "Same text.", to: "Same text"), [])
    }
    func testFillers() {
        XCTAssertEqual(Transcript.removingFillers("Um, so I think, uh, we ship it."), "So I think, we ship it.")
        XCTAssertEqual(Transcript.removingFillers("Send it. Um. Then call me."), "Send it. Then call me.")
        XCTAssertEqual(Transcript.removingFillers("We ship today, um."), "We ship today.")
        XCTAssertEqual(Transcript.removingFillers("The umbrella is at version 2.5 of iOS."), "The umbrella is at version 2.5 of iOS.")
        XCTAssertEqual(Transcript.removingFillers("Uh, use version 2.5 of node.js."), "Use version 2.5 of node.js.")
    }
}

final class CatalogTests: XCTestCase {
    func testCatalog() throws {
        let c = try Catalog(contentsOf: URL(fileURLWithPath: "Resources/packs.json"))
        let all = c.languages
        XCTAssertEqual(Set(all.map(\.code)).count, all.count)
        XCTAssertEqual(all.first { $0.code == "en" }?.pack.id, Catalog.bundledPack)
        XCTAssertEqual(all.first { $0.code == "fa" }?.pack.id, "fa")
        XCTAssertEqual(all.first { $0.code == "hi" }?.name, "Hindi")
        XCTAssertTrue(c.packs.allSatisfy { $0.sha256.count == 64 })
    }
}

final class InsightsTests: XCTestCase {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    private func at(_ day: Int, _ hour: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))! }

    func testCounts() {
        let i = Insights([(at(28, 23), "Ship the parrot today."), (at(29, 23), "The parrot sings, and the parrot really sings"), (at(31, 9), "Hello there")],
                         now: at(31, 12), calendar: cal)
        XCTAssertEqual(i.total, 14)
        XCTAssertEqual(i.byHour[23], 12)
        XCTAssertEqual(i.hours, .night)
        XCTAssertEqual(i.favourite?.word, "parrot"); XCTAssertEqual(i.favourite?.count, 3)
        XCTAssertEqual(i.best?.day, cal.startOfDay(for: at(29, 0)))
        XCTAssertEqual(i.streak, 1, "the 30th was quiet")
        XCTAssertEqual(i.warmth(cal.startOfDay(for: at(29, 0))), 4)
        XCTAssertEqual(i.warmth(cal.startOfDay(for: at(30, 0))), 0)
    }
    func testStreakSurvivesUntilTheDayEnds() {
        let i = Insights([(at(29, 9), "one"), (at(30, 9), "two")], now: at(31, 8), calendar: cal)
        XCTAssertEqual(i.streak, 2)
    }
    func testEmpty() {
        let i = Insights([], now: at(31, 8), calendar: cal)
        XCTAssertNil(i.hours); XCTAssertNil(i.favourite); XCTAssertNil(i.best); XCTAssertEqual(i.streak, 0)
    }
}
