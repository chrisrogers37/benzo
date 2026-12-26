import Combine
import Foundation

@MainActor
final class BenzoViewModel: ObservableObject {
    static let sleepUnavailableReason = "Apply your selected settings before using Sleep Now."
    static let selectionEditBlockedReason = "Resolve the current session or recovery before changing settings."
    static let helperAccessRequiredReason = "Power access is needed to change settings. Open Power Access to complete setup."
    static let helperRecoveryReason = "Settings may still be changed. Power access is needed to restore them. Your recovery record is retained."
    static let helperReplacementBlockedReason = "Turn Benzo off and resolve any recovery before updating power access. If this copy cannot restore settings, use the previous Benzo release."
    static let helperRemovalBlockedReason = "Turn Benzo off and resolve any recovery before removing power access."
    static let helperSetupInProgressReason = "Finish power access setup before changing settings or quitting Benzo."
    static let quitInProgressReason = "Benzo is preparing to quit. Wait for restoration to finish."

    @Published private(set) var controlState: ControlState = .checking
    @Published private(set) var conflicts: [RecoveryConflict] = []
    var conflictsAreCurrent: Bool { dependencies.coordinator.conflictsAreCurrent }
    @Published private(set) var selectionAlreadyMatched = false
    @Published private(set) var unavailableSettings: [SleepSetting: String] = [:]
    @Published private(set) var executionUncertain = false
    @Published private(set) var hasSession = false
    @Published private(set) var frozenSettings: [SleepSetting]?
    @Published private(set) var capturedAt: Date?
    @Published private(set) var settingStates: [SleepSetting: Bool]
    @Published var launchAtLogin = false {
        didSet {
            guard isInitialized else { return }
            guard !isPreparingToQuit else {
                // @Published reenters didSet on assignment; suppress that nested
                // observer while putting the displayed preference back.
                isInitialized = false
                launchAtLogin = oldValue
                isInitialized = true
                return
            }
            updateLaunchAtLogin()
        }
    }
    @Published private(set) var helperReadiness: HelperReadiness = .checking
    @Published private(set) var isRefreshingHelper = false
    @Published private(set) var isPerformingHelperSetup = false
    @Published private(set) var isPreparingToQuit = false
    @Published private(set) var helperSetupError: String?
    @Published var showHelperSetup = false {
        didSet {
            if showHelperSetup {
                closeDiagnostics()
                cancelScheduledSleep()
            }
        }
    }
    @Published private(set) var sleepRemainingSeconds: Int?
    @Published private var timerCanceled = false
    var sleepMessage: String? {
        guard sleepRemainingSeconds == nil,
              !sleepAdmissionInProgress || dependencies.coordinator.sleepRequestInFlight else { return nil }
        return timerCanceled ? "Sleep timer canceled." : dependencies.coordinator.sleepMessage
    }
    @Published private(set) var sleepRequestInFlight = false
    @Published private(set) var supportsSleep = false
    @Published var errorMessage: String?

    enum Panel { case home, power, suggestions, preview, lastChange }
    @Published private(set) var reviewChanged = false
    @Published private(set) var lockedStartupReading: ProfileReading?
    // Freeze the exact proposal while the user reads it, including a detour
    // through access setup. A wake or other refresh must not replace it in place.
    private(set) var presentedReview: PowerReview?
    @Published var panel: Panel = .home {
        didSet {
            guard oldValue != panel else { return }
            presentedReview = panel == .preview ? proposedReview : nil
            if panel != .suggestions { reviewChanged = false }
        }
    }
    // Only the most recent sleep entry may return to Home. Discard the rest of
    // the report on Back and discard this entry when the popover closes.
    @Published private(set) var lastSleep: SleepSession?
    @Published var showDiagnostics = false {
        didSet { if !showDiagnostics { closeDiagnostics() } }
    }
    @Published private(set) var settingsSessionSummary = SettingsSessionSummary(phase: .checking)
    @Published private(set) var sleepData: DiagnosticState<SleepReadPayload> = .idle
    @Published private(set) var usbDevices: DiagnosticState<[USBDevice]> = .idle
    @Published private(set) var observedSettings: DiagnosticState<[ObservedSetting]> = .idle
    private(set) var observedSettingsDate: Date?
    private var diagnosticVisitActive = false
    private var diagnosticGeneration = 0
    private var sleepReadGeneration = 0
    private var refreshHelperAgain = false
    private var isInitialized = false
    private let dependencies: BenzoDependencies
    private let sleepCountdown: SleepCountdown
    private var sleepGeneration: UInt64 = 0
    private var sleepAdmissionInProgress = false
    private(set) var sleepTask: Task<Void, Never>?
    private(set) var startupTask: Task<Void, Never>?
    var onStateChange: ((ControlState) -> Void)?

