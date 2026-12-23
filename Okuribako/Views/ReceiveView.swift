import SwiftUI

struct ReceiveView: View {
    var onReceived: (BoxStore.ImportResult) -> Void

    @Environment(BoxStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var isReceiving = false
    @State private var isChoosingFile = false
    @State private var errorMessage: String?

    private var code: String? { ShareCode.normalize(input) }

    var body: some View {
        NavigationStack {
            Form {
                if store.canDeliverByCode {
                    Section {
                        TextField("K7QM-3XPA", text: $input)
                            .font(.system(.title2, design: .monospaced, weight: .semibold))
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .keyboardType(.asciiCapable)
                            .submitLabel(.done)
                            .onSubmit(receiveByCode)
                            .accessibilityLabel("コード")
                        Button(action: receiveByCode) {
                            HStack {
                                Text("受け取る")
                                if isReceiving { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(code == nil || isReceiving)
                        .accessibilityIdentifier("receive-by-code")
                    } header: {
                        Text("コード")
                    } footer: {
                        Text("届いた 8 桁のコードを入力します。")
                    }
                } else {
                    Section {
                        Button("ファイルから", systemImage: "folder") { isChoosingFile = true }
                    } footer: {
                        Text("AirDrop やメッセージで届いた「.okuribako」ファイルを選びます。")
                    }
                }
            }
            .navigationTitle("箱を受け取る")
            .navigationBarTitleDisplayMode(.inline)
            .warmForm()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる", systemImage: "xmark", role: .close) { dismiss() }
                }
            }
        }
        .preferredColorScheme(.light)
        .presentationDetents([.medium, .large])
        .fileImporter(isPresented: $isChoosingFile, allowedContentTypes: [.okuribako]) { result in
            receive { try await store.importFile(at: result.get()) }
        }
        .alert("受け取れませんでした", isPresented: Binding(presenting: $errorMessage)) {} message: {
            Text(errorMessage ?? "")
        }
    }

    private func receiveByCode() {
        guard let code, !isReceiving else { return }
        receive { try await store.receive(code: code) }
    }

    private func receive(_ operation: @escaping () async throws -> BoxStore.ImportResult) {
        Task {
            isReceiving = true
            defer { isReceiving = false }
            do {
                let result = try await operation()
                dismiss()
                onReceived(result)
            } catch {
                errorMessage = userMessage(for: error)
            }
        }
    }
}

extension BoxStore {
    /// 他のアプリから渡されたファイルを読む
    func importFile(at url: URL) async throws -> ImportResult {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { throw OkuribakoFileError.unreadable }
        return try await importFile(data)
    }
}
