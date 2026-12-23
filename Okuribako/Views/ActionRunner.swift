import OSLog
import SwiftUI

/// ボタンから始める通信。二重に押せないようにし、失敗したら知らせる
@MainActor
@Observable
final class ActionRunner {
    private(set) var isWorking = false
    var errorMessage: String?

    func run(_ operation: @escaping @MainActor () async throws -> Void) {
        Task { await perform(operation) }
    }

    func perform(_ operation: () async throws -> Void) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do { try await operation() } catch {
            let cause = error as NSError
            Logger(subsystem: "com.mn329.okuribako", category: "action").error("\(cause.domain, privacy: .public) \(cause.code, privacy: .public): \(cause.localizedDescription)")
            errorMessage = userMessage(for: error)
        }
    }
}

struct ProgressLabel: View {
    let title: String
    let isWorking: Bool

    init(_ title: String, isWorking: Bool) {
        self.title = title
        self.isWorking = isWorking
    }

    var body: some View {
        HStack {
            Text(title)
            if isWorking { Spacer(); ProgressView() }
        }
    }
}

extension View {
    func errorAlert(_ runner: ActionRunner) -> some View {
        alert("うまくいきませんでした", isPresented: Binding(get: { runner.errorMessage != nil }, set: { if !$0 { runner.errorMessage = nil } })) {} message: {
            Text(runner.errorMessage ?? "")
        }
    }
}