    init(dependencies: BenzoDependencies, startupPolicy: BenzoStartupPolicy) {
        self.dependencies = dependencies
        sleepCountdown = SleepCountdown(scheduler: dependencies.sleepScheduler)
        let saved = dependencies.preferences.dictionary(forKey: BenzoPreferenceKey.settingStates) as? [String: Bool]
        settingStates = Dictionary(uniqueKeysWithValues: SleepSetting.allCases.map {
            ($0, saved?[$0.rawValue] ?? $0.defaultEnabled)
        })
        launchAtLogin = dependencies.loginItem.isEnabled
        isInitialized = true
        sleepCountdown.onChange = { [weak self] in self?.sleepRemainingSeconds = $0 }
        sleepCountdown.onFire = { [weak self] in self?.sleepNow() }
        dependencies.coordinator.onChange = { [weak self] in self?.publishControlState() }
        publishControlState()
        if startupPolicy == .automatic {
            startupTask = Task { [weak self] in
                guard let self else { return }
                await self.reconcile()
                // The folder guard can stop admission before the first profile read.
                // Keep this observation strictly separate from recovery and proposals.
                if self.needsRecovery && self.profiles == nil {
                    self.lockedStartupReading = try? await self.readProfiles()
                }
            }
        }
    }

    var isActive: Bool { controlState.isActive }
    var isLoadingDiagnostics: Bool { sleepData.isLoading || usbDevices.isLoading || observedSettings.isLoading }
    var isSelectionEditBlocked: Bool { controlState != .off || dependencies.coordinator.admitted || isPreparingToQuit }
    var activeCount: Int { frozenSettings?.count ?? selectedSettings.count }
    var hasHelperAccess: Bool { helperReadiness == .ready && !isPerformingHelperSetup && !isPreparingToQuit }
    // A pending operation or recovery issue has no safe two-position value.
    var powerSwitchPosition: Bool? {
        switch controlState {
        case .off: return false
        case .activeVerified: return true
        case .checking, .applying, .restoring, .recoveryRequired: return nil
        }
    }

    var canUsePowerSwitch: Bool {
        guard !showHelperSetup, !showDiagnostics, panel == .home || panel == .power,
              !isPreparingToQuit, !isPerformingHelperSetup, !sleepRequestInFlight,
              !dependencies.coordinator.admitted, let on = powerSwitchPosition else { return false }
        return on ? canRestore : !hasSession && !executionUncertain
    }

    func requestPower(_ on: Bool) async {
        guard canUsePowerSwitch, powerSwitchPosition == !on else { return }
        if !on {
            await revertToDefaults()
            return
        }
        // Turning on starts review. Only the confirmation button can apply.
        let origin = panel
        await refreshProfiles()
        guard canUsePowerSwitch, panel == origin, controlState == .off else { return }
        if profiles == nil { panel = .power }
        else { panel = proposedReview == nil ? .suggestions : .preview }
    }

    var canToggleMaster: Bool {
        !dependencies.coordinator.admitted && !sleepRequestInFlight && hasHelperAccess &&
            ((controlState == .off && activeCount > 0) || isActive)
    }
    var canRestore: Bool {
        !dependencies.coordinator.admitted && !sleepRequestInFlight && hasHelperAccess && hasSession &&
            !controlState.isBusy && !executionUncertain && conflicts.isEmpty
    }
    var canReplaceHelper: Bool {
        helperReadiness.supportsRepair && canChangeHelperInstallation
    }
    var canRemoveHelper: Bool {
        (helperReadiness == .ready || helperReadiness == .unavailable(.incompatible)) && canChangeHelperInstallation
    }
    var canBeginHelperSetup: Bool {
        folderIssue == nil && !dependencies.coordinator.admitted && !isPerformingHelperSetup && !isRefreshingHelper && !isPreparingToQuit
    }
    private var canChangeHelperInstallation: Bool {
        canBeginHelperSetup && controlState == .off && !hasSession && !executionUncertain && !sleepRequestInFlight
    }

