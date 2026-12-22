import SwiftUI

struct SendBoxView: View {
    let box: Box

    @Environment(BoxStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var code: String?
    @State private var file: BoxFileTransfer?
    @State private var isSending = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                if store.canDeliverByCode { codeSection }
                fileSection
            }
            .navigationTitle("「\(box.title)」を送る")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる", systemImage: "xmark", role: .close) { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .task {
            code = box.shareCode
            do { file = BoxFileTransfer(title: box.title, data: try store.exportFile(box)) } catch { errorMessage = userMessage(for: error) }
            // 送っている途中で閉じて、開き直したとき
            if store.isSending(box) { await send() }
        }
        .alert("うまくいきませんでした", isPresented: Binding(presenting: $errorMessage)) {} message: {
            Text(errorMessage ?? "")
        }
    }

    private var codeSection: some View {
        Section {
            if let code {
                Text(ShareCode.display(code))
                    .font(.system(.largeTitle, design: .monospaced, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("share-code")
                ShareLink(item: message(code: code)) {
                    Label("コードを共有", systemImage: "square.and.arrow.up")
                }
            } else {
                Button {
                    Task { await send() }
                } label: {
                    HStack {
                        Label("コードで送る", systemImage: "paperplane.fill")
                        if isSending { Spacer(); ProgressView() }
                    }
                }
                .disabled(isSending)
            }
        } header: {
            Text("コード")
        } footer: {
            Text("メッセージと写真がサーバー（Firebase）に保存されます。中身は、開ける日まで相手に渡されません。")
        }
    }

    private var fileSection: some View {
        Section {
            if let file {
                ShareLink(item: file, preview: SharePreview(box.title, image: Image(systemName: "gift.fill"))) {
                    Label("ファイルで送る", systemImage: "doc.fill")
                }
            }
        } header: {
            Text("ファイル")
        } footer: {
            Text("AirDrop などで送れます。ファイルには中身が含まれます。開ける日より前に見られる可能性があります。")
        }
    }

    private func message(code: String) -> String {
        """
        おくりばこが届きました🎁
        アプリの「受け取る」でコード \(ShareCode.display(code)) を入力してください
        \(ShareCode.link(for: code).absoluteString)
        """
    }

    private func send() async {
        isSending = true
        defer { isSending = false }
        do {
            let sent = try await store.send(box)
            withAnimation { code = sent }
        } catch {
            errorMessage = userMessage(for: error)
        }
    }
}
