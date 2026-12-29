import SwiftUI
import SwiftData

@main
struct TimeLoggerApp: App {
    init() {
        #if DEBUG
        // Keeps the iCloud development schema in step with the models (before the container exists).
        CloudSchema.initialize()
        if ScreenshotSeed.isRequested {
            ScreenshotSeed.run(in: AppStore.container.mainContext)
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .background(MacWindowLimit())
        }
        // Shared with the widgets, and synced through the iCloud container in the entitlements.
        .modelContainer(AppStore.container)
    }
}

/// Keeps the window from growing past a comfortable size on the Mac, where the one Today
/// column would otherwise float in a sea of empty space. iPhone and iPad are unaffected.
private struct MacWindowLimit: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView { LimitingView() }
    func updateUIView(_ uiView: UIView, context: Context) {}

    private final class LimitingView: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard ProcessInfo.processInfo.isiOSAppOnMac,
                  let restrictions = window?.windowScene?.sizeRestrictions else { return }
            restrictions.maximumSize = CGSize(width: 900, height: 1200)
        }
    }
}