    var needsSleepAccessUpdate: Bool { helperReadiness == .ready && !supportsSleep }
    private var sleepEligibility: Bool {
        helperReadiness == .ready && supportsSleep && controlState.isActive && hasSession &&
            !executionUncertain && conflicts.isEmpty && !isPerformingHelperSetup &&
            !isRefreshingHelper && !isPreparingToQuit && !showHelperSetup
    }
    var canSleep: Bool { sleepEligibility && !sleepRequestInFlight && dependencies.coordinator.canAdmitSleep }
    var sleepDisabledReason: String? {
        if sleepRequestInFlight { return "The sleep request is pending. Refresh recovery to check its result." }
        if isPreparingToQuit { return Self.quitInProgressReason }
        if isPerformingHelperSetup || showHelperSetup { return Self.helperSetupInProgressReason }
        if isRefreshingHelper { return "Wait for Power Access to finish checking." }
        if needsSleepAccessUpdate { return "Turn Benzo off, then use Update Power Access to enable Sleep Now for this Mac account." }
        if helperReadiness != .ready { return Self.helperAccessRequiredReason }
        if executionUncertain || !conflicts.isEmpty { return "Resolve recovery before using Sleep Now." }
        if !controlState.isActive { return Self.sleepUnavailableReason }
        return nil
    }

    func scheduleSleep(minutes: Int) {
        guard canSleep, SleepCountdown.presets.contains(minutes) else { return }
        sleepGeneration &+= 1
        timerCanceled = false
        sleepCountdown.start(minutes: minutes)
    }

    func cancelScheduledSleep() {
        sleepGeneration &+= 1
        let wasScheduled = sleepRemainingSeconds != nil
        sleepCountdown.cancel()
        if wasScheduled { timerCanceled = true }
    }

    func sleepNow() {
        guard canSleep else { errorMessage = sleepDisabledReason; return }
        cancelScheduledSleep()
        let generation = sleepGeneration
        sleepAdmissionInProgress = true
        sleepRequestInFlight = true
        timerCanceled = false
        sleepTask = Task { [weak self] in
            guard let self else { return }
            await self.dependencies.coordinator.requestSleep {
                self.sleepGeneration == generation && self.sleepEligibility
            }
            self.sleepAdmissionInProgress = false
            self.publishControlState()
        }
    }

    func systemWillSleep() { cancelScheduledSleep() }
    func systemDidWake() {
        cancelScheduledSleep()
        Task { [weak self] in
            guard let self else { return }
            await self.dependencies.coordinator.waitUntilIdle()
            await self.reconcile()
        }
    }

    // Eligibility is observed before a session is admitted. Stored choices are not proof of support.
    private var selectedSettings: [SleepSetting] {
        SleepSetting.allCases.filter { settingStates[$0] == true && unavailableSettings[$0] == nil }
    }

    func isSelected(_ setting: SleepSetting) -> Bool {
        if let frozenSettings { return frozenSettings.contains(setting) }
        return settingStates[setting] == true && unavailableSettings[setting] == nil
    }

    func refreshHelperReadiness() async {
        if isRefreshingHelper {
            refreshHelperAgain = true
            return
        }
        sleepGeneration &+= 1
        isRefreshingHelper = true
        defer {
            isRefreshingHelper = false
            if !sleepEligibility { cancelScheduledSleep() }
        }
        // Keep the previous observation visible while refreshing. The write
        // transport independently checks authority at admission. If an operation
        // settles during the read, check again after the older response arrives.
        repeat {
            refreshHelperAgain = false
            helperReadiness = await dependencies.helperSetup.refresh()
            supportsSleep = dependencies.helperSetup.supportsSleep
        } while refreshHelperAgain
    }

    func registerHelper() async {
        guard helperReadiness == .notInstalled || helperReadiness == .requiresApproval else { return }
        await performHelperSetup { try await self.dependencies.helperSetup.register() }
    }

