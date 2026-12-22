import CoreTransferable
import UniformTypeIdentifiers

extension UTType {
    static let okuribako = UTType(exportedAs: "com.mn329.okuribako", conformingTo: .json)
}

/// 共有シートに渡す `.okuribako` ファイル
struct BoxFileTransfer: Transferable {
    var title: String
    var data: Data

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .okuribako) { file in
            SentTransferredFile(try file.write())
        }
    }

    private func write() throws -> URL {
        let name = title.components(separatedBy: CharacterSet(charactersIn: "/:\\\n")).joined(separator: " ")
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: "\(name).okuribako")
        try data.write(to: url)
        return url
    }
}
