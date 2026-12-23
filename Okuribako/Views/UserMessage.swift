import Foundation

/// 開封画面用。受け取ったあとで見つからないのは、送り主が消したとき
func openingMessage(for error: any Error) -> String {
    if case DeliveryError.notFound = error { return "送り主がこの箱を削除したため、開けられません。" }
    return userMessage(for: error)
}

/// エラーを、使う人に伝える言葉にする
func userMessage(for error: any Error) -> String {
    switch error {
    case DeliveryError.unavailable: "この iPhone では、コードでの受け渡しを使えません。"
    case DeliveryError.notFound: "箱が見つかりませんでした。コードを確かめてください。"
    case DeliveryError.notYetOpen: "まだ開ける日になっていません。"
    case DeliveryError.offline: "通信できませんでした。通信できる場所でもう一度お試しください。"
    case DeliveryError.tooLarge: "箱が大きすぎて送れません。写真かメッセージを小さくしてください。"
    case DeliveryError.notOwner: "この iPhone からは消しましたが、送った箱は取り消せませんでした。相手は受け取れます。"
    case DeliveryError.sending: "箱を送っている途中です。終わってから、もう一度お試しください。"
    case FriendError.notFound: "フレンドが見つかりませんでした。コードを確かめてください。"
    case FriendError.isSelf: "これは自分のコードです。"
    case FriendError.refused: "この相手には届けられません。コードを共有して送ってください。"
    case FriendError.invalidName: "名前は 1〜20 文字で入力してください。"
    case FriendError.invalidHandle: "ユーザーIDは、英小文字で始まる 4〜15 文字にしてください。"
    case FriendError.invalidBio: "ひとことは 60 文字までです。"
    case FriendError.offensive: "名前・ひとこと・ユーザーIDに、使えない言葉が入っています。"
    case FriendError.handleTaken: "このユーザーIDは、もう使われています。"
    case AccountError.alreadyUsed: "このアカウントは、もう使われています。"
    case FriendError.cannotRequest: "この相手には申請できません。"
    case FriendError.notMyBox: "前のアカウントで送った箱です。コードを共有して送ってください。"
    case AccountError.otherProvider: "同じメールアドレスのアカウントがあります。前に使ったほうのログイン方法を選んでください。"
    case AccountError.mismatch: "ログイン中のアカウントと違います。同じアカウントを選んでください。"
    case OkuribakoFileError.unreadable: "このファイルは開けませんでした。"
    case OkuribakoFileError.unsupportedVersion: "この箱を開くには、アプリの更新が必要です。"
    case LetterImageError.notAllowed: "写真への追加が許可されていません。設定アプリの「おくりばこ」→「写真」で許可してください。"
    case ImageProcessorError.unreadable: "この写真は読み込めませんでした。"
    default:
        // 問い合わせを受けたときに、原因をたどれるようにする
        "時間をおいて、もう一度お試しください。\n（\((error as NSError).domain) \((error as NSError).code)）"
    }
}
