import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var appModel: NikiAppModel

    var body: some View {
        NikiShellView()
            .preferredColorScheme(.dark)
    }
}
