import SwiftUI
import WidgetKit

@main
struct TimeFlewWidgetsBundle: WidgetBundle {
    var body: some Widget {
        NowWidget()
        LockScreenWidget()
        TimerLiveActivity()
    }
}