    func authorizeCurrentAccount() async {
        guard helperReadiness == .needsOwnerAuthorization else { return }
        await performHelperSetup { try await self.dependencies.helperSetup.authorizeCurrentAccount() }
    }

    func replaceHelper() async {
        guard canReplaceHelper else { return }
        await performHelperSetup { try await self.dependencies.helperSetup.replace() }
    }

    func removeHelper() async {
        guard canRemoveHelper else { return }
        await performHelperSetup { try await self.dependencies.helperSetup.remove() }
    }

    func openHelperApprovalSettings() {
        guard helperReadiness == .requiresApproval, !isPerformingHelperSetup, !isPreparingToQuit else { return }
        dependencies.helperSetup.openApprovalSettings()
    }

    private func performHelperSetup(_ action: () async throws -> HelperReadiness) async {
        guard canBeginHelperSetup else { return }
        cancelScheduledSleep()
        isPerformingHelperSetup = true
        helperSetupError = nil
        defer { isPerformingHelperSetup = false }
        do { _ = try await action() }
        catch { helperSetupError = error.localizedDescription }
        // Setup returning successfully is not evidence that power access is ready.
        await refreshHelperReadiness()
    }

    func reconcile() async {
        selectionAlreadyMatched = false
        await dependencies.coordinator.reconcile()
        await refreshHelperReadiness()
    }

    private func requireHelperAccess() -> Bool {
        guard !isPreparingToQuit else {
            errorMessage = Self.quitInProgressReason
            return false
        }
        guard !isPerformingHelperSetup else {
            errorMessage = Self.helperSetupInProgressReason
            return false
        }
        guard hasHelperAccess else {
            errorMessage = hasSession ? Self.helperRecoveryReason : Self.helperAccessRequiredReason
            return false
        }
        return true
    }

    // Called only from the folder review. No admission, preference write,
    // privileged command, or mutation of the proposed settings.
    func earlierSettings() async -> EarlierSettingsReview? {
        guard folderIssue == .permissions(0o755), !hasSession, !executionUncertain,
              let reading = try? await readProfiles(), !Task.isCancelled,
              folderIssue == .permissions(0o755), !hasSession, !executionUncertain,
              let data = try? dependencies.readEarlierSettings() else { return nil }
        let flag = dependencies.preferences.object(forKey: BenzoPreferenceKey.isActive) as? NSNumber
        let active = flag.flatMap { CFGetTypeID($0) == CFBooleanGetTypeID() ? $0.boolValue : nil }
        return EarlierSettingsReview(data: data, reading: reading, active: active,
                                     rule: dependencies.observePermission())
    }

    var profiles: ProfileReading? { dependencies.coordinator.observedProfiles }
    func refreshProfiles() async { await dependencies.coordinator.refreshProfiles() }
    var proposedReview: PowerReview? { dependencies.coordinator.review(settings: selectedSettings) }
    func readProfiles() async throws -> ProfileReading { try await dependencies.coordinator.readProfiles() }

    // The app can only apply a reviewed proposal. Restoring an active session
    // is a separate action so a delayed click can never reverse its meaning.
    func confirmChanges(_ reviewed: PowerReview) async {
        guard panel == .preview, reviewed == presentedReview,
              controlState == .off, !dependencies.coordinator.admitted,
              !sleepRequestInFlight, !showHelperSetup, requireHelperAccess() else { return }
        errorMessage = nil
        guard reviewed == proposedReview else { return requestNewReview() }
        guard !reviewed.changes.isEmpty else {
            await reconcile()
            selectionAlreadyMatched = controlState == .off && reviewed == proposedReview
            return
        }
        await dependencies.coordinator.apply(review: reviewed)
        if panel == .preview && dependencies.coordinator.reviewChanged && controlState == .off {
            requestNewReview()
        }
        await refreshHelperReadiness()
    }

    private func requestNewReview() {
        panel = .suggestions
        reviewChanged = true
    }

    func toggleSetting(_ setting: SleepSetting) {
        guard !isPreparingToQuit else { errorMessage = Self.quitInProgressReason; return }
        guard dependencies.coordinator.mayEditSelections() else {
            errorMessage = Self.selectionEditBlockedReason
            return
        }
        guard unavailableSettings[setting] == nil else {
            errorMessage = unavailableSettings[setting]
            return
        }
        selectionAlreadyMatched = false
        reviewChanged = false
        settingStates[setting] = !(settingStates[setting] ?? false)
        dependencies.preferences.set(Dictionary(uniqueKeysWithValues: settingStates.map { ($0.key.rawValue, $0.value) }),
                                     forKey: BenzoPreferenceKey.settingStates)
        errorMessage = nil
    }

