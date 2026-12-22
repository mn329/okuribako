import SwiftUI

struct OpenBoxView: View {
    let box: Box
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button("閉じる", systemImage: "xmark") { dismiss() }
    }
}
