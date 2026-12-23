import FirebaseFirestore
import Foundation

/// フレンドの情報を Firestore に置く。だれが何を書けるかは `firebase/firestore.rules` で守る
extension FirestoreDelivery: FriendService {
    func publish(_ profile: Profile) async throws {
        try await run { [self] in
            let me = try await signIn(), person = person(me)
            let codes = firestore.collection("friendCodes"), handles = firestore.collection("handles"), directory = firestore.collection("directory")
            let taken = try await transact(returning: String.self) { transaction, errorPointer in
                let previous: String?
                do {
                    let code = try transaction.getDocument(codes.document(profile.code))
                    if code.exists, code.data()?["ownerUid"] as? String != me { return "code" }
                    if let handle = profile.handle {
                        let existing = try transaction.getDocument(handles.document(handle))
                        if existing.exists, existing.data()?["ownerUid"] as? String != me { return "handle" }
                    }
                    // 返事が途切れて端末が知らない ID も手放せるように、サーバーの記録を見る
                    previous = try transaction.getDocument(person).data()?["handle"] as? String
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
                if let previous, previous != profile.handle {
                    transaction.deleteDocument(handles.document(previous))
                    transaction.deleteDocument(directory.document(previous))
                }
                let owner = ["ownerUid": me, "name": profile.name]
                transaction.setData(owner, forDocument: codes.document(profile.code))
                var data: [String: Any] = ["name": profile.name, "code": profile.code]
                if let handle = profile.handle {
                    data["handle"] = handle
                    data["isListed"] = profile.isListed == true
                    transaction.setData(owner, forDocument: handles.document(handle))
                    if profile.isListed == true {
                        transaction.setData(["ownerUid": me, "name": profile.name, "grams": UserID.grams(handle)], forDocument: directory.document(handle))
                    } else {
                        transaction.deleteDocument(directory.document(handle))
                    }
                }
                transaction.setData(data, forDocument: person)
                return ""
            }
            switch taken {
            case "code": throw DeliveryError.codeTaken
            case "handle": throw FriendError.handleTaken
            default: break
            }
        }
    }

    func profile() async throws -> Profile? {
        try await run { [self] in
            let data = try await person(try await signIn()).getDocument(source: .server).data()
            guard let name = data?["name"] as? String, let code = data?["code"] as? String else { return nil }
            return Profile(name: name, code: code, handle: data?["handle"] as? String, isListed: data?["isListed"] as? Bool)
        }
    }

    func addDevice(_ token: String) async throws {
        try await run { [self] in
            let device = person(try await signIn()).collection("devices").document(token)
            try await write { $0.setData(["updatedAt": FieldValue.serverTimestamp()], forDocument: device) }
        }
    }

    func removeDevice(_ token: String) async throws {
        try await run(limit: .seconds(5)) { [self] in
            let device = person(try await signIn()).collection("devices").document(token)
            try await write { $0.deleteDocument(device) }
        }
    }

    func publish(_ card: ProfileCard) async throws {
        try await run { [self] in
            let mine = cardReference(try await signIn())
            try await write { transaction in
                var data: [String: Any] = [:]
                if let bio = card.bio { data["bio"] = bio }
                if let icon = card.icon { data["icon"] = icon }
                transaction.setData(data, forDocument: mine)
            }
        }
    }

    func myCard() async throws -> ProfileCard {
        try await run { [self] in
            let me = try await signIn()
            return try await card(of: me) ?? ProfileCard()
        }
    }

    func cards(of ids: [String]) async throws -> [String: ProfileCard] {
        try await run { [self] in
            _ = try await signIn()
            var cards: [String: ProfileCard] = [:]
            for id in ids { cards[id] = try await card(of: id) }
            return cards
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

    func block(_ friend: Friend) async throws {
        try await run { [self] in
            let me = try await signIn(), mine = friendReference(of: me, friend.id)
            let received = requestReference(to: me, from: friend.id)
            let asked = requestReference(to: friend.id, from: me), sent = sentReference(from: me, to: friend.id)
            try await write {
                // via は 8 文字と決まっている。コードを知らない相手なので、代わりの言葉を入れる
                $0.setData(["name": friend.name, "via": "blocking", "blocked": true], forDocument: mine)
                for reference in [received, asked, sent] { $0.deleteDocument(reference) }
            }
        }
    }

    func report(_ target: ReportTarget, reason: ReportReason) async throws {
        try await run { [self] in
            let me = try await signIn()
            let kind: String, id: String, owner: String?
            switch target {
            case .person(let person): (kind, id, owner) = ("person", person, nil)
            case .box(let code):
                // 送り主が箱を消しても、だれの箱だったか分かるようにする
                let box = try await firestore.collection("boxes").document(code).getDocument(source: .server).data()
                (kind, id, owner) = ("box", code, box?["ownerUid"] as? String)
            }
            let report = firestore.collection("reports").document("\(me)_\(id)")
            try await write {
                var data: [String: Any] = [
                    "reporterUid": me, "kind": kind, "target": id, "reason": reason.rawValue, "createdAt": FieldValue.serverTimestamp(),
                ]
                data["owner"] = owner
                $0.setData(data, forDocument: report)
            }
        }
    }

    func friends() async throws -> [Friend] { try await friends(blocked: false) }

    func blocked() async throws -> [Friend] { try await friends(blocked: true) }

    private func friends(blocked: Bool) async throws -> [Friend] {
        try await run { [self] in
            let me = try await signIn()
            return try await person(me).collection("friends").getDocuments(source: .server).documents.compactMap { document in
                let data = document.data()
                guard data["blocked"] as? Bool == blocked, let name = data["name"] as? String else { return nil }
                return Friend(id: document.documentID, name: name)
            }
        }
    }

    func notify(_ friend: Friend, boxCode: String) async throws {
        try await run { [self] in
            let me = try await signIn(), reference = person(friend.id).collection("inbox").document(boxCode)
            let box = try await firestore.collection("boxes").document(boxCode).getDocument(source: .server).data()
            if let owner = box?["ownerUid"] as? String, owner != me { throw FriendError.notMyBox }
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

    func leave(_ profile: Profile) async throws {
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
            let requests = try await person(me).collection("requests").getDocuments(source: .server).documents
            let sent = try await person(me).collection("sent").getDocuments(source: .server).documents
            let devices = try await person(me).collection("devices").getDocuments(source: .server).documents
            for request in sent {
                let theirs = requestReference(to: request.documentID, from: me)
                try await write { $0.deleteDocument(theirs) }
            }
            for reference in (friends + inbox + requests + sent + devices).map(\.reference) { try await write { $0.deleteDocument(reference) } }
            // 途中で切れてもやり直せるように、コードは最後に消す
            let saved = try await person(me).getDocument(source: .server).data()?["handle"] as? String
            var references: [DocumentReference] = []
            for handle in Set([saved, profile.handle].compactMap { $0 }) {
                references += [firestore.collection("directory").document(handle), firestore.collection("handles").document(handle)]
            }
            references += [cardReference(me), person(me), firestore.collection("friendCodes").document(profile.code)]
            for reference in references {
                do {
                    try await write { $0.deleteDocument(reference) }
                } catch where Self.isPermissionDenied(error) {
                    // ログイン情報を失ったあとなど、端末に残っていた登録が、いまの利用者のものではない
                }
            }
        }
    }

    // MARK: - 検索と申請

    func search(_ query: String) async throws -> [FoundUser] {
        try await run { [self] in
            let me = try await signIn()
            let matches = firestore.collection("directory").whereField("grams", arrayContains: query).limit(to: 10)
            return try await matches.getDocuments(source: .server).documents.compactMap { document in
                let data = document.data()
                guard let id = data["ownerUid"] as? String, id != me, let name = data["name"] as? String else { return nil }
                return FoundUser(id: id, handle: document.documentID, name: name)
            }
        }
    }

    func request(_ friend: Friend, myName: String) async throws {
        try await run { [self] in
            let me = try await signIn(), mine = friendReference(of: me, friend.id)
            let theirs = requestReference(to: friend.id, from: me), sent = sentReference(from: me, to: friend.id)
            // 自分が外していた記録が残っていると、相手が承認できない
            let isBlocked = try await mine.getDocument(source: .server).data()?["blocked"] as? Bool == true
            do {
                try await write {
                    if isBlocked { $0.deleteDocument(mine) }
                    $0.setData(["name": myName], forDocument: theirs)
                    $0.setData(["name": friend.name], forDocument: sent)
                }
            } catch where Self.isPermissionDenied(error) {
                // 相手の一覧には残っているので、自分が戻せば済む
                guard isBlocked else { throw FriendError.refused }
                try await refusable { try await self.write { $0.updateData(["blocked": false], forDocument: mine) } }
            }
        }
    }

    func requests() async throws -> [Friend] { try await people(in: "requests") }

    func sentRequests() async throws -> [Friend] { try await people(in: "sent") }

    func approve(_ friend: Friend, myName: String) async throws {
        try await run { [self] in
            let me = try await signIn()
            let mine = friendReference(of: me, friend.id), theirs = friendReference(of: friend.id, me)
            let request = requestReference(to: me, from: friend.id)
            try await refusable {
                try await self.write {
                    $0.setData(["name": friend.name, "via": "approval", "blocked": false], forDocument: mine)
                    $0.setData(["name": myName, "via": "approval", "blocked": false], forDocument: theirs)
                    $0.deleteDocument(request)
                }
            }
        }
    }

    func decline(_ friend: Friend) async throws {
        try await run { [self] in
            let request = requestReference(to: try await signIn(), from: friend.id)
            try await write { $0.deleteDocument(request) }
        }
    }

    func cancelRequest(to friend: Friend) async throws {
        try await run { [self] in
            let me = try await signIn()
            let request = requestReference(to: friend.id, from: me), sent = sentReference(from: me, to: friend.id)
            try await write {
                $0.deleteDocument(request)
                $0.deleteDocument(sent)
            }
        }
    }

    // MARK: -

    private func person(_ id: String) -> DocumentReference {
        firestore.collection("people").document(id)
    }

    private func cardReference(_ id: String) -> DocumentReference {
        firestore.collection("profiles").document(id)
    }

    private func card(of id: String) async throws -> ProfileCard? {
        let document = try await cardReference(id).getDocument(source: .server)
        return document.data().map { ProfileCard(bio: $0["bio"] as? String, icon: $0["icon"] as? Data) }
    }

    private func friendReference(of owner: String, _ friend: String) -> DocumentReference {
        person(owner).collection("friends").document(friend)
    }

    private func requestReference(to id: String, from me: String) -> DocumentReference {
        person(id).collection("requests").document(me)
    }

    private func sentReference(from me: String, to id: String) -> DocumentReference {
        person(me).collection("sent").document(id)
    }

    private func people(in collection: String) async throws -> [Friend] {
        try await run { [self] in
            try await person(try await signIn()).collection(collection).getDocuments(source: .server).documents.compactMap { document in
                (document.data()["name"] as? String).map { Friend(id: document.documentID, name: $0) }
            }
        }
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