    func revertToDefaults() async {
        cancelScheduledSleep()
        guard !isPreparingToQuit else { errorMessage = Self.quitInProgressReason; return }
        if sleepAdmissionInProgress || dependencies.coordinator.sleepRequestInFlight {
            await dependencies.coordinator.waitUntilIdle()
            guard !isPreparingToQuit else { errorMessage = Self.quitInProgressReason; return }
        }
        errorMessage = nil
        guard !hasSession || requireHelperAccess() else { return }
        await dependencies.coordinator.restore()
        await refreshHelperReadiness()
    }

    func resolveConflict(_ conflict: RecoveryConflict, choice: ConflictChoice) async {
        guard conflictsAreCurrent, conflicts.contains(conflict) else { return }
        cancelScheduledSleep()
        guard !isPreparingToQuit else { errorMessage = Self.quitInProgressReason; return }
        if choice == .restoreOriginal, !requireHelperAccess() { return }
        await dependencies.coordinator.resolveConflict(conflict, choice: choice)
        await refreshHelperReadiness()
    }

    func prepareToQuit() async -> Bool {
        cancelScheduledSleep()
        guard !isPreparingToQuit else { return false }
        guard !isPerformingHelperSetup else {
            errorMessage = Self.helperSetupInProgressReason
            return false
        }
        // An operation already in flight remains owned by the coordinator.
        if !controlState.isBusy && hasSession && !requireHelperAccess() { return false }
        // Keep admission closed after the coordinator restores Off, through the
        // AppKit termination reply. A new apply or helper lifecycle action must
        // never race a successful quit decision across an actor suspension.
        isPreparingToQuit = true
        let mayQuit = await dependencies.coordinator.prepareToQuit()
        if !mayQuit {
            await refreshHelperReadiness()
            isPreparingToQuit = false
        }
        return mayQuit
    }

    // AppKit owns the terminateLater / Retry / Stay Open / Quit Anyway decision.
    func quit() { dependencies.terminate() }

    var folderIssue: RecoveryFolderIssue? { dependencies.coordinator.folderIssue }
    var changeStatus: String { folderIssue == nil ? settingsSessionSummary.status : "Unknown" }

    var needsRecovery: Bool {
        if case .recoveryRequired = controlState { return true }
        return false
    }

    func preparePopover(diagnostics: Bool) {
        showHelperSetup = false
        // If the folder failed validation before we could read any session,
        // show the locked status and read-only Diagnostics on the welcome screen.
        panel = (isActive || hasSession || (needsRecovery && folderIssue == nil)) ? .power : .home
        showDiagnostics = diagnostics
    }

    func returnFromDiagnostics() {
        if case .success(let report) = sleepData { lastSleep = report.sessions.first }
        showDiagnostics = false
        panel = .home
    }

    func popoverClosed() {
        selectionAlreadyMatched = false
        closeDiagnostics()
        lastSleep = nil
    }

    func loadDiagnostics() {
        guard !diagnosticVisitActive else { return }
        diagnosticVisitActive = true
        diagnosticGeneration += 1
        let generation = diagnosticGeneration
        usbDevices = .loading
        observedSettings = .loading
        refreshSleepHistory()
        let dependencies = self.dependencies
        dependencies.runInBackground { [weak self] in
            let result = await dependencies.fetchUSBDevices()
            dependencies.runOnMain {
                guard let self, self.diagnosticGeneration == generation else { return }
                self.usbDevices = DiagnosticState(result)
            }
        }
        dependencies.runInBackground { [weak self] in
            let result = await dependencies.readObservedSettings()
            let readAt = Date()
            dependencies.runOnMain {
                guard let self, self.diagnosticGeneration == generation else { return }
                if case .success = result { self.observedSettingsDate = readAt }
                self.observedSettings = DiagnosticState(result)
            }
        }
    }

