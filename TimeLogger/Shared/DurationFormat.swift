import Foundation

extension TimeInterval {
    /// The one duration format used everywhere in the app:
    /// "0 min", "<1 min", "45 min", "2 hr", "1 hr 15 min".
    var shortDuration: String {
        if self < 1 {
            return String(localized: "0 min", comment: "Zero duration, e.g. nothing logged yet")
        }
        let totalMinutes = Int(self / 60)
        if totalMinutes < 1 {
            return String(localized: "<1 min", comment: "Duration shorter than one minute")
        }
        if totalMinutes < 60 {
            return String(localized: "\(totalMinutes) min", comment: "Duration in minutes, under an hour")
        }
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if minutes == 0 {
            return String(localized: "\(hours) hr", comment: "Duration in whole hours")
        }
        return String(localized: "\(hours) hr \(minutes) min", comment: "Duration in hours and minutes")
    }
}
