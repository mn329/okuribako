import Foundation

enum ShareCode {
    static func normalize(_ input: String) -> String? {
        input.uppercased().replacing("-", with: "")
    }

    static func display(_ code: String) -> String {
        "\(code.prefix(4))-\(code.dropFirst(4))"
    }
}
