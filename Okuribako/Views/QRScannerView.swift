import AVFoundation
import SwiftUI
import VisionKit

/// 相手の QR をカメラで読み取る。フレンドの QR が映ったら、コードを渡して閉じる
struct QRScannerView: View {
    let onFound: (String) -> Void

    private enum Access { case asking, allowed, denied, unsupported }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var access = Access.asking
    @State private var isOtherQR = false

    var body: some View {
        NavigationStack {
            Group {
                switch access {
                case .asking: Color.black.ignoresSafeArea()
                case .allowed: camera
                case .denied:
                    ContentUnavailableView {
                        Label("カメラを使えません", systemImage: "camera.fill")
                    } description: {
                        Text("iPhone の設定で、カメラを許可してください。")
                    } actions: {
                        Button("設定を開く") { URL(string: UIApplication.openSettingsURLString).map { openURL($0) } }.buttonStyle(.borderedProminent)
                    }
                case .unsupported:
                    ContentUnavailableView("カメラを使えません", systemImage: "camera.fill", description: Text("相手のコードを入力して追加してください。"))
                }
            }
            .navigationTitle("QRコードを読み取る")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる", systemImage: "xmark", role: .close) { dismiss() }
                }
            }
        }
        .tint(.brand)
        .task { await start() }
    }

    private var camera: some View {
        QRCamera { text in
            guard let code = ShareCode.friendCode(fromQR: text) else {
                isOtherQR = true
                return
            }
            onFound(code)
            dismiss()
        } onFailure: {
            access = .unsupported
        }
        .ignoresSafeArea()
        .overlay(alignment: .bottom) {
            Text(isOtherQR ? "おくりばこのフレンド用のQRコードではありません" : "相手の「自分のQRコード」を映してください")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .glassEffect()
                .padding(.bottom, 40)
        }
        .sensoryFeedback(.warning, trigger: isOtherQR) { _, isOther in isOther }
        .task(id: isOtherQR) {
            guard isOtherQR, (try? await Task.sleep(for: .seconds(3))) != nil else { return }
            isOtherQR = false
        }
    }

    private func start() async {
        #if DEBUG
        // シミュレータにはカメラが無いので、テストでは読み取った内容だけを渡す
        if let text = ProcessInfo.processInfo.environment["OKURIBAKO_TEST_QR"], let code = ShareCode.friendCode(fromQR: text) {
            onFound(code)
            dismiss()
            return
        }
        #endif
        guard DataScannerViewController.isSupported else { return access = .unsupported }
        access = await AVCaptureDevice.requestAccess(for: .video) ? .allowed : .denied
    }
}

/// カメラの映像はこの中だけで使い、保存も送信もしない
private struct QRCamera: UIViewControllerRepresentable {
    let onRead: (String) -> Void
    let onFailure: () -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.parent = self
        guard !scanner.isScanning, !context.coordinator.hasStarted else { return }
        context.coordinator.hasStarted = true
        do { try scanner.startScanning() } catch { Task { onFailure() } }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) { scanner.stopScanning() }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var parent: QRCamera
        var hasStarted = false
        private var isDone = false

        init(_ parent: QRCamera) { self.parent = parent }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let barcode) in addedItems {
                guard !isDone, let text = barcode.payloadStringValue else { continue }
                // 同じ QR で 2 度閉じない
                isDone = ShareCode.friendCode(fromQR: text) != nil
                parent.onRead(text)
            }
        }

        func dataScanner(_ dataScanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            parent.onFailure()
        }
    }
}
