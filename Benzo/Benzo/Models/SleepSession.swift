import Foundation

struct ReportedWake {
    enum Kind {
        case fullWake
        case darkWake
    }

    let date: Date
    let kind: Kind
    let reason: String?
    let battery: Int?
    let pairedSleepID: UUID?
}

struct SleepSession: Identifiable {
    let id = UUID()
    let sleepTime: Date
    let batteryAtSleep: Int?
    var wake: ReportedWake?

    var wakeTime: Date? { wake?.date }
    var batteryAtWake: Int? { wake?.battery }
    var wakeReason: String? { wake?.reason }

    var duration: TimeInterval? {
        wakeTime?.timeIntervalSince(sleepTime)
    }

    var batteryDelta: Int? {
        guard let s = batteryAtSleep, let w = batteryAtWake else { return nil }
        return w - s
    }

    var formattedDuration: String? {
        guard let duration else { return nil }
        let hours = Int(duration) / 3600
        let minutes = (Int(duration) % 3600) / 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        return "\(minutes)m"
    }
}

extension SleepSession {
    /// An independent wake event or a DarkWake is never a duration endpoint.
    var pairedWake: ReportedWake? {
        guard let wake, wake.kind == .fullWake, wake.pairedSleepID == id,
              wake.date > sleepTime else { return nil }
        return wake
    }
}

extension ReportedWake {
    var displayReason: String {
        switch reason {
        case "EC.LidOpen", "LidOpen": return "Lid opened"
        case .some(let text) where !text.isEmpty: return text
        default: return "Not reported"
        }
    }
}
