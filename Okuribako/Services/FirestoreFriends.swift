import FirebaseFirestore
import Foundation

/// フレンドの情報を Firestore に置く。だれが何を書けるかは `firebase/firestore.rules` で守る
extension FirestoreDelivery: FriendService {
    func register(name: String, code: String) async throws {
        try await run { [self] in
            let me = try await signIn(), reference = firestore.collection("friendCodes").document(code)
            let isMine = try await transact { transaction, errorPointer in
                do {
                    let existing = try transaction.getDocument(reference)
                    if existing.exists, existing.data()?["ownerUid"] as? String != me { return false }
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
                transaction.setData(["ownerUid": me, "name": name], forDocument: reference)
                return true
            }
            guard isMine else { throw DeliveryError.codeTaken }
        }
    }

    func rename(to name: String, for friends: [Friend]) async throws {
        try await run { [self] in
            let me = try await signIn()
            for friend in friends {
                // 相手が外していたり、やめていたりしたら直せないので、残りを続ける
                do {
                    try await write { [reference = friendReference(of: friend.id, me)] in $0.updateData(["name": name], forDocument: reference) }
                } catch where Self.isPermissionDenied(error) || Self.isMissing(error) {}
            }
        }
    }

    func lookup(code: String) async throws -> Friend {
        try await run { [self] in
            _ = try await signIn()
            let data = try await firestore.collection("friendCodes").document(code).getDocument(source: .server).data()
            guard let id = data?["ownerUid"] as? String, let name = data?["name"] as? String else { throw FriendError.notFound }
            return Friend(id: id, name: name)
        }
    }

    func add(_ friend: Friend, code: String, myName: String) async throws {
        try await run { [self] in
            let me = try await signIn()
            let mine = friendReference(of: me, friend.id), theirs = friendReference(of: friend.id, me)
            try await refusable {
                try await self.write {
                    $0.setData(["name": friend.name, "via": code, "blocked": false], forDocument: mine)
                    $0.setData(["name": myName, "via": code, "blocked": false], forDocument: theirs)
                }
            }
        }
    }

    func remove(_ friend: Friend) async throws {
        try await run { [self] in
            let reference = friendReference(of: try await signIn(), friend.id)
            // 相手がフレンド機能をやめて、もう消えていることもある
            do {
                try await write { $0.updateData(["blocked": true], forDocument: reference) }
            } catch where Self.isMissing(error) {}
        }
    }

    func friends() async throws -> [Friend] {
        try await run { [self] in
            let me = try await signIn()
            return try await person(me).collection("friends").getDocuments(source: .server).documents.compactMap { document in
                let data = document.data()
                guard data["blocked"] as? Bool == false, let name = data["name"] as? String else { return nil }
                return Friend(id: document.documentID, name: name)
            }
        }
    }

    func notify(_ friend: Friend, boxCode: String) async throws {
        try await run { [self] in
            let me = try await signIn(), reference = person(friend.id).collection("inbox").document(boxCode)
            try await refusable { try await self.write { $0.setData(["from": me], forDocument: reference) } }
        }
    }

    func inbox() async throws -> [InboxItem] {
        try await run { [self] in
            let me = try await signIn()
            return try await person(me).collection("inbox").getDocuments(source: .server).documents.compactMap { document in
                (document.data()["from"] as? String).map { InboxItem(code: document.documentID, from: $0) }
            }
        }
    }

    func clear(_ item: InboxItem) async throws {
        try await run { [self] in
            let reference = person(try await signIn()).collection("inbox").document(item.code)
            try await write { $0.deleteDocument(reference) }
        }
    }

    func leave(code: String) async throws {
        try await run(limit: .seconds(60)) { [self] in
            let me = try await signIn()
            let friends = try await person(me).collection("friends").getDocuments(source: .server).documents
            for friend in friends {
                let theirs = friendReference(of: friend.documentID, me)
                do {
                    try await write { $0.deleteDocument(theirs) }
                } catch where Self.isPermissionDenied(error) {
                    // 相手がこちらを外している。その記録は相手のもの
                }
            }
            let inbox = try await person(me).collection("inbox").getDocuments(source: .server).documents
            for reference in (friends + inbox).map(\.reference) { try await write { $0.deleteDocument(reference) } }
            // 途中で切れてもやり直せるように、コードは最後に消す
            let reference = firestore.collection("friendCodes").document(code)
            try await write { $0.deleteDocument(reference) }
        }
    }

    // MARK: -

    private func person(_ id: String) -> DocumentReference {
        firestore.collection("people").document(id)
    }

    private func friendReference(of owner: String, _ friend: String) -> DocumentReference {
        person(owner).collection("friends").document(friend)
    }

    /// 通信できないときに溜めて後から送らないよう、書くだけでもトランザクションを使う
    private func write(_ changes: @escaping @Sendable (Transaction) -> Void) async throws {
        _ = try await transact { transaction, _ in
            changes(transaction)
            return true
        }
    }

    private func refusable(_ operation: () async throws -> Void) async throws {
        do { try await operation() } catch where Self.isPermissionDenied(error) { throw FriendError.refused }
    }

    private static func isMissing(_ error: any Error) -> Bool {
        let error = error as NSError
        return error.domain == FirestoreErrorDomain
            && [FirestoreErrorCode.notFound.rawValue, FirestoreErrorCode.failedPrecondition.rawValue].contains(error.code)
    }
}
