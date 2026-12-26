import Darwin
import Foundation
import XCTest

@MainActor
final class SleepAppTests: XCTestCase {
    private func activeHarness() async -> (FakeDependencies, BenzoViewModel) {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        await harness.coordinator.apply(settings: [.disablePowerNap])
        XCTAssertTrue(viewModel.canSleep)
        return (harness, viewModel)
    }

    func testWelcomeAndLastChangeHaveNoImplicitDiagnosticOrPowerActions() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel(startupPolicy: .manual)
        viewModel.preparePopover(diagnostics: false)
        XCTAssertEqual(viewModel.panel, .home)
        XCTAssertFalse(viewModel.canToggleMaster)
        XCTAssertFalse(viewModel.canSleep)
        XCTAssertEqual(harness.transport.captureCalls, 0)

        harness.helperSetup.readiness = .notInstalled
        await viewModel.reconcile()
        viewModel.panel = .power
        XCTAssertFalse(viewModel.canToggleMaster)
        viewModel.panel = .lastChange
        XCTAssertEqual(viewModel.settingsSessionSummary.status, "No changes recorded")
        viewModel.popoverClosed()

        XCTAssertTrue(harness.backgroundQueue.isEmpty)
        XCTAssertEqual(harness.diagnosticCalls, 0)
        XCTAssertTrue(harness.transport.writes.isEmpty)
        XCTAssertTrue(harness.login.calls.isEmpty)
        XCTAssertTrue(harness.preferences.writes.isEmpty)
        XCTAssertEqual(harness.helperSetup.calls, ["refresh"])
    }

    func testReturnedReportLivesOnlyWithinAnExplicitPopoverVisit() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        let start = Date(timeIntervalSinceReferenceDate: 0)
        var last = SleepSession(sleepTime: start, batteryAtSleep: nil)
        last.wake = ReportedWake(date: start.addingTimeInterval(27_900), kind: .fullWake,
                                 reason: "EC.LidOpen", battery: nil, pairedSleepID: last.id)
        let earlier = SleepSession(sleepTime: start.addingTimeInterval(-3600), batteryAtSleep: nil)
        harness.sleepResult = .success(.init(sessions: [last, earlier], lastWake: last.wake))
        viewModel.preparePopover(diagnostics: true)
        XCTAssertTrue(viewModel.showDiagnostics)
        viewModel.loadDiagnostics()
        await harness.runBackgroundQueue()
        harness.runMainQueue()
        XCTAssertNil(viewModel.lastSleep)
        viewModel.returnFromDiagnostics()
        XCTAssertFalse(viewModel.showDiagnostics)
        XCTAssertEqual(viewModel.panel, .home)
        XCTAssertEqual(viewModel.lastSleep?.id, last.id)
        XCTAssertEqual(viewModel.lastSleep?.pairedWake?.displayReason, "Lid opened")
        XCTAssertEqual(viewModel.lastSleep?.formattedDuration, "7h 45m")
        guard case .idle = viewModel.sleepData, case .idle = viewModel.usbDevices,
              case .idle = viewModel.observedSettings else { return XCTFail("Full diagnostics retained") }
        XCTAssertEqual(harness.diagnosticCalls, 3)
        viewModel.popoverClosed()
        XCTAssertNil(viewModel.lastSleep)
        viewModel.preparePopover(diagnostics: true)
        viewModel.loadDiagnostics()
        await harness.runBackgroundQueue()
        viewModel.popoverClosed()
        harness.runMainQueue()
        viewModel.returnFromDiagnostics()
        XCTAssertNil(viewModel.lastSleep)
    }

    func testNewReadDropsPriorSummaryEvenWhenResultFailedOrEmpty() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        let session = SleepSession(sleepTime: Date(timeIntervalSinceReferenceDate: 0), batteryAtSleep: nil)
        for result: Result<SleepReadPayload, DiagnosticReadError> in [
            .success(.init(sessions: [session], lastWake: nil)),
            .failure(.malformedFormat),
            .success(.init(sessions: [], lastWake: nil))
        ] {
            harness.sleepResult = result
            viewModel.showDiagnostics = true
            viewModel.loadDiagnostics()
            XCTAssertNil(viewModel.lastSleep)
            await harness.runBackgroundQueue()
            harness.runMainQueue()
            viewModel.returnFromDiagnostics()
            let expected = try? result.get().sessions.first?.id
            XCTAssertEqual(viewModel.lastSleep?.id, expected)
        }
    }

    func testHomeDoesNotPairIndependentOrMaintenanceWake() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        var session = SleepSession(sleepTime: start, batteryAtSleep: nil)
        for (kind, id, seconds): (ReportedWake.Kind, UUID?, TimeInterval) in [
            (.fullWake, nil, 60), (.fullWake, UUID(), 60), (.darkWake, session.id, 60),
            (.fullWake, session.id, 0), (.fullWake, session.id, -30)
        ] {
            session.wake = ReportedWake(date: start.addingTimeInterval(seconds), kind: kind,
                                        reason: "RTC", battery: nil, pairedSleepID: id)
            XCTAssertNil(session.pairedWake)
        }
    }

    func testOpeningWithATimerOrRecoveryPrioritizesPowerWithoutDispatching() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        await viewModel.toggleMaster()
        viewModel.scheduleSleep(minutes: 15)
        viewModel.popoverClosed()
        harness.scheduler.advance(seconds: 28)
        viewModel.preparePopover(diagnostics: false)
        XCTAssertEqual(viewModel.panel, .power)
        XCTAssertEqual(viewModel.sleepRemainingSeconds, 872)

        viewModel.preparePopover(diagnostics: true)
        XCTAssertTrue(viewModel.showDiagnostics)
        viewModel.returnFromDiagnostics()
        XCTAssertEqual(viewModel.panel, .home)
        XCTAssertEqual(viewModel.sleepRemainingSeconds, 872)

        harness.transport.values["hibernatemode"] = 0
        await viewModel.reconcile()
        viewModel.popoverClosed()
        viewModel.preparePopover(diagnostics: false)
        XCTAssertTrue(viewModel.needsRecovery)
        XCTAssertEqual(viewModel.panel, .power)
        XCTAssertFalse(viewModel.canToggleMaster)
        XCTAssertFalse(viewModel.canSleep)
        XCTAssertNil(viewModel.sleepRemainingSeconds)
        XCTAssertTrue(harness.transport.sleepRequests.isEmpty)
    }

    func testFailedRecoveryRefreshRetainsEvidenceWithoutOfferingStaleChoices() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        await viewModel.toggleMaster()
        harness.transport.values["hibernatemode"] = 0
        await viewModel.reconcile()
        let prior = viewModel.conflicts
        guard let conflict = prior.first else { return XCTFail("Expected a conflict") }
        XCTAssertTrue(viewModel.conflictsAreCurrent)
        let writes = harness.transport.writes

        harness.transport.captureError = RecoveryEvidenceError.invalid("Could not read power settings.")
        await viewModel.reconcile()
        XCTAssertTrue(viewModel.needsRecovery)
        XCTAssertEqual(viewModel.controlState.message, "Could not read power settings.")
        XCTAssertFalse(viewModel.conflictsAreCurrent)
        XCTAssertEqual(viewModel.conflicts, prior)
        XCTAssertFalse(viewModel.canRestore)
        XCTAssertFalse(viewModel.canSleep)

        harness.transport.captureError = nil
        await viewModel.resolveConflict(conflict, choice: .restoreOriginal)
        await viewModel.resolveConflict(conflict, choice: .keepCurrent)
        XCTAssertFalse(viewModel.conflictsAreCurrent)
        await viewModel.reconcile()
        XCTAssertTrue(viewModel.conflictsAreCurrent)
        XCTAssertEqual(viewModel.conflicts, prior)
        XCTAssertEqual(harness.transport.writes, writes)
    }

    func testSleepUpgradeAllowsSettingsAndNoOpOnlyAppearsAfterSuccessfulReadback() async {
        let harness = FakeDependencies()
        harness.transport.values = ["powernap": 0, "womp": 0]
        harness.helperSetup.supportsSleep = false
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        XCTAssertTrue(viewModel.needsSleepAccessUpdate)
        XCTAssertTrue(viewModel.canReplaceHelper)
        XCTAssertTrue(viewModel.canToggleMaster)
        XCTAssertFalse(viewModel.selectionAlreadyMatched)
        await viewModel.toggleMaster()
        XCTAssertEqual(viewModel.controlState, .off)
        XCTAssertTrue(viewModel.selectionAlreadyMatched)
        XCTAssertTrue(harness.transport.writes.isEmpty)

        viewModel.toggleSetting(.disableNetworkWake)
        XCTAssertFalse(viewModel.selectionAlreadyMatched)
        harness.transport.captureError = RecoveryEvidenceError.invalid("Read failed.")
        await viewModel.toggleMaster()
        XCTAssertTrue(viewModel.needsRecovery)
        XCTAssertFalse(viewModel.selectionAlreadyMatched)
        XCTAssertTrue(harness.transport.writes.isEmpty)
    }

    func testCancelFromHomeKeepsActiveSettingsAndReportsCancellation() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        await viewModel.toggleMaster()
        viewModel.scheduleSleep(minutes: 5)
        viewModel.panel = .home
        viewModel.cancelScheduledSleep()
        harness.scheduler.advance(seconds: 301)
        XCTAssertNil(viewModel.sleepRemainingSeconds)
        XCTAssertEqual(viewModel.sleepMessage, "Sleep timer canceled.")
        XCTAssertTrue(viewModel.isActive)
        XCTAssertEqual(viewModel.panel, .home)
        XCTAssertTrue(harness.transport.sleepRequests.isEmpty)
    }

    func testReviewedConflictMustMatchBothReadsBeforeKeepOrRestore() async {
        for choice in [ConflictChoice.keepCurrent, .restoreOriginal] {
            for read in [1, 2] {
                let harness = FakeDependencies()
                let viewModel = harness.makeViewModel()
                await viewModel.reconcile()
                await viewModel.toggleMaster()
                harness.transport.values["hibernatemode"] = 0
                await viewModel.reconcile()
                guard let reviewed = viewModel.conflicts.first else { return XCTFail("Expected a conflict") }
                let originalEvidence = harness.store.journal
                let writes = harness.transport.writes
                let target = harness.transport.captureCalls + read
                harness.transport.beforeCapture = { [unowned harness] in
                    if harness.transport.captureCalls == target {
                        // Even a return to the original cannot release ownership
                        // as a side effect of a decision about a different value.
                        harness.transport.values["hibernatemode"] = read == 1 ? 3 : 25
                    }
                }
                await viewModel.resolveConflict(reviewed, choice: choice)
                XCTAssertEqual(harness.transport.captureCalls, target)
                XCTAssertTrue(viewModel.needsRecovery)
                XCTAssertFalse(viewModel.conflictsAreCurrent)
                XCTAssertEqual(viewModel.conflicts, [reviewed])
                XCTAssertEqual(harness.store.journal, originalEvidence)
                XCTAssertNil(harness.store.receipt)
                XCTAssertEqual(harness.transport.writes, writes)
            }
        }
    }

    func testApplyPreflightBlocksHelperChangesDuringTransientOff() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        let target = harness.transport.captureCalls + 2
        var checked = false
        harness.transport.beforeCapture = { [unowned harness, unowned viewModel] in
            guard harness.transport.captureCalls == target else { return }
            checked = true
            XCTAssertEqual(viewModel.controlState, .off)
            XCTAssertFalse(viewModel.canBeginHelperSetup)
            XCTAssertFalse(viewModel.canReplaceHelper)
            XCTAssertFalse(viewModel.canRemoveHelper)
            XCTAssertFalse(viewModel.canToggleMaster)
            XCTAssertTrue(viewModel.isSelectionEditBlocked)
            await viewModel.replaceHelper()
            await viewModel.removeHelper()
            XCTAssertEqual(harness.helperSetup.calls, ["refresh"])
        }
        await viewModel.toggleMaster()
        XCTAssertTrue(checked)
        XCTAssertTrue(viewModel.isActive)
        await viewModel.toggleMaster()
        XCTAssertTrue(viewModel.canReplaceHelper)
        XCTAssertTrue(viewModel.canRemoveHelper)
    }

    func testSleepFeedbackCannotLeakIntoANewSettingsSession() async {
        let (harness, viewModel) = await activeHarness()
        viewModel.sleepNow()
        await viewModel.sleepTask?.value
        XCTAssertTrue(viewModel.sleepMessage?.contains("Physical sleep is not verified") == true)
        await viewModel.toggleMaster()
        await viewModel.toggleMaster()
        XCTAssertTrue(viewModel.isActive)
        XCTAssertNil(viewModel.sleepMessage)
        await viewModel.reconcile()
        XCTAssertNil(viewModel.settingsSessionSummary.sleepRequest)
        XCTAssertNil(viewModel.sleepMessage)
        XCTAssertEqual(harness.transport.sleepRequests.count, 1)
    }

    func testFailedEvidenceRefreshClearsOldSleepFeedback() async {
        let (harness, viewModel) = await activeHarness()
        viewModel.sleepNow()
        await viewModel.sleepTask?.value
        XCTAssertEqual(viewModel.settingsSessionSummary.sleepRequest, .sent)
        harness.transport.captureError = RecoveryEvidenceError.invalid("Read failed.")
        await viewModel.reconcile()
        XCTAssertTrue(viewModel.needsRecovery)
        XCTAssertEqual(viewModel.controlState.message, "Read failed.")
        XCTAssertNil(viewModel.sleepMessage)
        XCTAssertEqual(viewModel.settingsSessionSummary.sleepRequest, .unknown)
    }

    func testSleepRecapHidesPreviousOutcomeDuringEvidenceRefresh() async {
        let (harness, viewModel) = await activeHarness()
        await harness.coordinator.requestSleep { true }
        XCTAssertEqual(viewModel.settingsSessionSummary.sleepRequest, .sent)

        harness.store.sleepIntent = nil
        var checkedDuringRead = false
        harness.transport.beforeCapture = {
            checkedDuringRead = true
            XCTAssertNil(viewModel.sleepMessage)
            XCTAssertNil(viewModel.settingsSessionSummary.sleepRequest)
        }
        await harness.coordinator.reconcile()
        XCTAssertTrue(checkedDuringRead)
        XCTAssertNil(viewModel.sleepMessage)
        XCTAssertNotEqual(viewModel.settingsSessionSummary.sleepRequest, .sent)
    }

    func testSettingsRecapShowsActiveAndClosedNetworkWakeObservations() async {
        let harness = FakeDependencies()
        _ = harness.makeViewModel()
        let coordinator = harness.coordinator!
        XCTAssertEqual(coordinator.settingsSessionSummary, .init(phase: .checking))
        await coordinator.reconcile()
        XCTAssertEqual(coordinator.settingsSessionSummary, .init(phase: .none))

        await coordinator.apply(settings: [.disableNetworkWake])
        let active = coordinator.settingsSessionSummary
        let networkWake = ManagedCell(profile: .ac, key: .womp)
        XCTAssertEqual(active.phase, .active)
        XCTAssertNotNil(active.date)
        XCTAssertEqual(active.settings, [.init(cell: networkWake, original: 1, recorded: 0)])

        await coordinator.restore()
        let closed = coordinator.settingsSessionSummary
        XCTAssertEqual(closed.phase, .resolved)
        XCTAssertEqual(closed.status, "1 value matches original")
        XCTAssertEqual(closed.date, harness.store.receipt?.resolvedAt)
        XCTAssertEqual(closed.settings, [.init(cell: networkWake, original: 1, recorded: 1)])

        harness.transport.values["womp"] = 0
        await coordinator.reconcile()
        XCTAssertEqual(coordinator.settingsSessionSummary, closed)

        // A matching proposal must not replace the last real change with an empty session.
        let commits = harness.store.journalCommits
        await coordinator.apply(settings: [.disableNetworkWake])
        XCTAssertEqual(harness.store.journalCommits, commits)
        XCTAssertEqual(coordinator.settingsSessionSummary, closed)
    }

    func testSettingsRecapUsesRecordedKeepCurrentAlongsideRestoredCells() async {
        let harness = FakeDependencies()
        _ = harness.makeViewModel()
        let coordinator = harness.coordinator!
        await coordinator.apply(settings: [.hibernateMode, .disableNetworkWake])
        harness.transport.values["hibernatemode"] = 0
        await coordinator.reconcile()
        XCTAssertEqual(coordinator.settingsSessionSummary, .init(phase: .needsReview))

        let hibernate = ManagedCell(profile: .ac, key: .hibernatemode)
        guard let reviewed = coordinator.conflicts.first else { return XCTFail("Expected a conflict") }
        await coordinator.resolveConflict(reviewed, choice: .keepCurrent)
        harness.transport.values["hibernatemode"] = 3
        await coordinator.restore()
        let closed = coordinator.settingsSessionSummary
        XCTAssertEqual(closed.phase, .resolved)
        XCTAssertEqual(closed.status, "Recorded differences")
        XCTAssertEqual(closed.settings.first { $0.cell == hibernate },
                       .init(cell: hibernate, original: 3, recorded: 0))
        XCTAssertEqual(closed.settings.first { $0.cell.key == .womp }?.recorded, 1)

        harness.store.journal?.cells[0].observed = nil
        await coordinator.reconcile()
        XCTAssertEqual(coordinator.settingsSessionSummary, .init(phase: .needsReview))
    }

    func testSettingsRecapShowsLatestSleepAttemptAcrossRetryAndRelaunch() async {
        let (harness, _) = await activeHarness()
        let coordinator = harness.coordinator!
        await coordinator.requestSleep { true }
        XCTAssertEqual(coordinator.settingsSessionSummary.sleepRequest, .sent)
        let oldSuccess = harness.store.sleepIntent

        harness.transport.beforePrepareSleep = {
            XCTAssertEqual(coordinator.settingsSessionSummary.sleepRequest, .pending)
        }
        harness.transport.sleepOutcome = .completed(exitStatus: 1)
        await coordinator.requestSleep { true }
        XCTAssertEqual(coordinator.settingsSessionSummary.sleepRequest, .failed)
        let latest = harness.store.sleepIntent

        harness.store.sleepIntent = oldSuccess
        await coordinator.reconcile()
        XCTAssertEqual(coordinator.settingsSessionSummary.sleepRequest, .unknown)
        await coordinator.reconcile()
        XCTAssertEqual(coordinator.settingsSessionSummary.sleepRequest, .unknown)

        harness.store.sleepIntent = nil
        await coordinator.reconcile()
        XCTAssertEqual(coordinator.settingsSessionSummary.sleepRequest, .unknown)

        harness.store.sleepIntent = latest
        _ = harness.makeViewModel()
        await harness.coordinator.reconcile()
        XCTAssertEqual(harness.coordinator.settingsSessionSummary.sleepRequest, .failed)
        await harness.coordinator.restore()
        XCTAssertEqual(harness.coordinator.settingsSessionSummary.sleepRequest, .failed)
        await harness.coordinator.apply(settings: [.disablePowerNap])
        XCTAssertEqual(harness.coordinator.settingsSessionSummary.phase, .active)
        XCTAssertNil(harness.coordinator.settingsSessionSummary.sleepRequest)
    }

    func testSleepRecapReportsNotRunAndHidesCorruptLoad() async {
        let (harness, _) = await activeHarness()
        let coordinator = harness.coordinator!
        harness.transport.sleepOutcome = .notExecuted(reason: "The request expired.")
        await coordinator.requestSleep { true }
        XCTAssertEqual(coordinator.settingsSessionSummary.sleepRequest, .notRun)

        harness.store.sleepIntent?.schema = 0
        await coordinator.reconcile()
        XCTAssertEqual(coordinator.settingsSessionSummary, .init(phase: .needsReview, sleepRequest: .unknown))
    }

    func testSleepRecapKeepsTerminalPersistenceFailureUnknown() async {
        let (harness, _) = await activeHarness()
        let coordinator = harness.coordinator!
        harness.transport.beforeSendSleep = {
            harness.store.sleepCommitError = RecoveryEvidenceError.invalid("Injected terminal persistence failure")
        }
        await coordinator.requestSleep { true }
        XCTAssertEqual(coordinator.settingsSessionSummary, .init(phase: .needsReview, sleepRequest: .unknown))
        XCTAssertEqual(harness.transport.sleepAcks, 0)
    }

    func testAllPresetsFireOnceAndNeverPersistSchedulingState() {
        for minutes in SleepCountdown.presets {
            let scheduler = FakeSleepScheduler()
            let countdown = SleepCountdown(scheduler: scheduler)
            var fires = 0
            countdown.onFire = { fires += 1 }
            countdown.start(minutes: minutes)
            XCTAssertEqual(countdown.remainingSeconds, minutes * 60)
            scheduler.advance(seconds: minutes * 60 - 1)
            XCTAssertEqual(fires, 0)
            scheduler.advance(seconds: 1)
            XCTAssertEqual(fires, 1)
            XCTAssertNil(countdown.remainingSeconds)
            scheduler.advance(seconds: 10)
            XCTAssertEqual(fires, 1)
        }
    }

    func testCancelAndReplacementRejectAlreadyQueuedCallbacks() {
        let scheduler = FakeSleepScheduler()
        let countdown = SleepCountdown(scheduler: scheduler)
        var fires = 0
        countdown.onFire = { fires += 1 }
        countdown.start(minutes: 5)
        let stale = scheduler.callbacks[0].action
        countdown.start(minutes: 15)
        stale()
        XCTAssertEqual(countdown.remainingSeconds, 900)
        countdown.cancel()
        scheduler.callbacks.last?.action()
        XCTAssertNil(countdown.remainingSeconds)
        XCTAssertEqual(fires, 0)
    }

    func testOverdueWakeCallbackCancelsEvenBeforeWakeNotification() {
        let scheduler = FakeSleepScheduler()
        let countdown = SleepCountdown(scheduler: scheduler)
        var fires = 0
        countdown.onFire = { fires += 1 }
        countdown.start(minutes: 5)
        scheduler.now += 301
        scheduler.callbacks[0].action()
        XCTAssertNil(countdown.remainingSeconds)
        XCTAssertEqual(fires, 0)
    }

    func testInvalidPresetDoesNotReplaceExistingTimer() {
        let scheduler = FakeSleepScheduler()
        let countdown = SleepCountdown(scheduler: scheduler)
        countdown.start(minutes: 15)
        countdown.start(minutes: 1)
        XCTAssertEqual(countdown.remainingSeconds, 900)
    }

    func testTimerDoesNotWritePreferencesOrSettingsAndFiresOneSleepRequest() async {
        let (harness, viewModel) = await activeHarness()
        let journal = harness.store.journal
        let settingsWrites = harness.transport.writes
        viewModel.scheduleSleep(minutes: 5)
        XCTAssertNil(harness.store.sleepIntent)
        XCTAssertTrue(harness.preferences.writes.isEmpty)
        XCTAssertEqual(harness.store.journal, journal)
        harness.scheduler.advance(seconds: 300)
        await viewModel.sleepTask?.value
        XCTAssertEqual(harness.transport.sleepRequests.count, 1)
        XCTAssertEqual(harness.transport.writes, settingsWrites)
        XCTAssertEqual(harness.store.journal, journal)
        XCTAssertTrue(viewModel.sleepMessage?.contains("Physical sleep is not verified") == true)
    }

    func testOldToolDisablesOnlySleepAndSettingsStillRestore() async {
        let (harness, viewModel) = await activeHarness()
        harness.helperSetup.supportsSleep = false
        await viewModel.refreshHelperReadiness()
        XCTAssertTrue(viewModel.needsSleepAccessUpdate)
        XCTAssertFalse(viewModel.canSleep)
        XCTAssertTrue(viewModel.canToggleMaster)
        XCTAssertTrue(viewModel.canRestore)
        viewModel.sleepNow()
        XCTAssertTrue(harness.transport.sleepRequests.isEmpty)
        await viewModel.toggleMaster()
        XCTAssertEqual(viewModel.controlState, .off)
        XCTAssertEqual(harness.transport.values["powernap"], 1)
    }

    func testOffSetupSleepAndWakeCancelWithoutRearming() async {
        let (harness, viewModel) = await activeHarness()
        viewModel.scheduleSleep(minutes: 5)
        viewModel.systemWillSleep()
        XCTAssertNil(viewModel.sleepRemainingSeconds)
        viewModel.systemDidWake()
        harness.scheduler.advance(seconds: 301)
        XCTAssertTrue(harness.transport.sleepRequests.isEmpty)
        await harness.coordinator.waitUntilIdle()
        await viewModel.reconcile()
        viewModel.scheduleSleep(minutes: 15)
        viewModel.showHelperSetup = true
        XCTAssertNil(viewModel.sleepRemainingSeconds)
        viewModel.showHelperSetup = false
        viewModel.scheduleSleep(minutes: 30)
        await viewModel.toggleMaster()
        XCTAssertNil(viewModel.sleepRemainingSeconds)
        XCTAssertEqual(viewModel.controlState, .off)
        XCTAssertTrue(harness.transport.sleepRequests.isEmpty)
    }

    func testReadinessRefreshPreservesTimerButBlocksExpiryDuringCheck() async {
        let (harness, viewModel) = await activeHarness()
        viewModel.scheduleSleep(minutes: 5)
        await viewModel.refreshHelperReadiness()
        XCTAssertEqual(viewModel.sleepRemainingSeconds, 300)
        var resume: CheckedContinuation<HelperReadiness, Never>?
        harness.helperSetup.refreshHandler = { await withCheckedContinuation { resume = $0 } }
        let refresh = Task { await viewModel.refreshHelperReadiness() }
        while resume == nil { await Task.yield() }
        XCTAssertFalse(viewModel.canSleep)
        harness.scheduler.advance(seconds: 300)
        XCTAssertTrue(harness.transport.sleepRequests.isEmpty)
        XCTAssertNil(viewModel.sleepRemainingSeconds)
        resume?.resume(returning: .ready)
        await refresh.value
        XCTAssertNil(viewModel.sleepRemainingSeconds)
        XCTAssertTrue(harness.transport.sleepRequests.isEmpty)
    }

    func testCancelMessageIsNotOverwrittenByAnOlderSleepReceipt() async {
        let (harness, viewModel) = await activeHarness()
        viewModel.sleepNow()
        await viewModel.sleepTask?.value
        viewModel.scheduleSleep(minutes: 15)
        XCTAssertNil(viewModel.sleepMessage)
        viewModel.cancelScheduledSleep()
        harness.coordinator.onChange?()
        XCTAssertEqual(viewModel.sleepMessage, "Sleep timer canceled.")
    }

    func testQuitAndReadinessLossCancelCountdown() async {
        let (harness, viewModel) = await activeHarness()
        viewModel.scheduleSleep(minutes: 5)
        harness.helperSetup.readiness = .notInstalled
        await viewModel.refreshHelperReadiness()
        XCTAssertNil(viewModel.sleepRemainingSeconds)
        harness.helperSetup.readiness = .ready
        await viewModel.refreshHelperReadiness()
        viewModel.scheduleSleep(minutes: 15)
        let quit = await viewModel.prepareToQuit()
        XCTAssertTrue(quit)
        XCTAssertNil(viewModel.sleepRemainingSeconds)
        XCTAssertTrue(harness.transport.sleepRequests.isEmpty)
    }

    func testCancellationAtEveryAdmissionAwaitPreventsIntentAndDispatch() async {
        for boundary in 0..<3 {
            let (harness, viewModel) = await activeHarness()
            var captures = 0
            harness.transport.beforeCapture = {
                captures += 1
                if (boundary == 0 && captures == 1) || (boundary == 2 && captures == 2) {
                    viewModel.cancelScheduledSleep()
                }
            }
            harness.transport.beforePrepareSleep = {
                if boundary == 1 { viewModel.cancelScheduledSleep() }
            }
            viewModel.sleepNow()
            await viewModel.sleepTask?.value
            XCTAssertTrue(harness.transport.sleepRequests.isEmpty, "boundary \(boundary)")
            XCTAssertNil(harness.store.sleepIntent, "boundary \(boundary)")
            XCTAssertTrue(viewModel.isActive)
        }
    }

    func testCapabilityLossDuringPreparationPreventsDispatch() async {
        let (harness, viewModel) = await activeHarness()
        harness.transport.beforePrepareSleep = {
            harness.helperSetup.supportsSleep = false
            await viewModel.refreshHelperReadiness()
        }
        viewModel.sleepNow()
        await viewModel.sleepTask?.value
        XCTAssertNil(harness.store.sleepIntent)
        XCTAssertTrue(harness.transport.sleepRequests.isEmpty)
    }

    func testDriftDuringPreparationRequiresRecoveryWithoutSleep() async {
        let (harness, viewModel) = await activeHarness()
        harness.transport.beforePrepareSleep = { harness.transport.values["powernap"] = 1 }
        viewModel.sleepNow()
        await viewModel.sleepTask?.value
        XCTAssertFalse(viewModel.isActive)
        XCTAssertNil(harness.store.sleepIntent)
        XCTAssertTrue(harness.transport.sleepRequests.isEmpty)
    }

    func testInitialIntentFailureNeverDispatchesAndPreservesSettingsJournal() async {
        let (harness, viewModel) = await activeHarness()
        let journal = harness.store.journal
        harness.store.sleepCommitError = RecoveryEvidenceError.invalid("Injected persistence failure")
        viewModel.sleepNow()
        await viewModel.sleepTask?.value
        XCTAssertTrue(harness.transport.sleepRequests.isEmpty)
        XCTAssertEqual(harness.store.journal, journal)
        XCTAssertTrue(viewModel.executionUncertain)
    }

    func testSentRequestCannotBeCanceledOrSentTwice() async {
        let (harness, viewModel) = await activeHarness()
        harness.transport.beforeSendSleep = {
            viewModel.cancelScheduledSleep()
            viewModel.sleepNow()
            viewModel.systemWillSleep()
        }
        viewModel.sleepNow()
        await viewModel.sleepTask?.value
        XCTAssertEqual(harness.transport.sleepRequests.count, 1)
        XCTAssertEqual(harness.store.sleepIntent?.acknowledged, true)
        XCTAssertTrue(viewModel.sleepMessage?.contains("Physical sleep is not verified") == true)
        XCTAssertFalse(viewModel.sleepMessage?.contains("canceled") == true)
    }

    func testLostReplyReconcilesBeforeRestoreWithoutReplayOrJournalReplacement() async {
        let (harness, viewModel) = await activeHarness()
        let successfulApply = harness.store.journal?.operation
        let originals = harness.store.journal?.cells.map(\.original)
        harness.transport.sleepOutcome = nil
        harness.transport.reconciledSleepOutcome = .childStoppedOutcomeUnknown(reason: "Owned child stopped without an exit receipt")
        viewModel.sleepNow()
        await viewModel.sleepTask?.value
        XCTAssertEqual(harness.store.journal?.operation, successfulApply)
        XCTAssertTrue(viewModel.executionUncertain)
        await harness.coordinator.restore()
        XCTAssertEqual(viewModel.controlState, .off)
        XCTAssertEqual(harness.transport.sleepRequests.count, 1)
        XCTAssertEqual(harness.transport.sleepReconciliations, 1)
        XCTAssertEqual(harness.store.sleepIntent?.acknowledged, true)
        XCTAssertEqual(harness.store.journal?.cells.map(\.original), originals)
        XCTAssertTrue(viewModel.sleepMessage?.contains("result is unknown") == true)
    }

    func testUnprovedChildRemainsFencedDespiteMatchingSettings() async {
        let (harness, viewModel) = await activeHarness()
        harness.transport.sleepOutcome = nil
        harness.transport.reconciledSleepOutcome = .intent
        viewModel.sleepNow()
        await viewModel.sleepTask?.value
        let writes = harness.transport.writes
        harness.transport.values["powernap"] = 1
        await harness.coordinator.restore()
        XCTAssertTrue(viewModel.executionUncertain)
        XCTAssertEqual(harness.transport.writes, writes)
        XCTAssertNil(harness.store.receipt)
        XCTAssertEqual(harness.transport.sleepAcks, 0)

        _ = harness.makeViewModel()
        await harness.coordinator.reconcile()
        XCTAssertEqual(harness.coordinator.settingsSessionSummary,
                       .init(phase: .needsReview, sleepRequest: .unknown))
    }

    func testTerminalSavedBeforeAckAndLostAckBlocksSettingsUntilRetry() async {
        let (harness, viewModel) = await activeHarness()
        harness.transport.beforeSleepAck = {
            XCTAssertNotNil(harness.store.sleepIntent?.terminal)
            XCTAssertEqual(harness.store.sleepEvents, ["intent", "terminal"])
        }
        harness.transport.sleepAckError = RecoveryEvidenceError.invalid("Lost ACK reply")
        viewModel.sleepNow()
        await viewModel.sleepTask?.value
        XCTAssertFalse(viewModel.executionUncertain)
        XCTAssertTrue(viewModel.sleepRequestInFlight)
        XCTAssertEqual(harness.coordinator.settingsSessionSummary,
                       .init(phase: .needsReview, sleepRequest: .unknown))
        let writes = harness.transport.writes
        await harness.coordinator.restore()
        XCTAssertEqual(harness.transport.writes, writes)
        harness.transport.beforeSleepAck = nil
        harness.transport.sleepAckError = nil
        await harness.coordinator.restore()
        XCTAssertEqual(viewModel.controlState, .off)
        XCTAssertEqual(harness.transport.sleepRequests.count, 1)
        XCTAssertEqual(harness.transport.sleepReconciliations, 0)
        XCTAssertEqual(harness.coordinator.settingsSessionSummary.sleepRequest, .sent)
    }

    func testRelaunchConsumesSavedSleepReceiptWithoutReplaying() async {
        let (harness, viewModel) = await activeHarness()
        harness.transport.sleepOutcome = nil
        viewModel.sleepNow()
        await viewModel.sleepTask?.value
        let relaunched = harness.makeViewModel()
        XCTAssertNil(relaunched.sleepRemainingSeconds)
        await relaunched.reconcile()
        XCTAssertTrue(relaunched.isActive)
        XCTAssertFalse(relaunched.sleepRequestInFlight)
        XCTAssertEqual(harness.transport.sleepRequests.count, 1)
        XCTAssertEqual(harness.store.sleepIntent?.acknowledged, true)
    }

    func testRealSleepStorageIsSeparateAndTerminalCompletionMarkerNeedsFreshProof() async throws {
        let directory = URL(fileURLWithPath: "/private/tmp/benzo-sleep-tests-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var failCompletion = false
        let host = "99999999-9999-4999-8999-999999999999"
        let boot = "11111111-1111-4111-8111-111111111111"
        let store = DurableJournal(directory: directory, uid: getuid(), hostID: host, beforeBoundary: {
            if failCompletion, $0 == .completionMarkerRemove {
                failCompletion = false
                throw RecoveryEvidenceError.invalid("Injected completion marker failure")
            }
        })
        let transport = IntegrationRecoveryTransport()
        let coordinator = OperationCoordinator(store: store, transport: transport, uid: getuid(), hostID: host,
            bootID: { boot }, now: { Date(timeIntervalSince1970: 1000) }, legacyActive: { false }, legacyRule: { .noLegacyRule })
        await coordinator.apply(settings: [.disablePowerNap])
        let before = try store.loadJournal()
        failCompletion = true
        await coordinator.requestSleep { true }
        XCTAssertTrue(coordinator.executionUncertain)
        XCTAssertEqual(transport.sleepAcks, 0)
        XCTAssertNil(try store.loadSleepIntent()?.terminal)
        XCTAssertEqual(try store.loadJournal(), before)
        var unverified = try XCTUnwrap(store.loadSleepIntent())
        unverified.terminal = PowerSleepReceipt(request: unverified.request, outcome: .completed(exitStatus: 0))
        XCTAssertThrowsError(try store.commitSleepIntent(unverified))
        await coordinator.reconcile()
        XCTAssertTrue(coordinator.state.isActive)
        XCTAssertEqual(transport.sleepRequests.count, 1)
        XCTAssertEqual(transport.sleepReconciliations, 1)
        XCTAssertEqual(try store.loadSleepIntent()?.acknowledged, true)
        XCTAssertEqual(try store.loadJournal(), before)
        await coordinator.restore()
        XCTAssertEqual(coordinator.state, .off)
    }
}
