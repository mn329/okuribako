import Foundation

/// エラーを、使う人に伝える言葉にする
func userMessage(for error: any Error) -> String {
    switch error {
    case DeliveryError.unavailable: "この端末では、コードでの受け渡しを使えません。"
    case DeliveryError.notFound: "箱が見つかりませんでした。コードを確かめてください。"
    case DeliveryError.notYetOpen: "まだ開ける日になっていません。"
    case DeliveryError.offline: "通信できませんでした。通信できる場所でもう一度お試しください。"
    case DeliveryError.tooLarge: "箱が大きすぎて送れません。写真かメッセージを小さくしてください。"
    case DeliveryError.notOwner: "この端末からは消しましたが、送った箱はサーバーに残っています。"
    case OkuribakoFileError.unreadable: "このファイルは開けませんでした。"
    case OkuribakoFileError.unsupportedVersion: "新しい形式の箱です。アプリを更新してください。"
    case ImageProcessorError.unreadable: "この写真は読み込めませんでした。"
    default: "時間をおいて、もう一度お試しください。"
    }
}
