import FirebaseAuth
import FirebaseFirestore
import Foundation

/// 箱を Firestore 経由で届ける。写真は Base64 にしてドキュメントに同梱する（Spark プランで動かすため）
@MainActor
final class FirestoreDelivery: BoxDelivery {
    /// 写真を含むので、遅い回線でも終わるように長めに待つ
    private static let contentTimeout: Duration = .seconds(60)

    let auth: Auth
    let firestore: Firestore

    init(auth: Auth, firestore: Firestore) {
        self.auth = auth
        self.firestore = firestore
    }

    func send(_ box: Box, content: BoxContent, code: String) async throws {
        guard content.payloadSize < BoxContent.maxPayloadSize else { throw DeliveryError.tooLarge }
        try await run(limit: Self.contentTimeout) { [self] in
            let owner = try await signIn()
            guard try await create(box, content: content, code: code, owner: owner) else { throw DeliveryError.codeTaken }
        }
    }

    func receive(code: String) async throws -> Box {
        try await run { [self] in
            _ = try await signIn()
            let snapshot = try await boxReference(code).getDocument(source: .server)
            guard
                let data = snapshot.data(),
                let title = data["title"] as? String,
                let openAt = data["openAt"] as? Timestamp
            else { throw DeliveryError.notFound }
            return Box(
                title: title, message: "", openDate: openAt.dateValue(),
                color: (data["color"] as? String).flatMap(BoxColor.init) ?? .red,
                origin: .received, createdAt: .now, shareCode: code, isContentFetched: false
            )
        }
    }

    func fetchContent(for box: Box) async throws -> BoxContent {
        guard let code = box.shareCode else { throw DeliveryError.notFound }
        return try await run(limit: Self.contentTimeout) { [self] in
            _ = try await signIn()
            do {
                let snapshot = try await contentReference(code).getDocument(source: .server)
                guard let data = snapshot.data(), let message = data["message"] as? String else { throw DeliveryError.notFound }
                var content = BoxContent(
                    message: message, photoJPEG: Self.photo(in: data),
                    letter: (data["letter"] as? [String: String]).map(LetterStyle.init(fields:))
                )
                for reference in memoryReferences(code).prefix(data["memoryCount"] as? Int ?? 0) {
                    // 無ければ、読んでいる間に送り主が消した
                    let memory = try await reference.getDocument(source: .server).data().flatMap(Self.photo)
                    guard let memory else { throw DeliveryError.notFound }
                    content.memories.append(memory)
                }
                return content
            } catch where Self.isPermissionDenied(error) {
                // 送り主が箱を消した場合も拒否されるので、見分ける
                let exists = try await boxReference(code).getDocument(source: .server).exists
                throw exists ? DeliveryError.notYetOpen : DeliveryError.notFound
            }
        }
    }

    func delete(code: String) async throws {
        try await run { [self] in
            let owner = try await signIn()
            let snapshot = try await boxReference(code).getDocument(source: .server)
            guard let data = snapshot.data() else { throw DeliveryError.notFound }
            guard data["ownerUid"] as? String == owner else { throw DeliveryError.notOwner }
            let box = boxReference(code), content = contentReference(code), memories = memoryReferences(code)
            // 箱を消しても下の階層は残るので、両方を消す
            _ = try await transact { transaction, _ in
                for memory in memories { transaction.deleteDocument(memory) }
                transaction.deleteDocument(content)
                transaction.deleteDocument(box)
                return true
            }
        }
    }

    /// いまの利用者が送った箱をすべて消す。端末に控えの無い箱も、サーバーに聞いて探す
    func deleteSentBoxes(_ onDelete: (String) throws -> Void) async throws {
        let codes = try await run { [self] in
            let owner = try await signIn()
            return try await firestore.collection("boxes").whereField("ownerUid", isEqualTo: owner)
                .getDocuments(source: .server).documents.map(\.documentID)
        }
        for code in codes {
            do { try await delete(code: code) } catch DeliveryError.notFound {}
            try onDelete(code)
        }
    }

    // MARK: -

