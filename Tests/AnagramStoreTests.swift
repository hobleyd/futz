import XCTest
@testable import Futz

@MainActor
final class AnagramStoreTests: XCTestCase {
    private func store(_ fake: FakeAnagramService = FakeAnagramService()) async -> (AnagramStore, FakeAnagramService) {
        let store = AnagramStore(service: fake)
        await store.load()
        return (store, fake)
    }

    func testLoadPicksUpThePuzzleInProgress() async {
        let (store, _) = await store()
        XCTAssertEqual(store.inProgress?.id, "a1")
        XCTAssertEqual(store.letters, ["T", "A", "E"])
        XCTAssertEqual(store.order, [0, 1, 2])
    }

    func testAFoundWordIsShownAndLitUp() async {
        let (store, fake) = await store()
        await store.guess("TEA")
        XCTAssertEqual(fake.guesses, ["tea"], "sent lower-case")
        XCTAssertEqual(store.feedback?.result, .found)
        XCTAssertEqual(store.lastFound, "tea")
        XCTAssertEqual(store.game?.found, 1)
    }

    func testShortTracesAndRepeatsDontGoToTheEngine() async {
        let (store, fake) = await store()
        await store.guess("T")
        XCTAssertNil(store.feedback, "a tap is nothing")
        await store.guess("TA")
        XCTAssertEqual(store.feedback?.result, .tooShort)
        await store.guess("EAT")
        await store.guess("EAT")
        XCTAssertEqual(store.feedback?.result, .alreadyFound)
        XCTAssertEqual(fake.guesses, ["eat"])
    }

    func testAWordNotInTheDictionary() async {
        let (store, _) = await store()
        await store.guess("AET")
        XCTAssertEqual(store.feedback?.result, .notAWord)
        XCTAssertNil(store.lastFound)
    }

    func testFindingTheCrosswordsWordsFinishesThePuzzle() async {
        let (store, fake) = await store()
        await store.guess("TEA")
        XCTAssertEqual(store.game?.score, 6, "off the grid: double")
        XCTAssertEqual(store.lastExtra, "tea")
        await store.guess("EAT")
        XCTAssertEqual(store.lastExtra, "tea", "eat's in the crossword")
        XCTAssertEqual(store.game?.finished, false)
        for w in AnagramGame.sampleGrid { await store.guess(w.uppercased()) }
        XCTAssertEqual(store.game?.finished, true)
        XCTAssertEqual(store.game?.score, 12)
        XCTAssertNil(store.inProgress)
        await store.guess("ATE")
        XCTAssertEqual(fake.guesses.count, 3, "nothing more once it's over")
    }

    func testShowingALetterAsksTheEngine() async {
        let (store, fake) = await store()
        await store.showLetter(row: 2, col: 1)
        XCTAssertEqual(fake.shownCells, [[2, 1]])
        await store.reveal()
        await store.showLetter(row: 1, col: 1)
        XCTAssertEqual(fake.shownCells.count, 1, "not once it's over")
    }

    func testANewPuzzleAsksForACrosswordThatFits() async {
        let (store, fake) = await store()
        store.gridLimits = GridLimits(cols: 11, rows: 7)
        await store.start(length: 5)
        await store.enter(letters: "rack")
        XCTAssertEqual(fake.limits, [GridLimits(cols: 11, rows: 7), GridLimits(cols: 11, rows: 7)])
    }

    func testRevealShowsEveryWord() async {
        let (store, _) = await store()
        await store.guess("EAT")
        await store.reveal()
        XCTAssertEqual(store.game?.revealed, true)
        XCTAssertTrue(store.game?.words.allSatisfy { $0.word != nil } ?? false)
    }

    func testShuffleMovesTheLetters() async {
        let (store, _) = await store()
        store.shuffle()
        XCTAssertNotEqual(store.order, [0, 1, 2])
        XCTAssertEqual(store.order.sorted(), [0, 1, 2])
    }

    func testBadLettersReportAnError() async {
        let (store, _) = await store()
        let ok = await store.enter(letters: "ab")
        XCTAssertFalse(ok)
        XCTAssertNotNil(store.error)
    }
}
