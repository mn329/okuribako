import Foundation

/// 開封画面用。受け取ったあとで見つからないのは、送り主が消したとき
func openingMessage(for error: any Error) -> String {
    if case DeliveryError.notFound = error { return "送り主がこの箱を削除したため、開けられません。" }
    return userMessage(for: error)
}

/// エラーを、使う人に伝える言葉にする
func userMessage(for error: any Error) -> String {
    switch error {
    case DeliveryError.unavailable: "この端末では、コードでの受け渡しを使えません。"
    case DeliveryError.notFound: "箱が見つかりませんでした。コードを確かめてください。"
    case DeliveryError.notYetOpen: "まだ開ける日になっていません。"
    case DeliveryError.offline: "通信できませんでした。通信できる場所でもう一度お試しください。"
    case DeliveryError.tooLarge: "箱が大きすぎて送れません。写真かメッセージを小さくしてください。"
    case DeliveryError.notOwner: "この端末からは消しましたが、送った箱はサーバーに残っています。"
    case DeliveryError.sending: "箱を送っている途中です。終わってから、もう一度お試しください。"
    case FriendError.notFound: "フレンドが見つかりませんでした。コードを確かめてください。"
    case FriendError.isSelf: "これは自分のコードです。"
    case FriendError.refused: "この相手には届けられません。コードを共有して送ってください。"
    case FriendError.invalidName: "名前は 1〜20 文字で入力してください。"
    case OkuribakoFileError.unreadable: "このファイルは開けませんでした。"
    case OkuribakoFileError.unsupportedVersion: "新しい形式の箱です。アプリを更新してください。"
    case LetterImageError.notAllowed: "写真への追加が許可されていません。設定アプリの「おくりばこ」→「写真」で許可してください。"
    case ImageProcessorError.unreadable: "この写真は読み込めませんでした。"
    default: "時間をおいて、もう一度お試しください。"
    }
}
