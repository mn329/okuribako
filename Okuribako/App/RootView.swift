import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            Tab("とどいた", systemImage: "tray.and.arrow.down.fill") {
                Text("とどいた箱")
            }
            Tab("つくった", systemImage: "paperplane.fill") {
                Text("つくった箱")
            }
        }
        .preferredColorScheme(.dark)
    }
}
