import Foundation
import Testing
@testable import Okuribako

@MainActor
struct OpeningSequenceTests {
    @Test func chargesWhileHolding() {
        let sequence = OpeningSequence()
        sequence.press(at: 0)
        sequence.tick(at: 0.6)
        #expect(sequence.phase == .charging)
        #expect(abs(sequence.holdProgress - 0.5) < 0.001)
    }

    @Test func releasingEarlyGoesBackToTheStart() {
        let sequence = OpeningSequence()
        sequence.press(at: 0)
        sequence.tick(at: 1.1)
        sequence.release()
        #expect(sequence.phase == .idle)
        #expect(sequence.holdProgress == 0)
        sequence.tick(at: 5)
        #expect(sequence.phase == .idle)
        // もう一度押したら、最初からためる
        sequence.press(at: 10)
        sequence.tick(at: 10.6)
        #expect(sequence.phase == .charging)
    }

    @Test func releaseAfterFullHoldDoesNotStopTheOpening() {
        let sequence = OpeningSequence()
        sequence.press(at: 10)
        sequence.tick(at: 11.2)
        #expect(sequence.phase == .untie)
        sequence.release()
        #expect(sequence.phase == .untie)
        #expect(sequence.holdProgress == 1)
    }

    @Test(arguments: [
        (0.44, OpeningPhase.untie), (0.45, .slip), (0.95, .lift), (1.21, .hinge),
        (1.86, .rise), (3.65, .rise), (3.66, .read), (60, .read),
    ])
    func followsTheTimeline(elapsed: Double, phase: OpeningPhase) {
        let sequence = OpeningSequence()
        sequence.press(at: 0)
        sequence.tick(at: 1.2)
        sequence.tick(at: 1.2 + elapsed + 0.0001)
        #expect(sequence.phase == phase)
    }

    // 思い出 6 枚で 4 秒のびる
    @Test(arguments: [
        (1.85, OpeningPhase.hinge), (1.86, .memories), (5.85, .memories), (5.86, .rise), (7.65, .rise), (7.66, .read),
    ])
    func memoriesFloatBeforeTheLetter(elapsed: Double, phase: OpeningPhase) {
        let sequence = OpeningSequence()
        sequence.memoryCount = 6
        sequence.press(at: 0)
        sequence.tick(at: 1.2)
        sequence.tick(at: 1.2 + elapsed + 0.0001)
        #expect(sequence.phase == phase)
    }

    @Test func tappingSkipsToTheLetterWithoutMovingThePhotos() {
        let sequence = OpeningSequence()
        sequence.memoryCount = 6
        sequence.press(at: 0)
        sequence.skipMemories(at: 0.5)
        #expect(sequence.phase == .charging, "思い出が浮かぶ前は効かない")
        sequence.tick(at: 1.2)
        sequence.tick(at: 1.2 + 1.86 + 1)
        #expect(sequence.phase == .memories)
        #expect(abs(sequence.memoryElapsed - 1) < 0.001)
        sequence.skipMemories(at: 1.2 + 1.86 + 1)
        #expect(sequence.phase == .rise)
        #expect(abs(sequence.letterElapsed - 1.86) < 0.001)
        sequence.tick(at: 1.2 + 1.86 + 1.5)
        #expect(abs(sequence.memoryElapsed - 1) < 0.001, "飛ばしたあとは、その場で消える")
        #expect(abs(sequence.letterElapsed - 2.36) < 0.001)
        sequence.tick(at: 1.2 + 1.86 + 1 + 1.81)
        #expect(sequence.phase == .read)
    }

    @Test func finishWithMemoriesShowsTheWholeLetter() {
        let sequence = OpeningSequence()
        sequence.memoryCount = 6
        sequence.finish()
        #expect(sequence.letterElapsed >= 3.66)
    }

    @Test func openingWithoutHoldingSkipsTheRibbon() {
        let sequence = OpeningSequence()
        sequence.replay(at: 100)
        #expect(sequence.phase == .lift)
        sequence.tick(at: 100.27)
        #expect(sequence.phase == .hinge)
        sequence.tick(at: 103)
        #expect(sequence.phase == .read)
    }

    @Test func reportsTimeSinceOpeningForTheLetter() {
        let sequence = OpeningSequence()
        #expect(sequence.elapsed == 0)
        sequence.replay(at: 100)
        sequence.tick(at: 101)
        #expect(abs(sequence.elapsed - 1.95) < 0.001)
    }

    @Test func finishJumpsToReading() {
        let sequence = OpeningSequence()
        sequence.press(at: 0)
        sequence.finish()
        #expect(sequence.phase == .read)
        #expect(sequence.elapsed >= 3.66)
        #expect(!sequence.isRunning)
    }
}
