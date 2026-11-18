import SwiftUI

@main
struct ShieldApp: App {
    @StateObject private var model = ShieldModel()

    var body: some Scene {
        WindowGroup("Shield") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 560, minHeight: 560)
                .task { await model.refreshStates() }
        }
        .windowResizability(.contentSize)
    }
}
