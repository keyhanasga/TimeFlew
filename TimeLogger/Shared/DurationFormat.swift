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

    /// A tighter form for big numbers in narrow rows: "0m", "<1m", "45m", "2h", "1h 15m".
    var compactDuration: String {
        if self < 1 {
            return String(localized: "0m", comment: "Zero duration, compact")
        }
        let totalMinutes = Int(self / 60)
        if totalMinutes < 1 {
            return String(localized: "<1m", comment: "Duration shorter than one minute, compact")
        }
        if totalMinutes < 60 {
            return String(localized: "\(totalMinutes)m", comment: "Duration in minutes, compact")
        }
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if minutes == 0 {
            return String(localized: "\(hours)h", comment: "Duration in whole hours, compact")
        }
        return String(localized: "\(hours)h \(minutes)m", comment: "Duration in hours and minutes, compact")
    }
}
