import SwiftUI

extension View {
    /// 通報の理由を選んでもらう。選ぶとすぐに送る
    func reportDialog(isPresented: Binding<Bool>, message: String, onReport: @escaping (ReportReason) -> Void) -> some View {
        alert("通報しますか？", isPresented: isPresented) {
            ForEach(ReportReason.allCases, id: \.self) { reason in
                Button(reason.label, role: .destructive) { onReport(reason) }
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text(message)
        }
    }
}

/// 人のページや行に付ける「…」。通報とブロック
struct PersonMenu: View {
    let person: Friend
    let runner: ActionRunner
    var onDone: () -> Void = {}

    @Environment(FriendStore.self) private var friends
    @State private var isReporting = false
    @State private var isBlocking = false

    var body: some View {
        Menu {
            Button("通報する", systemImage: "exclamationmark.bubble") { isReporting = true }
            Button("ブロックする", systemImage: "hand.raised", role: .destructive) { isBlocking = true }
        } label: {
            Image(systemName: "ellipsis").frame(width: 32, height: 32).contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .disabled(runner.isWorking)
        .accessibilityLabel("\(person.name)さんのメニュー")
        .reportDialog(isPresented: $isReporting, message: "運営が内容を確認します。\(person.name)さんはブロックされます。相手には通知されません。") { reason in
            run { try await friends.report(person, reason: reason) }
        }
        .alert("\(person.name)さんをブロックしますか？", isPresented: $isBlocking) {
            Button("キャンセル", role: .cancel) {}
            Button("ブロックする", role: .destructive) { run { try await friends.block(person) } }
        } message: {
            Text("この相手から、申請も箱も届かなくなります。相手には通知されません。")
        }
    }

    private func run(_ operation: @escaping @MainActor () async throws -> Void) {
        runner.run {
            try await operation()
            onDone()
        }
    }
}
