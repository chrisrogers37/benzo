import Foundation

struct SettingsSessionSummary: Equatable {
    enum Phase: Equatable {
        case checking, applying, restoring, none, active, resolved, needsReview
    }

    enum Request: Equatable {
        case pending, sent, failed, notRun, unknown
    }

    struct Setting: Equatable, Identifiable {
        let cell: ManagedCell
        let original: Int
        let recorded: Int?
        var id: ManagedCell { cell }
    }

    let phase: Phase
    let date: Date?
    let settings: [Setting]
    let sleepRequest: Request?

    init(phase: Phase, date: Date? = nil, settings: [Setting] = [], sleepRequest: Request? = nil) {
        self.phase = phase
        self.date = date
        self.settings = settings
        self.sleepRequest = sleepRequest
    }
}

extension SettingsSessionSummary {
    /// An observation can match an original even if someone else put it back.
    var status: String {
        switch phase {
        case .checking: return "Checking settings…"
        case .applying: return "Applying settings…"
        case .restoring: return "Restoring settings…"
        case .none: return "No changes recorded"
        case .active: return "Settings applied"
        case .needsReview: return "Review required"
        case .resolved:
            guard !settings.isEmpty else { return "No changes recorded" }
            guard settings.allSatisfy({ $0.recorded != nil }) else { return "Incomplete record" }
            guard settings.allSatisfy({ $0.recorded == $0.original }) else { return "Recorded differences" }
            return settings.count == 1 ? "1 value matches original" : "\(settings.count) values match originals"
        }
    }
}
