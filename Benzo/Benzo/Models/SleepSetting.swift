import Foundation

enum SleepSetting: String, CaseIterable, Identifiable {
    case hibernateMode
    case disablePowerNap
    case disableProximityWake
    case disableNetworkWake
    case disableTcpKeepAlive

    var id: String { rawValue }

    var label: String {
        switch self {
        case .hibernateMode: return "Hibernate Mode"
        case .disablePowerNap: return "Disable Power Nap"
        case .disableTcpKeepAlive: return "Disable TCP Keep-Alive"
        case .disableProximityWake: return "Disable Proximity Wake"
        case .disableNetworkWake: return "Disable Network Wake"
        }
    }

    var description: String {
        switch self {
        case .hibernateMode: return "Save memory to disk and turn off standby and automatic power-off. Waking can take longer."
        case .disablePowerNap: return "Reduce background updates during sleep. Mail and other updates may wait."
        case .disableTcpKeepAlive: return "Stop maintaining network connections during sleep. This may affect Find My."
        case .disableProximityWake: return "Ignore wake requests from nearby devices. Some features may respond later."
        case .disableNetworkWake: return "Prevent network requests from waking this Mac for shared services. Remote access may have to wait."
        }
    }

    // Initial suggestions only. They never describe or change the Mac's state.
    var defaultEnabled: Bool { self == .disablePowerNap || self == .disableNetworkWake }

    /// The pmset key-value pairs to set when this setting is enabled
    var pmsetCommands: [(key: String, value: String)] {
        switch self {
        case .hibernateMode:
            return [("hibernatemode", "25"), ("standby", "0"), ("autopoweroff", "0")]
        case .disablePowerNap:
            return [("powernap", "0")]
        case .disableTcpKeepAlive:
            return [("tcpkeepalive", "0")]
        case .disableProximityWake:
            return [("proximitywake", "0")]
        case .disableNetworkWake:
            return [("womp", "0")]
        }
    }

    /// All pmset keys this setting touches (used for backup/restore)
    var pmsetKeys: [String] {
        pmsetCommands.map(\.key)
    }
}
