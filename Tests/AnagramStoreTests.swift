import XCTest
@testable import FutzKit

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
        await store.guess("TEA")
        await store.guess("EAT")
        XCTAssertEqual(store.lastFound, "tea", "a repeat doesn't move the highlight")
    }

    func testAWordNotInTheDictionary() async {
        let (store, _) = await store()
        await store.guess("AET")
        XCTAssertEqual(store.feedback?.result, .notAWord)
        XCTAssertNil(store.lastFound)
    }

    func testCompletingTheCrosswordGoesOnToTheNextPuzzle() async {
        let (store, fake) = await store()
        store.gridLimits = GridLimits(cols: 11, rows: 7)
        await store.guess("TEA")
        XCTAssertEqual(store.game?.score, 6, "off the grid: double")
        XCTAssertEqual(store.lastExtra, "tea")
        await store.guess("EAT")
        XCTAssertEqual(store.lastExtra, "tea", "eat's in the crossword")
        XCTAssertEqual(store.game?.finished, false)
        XCTAssertTrue(fake.nexts.isEmpty)
        await store.guess("ATE")
        XCTAssertEqual(store.game?.completed, true)
        XCTAssertTrue(fake.nexts.isEmpty, "the completed crossword stays to be looked over")
        await store.nextPuzzle()
        XCTAssertEqual(fake.nexts, [GridLimits(cols: 11, rows: 7)], "a crossword that fits")
        XCTAssertEqual(store.game?.id, "a2")
        XCTAssertEqual(store.game?.puzzle, 2)
        XCTAssertEqual(store.game?.score, 12, "the score carried over")
        XCTAssertEqual(store.game?.found, 0)
        XCTAssertNil(store.lastExtra)
        XCTAssertEqual(store.inProgress?.id, "a2")
    }

    func testAPuzzleLeftCompletedWaitsForTheNextWhenLoaded() async {
        let (store, fake) = await store(FakeAnagramService(game: .sample(found: AnagramGame.sampleGrid)))
        XCTAssertTrue(fake.nexts.isEmpty)
        XCTAssertEqual(store.game?.completed, true)
        await store.nextPuzzle()
        XCTAssertEqual(fake.nexts.count, 1)
        XCTAssertEqual(store.game?.carried, 6)
        XCTAssertEqual(store.game?.finished, false)
    }

    func testShowingALetterAsksTheEngine() async {
        let (store, fake) = await store()
        await store.showLetter(row: 2, col: 1)
        XCTAssertEqual(fake.shownCells, [[2, 1]])
        await store.giveUp()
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

    func testGivingUpShowsEveryWordForAPointABlankSquare() async {
        let (store, fake) = await store()
        await store.guess("EAT")
        XCTAssertEqual(store.game?.blanks, 2)
        await store.giveUp()
        XCTAssertEqual(store.game?.revealed, true)
        XCTAssertEqual(store.game?.score, 3 - 2)
        XCTAssertTrue(store.game?.words.allSatisfy { $0.word != nil } ?? false)
        XCTAssertNil(store.inProgress, "the game's over")
        await store.guess("ATE")
        XCTAssertEqual(fake.guesses, ["eat"], "nothing more once it's over")
        XCTAssertTrue(fake.nexts.isEmpty)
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

    // MARK: Matches

    private func match() async -> (AnagramStore, FakeAnagramService) {
        await store(FakeAnagramService(game: .sample(versus: true)))
    }

    func testAWordFoundInAMatchIsSentToTheOtherPhone() async {
        let (store, _) = await match()
        var sent: [String] = []
        store.onFound = { sent.append($0) }
        await store.guess("EAT")
        await store.guess("QQQ")
        XCTAssertEqual(sent, ["eat"])
    }

    func testAWordTheOtherPlayerFoundIsTheirs() async {
        let (store, fake) = await match()
        store.opponentName = "Ada"
        await store.opponentFound("tea", winsTies: true)
        XCTAssertEqual(fake.opponentFinds.map(\.word), ["tea"])
        XCTAssertEqual(store.feedback?.result, .taken)
        XCTAssertEqual(store.feedback?.byOpponent, true)
        XCTAssertEqual(store.game?.opponentScore, 6)
        XCTAssertEqual(store.game?.words.first { $0.word == "tea" }?.taken, true)

        await store.guess("TEA")
        XCTAssertEqual(store.feedback?.result, .taken)
        XCTAssertEqual(store.feedback?.byOpponent, false)
        XCTAssertTrue(fake.guesses.isEmpty, "known to be theirs: not asked")
    }

    func testATieGoesToTheHost() async {
        let (host, _) = await match()
        await host.guess("EAT")
        await host.opponentFound("eat", winsTies: true)
        XCTAssertEqual(host.game?.words.first { $0.word == "eat" }?.found, true, "the host keeps it")

        let (guest, _) = await match()
        await guest.guess("EAT")
        XCTAssertEqual(guest.lastFound, "eat")
        await guest.opponentFound("eat", winsTies: false)
        XCTAssertEqual(guest.game?.words.first { $0.word == "eat" }?.taken, true, "the guest gives it up")
        XCTAssertNil(guest.lastFound)
        XCTAssertEqual(guest.game?.score, 0)
    }

    func testEndingAMatchTellsTheOtherPhoneOnlyIfItWasThisOne() async {
        var ended = 0
        let (store, _) = await match()
        store.onEndMatch = { ended += 1 }
        await store.giveUp()
        XCTAssertEqual(ended, 1)
        XCTAssertEqual(store.game?.revealed, true)
        XCTAssertEqual(store.game?.score, 0, "no points off in a match")

        let (other, _) = await match()
        other.onEndMatch = { ended += 1 }
        await other.giveUp(fromOpponent: true)
        XCTAssertEqual(other.game?.revealed, true)
        XCTAssertEqual(ended, 1)
    }

    func testAMatchStartsFromTheSeedAndTheSharedGrid() async {
        let (store, fake) = await store()
        store.gridLimits = GridLimits(cols: 14, rows: 10)
        await store.start(length: 6, seed: 9, grid: GridLimits(cols: 10, rows: 7))
        XCTAssertEqual(fake.limits, [GridLimits(cols: 10, rows: 7)])
    }
}
