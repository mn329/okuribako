import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class BoxStore {
    enum ImportResult: Equatable {
        case added(UUID), duplicate(UUID)
    }

    private(set) var boxes: [Box]

    @ObservationIgnored private let persistence: BoxPersistence
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let processPhoto: @Sendable (Data) async throws -> ProcessedPhoto
    @ObservationIgnored private let delivery: (any BoxDelivery)?
    @ObservationIgnored private let logger = Logger(subsystem: "com.mn329.okuribako", category: "store")

    init(
        persistence: BoxPersistence,
        defaults: UserDefaults,
        now: @escaping () -> Date,
        processPhoto: @escaping @Sendable (Data) async throws -> ProcessedPhoto = ImageProcessor.process,
        delivery: (any BoxDelivery)? = nil
    ) {
        self.persistence = persistence
        self.defaults = defaults
        self.now = now
        self.processPhoto = processPhoto
        self.delivery = delivery
        do {
            boxes = try persistence.load()
        } catch {
            boxes = []
            logger.error("一覧を読めないため退避します: \(error)")
            try? persistence.setAsideUnreadableIndex()
        }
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
            try commit(boxes + samples)
            defaults.set(true, forKey: "didSeed")
        } catch {
            logger.error("サンプルを保存できません: \(error)")
        }
    }

    func add(_ box: Box, photo: ProcessedPhoto?) throws {
        var box = box
        if let photo {
            let names = try persistence.writePhoto(photo, id: box.id)
            box.photoFileName = names.photo
            box.thumbFileName = names.thumb
        }
        try commit(boxes + [box])
    }

    /// 送った箱は、先にサーバーから消す。通信できなければ、やり直せるように端末側も残す
    func delete(_ box: Box) async throws {
        var isLeftOnServer = false
        if box.origin == .created, let code = box.shareCode {
            guard let delivery else { throw DeliveryError.unavailable }
            do {
                try await delivery.delete(code: code)
            } catch DeliveryError.notFound {
                // もう消えている
            } catch DeliveryError.notOwner {
                // 匿名 ID を失うと二度と消せないので、端末からは消して伝える
                isLeftOnServer = true
            }
        }
        try commit(boxes.filter { $0.id != box.id })
        try persistence.deletePhotos(of: box)
        if isLeftOnServer { throw DeliveryError.notOwner }
    }

    func markOpened(_ box: Box) throws {
        try update(box.id) { $0.openedAt = $0.openedAt ?? now() }
    }

    func photoURL(for box: Box, thumbnail: Bool) -> URL? {
        (thumbnail ? box.thumbFileName : box.photoFileName).map(persistence.photoURL)
    }

    // MARK: - ファイルでの受け渡し

    func exportFile(_ box: Box) throws -> Data {
        let photo = try photoURL(for: box, thumbnail: false).map { try Data(contentsOf: $0) }
        return try OkuribakoFile(box: box, photoJPEG: photo).encoded()
    }

    func importFile(_ data: Data) async throws -> ImportResult {
        let file = try OkuribakoFile.decode(data)
        if let existing = received(where: { $0.sourceID == file.id }) { return .duplicate(existing.id) }
        var photo: ProcessedPhoto?
        if let jpeg = file.photoJPEG { photo = try await processPhoto(jpeg) }
        // 写真の処理中に同じファイルがもう一度開かれた場合
        if let existing = received(where: { $0.sourceID == file.id }) { return .duplicate(existing.id) }
        let box = Box(
            title: file.title, message: file.message, openDate: file.openDate, color: file.color,
            origin: .received, createdAt: now(), sourceID: file.id
        )
        try add(box, photo: photo)
        return .added(box.id)
    }

    // MARK: - コードでの受け渡し

    var canDeliverByCode: Bool { delivery != nil }

    /// 送ってコードを返す。送信済みなら同じコードを返す
    func send(_ box: Box) async throws -> String {
        if let code = boxes.first(where: { $0.id == box.id })?.shareCode { return code }
        guard let delivery else { throw DeliveryError.unavailable }
        let photo = try photoURL(for: box, thumbnail: false).map { try Data(contentsOf: $0) }
        let code = try await delivery.send(box, content: BoxContent(message: box.message, photoJPEG: photo))
        try update(box.id) { $0.shareCode = code }
        return code
    }

    /// 箱の外側だけを受け取る。中身は開けるときに取りに行く
    func receive(code: String) async throws -> ImportResult {
        guard let delivery else { throw DeliveryError.unavailable }
        if let existing = received(where: { $0.shareCode == code }) { return .duplicate(existing.id) }
        let box = try await delivery.receive(code: code)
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
        if let jpeg = content.photoJPEG {
            let names = try persistence.writePhoto(try await processPhoto(jpeg), id: box.id)
            prepared.photoFileName = names.photo
            prepared.thumbFileName = names.thumb
        }
        prepared.isContentFetched = true
        try update(box.id) { $0 = prepared }
        return prepared
    }

    // MARK: -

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
    }
}
