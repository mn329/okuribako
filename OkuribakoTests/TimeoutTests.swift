import Testing
@testable import Okuribako

@MainActor
struct TimeoutTests {
    @Test func returnsTheResultInTime() async throws {
        #expect(try await withTimeout(.seconds(5)) { 42 } == 42)
    }

    /// 取り消しに応じない処理でも、待ち続けない
    @Test(.timeLimit(.minutes(1))) func givesUpOnWorkThatNeverEnds() async {
        await #expect(throws: DeliveryError.offline) {
            try await withTimeout(.milliseconds(50)) {
                await withUnsafeContinuation { (_: UnsafeContinuation<Void, Never>) in }
            }
        }
    }

    @Test func passesErrorsThrough() async {
        await #expect(throws: DeliveryError.notFound) {
            try await withTimeout(.seconds(5)) { throw DeliveryError.notFound }
        }
    }
}
