import SwiftUI

@main
struct StudioXRApp: App {
    @StateObject private var settings = XRSettings()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
                .statusBar(hidden: true)
                .onAppear {
                    // 생방송 중 화면 꺼짐 방지
                    UIApplication.shared.isIdleTimerDisabled = true
                }
        }
    }
}
