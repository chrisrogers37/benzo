import Foundation

/// A folder check can fail before any session can be read. Keep the same
/// recovery interlock while distinguishing unknown history from a known conflict.
enum RecoveryFolderIssue: LocalizedError, Equatable {
    case inaccessible, unexpectedType, differentOwner, permissions(UInt16)

    var errorDescription: String? {
        switch self {
        case .inaccessible: return "Benzo couldn’t inspect its recovery folder."
        case .unexpectedType: return "Benzo expected a recovery folder at this location."
        case .differentOwner: return "The recovery folder belongs to a different account."
        case .permissions(let mode):
            return "The recovery folder has permissions " + String(format: "%04o", Int(mode)) + ". Benzo requires 0700."
        }
    }
}

enum ControlState: Equatable {
    case checking
    case off
    case applying
    case activeVerified(Date)
    case restoring
    case recoveryRequired(String)

    var isActive: Bool {
        if case .activeVerified = self { return true }
        return false
    }

    var isBusy: Bool {
        switch self {
        case .checking, .applying, .restoring: return true
        default: return false
        }
    }

    var title: String {
        switch self {
        case .checking: return "Checking Settings"
        case .off: return "Settings Are Off"
        case .applying: return "Applying Settings"
        case .activeVerified: return "Settings Applied"
        case .restoring: return "Restoring Settings"
        case .recoveryRequired: return "Recovery Required"
        }
    }

    var message: String {
        switch self {
        case .checking: return "Checking your settings."
        case .off: return "Benzo is off."
        case .applying: return "Applying your selected settings."
        case .activeVerified: return "Your selected settings are applied."
        case .restoring: return "Restoring your previous settings."
        case .recoveryRequired(let reason): return reason
        }
    }
}

struct RecoveryConflict: Equatable, Identifiable {
    let cell: ManagedCell
    let original: Int
    let current: Int?
    let lastVerified: Int?
    var id: ManagedCell { cell }
}