    func closeDiagnostics() {
        guard diagnosticVisitActive else { return }
        diagnosticVisitActive = false
        diagnosticGeneration += 1
        sleepReadGeneration += 1
        sleepData = .idle
        usbDevices = .idle
        observedSettingsDate = nil
        observedSettings = .idle
    }

    func refreshSleepHistory() {
        guard diagnosticVisitActive, !sleepData.isLoading else { return }
        sleepReadGeneration += 1
        let generation = sleepReadGeneration
        lastSleep = nil
        sleepData = .loading
        let dependencies = self.dependencies
        dependencies.runInBackground { [weak self] in
            let result = await dependencies.fetchSleepData()
            dependencies.runOnMain {
                guard let self, self.sleepReadGeneration == generation else { return }
                self.sleepData = DiagnosticState(result)
            }
        }
    }

    private func publishControlState() {
        controlState = dependencies.coordinator.state
        if isActive || (needsRecovery && (folderIssue == nil || dependencies.coordinator.hasSession ||
                                          panel == .suggestions || panel == .preview)) {
            panel = .power
        }
        conflicts = dependencies.coordinator.conflicts
        unavailableSettings = dependencies.coordinator.unavailable
        executionUncertain = dependencies.coordinator.executionUncertain
        hasSession = dependencies.coordinator.hasSession
        frozenSettings = dependencies.coordinator.frozenSettings
        capturedAt = dependencies.coordinator.capturedAt
        settingsSessionSummary = dependencies.coordinator.settingsSessionSummary
        sleepRequestInFlight = sleepAdmissionInProgress || dependencies.coordinator.sleepRequestInFlight
        if panel == .preview, controlState == .off, !dependencies.coordinator.admitted,
           presentedReview != proposedReview {
            requestNewReview()
        }
        if controlState == .applying { timerCanceled = false }
        if !sleepEligibility && !sleepAdmissionInProgress { cancelScheduledSleep() }
        onStateChange?(controlState)
    }

    private func updateLaunchAtLogin() {
        do {
            if launchAtLogin { try dependencies.loginItem.register() }
            else { try dependencies.loginItem.unregister() }
        } catch {
            errorMessage = "Failed to update launch at login: \(error.localizedDescription)"
        }
    }
}

/// Untrusted, display-only history. No source identity or change ownership is
/// available in the older flat format, even when every comparable value matches.
struct EarlierSettingsReview {
    let saved: [ManagedKey: Int]
    let reading: ProfileReading
    let active: Bool?
    let rule: PermissionObservation

    init?(data: Data, reading: ProfileReading, active: Bool?, rule: PermissionObservation) {
        struct Flat: Decodable { let values: [String: String]; let capturedAt: Double }
        guard data.count <= 65_536, let backup = try? JSONDecoder().decode(Flat.self, from: data),
              backup.capturedAt.isFinite, backup.capturedAt >= 0 else { return nil }
        // A decoder can collapse duplicate object keys. Count all structural
        // separators outside JSON strings, including unknown outer fields.
        var fields = 0, quoted = false, escaped = false
        for byte in data {
            if escaped { escaped = false }
            else if quoted && byte == 92 { escaped = true }
            else if byte == 34 { quoted.toggle() }
            else if !quoted && byte == 58 { fields += 1 }
        }
        guard fields == backup.values.count + 2 else { return nil }
        var values: [ManagedKey: Int] = [:]
        for key in ManagedKey.allCases {
            guard let raw = backup.values[key.rawValue] else { continue }
            guard let value = Int(raw), String(value) == raw, key.isValid(value) else { return nil }
            values[key] = value
        }
        guard !values.isEmpty else { return nil }
        self.saved = values
        self.reading = reading
        self.active = active
        self.rule = rule
    }

    func comparable(_ source: PowerProfile) -> Int {
        saved.keys.filter { reading.snapshot.value(for: .init(profile: source, key: $0)) != nil }.count
    }

    func matches(_ source: PowerProfile) -> Int {
        saved.filter { reading.snapshot.value(for: .init(profile: source, key: $0.key)) == $0.value }.count
    }

    var allSavedMatch: Bool { reading.snapshot.profiles.allSatisfy { matches($0) == saved.count } }
    var hasDifferences: Bool { reading.snapshot.profiles.contains { matches($0) < comparable($0) } }
}
