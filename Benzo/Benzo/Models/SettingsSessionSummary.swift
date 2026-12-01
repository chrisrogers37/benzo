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
