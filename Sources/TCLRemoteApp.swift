import SwiftUI

@main
struct TCLRemoteApp: App {
    @StateObject private var tv = TVConnectionManager()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(tv)
                .preferredColorScheme(.dark)
                .onChange(of: scenePhase) { newPhase in
                    if newPhase == .active {
                        tv.ensureConnected()
                    }
                }
        }
    }
}