    /// 箱と中身を同時に書く。他の人がコードを使っていたら false。
    /// 自分の箱がもうあれば、前回の送信が届いていたということなので true。
    /// トランザクションは通信できないと失敗するので、「後から勝手に送られる」ことがない
    private func create(_ box: Box, content: BoxContent, code: String, owner: String) async throws -> Bool {
        let boxReference = boxReference(code), contentReference = contentReference(code)
        let title = box.title, color = box.color.rawValue, openAt = Timestamp(date: box.openDate)
        let message = content.message, photo = content.photoJPEG?.base64EncodedString()
        let letter = content.letter?.fields
        let memories = Array(zip(memoryReferences(code), content.memories.map { $0.base64EncodedString() }))
        return try await transact { transaction, errorPointer in
            do {
                let existing = try transaction.getDocument(boxReference)
                if existing.exists { return existing.data()?["ownerUid"] as? String == owner }
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
            transaction.setData([
                "title": title, "color": color, "openAt": openAt, "ownerUid": owner,
                "createdAt": FieldValue.serverTimestamp(), "schemaVersion": memories.isEmpty ? 1 : 2,
            ], forDocument: boxReference)
            var data: [String: Any] = ["message": message, "ownerUid": owner, "memoryCount": memories.count]
            data["photoBase64"] = photo
            data["letter"] = letter
            transaction.setData(data, forDocument: contentReference)
            // 1 つのドキュメントには入りきらないので、1 枚ずつ分ける
            for (reference, photo) in memories {
                transaction.setData(["photoBase64": photo, "ownerUid": owner], forDocument: reference)
            }
            return true
        }
    }

    /// 中の処理は Firestore のスレッドで呼ばれるので、`@Sendable` にして MainActor から切り離す
    func transact(_ update: @escaping @Sendable (Transaction, NSErrorPointer) -> Any?) async throws -> Bool {
        try await transact(returning: Bool.self, update) ?? false
    }

    func transact<T: Sendable>(returning: T.Type, _ update: @escaping @Sendable (Transaction, NSErrorPointer) -> Any?) async throws -> T? {
        try await withCheckedThrowingContinuation { continuation in
            firestore.runTransaction(update) { @Sendable result, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: result as? T)
                }
            }
        }
    }

    private func boxReference(_ code: String) -> DocumentReference {
        firestore.collection("boxes").document(code)
    }

    private func contentReference(_ code: String) -> DocumentReference {
        boxReference(code).collection("content").document("main")
    }

    private func memoryReferences(_ code: String) -> [DocumentReference] {
        (0..<BoxContent.maxMemories).map { boxReference(code).collection("content").document("memory\($0)") }
    }

    private static func photo(in data: [String: Any]) -> Data? {
        (data["photoBase64"] as? String).flatMap { Data(base64Encoded: $0) }
    }

    func signIn() async throws -> String {
        if let user = auth.currentUser { return user.uid }
        return try await auth.signInAnonymously().user.uid
    }

    /// 時間切れと、Firebase のエラーの言い換えをまとめて行う
    func run<T: Sendable>(limit: Duration = .seconds(15), _ operation: @escaping @MainActor () async throws -> T) async throws -> T {
        do {
            return try await withTimeout(limit, operation)
        } catch {
            throw Self.translate(error)
        }
    }

    static func isPermissionDenied(_ error: any Error) -> Bool {
        let error = error as NSError
        return error.domain == FirestoreErrorDomain && error.code == FirestoreErrorCode.permissionDenied.rawValue
    }

    private static func translate(_ error: any Error) -> any Error {
        let error = error as NSError
        switch (error.domain, error.code) {
        case (FirestoreErrorDomain, FirestoreErrorCode.unavailable.rawValue),
             (FirestoreErrorDomain, FirestoreErrorCode.deadlineExceeded.rawValue),
             (AuthErrorDomain, AuthErrorCode.networkError.rawValue):
            return DeliveryError.offline
        default:
            return error
        }
    }
}

/// 時間内に終わらなければ `DeliveryError.offline` にする。
/// Firestore の処理は取り消せないので、終わるのを待たずに戻る
@MainActor
func withTimeout<T: Sendable>(_ limit: Duration, _ operation: @escaping @MainActor () async throws -> T) async throws -> T {
    let (stream, continuation) = AsyncThrowingStream.makeStream(of: T.self)
    let work = Task {
        do {
            continuation.yield(try await operation())
            continuation.finish()
        } catch {
            continuation.finish(throwing: error)
        }
    }
    let timer = Task {
        try await Task.sleep(for: limit)
        continuation.finish(throwing: DeliveryError.offline)
        work.cancel()
    }
    defer { timer.cancel() }
    for try await value in stream { return value }
    throw DeliveryError.offline
}
