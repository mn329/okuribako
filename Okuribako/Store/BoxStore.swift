import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class BoxStore {
    enum ImportResult: Equatable {
        case added(UUID), duplicate(UUID)
    }

    private(set) var boxes: [Box] = []
    /// 一覧を読めたか。読めるまでは保存しない。箱は端末にしか無いので、空の一覧で上書きすると戻せない
    @ObservationIgnored private var isLoaded = false

    /// 送信中の箱
    private var uploads: [UUID: Task<String, any Error>] = [:]

    @ObservationIgnored private let persistence: BoxPersistence
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let processPhoto: @Sendable (Data) async throws -> ProcessedPhoto
    @ObservationIgnored private let processMemory: @Sendable (Data) async throws -> ProcessedMemory
    @ObservationIgnored private let delivery: (any BoxDelivery)?
    /// 一覧を読めたときと、変わったあとに呼ばれる
    @ObservationIgnored private let onChange: ([Box]) -> Void
    @ObservationIgnored private let logger = Logger(subsystem: "com.mn329.okuribako", category: "store")

    init(
        persistence: BoxPersistence,
        defaults: UserDefaults,
        now: @escaping () -> Date,
        processPhoto: @escaping @Sendable (Data) async throws -> ProcessedPhoto = ImageProcessor.process,
        processMemory: @escaping @Sendable (Data) async throws -> ProcessedMemory = ImageProcessor.processMemory,
        delivery: (any BoxDelivery)? = nil,
        onChange: @escaping ([Box]) -> Void = { _ in }
    ) {
        self.persistence = persistence
        self.defaults = defaults
        self.now = now
        self.processPhoto = processPhoto
        self.processMemory = processMemory
        self.delivery = delivery
        self.onChange = onChange
        do { try loadIfNeeded() } catch { logger.error("一覧をまだ読めません: \(error)") }
    }

    /// ロック中に起こされたときなど、起動時に読めなかった一覧を読み直す
    func loadIfNeeded() throws {
        guard !isLoaded else { return }
        boxes = try persistence.load()
        isLoaded = true
        onChange(boxes)
    }

    func seedIfNeeded() {
        guard !defaults.bool(forKey: "didSeed") else { return }
        let today = Calendar.current.startOfDay(for: now())
        let samples = [
            Box(
                title: "サンプルの箱",
                message: "開けてくれてありがとう。大切な日に、こんなふうにメッセージが届きます。",
                openDate: today, color: .red, origin: .received, createdAt: now()
            ),
            Box(
                title: "3日後のおたのしみ",
                message: "待っていてくれてありがとう。",
                openDate: Calendar.current.date(byAdding: .day, value: 3, to: today)!,
                color: .green, origin: .received, createdAt: now()
            ),
        ]
        do {
            try loadIfNeeded()
            try commit(boxes + samples)
            defaults.set(true, forKey: "didSeed")
        } catch {
            logger.error("サンプルを保存できません: \(error)")
        }
    }

    func memoryURLs(for box: Box) -> [URL] {
        (box.memoryFileNames ?? []).map(persistence.photoURL)
    }

    func add(_ box: Box, photo: ProcessedPhoto?, memories: [Data] = []) throws {
        try loadIfNeeded()
        var box = box
        if let photo {
            let names = try persistence.writePhoto(photo, id: box.id)
            box.photoFileName = names.photo
            box.thumbFileName = names.thumb
        }
        if !memories.isEmpty { box.memoryFileNames = try persistence.writeMemories(memories, id: box.id) }
        try commit(boxes + [box])
    }

    /// 送った箱は、先にサーバーから消す。通信できなければ、やり直せるように端末側も残す
    func delete(_ box: Box) async throws {
        try loadIfNeeded()
        guard !isSending(box) else { throw DeliveryError.sending }
        // 画面が持っている箱は、送る前の古い状態かもしれない
        let box = boxes.first { $0.id == box.id } ?? box
        var isLeftOnServer = false
        if box.origin == .created, let code = box.shareCode ?? box.pendingShareCode {
            guard let delivery else { throw DeliveryError.unavailable }
            do {
                try await delivery.delete(code: code)
            } catch DeliveryError.notFound {
                // もう消えている
            } catch DeliveryError.notOwner {
                // 匿名 ID を失うと二度と消せないので、端末からは消して伝える
                // 送信が終わっていないコードなら、他の人の箱に当たっただけ
                isLeftOnServer = box.shareCode != nil
            }
        }
        try commit(boxes.filter { $0.id != box.id })
        try persistence.deletePhotos(of: box)
        if isLeftOnServer { throw DeliveryError.notOwner }
    }

    func markOpened(_ box: Box) throws {
        try update(box.id) { $0.openedAt = $0.openedAt ?? now() }
    }

    func markDelivered(_ box: Box, to friendID: String) throws {
        try update(box.id) { $0.deliveredTo = ($0.deliveredTo ?? []).filter { $0 != friendID } + [friendID] }
    }

    /// コードで届いた箱を通報して、一覧から消す
    func report(_ box: Box, reason: ReportReason) async throws {
        guard let delivery, let code = box.shareCode else { throw DeliveryError.unavailable }
        try await delivery.report(.box(code: code), reason: reason)
        try await delete(box)
    }

    /// サーバーの箱が消えたあと。作った箱は残し、また送れるようにする
    func forgetSent(_ code: String) throws {
        try loadIfNeeded()
        try commit(boxes.map { box in
            guard box.origin == .created, (box.shareCode ?? box.pendingShareCode) == code else { return box }
            var box = box
            box.shareCode = nil
            box.pendingShareCode = nil
            box.deliveredTo = nil
            return box
        })
    }

    func photoURL(for box: Box, thumbnail: Bool) -> URL? {
        (thumbnail ? box.thumbFileName : box.photoFileName).map(persistence.photoURL)
    }

    // MARK: - ファイルでの受け渡し

    func exportFile(_ box: Box) throws -> Data {
        let photo = try photoURL(for: box, thumbnail: false).map { try Data(contentsOf: $0) }
        return try OkuribakoFile(box: box, photoJPEG: photo, memories: memoryData(of: box)).encoded()
    }

    func importFile(_ data: Data) async throws -> ImportResult {
        try loadIfNeeded()
        let file = try OkuribakoFile.decode(data)
        if let existing = received(where: { $0.sourceID == file.id }) { return .duplicate(existing.id) }
        var photo: ProcessedPhoto?
        if let jpeg = file.photoJPEG { photo = try await processPhoto(jpeg) }
        let memories = try await receivedMemories(file.memories ?? [])
        // 写真の処理中に同じファイルがもう一度開かれた場合
        if let existing = received(where: { $0.sourceID == file.id }) { return .duplicate(existing.id) }
        let box = Box(
            title: file.title, message: file.message, openDate: file.openDate, color: file.color,
            origin: .received, createdAt: now(), sourceID: file.id, letter: file.letter
        )
        try add(box, photo: photo, memories: memories)
        return .added(box.id)
    }

    // MARK: - コードでの受け渡し

    var canDeliverByCode: Bool { delivery != nil }

    var isSendingAny: Bool { !uploads.isEmpty }

    func isSending(_ box: Box) -> Bool { uploads[box.id] != nil }

    /// 送ってコードを返す。送信済みなら同じコードを、送信中ならその結果を返す
    func send(_ box: Box) async throws -> String {
        if let code = boxes.first(where: { $0.id == box.id })?.shareCode { return code }
        if let upload = uploads[box.id] { return try await upload.value }
        // 画面を閉じても、最後まで送ってコードを残す
        let upload = Task { try await self.upload(box.id) }
        uploads[box.id] = upload
        defer { uploads[box.id] = nil }
        return try await upload.value
    }

    private func upload(_ id: UUID) async throws -> String {
        guard let delivery else { throw DeliveryError.unavailable }
        while true {
            guard let box = boxes.first(where: { $0.id == id }) else { throw DeliveryError.notFound }
            let photo = try photoURL(for: box, thumbnail: false).map { try Data(contentsOf: $0) }
            let content = BoxContent(message: box.message, photoJPEG: photo, memories: try memoryData(of: box), letter: box.letter)
            let code = box.pendingShareCode ?? ShareCode.generate()
            try update(id) { $0.pendingShareCode = code }
            do {
                try await delivery.send(box, content: content, code: code)
            } catch DeliveryError.codeTaken {
                try update(id) { $0.pendingShareCode = nil }
                continue
            } catch DeliveryError.tooLarge {
                // 送る前に断られたので、サーバーには何も無い
                try update(id) { $0.pendingShareCode = nil }
                throw DeliveryError.tooLarge
            }
            try update(id) {
                $0.shareCode = code
                $0.pendingShareCode = nil
            }
            return code
        }
    }

    /// 箱の外側だけを受け取る。中身は開けるときに取りに行く
    func receive(code: String, from senderName: String? = nil) async throws -> ImportResult {
        try loadIfNeeded()
        guard let delivery else { throw DeliveryError.unavailable }
        if let existing = received(where: { $0.shareCode == code }) { return .duplicate(existing.id) }
        var box = try await delivery.receive(code: code)
        box.senderName = senderName
        if let existing = received(where: { $0.shareCode == code }) { return .duplicate(existing.id) }
        try add(box, photo: nil)
        return .added(box.id)
    }

    /// 中身が未取得なら、取得して保存する
    func prepareForOpening(_ box: Box) async throws -> Box {
        guard var prepared = boxes.first(where: { $0.id == box.id }), !prepared.isContentFetched else { return box }
        guard let delivery else { throw DeliveryError.unavailable }
        let content = try await delivery.fetchContent(for: prepared)
        prepared.message = content.message
        prepared.letter = content.letter
        if let jpeg = content.photoJPEG {
            let names = try persistence.writePhoto(try await processPhoto(jpeg), id: box.id)
            prepared.photoFileName = names.photo
            prepared.thumbFileName = names.thumb
        }
        let memories = try await receivedMemories(content.memories)
        if !memories.isEmpty { prepared.memoryFileNames = try persistence.writeMemories(memories, id: box.id) }
        prepared.isContentFetched = true
        try update(box.id) { $0 = prepared }
        return prepared
    }

    // MARK: -

    private func memoryData(of box: Box) throws -> [Data] {
        try memoryURLs(for: box).map { try Data(contentsOf: $0) }
    }

    /// 届いた写真も、大きさと枚数を確かめてから保存する
    private func receivedMemories(_ memories: [Data]) async throws -> [Data] {
        var processed: [Data] = []
        for jpeg in memories.prefix(BoxContent.maxMemories) { processed.append(try await processMemory(jpeg).jpeg) }
        return processed
    }

    private func received(where matches: (Box) -> Bool) -> Box? {
        boxes.first { $0.origin == .received && matches($0) }
    }

    private func update(_ id: UUID, _ change: (inout Box) -> Void) throws {
        guard let index = boxes.firstIndex(where: { $0.id == id }) else { return }
        var updated = boxes
        change(&updated[index])
        try commit(updated)
    }

    /// 保存できたときだけ画面の状態を変える
    private func commit(_ updated: [Box]) throws {
        try persistence.save(updated)
        boxes = updated
        onChange(updated)
    }
}
