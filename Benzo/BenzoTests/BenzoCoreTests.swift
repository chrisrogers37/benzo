import Foundation
import XCTest

@MainActor
final class BenzoCoreTests: XCTestCase {
    func testParsesValidSpaceSeparatedSettings() {
        let state = PMSetState(parsing: """
         hibernatemode        3
         standby             1
         powernap            0
        """)

        XCTAssertEqual(state.values, ["hibernatemode": "3", "standby": "1", "powernap": "0"])
        XCTAssertEqual(state.value(for: "standby"), "1")
        XCTAssertNil(state.value(for: "missing"))
    }

    func testBackupRoundTripUsesOnlyExplicitScratchURLAndClock() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = FakeClock()
        let store = BackupService(fileURL: directory.appendingPathComponent("originals.json"), clock: clock)
        let state = PMSetState(parsing: "hibernatemode 3\nstandby 1")

        XCTAssertEqual(store.evidencePresence(), .absent)
        XCTAssertFalse(store.hasBackup())
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
        try store.save(state)
        let backup = try store.load()

        XCTAssertTrue(store.hasBackup())
        XCTAssertEqual(store.evidencePresence(), .present)
        XCTAssertEqual(backup.values, state.values)
        XCTAssertEqual(backup.capturedAt, clock.now)
    }

    func testBackupReadFailuresPropagateFromScratchStorage() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("originals.json")
        let store = BackupService(fileURL: url, clock: FakeClock())

        XCTAssertThrowsError(try store.load())
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("invalid JSON".utf8).write(to: url)
        XCTAssertThrowsError(try store.load()) { error in
            XCTAssertTrue(error is DecodingError)
        }
    }

    func testCorruptBackupEvidenceIsPresentAndUnchanged() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("originals.json")
        let bytes = Data("invalid JSON".utf8)
        try bytes.write(to: url)
        let store = BackupService(fileURL: url, clock: FakeClock())

        XCTAssertEqual(store.evidencePresence(), .present)
        XCTAssertEqual(try Data(contentsOf: url), bytes)
    }

    func testAmbiguousBackupPathIsUnknownAndUnchanged() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let parentFile = directory.appendingPathComponent("not-a-directory")
        let bytes = Data("retain this evidence".utf8)
        try bytes.write(to: parentFile)
        let store = BackupService(fileURL: parentFile.appendingPathComponent("originals.json"), clock: FakeClock())

        guard case .unknown = store.evidencePresence() else {
            return XCTFail("An invalid parent path must not count as confirmed absence")
        }
        XCTAssertEqual(try Data(contentsOf: parentFile), bytes)
    }

    func testDanglingSymlinkAndDirectoryStillCountAsEvidence() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let link = directory.appendingPathComponent("originals.json")
        let missingTarget = directory.appendingPathComponent("missing.json").path
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: missingTarget)

        XCTAssertEqual(BackupService(fileURL: link, clock: FakeClock()).evidencePresence(), .present)
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: link.path), missingTarget)
        XCTAssertFalse(FileManager.default.fileExists(atPath: missingTarget))
        XCTAssertEqual(BackupService(fileURL: directory, clock: FakeClock()).evidencePresence(), .present)
    }

    func testNestedMissingBackupDirectoriesAreAbsentAndRemainUncreated() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("missing/nested/originals.json")
        let store = BackupService(fileURL: url, clock: FakeClock())

        XCTAssertEqual(store.evidencePresence(), .absent)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    func testManualStartupDoesNotReadOrWriteAnyRecoveryBoundary() {
        let harness = FakeDependencies()
        harness.login.isEnabled = true
        harness.preferences.values[BenzoPreferenceKey.isActive] = true
        let viewModel = harness.makeViewModel()
        XCTAssertTrue(viewModel.launchAtLogin)
        XCTAssertEqual(viewModel.controlState, .checking)
        XCTAssertFalse(viewModel.isActive)
        XCTAssertEqual(harness.permissionObservations, 0)
        XCTAssertFalse(viewModel.showHelperSetup)
        XCTAssertTrue(harness.helperSetup.calls.isEmpty)
        XCTAssertEqual(harness.store.lockCalls, 0)
        XCTAssertEqual(harness.transport.captureCalls, 0)
        XCTAssertTrue(harness.transport.writes.isEmpty)
        XCTAssertTrue(harness.preferences.writes.isEmpty)
        XCTAssertTrue(harness.login.calls.isEmpty)
    }

    func testSwitchOpensReviewBeforeAccessAndOffRestoresOnlyVerifiedChanges() async throws {
        let f = FakeDependencies(previousSelection: false)
        f.helperSetup.readiness = .notInstalled
        let vm = f.makeViewModel()
        XCTAssertNil(vm.powerSwitchPosition)
        await vm.reconcile()
        XCTAssertEqual(vm.powerSwitchPosition, false)
        XCTAssertTrue(vm.canUsePowerSwitch)
        await vm.requestPower(true)
        XCTAssertEqual(vm.panel, .preview)
        XCTAssertEqual(vm.powerSwitchPosition, false)
        XCTAssertFalse(vm.canUsePowerSwitch)
        XCTAssertNil(f.store.journal)
        XCTAssertTrue(f.transport.writes.isEmpty)
        XCTAssertEqual(f.helperSetup.calls, ["refresh"])
        f.helperSetup.readiness = .ready
        await vm.refreshHelperReadiness()
        let review = try XCTUnwrap(vm.presentedReview)
        await vm.confirmChanges(review)
        XCTAssertEqual(vm.powerSwitchPosition, true)
        let writes = f.transport.writes
        await vm.requestPower(true)
        XCTAssertEqual(f.transport.writes, writes)
        vm.showDiagnostics = true
        await vm.requestPower(false)
        XCTAssertEqual(f.transport.writes, writes)
        vm.returnFromDiagnostics()
        f.transport.values["standby"] = 0
        await vm.requestPower(false)
        XCTAssertEqual(vm.powerSwitchPosition, false)
        XCTAssertEqual(f.transport.values["standby"], 0)
        XCTAssertEqual(f.transport.values["powernap"], 1)
        XCTAssertEqual(f.transport.values["womp"], 1)
        XCTAssertTrue(f.transport.sleepRequests.isEmpty)
    }

    func testLockedSwitchHasNoPositionAndNeverDispatchesOrRechecks() async {
        let f = FakeDependencies()
        f.store.error = RecoveryFolderIssue.permissions(0o755)
        let vm = f.makeViewModel()
        await vm.reconcile()
        let locks = f.store.lockCalls
        let reads = f.transport.captureCalls
        XCTAssertNil(vm.powerSwitchPosition)
        XCTAssertFalse(vm.canUsePowerSwitch)
        await vm.requestPower(true)
        await vm.requestPower(false)
        XCTAssertEqual(f.store.lockCalls, locks)
        XCTAssertEqual(f.transport.captureCalls, reads)
        XCTAssertTrue(f.transport.writes.isEmpty)
        XCTAssertTrue(f.preferences.writes.isEmpty)
        XCTAssertNil(f.store.journal)
    }

    func testFirstReviewNeedsNoGrantAndAccessAloneNeverApplies() async throws {
        let harness = FakeDependencies(previousSelection: false)
        harness.transport.batteryValues = harness.transport.values
        harness.transport.batteryValues?["powernap"] = 0
        harness.transport.batteryValues?["womp"] = 0
        harness.helperSetup.readiness = .notInstalled
        let vm = harness.makeViewModel()
        await vm.reconcile()
        vm.preparePopover(diagnostics: false)
        XCTAssertEqual(vm.panel, .home)
        XCTAssertFalse(vm.showHelperSetup)
        XCTAssertEqual(vm.profiles?.snapshot.profiles, [.ac, .battery])
        let review = try XCTUnwrap(vm.proposedReview)
        XCTAssertEqual(review.settings, [.disablePowerNap, .disableNetworkWake])
        XCTAssertEqual(review.changes.map(\.cell.key), [.powernap, .womp])
        XCTAssertTrue(review.changes.allSatisfy { $0.cell.profile == .ac })
        vm.panel = .preview
        await vm.confirmChanges(review)
        XCTAssertTrue(harness.transport.writes.isEmpty)
        harness.helperSetup.readiness = .ready
        await vm.refreshHelperReadiness()
        XCTAssertNil(harness.store.journal)
        XCTAssertTrue(harness.transport.writes.isEmpty)
        XCTAssertTrue(harness.preferences.writes.isEmpty)

        harness.transport.batteryValues?["womp"] = 1
        await vm.confirmChanges(review)
        XCTAssertEqual(vm.controlState, .off)
        XCTAssertTrue(vm.reviewChanged)
        XCTAssertEqual(vm.panel, .suggestions)
        XCTAssertEqual(vm.proposedReview?.changes.count, 3)
        XCTAssertNil(harness.store.journal)
        XCTAssertTrue(harness.transport.writes.isEmpty)
    }

    func testCanceledPreviewOrWakeDuringAccessSetupInvalidatesConfirmation() async throws {
        let harness = FakeDependencies(previousSelection: false)
        let vm = harness.makeViewModel()
        await vm.reconcile()
        vm.panel = .preview
        let initial = try XCTUnwrap(vm.presentedReview)
        vm.panel = .home
        await vm.confirmChanges(initial)
        XCTAssertTrue(harness.transport.writes.isEmpty)
        vm.panel = .preview
        vm.showHelperSetup = true
        harness.transport.values["womp"] = 0
        await vm.reconcile()
        vm.showHelperSetup = false
        XCTAssertEqual(vm.panel, .suggestions)
        XCTAssertTrue(vm.reviewChanged)
        XCTAssertNil(vm.presentedReview)
        await vm.confirmChanges(initial)
        XCTAssertTrue(harness.transport.writes.isEmpty)
        XCTAssertNil(harness.store.journal)
        vm.panel = .preview
        let revised = try XCTUnwrap(vm.presentedReview)
        XCTAssertEqual(revised.changes.count, 1)
        await vm.confirmChanges(revised)
        XCTAssertTrue(vm.isActive)
        XCTAssertEqual(harness.transport.writes.map(\.cell.key), [.powernap])
    }

    func testRefreshingUnavailableProfilesDropsTheProposalUntilReadSucceeds() async {
        let harness = FakeDependencies(previousSelection: false)
        let vm = harness.makeViewModel()
        await vm.reconcile()
        let locks = harness.store.lockCalls
        harness.transport.captureError = RecoveryEvidenceError.invalid("Incomplete observation")
        await vm.refreshProfiles()
        XCTAssertNil(vm.profiles)
        XCTAssertNil(vm.proposedReview)
        XCTAssertEqual(vm.controlState, .off)
        harness.transport.captureError = nil
        harness.transport.values["womp"] = nil
        await vm.refreshProfiles()
        XCTAssertNotNil(vm.profiles)
        XCTAssertEqual(vm.proposedReview?.settings, [.disablePowerNap])
        XCTAssertEqual(harness.store.lockCalls, locks)
        XCTAssertTrue(harness.transport.writes.isEmpty)
    }

    func testEarlierComparisonLeavesOneUnknownAndKeepsTheOldRuleAndBackup() async throws {
        let f = FakeDependencies(previousSelection: false)
        f.store.error = RecoveryFolderIssue.permissions(0o755)
        f.transport.batteryValues = f.transport.values
        f.preferences.values[BenzoPreferenceKey.isActive] = false
        f.permissionObservation = .legacyRulePresent
        let bytes = Data(#"{"capturedAt":123,"values":{"hibernatemode":"3","standby":"1","autopoweroff":"1","powernap":"1","womp":"1","tcpkeepalive":"1","sleep":"10"}}"#.utf8)
        f.store.legacy = bytes
        let vm = f.makeViewModel()
        await vm.reconcile()
        let locks = f.store.lockCalls
        let first = await vm.earlierSettings()
        let review = try XCTUnwrap(first)
        XCTAssertTrue(review.allSavedMatch)
        XCTAssertEqual(review.saved.count, 6)
        XCTAssertNil(review.saved[.proximitywake])
        XCTAssertEqual(review.matches(.ac), 6)
        XCTAssertEqual(review.matches(.battery), 6)
        XCTAssertEqual(review.active, false)
        XCTAssertEqual(review.rule, .legacyRulePresent)
        f.transport.batteryValues?["womp"] = 0
        let changed = await vm.earlierSettings()
        XCTAssertEqual(changed?.matches(.battery), 5)
        XCTAssertEqual(changed?.allSavedMatch, false)
        XCTAssertEqual(changed?.hasDifferences, true)
        f.transport.batteryValues?["womp"] = 1
        f.transport.values["powernap"] = nil
        let missing = await vm.earlierSettings()
        XCTAssertEqual(missing?.comparable(.ac), 5)
        XCTAssertEqual(missing?.hasDifferences, false)
        XCTAssertEqual(missing?.allSavedMatch, false)
        XCTAssertEqual(missing?.matches(.ac), 5)
        XCTAssertTrue(vm.needsRecovery)
        XCTAssertFalse(vm.canBeginHelperSetup)
        XCTAssertFalse(vm.canRestore)
        XCTAssertNil(vm.proposedReview)
        XCTAssertEqual(f.store.lockCalls, locks)
        XCTAssertEqual(f.store.legacy, bytes)
        XCTAssertNil(f.store.journal)
        XCTAssertTrue(f.preferences.writes.isEmpty)
        XCTAssertTrue(f.transport.writes.isEmpty)
        XCTAssertTrue(f.transport.sleepRequests.isEmpty)
        XCTAssertEqual(f.helperSetup.calls, ["refresh"])
    }

    func testEarlierComparisonRejectsAmbiguousBackupAndUnknownFlagsStayUnknown() async {
        let f = FakeDependencies()
        f.store.error = RecoveryFolderIssue.permissions(0o755)
        f.permissionObservation = .unknown("private error")
        let vm = f.makeViewModel()
        await vm.reconcile()
        for json in [
            #"{"capturedAt":11,"values":{"womp":"0","womp":"1"}}"#,
            #"{"capturedAt":11,"values":{"womp":"0","w\u006fmp":"1"}}"#,
            #"{"capturedAt":11,"values":{"womp":"2"}}"#,
            #"{"capturedAt":11,"values":{"womp":true}}"#,
            #"{"capturedAt":11,"values":{"sleep":"10"}}"#,
            #"{"capturedAt":11,"values":{"womp":"1"},"other":null}"#
        ] {
            f.store.legacy = Data(json.utf8)
            let result = await vm.earlierSettings()
            XCTAssertNil(result)
        }
        f.store.legacy = Data(#"{"capturedAt":11,"values":{"womp":"1"}}"#.utf8)
        let result = await vm.earlierSettings()
        XCTAssertNotNil(result)
        XCTAssertNil(result?.active)
        XCTAssertEqual(result?.rule, .unknown("private error"))
        f.transport.captureError = RecoveryEvidenceError.invalid("Unavailable")
        let failed = await vm.earlierSettings()
        XCTAssertNil(failed)
        XCTAssertTrue(vm.needsRecovery)
        XCTAssertTrue(f.transport.writes.isEmpty)
    }

    func testReadOnlyProfilesWithLegacyFolderNeverUnlockOrTouchEvidence() async throws {
        let harness = FakeDependencies()
        harness.store.error = RecoveryFolderIssue.permissions(0o755)
        harness.store.legacy = Data("preserved".utf8)
        let vm = harness.makeViewModel(startupPolicy: .automatic)
        await vm.startupTask?.value
        XCTAssertEqual(harness.transport.captureCalls, 1)
        XCTAssertNotNil(vm.lockedStartupReading)
        XCTAssertNil(vm.profiles)
        let locks = harness.store.lockCalls
        let reading = try await vm.readProfiles()
        XCTAssertEqual(reading.snapshot.value(for: ManagedCell(profile: .ac, key: .hibernatemode)), 3)
        XCTAssertNil(vm.proposedReview)
        XCTAssertTrue(vm.needsRecovery)
        XCTAssertFalse(vm.canToggleMaster)
        XCTAssertEqual(harness.store.lockCalls, locks)
        XCTAssertEqual(harness.store.legacy, Data("preserved".utf8))
        XCTAssertTrue(harness.transport.writes.isEmpty)
        XCTAssertEqual(harness.store.journalCommits, 0)
    }

    func testFolderIssueIsUnknownHistoryAndNeverEnablesControlsOrChangesLogin() async {
        let harness = FakeDependencies()
        harness.login.isEnabled = true
        harness.store.error = RecoveryFolderIssue.permissions(0o755)
        let vm = harness.makeViewModel(startupPolicy: .manual)
        await vm.reconcile()
        XCTAssertEqual(vm.folderIssue, .permissions(0o755))
        XCTAssertTrue(vm.controlState.message.contains("0755"))
        XCTAssertTrue(vm.controlState.message.contains("0700"))
        XCTAssertEqual(vm.changeStatus, "Unknown")
        XCTAssertTrue(vm.needsRecovery)
        XCTAssertFalse(vm.hasSession)
        XCTAssertFalse(vm.canToggleMaster)
        XCTAssertFalse(vm.canRestore)
        XCTAssertTrue(vm.isSelectionEditBlocked)
        XCTAssertTrue(vm.launchAtLogin)
        XCTAssertEqual(vm.panel, .home)
        vm.preparePopover(diagnostics: false)
        XCTAssertEqual(vm.panel, .home)
        vm.preparePopover(diagnostics: true)
        XCTAssertTrue(vm.showDiagnostics)
        XCTAssertTrue(harness.login.calls.isEmpty)
        XCTAssertEqual(harness.store.journalCommits, 0)
        XCTAssertEqual(harness.transport.captureCalls, 0)
        XCTAssertTrue(harness.transport.writes.isEmpty)
        XCTAssertTrue(harness.transport.sleepRequests.isEmpty)
        harness.store.error = RecoveryEvidenceError.invalid("Unresolved evidence")
        await vm.reconcile()
        XCTAssertNil(vm.folderIssue)
        XCTAssertTrue(vm.needsRecovery)
        XCTAssertEqual(vm.changeStatus, "Review required")
        XCTAssertEqual(vm.panel, .power)
        XCTAssertEqual(vm.controlState.message, "Unresolved evidence")
    }

    func testAutomaticStartupReconcilesReadOnlyAndDoesNotTrustSavedActive() async {
        let harness = FakeDependencies()
        harness.preferences.values[BenzoPreferenceKey.isActive] = true
        let viewModel = harness.makeViewModel(startupPolicy: .automatic)
        await viewModel.startupTask?.value
        guard case .recoveryRequired = viewModel.controlState else { return XCTFail("A saved Boolean is legacy evidence, never proof of active or Off") }
        XCTAssertFalse(viewModel.isActive)
        XCTAssertEqual(harness.permissionObservations, 0)
        XCTAssertEqual(harness.helperSetup.calls, ["refresh"])
        XCTAssertFalse(viewModel.showHelperSetup)
        XCTAssertTrue(harness.transport.writes.isEmpty)
        XCTAssertTrue(harness.preferences.writes.isEmpty)
        XCTAssertTrue(harness.login.calls.isEmpty)
    }

    func testHelperRefreshOnlyUpdatesReadinessAndPreservesRecoveryAndNavigation() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        let states = viewModel.settingStates
        viewModel.errorMessage = "Preserve unrelated error"
        var stateChanges = 0
        viewModel.onStateChange = { _ in stateChanges += 1 }
        for readiness in [HelperReadiness.notInstalled, .requiresApproval, .differentAccount] {
            harness.helperSetup.readiness = readiness
            await viewModel.refreshHelperReadiness()
            XCTAssertEqual(viewModel.helperReadiness, readiness)
        }
        viewModel.showHelperSetup = true
        viewModel.showHelperSetup = false
        XCTAssertEqual(viewModel.settingStates, states)
        XCTAssertEqual(viewModel.errorMessage, "Preserve unrelated error")
        XCTAssertEqual(stateChanges, 0)
        XCTAssertEqual(harness.permissionObservations, 0)
        XCTAssertEqual(harness.helperSetup.calls, ["refresh", "refresh", "refresh"])
        XCTAssertTrue(harness.preferences.writes.isEmpty)
        XCTAssertTrue(harness.transport.writes.isEmpty)
        XCTAssertEqual(harness.store.lockCalls, 0)
    }

    func testAccessStatusDistinguishesMissingPermissionFromAnUnverifiedCheck() {
        XCTAssertEqual(HelperReadiness.checking.title, "Checking access…")
        for state in [HelperReadiness.notInstalled, .requiresApproval, .needsOwnerAuthorization, .differentAccount] {
            XCTAssertEqual(state.title, "Access not granted")
        }
        for reason in [HelperUnavailableReason.connection, .incompatible, .signingUnavailable, .executionUncertain] {
            XCTAssertEqual(HelperReadiness.unavailable(reason).title, "Access unverified")
        }
    }

    func testOneExplicitSetupGrantsAccessAfterReadinessIsConfirmed() async {
        let harness = FakeDependencies()
        harness.helperSetup.readiness = .notInstalled
        harness.helperSetup.registrationResult = .ready
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        XCTAssertEqual(viewModel.controlState, .off)
        XCTAssertFalse(viewModel.canToggleMaster)
        await viewModel.toggleMaster()
        XCTAssertNil(harness.store.journal)
        await viewModel.registerHelper()
        XCTAssertEqual(viewModel.helperReadiness, .ready)
        XCTAssertEqual(viewModel.helperReadiness.title, "Access granted")
        XCTAssertEqual(viewModel.powerSwitchPosition, false)
        XCTAssertTrue(viewModel.canToggleMaster)
        XCTAssertEqual(harness.helperSetup.calls, ["refresh", "register", "refresh"])
        XCTAssertTrue(harness.transport.writes.isEmpty)
        XCTAssertNil(harness.store.journal)

        await viewModel.toggleMaster()
        await viewModel.toggleMaster()
        XCTAssertEqual(viewModel.helperReadiness.title, "Access granted")
        XCTAssertEqual(viewModel.powerSwitchPosition, false)
        let mayQuit = await viewModel.prepareToQuit()
        XCTAssertTrue(mayQuit)
        XCTAssertEqual(harness.helperSetup.calls.filter { $0 != "refresh" }, ["register"])
    }

    func testSetupSuccessDoesNotTreatRegistrationAsReadiness() async {
        let harness = FakeDependencies()
        harness.helperSetup.readiness = .notInstalled
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        harness.helperSetup.registrationResult = .ready
        harness.helperSetup.refreshHandler = { .requiresApproval }
        await viewModel.registerHelper()
        XCTAssertEqual(viewModel.helperReadiness, .requiresApproval)
        XCTAssertFalse(viewModel.canToggleMaster)
        XCTAssertTrue(harness.transport.writes.isEmpty)
    }

    func testSetupCancellationAndDenialRemainDistinctAfterRefresh() async {
        for message in ["Authorization was cancelled.", "Authorization was denied."] {
            let harness = FakeDependencies()
            harness.helperSetup.readiness = .needsOwnerAuthorization
            harness.helperSetup.error = NSError(domain: "SetupTest", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
            let viewModel = harness.makeViewModel()
            await viewModel.reconcile()
            await viewModel.authorizeCurrentAccount()
            XCTAssertEqual(viewModel.helperSetupError, message)
            XCTAssertEqual(viewModel.helperReadiness, .needsOwnerAuthorization)
            XCTAssertEqual(harness.helperSetup.calls, ["refresh", "authorize", "refresh"])
            XCTAssertFalse(viewModel.isPerformingHelperSetup)
            XCTAssertTrue(harness.transport.writes.isEmpty)
        }
    }

    func testPowerAccessRepairIsExplicitAndAvailableWhenOff() async {
        for readiness in [HelperReadiness.ready, .unavailable(.incompatible), .unavailable(.connection)] {
            let harness = FakeDependencies()
            harness.helperSetup.readiness = readiness
            let viewModel = harness.makeViewModel(startupPolicy: .automatic)
            await viewModel.startupTask?.value
            XCTAssertEqual(viewModel.controlState, .off)
            XCTAssertTrue(viewModel.canReplaceHelper)
            XCTAssertEqual(harness.helperSetup.calls, ["refresh"])
            await viewModel.replaceHelper()
            XCTAssertEqual(harness.helperSetup.calls, ["refresh", "replace", "refresh"])
            XCTAssertEqual(viewModel.helperReadiness, .ready)
            XCTAssertTrue(viewModel.canReplaceHelper)
            XCTAssertTrue(harness.transport.writes.isEmpty)
            XCTAssertNil(harness.store.journal)
        }
    }

    func testHelperReplacementDoesNotUseReturnedSuccessAsReadiness() async {
        let harness = FakeDependencies()
        harness.helperSetup.readiness = .unavailable(.incompatible)
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        harness.helperSetup.refreshHandler = { .requiresApproval }
        await viewModel.replaceHelper()
        XCTAssertEqual(viewModel.helperReadiness, .requiresApproval)
        XCTAssertFalse(viewModel.hasHelperAccess)
        XCTAssertTrue(harness.transport.writes.isEmpty)
    }

    func testHelperReplacementIsBlockedDuringActiveSessionAndRecovery() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        await viewModel.toggleMaster()
        harness.helperSetup.readiness = .unavailable(.incompatible)
        await viewModel.refreshHelperReadiness()
        XCTAssertFalse(viewModel.canReplaceHelper)
        let journal = harness.store.journal
        let fence = harness.store.fence
        await viewModel.replaceHelper()
        XCTAssertFalse(harness.helperSetup.calls.contains("replace"))
        XCTAssertEqual(harness.store.journal, journal)
        XCTAssertEqual(harness.store.fence, fence)

        harness.transport.values["hibernatemode"] = 0
        await viewModel.reconcile()
        guard case .recoveryRequired = viewModel.controlState else { return XCTFail("Expected recovery") }
        XCTAssertFalse(viewModel.canReplaceHelper)
        let recoveryJournal = harness.store.journal
        await viewModel.replaceHelper()
        XCTAssertFalse(harness.helperSetup.calls.contains("replace"))
        XCTAssertEqual(harness.store.journal, recoveryJournal)
    }

    func testHelperReplacementIsBlockedInLegacyRecoveryWithoutCurrentSession() async {
        let harness = FakeDependencies()
        harness.store.legacy = Data("preserve legacy evidence".utf8)
        harness.helperSetup.readiness = .unavailable(.incompatible)
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        XCTAssertFalse(viewModel.hasSession)
        XCTAssertFalse(viewModel.canReplaceHelper)
        await viewModel.replaceHelper()
        XCTAssertFalse(harness.helperSetup.calls.contains("replace"))
        XCTAssertEqual(harness.store.legacy, Data("preserve legacy evidence".utf8))
    }

    func testHelperReplacementCannotBeStartedTwiceWhileSetupIsPending() async {
        let harness = FakeDependencies()
        harness.helperSetup.readiness = .unavailable(.incompatible)
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        var resume: CheckedContinuation<HelperReadiness, Never>?
        harness.helperSetup.replacementHandler = { await withCheckedContinuation { resume = $0 } }
        let replacement = Task { await viewModel.replaceHelper() }
        while resume == nil { await Task.yield() }
        XCTAssertTrue(viewModel.isPerformingHelperSetup)
        XCTAssertFalse(viewModel.canReplaceHelper)
        harness.helperSetup.readiness = .ready
        await viewModel.refreshHelperReadiness()
        XCTAssertEqual(viewModel.helperReadiness, .ready)
        XCTAssertFalse(viewModel.hasHelperAccess)
        XCTAssertFalse(viewModel.canToggleMaster)
        await viewModel.toggleMaster()
        let mayQuit = await viewModel.prepareToQuit()
        XCTAssertFalse(mayQuit)
        XCTAssertEqual(viewModel.errorMessage, BenzoViewModel.helperSetupInProgressReason)
        await viewModel.replaceHelper()
        XCTAssertEqual(harness.helperSetup.calls.filter { $0 == "replace" }.count, 1)
        resume?.resume(returning: .ready)
        await replacement.value
        XCTAssertFalse(viewModel.isPerformingHelperSetup)
        XCTAssertEqual(viewModel.helperReadiness, .ready)
        XCTAssertTrue(harness.transport.writes.isEmpty)
    }

    func testHelperRemovalIsExplicitAndRetainsResolvedRecoveryEvidence() async {
        for readiness in [HelperReadiness.ready, .unavailable(.incompatible)] {
            let harness = FakeDependencies()
            let viewModel = harness.makeViewModel()
            await viewModel.reconcile()
            await viewModel.toggleMaster()
            await viewModel.revertToDefaults()
            XCTAssertEqual(viewModel.controlState, .off)
            let journal = harness.store.journal
            let receipt = harness.store.receipt
            let fence = harness.store.fence
            let writes = harness.transport.writes
            harness.helperSetup.readiness = readiness
            await viewModel.refreshHelperReadiness()
            XCTAssertTrue(viewModel.canRemoveHelper)
            XCTAssertFalse(harness.helperSetup.calls.contains("remove"))
            await viewModel.removeHelper()
            XCTAssertEqual(Array(harness.helperSetup.calls.suffix(2)), ["remove", "refresh"])
            XCTAssertEqual(viewModel.helperReadiness, .notInstalled)
            XCTAssertFalse(viewModel.canRemoveHelper)
            XCTAssertEqual(harness.store.journal, journal)
            XCTAssertEqual(harness.store.receipt, receipt)
            XCTAssertEqual(harness.store.fence, fence)
            XCTAssertEqual(harness.transport.writes, writes)
        }
    }

    func testHelperRemovalRefusesActiveSessionConflictAndExecutionUncertainty() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        await viewModel.toggleMaster()
        XCTAssertFalse(viewModel.canRemoveHelper)
        await viewModel.removeHelper()
        XCTAssertFalse(harness.helperSetup.calls.contains("remove"))
        harness.transport.values["hibernatemode"] = 0
        await viewModel.reconcile()
        XCTAssertFalse(viewModel.conflicts.isEmpty)
        XCTAssertFalse(viewModel.canRemoveHelper)
        await viewModel.removeHelper()
        XCTAssertFalse(harness.helperSetup.calls.contains("remove"))

        let uncertain = FakeDependencies()
        let uncertainViewModel = uncertain.makeViewModel()
        await uncertainViewModel.reconcile()
        uncertain.transport.writeOutcome = .uncertain("Execution did not settle.")
        await uncertainViewModel.toggleMaster()
        XCTAssertTrue(uncertainViewModel.executionUncertain)
        XCTAssertFalse(uncertainViewModel.canRemoveHelper)
        let journal = uncertain.store.journal
        let fence = uncertain.store.fence
        await uncertainViewModel.removeHelper()
        XCTAssertFalse(uncertain.helperSetup.calls.contains("remove"))
        XCTAssertEqual(uncertain.store.journal, journal)
        XCTAssertEqual(uncertain.store.fence, fence)
    }

    func testFailedHelperRemovalRetainsEvidenceAndSurfacesTheError() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        await viewModel.toggleMaster()
        await viewModel.revertToDefaults()
        let journal = harness.store.journal
        let receipt = harness.store.receipt
        let fence = harness.store.fence
        let writes = harness.transport.writes
        harness.helperSetup.error = NSError(domain: "SetupTest", code: 2,
            userInfo: [NSLocalizedDescriptionKey: "Helper removal was denied."])
        await viewModel.removeHelper()
        XCTAssertEqual(viewModel.helperSetupError, "Helper removal was denied.")
        XCTAssertEqual(viewModel.helperReadiness, .ready)
        XCTAssertEqual(harness.store.journal, journal)
        XCTAssertEqual(harness.store.receipt, receipt)
        XCTAssertEqual(harness.store.fence, fence)
        XCTAssertEqual(harness.transport.writes, writes)
    }

    func testPendingHelperRemovalBlocksDuplicateSetupWritesAndOrdinaryQuit() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        var resume: CheckedContinuation<HelperReadiness, Never>?
        harness.helperSetup.removalHandler = { await withCheckedContinuation { resume = $0 } }
        let removal = Task { await viewModel.removeHelper() }
        while resume == nil { await Task.yield() }
        XCTAssertTrue(viewModel.isPerformingHelperSetup)
        XCTAssertFalse(viewModel.canRemoveHelper)
        XCTAssertFalse(viewModel.canToggleMaster)
        await viewModel.toggleMaster()
        await viewModel.removeHelper()
        let mayQuit = await viewModel.prepareToQuit()
        XCTAssertFalse(mayQuit)
        XCTAssertEqual(viewModel.errorMessage, BenzoViewModel.helperSetupInProgressReason)
        XCTAssertEqual(harness.helperSetup.calls.filter { $0 == "remove" }.count, 1)
        XCTAssertTrue(harness.transport.writes.isEmpty)
        resume?.resume(returning: .notInstalled)
        await removal.value
        XCTAssertFalse(viewModel.isPerformingHelperSetup)
        XCTAssertEqual(viewModel.helperReadiness, .notInstalled)
    }

    func testSuccessfulQuitKeepsMutationAdmissionClosedUntilApplicationTerminates() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        await viewModel.toggleMaster()
        harness.helperSetup.refreshHandler = {
            XCTFail("Successful quit must not reopen an asynchronous helper refresh window")
            return .ready
        }

        let mayQuit = await viewModel.prepareToQuit()
        XCTAssertTrue(mayQuit)
        XCTAssertTrue(viewModel.isPreparingToQuit)
        XCTAssertEqual(viewModel.controlState, .off)
        XCTAssertFalse(viewModel.hasSession)
        XCTAssertFalse(viewModel.canToggleMaster)
        XCTAssertFalse(viewModel.canRestore)
        XCTAssertFalse(viewModel.canRemoveHelper)
        let writes = harness.transport.writes
        let journal = harness.store.journal
        let receipt = harness.store.receipt
        let selection = viewModel.settingStates
        let preferenceWrites = harness.preferences.writes
        let setupCalls = harness.helperSetup.calls

        // AppKit has not yet replied to the termination request. No new action
        // may invalidate the successful restoration result in this interval.
        await viewModel.toggleMaster()
        viewModel.toggleSetting(.disablePowerNap)
        await viewModel.revertToDefaults()
        await viewModel.removeHelper()
        viewModel.launchAtLogin = true
        XCTAssertFalse(viewModel.launchAtLogin)
        XCTAssertEqual(harness.transport.writes, writes)
        XCTAssertEqual(harness.store.journal, journal)
        XCTAssertEqual(harness.store.receipt, receipt)
        XCTAssertEqual(viewModel.settingStates, selection)
        XCTAssertEqual(harness.preferences.writes, preferenceWrites)
        XCTAssertEqual(harness.helperSetup.calls, setupCalls)
        XCTAssertTrue(harness.login.calls.isEmpty)
        XCTAssertEqual(viewModel.controlState, .off)
        XCTAssertFalse(viewModel.hasSession)
    }

    func testPendingQuitBlocksSetupAndSelectionAcrossHelperReadinessStates() async {
        for readiness in [HelperReadiness.ready, .notInstalled, .needsOwnerAuthorization,
                          .requiresApproval, .unavailable(.incompatible)] {
            let harness = FakeDependencies()
            harness.helperSetup.readiness = readiness
            let viewModel = harness.makeViewModel()
            await viewModel.reconcile()
            let started = expectation(description: "Quit capture started: \(readiness)")
            var resume: CheckedContinuation<Void, Never>?
            harness.transport.beforeCapture = {
                await withCheckedContinuation { resume = $0; started.fulfill() }
            }
            let pendingQuit = Task { await viewModel.prepareToQuit() }
            await fulfillment(of: [started], timeout: 1)
            guard let resume else { return XCTFail("Quit did not reach its injected capture") }
            XCTAssertTrue(viewModel.isPreparingToQuit)
            XCTAssertFalse(viewModel.canToggleMaster)
            XCTAssertFalse(viewModel.canRestore)
            XCTAssertFalse(viewModel.canReplaceHelper)
            XCTAssertFalse(viewModel.canRemoveHelper)
            let selection = viewModel.settingStates
            let setupCalls = harness.helperSetup.calls
            let preferenceWrites = harness.preferences.writes

            await viewModel.toggleMaster()
            viewModel.toggleSetting(.disablePowerNap)
            await viewModel.registerHelper()
            await viewModel.authorizeCurrentAccount()
            await viewModel.replaceHelper()
            await viewModel.removeHelper()
            viewModel.openHelperApprovalSettings()
            viewModel.launchAtLogin = true
            XCTAssertFalse(viewModel.launchAtLogin)
            XCTAssertEqual(viewModel.settingStates, selection)
            XCTAssertEqual(harness.preferences.writes, preferenceWrites)
            XCTAssertEqual(harness.helperSetup.calls, setupCalls)
            XCTAssertFalse(viewModel.isPerformingHelperSetup)
            XCTAssertTrue(harness.transport.writes.isEmpty)
            XCTAssertTrue(harness.login.calls.isEmpty)

            harness.transport.beforeCapture = nil
            resume.resume()
            let mayQuit = await pendingQuit.value
            XCTAssertTrue(mayQuit)
            XCTAssertTrue(viewModel.isPreparingToQuit)
            XCTAssertEqual(viewModel.controlState, .off)
            XCTAssertFalse(viewModel.hasSession)
        }
    }

    func testFailedQuitReleasesAdmissionSoRestorationCanBeRetried() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        await viewModel.toggleMaster()
        harness.transport.captureError = NSError(domain: "QuitTest", code: 1)
        let firstAttempt = await viewModel.prepareToQuit()
        XCTAssertFalse(firstAttempt)
        XCTAssertFalse(viewModel.isPreparingToQuit)
        XCTAssertTrue(viewModel.hasSession)
        XCTAssertTrue(viewModel.hasHelperAccess)
        XCTAssertNotNil(harness.store.journal)

        harness.transport.captureError = nil
        let retry = await viewModel.prepareToQuit()
        XCTAssertTrue(retry)
        XCTAssertTrue(viewModel.isPreparingToQuit)
        XCTAssertEqual(viewModel.controlState, .off)
        XCTAssertFalse(viewModel.hasSession)
        XCTAssertNotNil(harness.store.receipt)
    }

    func testRefreshingReadyHelperKeepsLastObservationUntilNewStatusArrives() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        var resume: CheckedContinuation<HelperReadiness, Never>?
        harness.helperSetup.refreshHandler = { await withCheckedContinuation { resume = $0 } }
        let refresh = Task { await viewModel.refreshHelperReadiness() }
        while resume == nil { await Task.yield() }
        XCTAssertTrue(viewModel.isRefreshingHelper)
        XCTAssertTrue(viewModel.hasHelperAccess)
        XCTAssertTrue(viewModel.canToggleMaster)
        resume?.resume(returning: .unavailable(.connection))
        await refresh.value
        XCTAssertFalse(viewModel.isRefreshingHelper)
        XCTAssertFalse(viewModel.hasHelperAccess)
    }

    func testUnavailableHelperPreservesActiveRecoveryAndBlocksRestoreAndQuit() async {
        for readiness in [HelperReadiness.notInstalled, .requiresApproval, .needsOwnerAuthorization, .differentAccount,
                          .unavailable(.connection), .unavailable(.incompatible), .unavailable(.signingUnavailable), .unavailable(.executionUncertain)] {
            let harness = FakeDependencies()
            let viewModel = harness.makeViewModel()
            await viewModel.reconcile()
            await viewModel.toggleMaster()
            let journal = harness.store.journal
            let fence = harness.store.fence
            let writes = harness.transport.writes
            let commits = harness.store.journalCommits
            harness.helperSetup.readiness = readiness
            await viewModel.refreshHelperReadiness()
            XCTAssertTrue(viewModel.isActive)
            XCTAssertTrue(viewModel.hasSession)
            XCTAssertFalse(viewModel.canRestore)
            XCTAssertFalse(viewModel.canToggleMaster)
            await viewModel.toggleMaster()
            await viewModel.revertToDefaults()
            let mayQuit = await viewModel.prepareToQuit()
            XCTAssertFalse(mayQuit)
            XCTAssertEqual(viewModel.errorMessage, BenzoViewModel.helperRecoveryReason)
            XCTAssertEqual(harness.store.journal, journal)
            XCTAssertEqual(harness.store.fence, fence)
            XCTAssertEqual(harness.store.journalCommits, commits)
            XCTAssertEqual(harness.transport.writes, writes)
            viewModel.showHelperSetup = true
            viewModel.showHelperSetup = false
            XCTAssertTrue(viewModel.hasSession)
        }
    }

    func testOperationFinishingDuringHelperRefreshQueuesASettledStatusRead() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        var resume: CheckedContinuation<HelperReadiness, Never>?
        var reads = 0
        harness.helperSetup.refreshHandler = {
            reads += 1
            if reads == 1 { return await withCheckedContinuation { resume = $0 } }
            return .ready
        }
        let refresh = Task { await viewModel.refreshHelperReadiness() }
        while resume == nil { await Task.yield() }
        await viewModel.toggleMaster()
        XCTAssertTrue(viewModel.isActive)
        resume?.resume(returning: .unavailable(.executionUncertain))
        await refresh.value
        XCTAssertEqual(reads, 2)
        XCTAssertEqual(viewModel.helperReadiness, .ready)
        XCTAssertTrue(viewModel.canRestore)
    }

    func testMissingHelperBlocksConflictRestoreWithoutClearingEvidence() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        await viewModel.toggleMaster()
        harness.transport.values["hibernatemode"] = 0
        harness.helperSetup.readiness = .differentAccount
        await viewModel.reconcile()
        guard let conflict = viewModel.conflicts.first else { return XCTFail("Expected conflict") }
        let journal = harness.store.journal
        let writes = harness.transport.writes
        await viewModel.resolveConflict(conflict, choice: .restoreOriginal)
        XCTAssertEqual(viewModel.conflicts, [conflict])
        XCTAssertEqual(harness.store.journal, journal)
        XCTAssertEqual(harness.transport.writes, writes)
    }

    func testSleepNowRequiresReadinessAndActiveSessionWithoutStartingAnyWork() {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        viewModel.sleepNow()
        XCTAssertEqual(viewModel.errorMessage, viewModel.sleepDisabledReason)
        XCTAssertEqual(harness.transport.captureCalls, 0)
        XCTAssertTrue(harness.transport.writes.isEmpty)
        XCTAssertTrue(harness.preferences.writes.isEmpty)
        XCTAssertTrue(harness.mainQueue.isEmpty)
        XCTAssertTrue(harness.backgroundQueue.isEmpty)
    }

    func testCheckingAndLegacyRecoveryFreezePreferences() async {
        let harness = FakeDependencies()
        harness.store.legacy = Data("untrusted legacy bytes".utf8)
        let viewModel = harness.makeViewModel()
        let states = viewModel.settingStates
        viewModel.toggleSetting(.hibernateMode)
        XCTAssertEqual(viewModel.settingStates, states)
        XCTAssertTrue(harness.preferences.writes.isEmpty)
        await viewModel.reconcile()
        guard case .recoveryRequired = viewModel.controlState else { return XCTFail("Legacy evidence requires recovery") }
        viewModel.toggleSetting(.hibernateMode)
        await viewModel.revertToDefaults()
        XCTAssertEqual(viewModel.settingStates, states)
        XCTAssertTrue(harness.preferences.writes.isEmpty)
        XCTAssertTrue(harness.transport.writes.isEmpty)
        XCTAssertEqual(harness.store.legacy, Data("untrusted legacy bytes".utf8))
    }

    func testOffSelectionEditRechecksFreshProvenanceBeforePersistence() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        XCTAssertEqual(viewModel.controlState, .off)
        viewModel.toggleSetting(.disableTcpKeepAlive)
        XCTAssertEqual(viewModel.settingStates[.disableTcpKeepAlive], true)
        XCTAssertEqual(harness.preferences.writes, [BenzoPreferenceKey.settingStates])
        let states = viewModel.settingStates
        harness.store.legacy = Data("new evidence".utf8)
        viewModel.toggleSetting(.disableTcpKeepAlive)
        XCTAssertEqual(viewModel.settingStates, states)
        XCTAssertEqual(harness.preferences.writes, [BenzoPreferenceKey.settingStates])
        XCTAssertTrue(harness.transport.writes.isEmpty)
    }

    func testUnavailableControlsAreUncheckedAndCannotPersistAnEdit() async {
        let harness = FakeDependencies()
        harness.transport.values.removeValue(forKey: "hibernatemode")
        harness.transport.values.removeValue(forKey: "autopoweroff")
        harness.transport.values.removeValue(forKey: "proximitywake")
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        XCTAssertFalse(viewModel.isSelected(.hibernateMode))
        XCTAssertFalse(viewModel.isSelected(.disableProximityWake))
        XCTAssertEqual(viewModel.activeCount, 2)
        viewModel.toggleSetting(.hibernateMode)
        XCTAssertNotNil(viewModel.errorMessage)
        XCTAssertTrue(harness.preferences.writes.isEmpty)
        await viewModel.toggleMaster()
        XCTAssertTrue(viewModel.isActive)
        XCTAssertEqual(Set(harness.transport.writes.map { $0.cell.key.rawValue }), Set(["powernap", "womp"]))
    }

    func testSystemDefaultsRequiresResolvingConflictsFirst() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        await viewModel.toggleMaster()
        XCTAssertTrue(viewModel.canRestore)
        harness.transport.values["hibernatemode"] = 0
        await viewModel.reconcile()
        XCTAssertFalse(viewModel.canRestore)
        XCTAssertEqual(viewModel.conflicts.count, 1)
        guard let conflict = viewModel.conflicts.first else { return }
        await viewModel.resolveConflict(conflict, choice: .keepCurrent)
        XCTAssertTrue(viewModel.canRestore)
    }

    func testActiveSessionFreezesSelectionsAndSystemDefaultsRestoresCapturedValues() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        let originalValues = harness.transport.values
        await viewModel.toggleMaster()
        XCTAssertTrue(viewModel.isActive)
        let states = viewModel.settingStates
        viewModel.toggleSetting(.disableTcpKeepAlive)
        XCTAssertEqual(viewModel.settingStates, states)
        XCTAssertTrue(harness.preferences.writes.isEmpty)
        XCTAssertNotNil(viewModel.capturedAt)
        await viewModel.revertToDefaults()
        XCTAssertEqual(viewModel.controlState, .off)
        XCTAssertEqual(harness.transport.values, originalValues)
        XCTAssertNotNil(harness.store.receipt)
        XCTAssertFalse(harness.preferences.writes.contains(BenzoPreferenceKey.isActive))
    }

    func testFailedRestorationCannotApproveQuitAndPreservesEvidence() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        await viewModel.reconcile()
        await viewModel.toggleMaster()
        let originalJournal = harness.store.journal
        harness.transport.writeOutcome = .uncertain("Fixture authorization result is uncertain")
        let shouldQuit = await viewModel.prepareToQuit()
        XCTAssertFalse(shouldQuit)
        XCTAssertTrue(viewModel.executionUncertain)
        guard case .recoveryRequired = viewModel.controlState else { return XCTFail("Failed restore must remain recovery") }
        XCTAssertEqual(harness.store.journal?.sessionID, originalJournal?.sessionID)
        XCTAssertEqual(harness.terminationCalls, 0)
        let writes = harness.transport.writes.count
        let retry = await viewModel.prepareToQuit()
        XCTAssertFalse(retry)
        XCTAssertEqual(harness.transport.writes.count, writes)
        viewModel.quit()
        XCTAssertEqual(harness.terminationCalls, 1, "The menu requests AppKit termination; it does not discard evidence")
        XCTAssertNotNil(harness.store.journal)
        XCTAssertNotNil(harness.store.fence)
    }

    func testLoginSetterReachesOnlyInjectedRegisterAndUnregister() {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()

        viewModel.launchAtLogin = true
        viewModel.launchAtLogin = false

        XCTAssertEqual(harness.login.calls, ["register", "unregister"])
        XCTAssertTrue(harness.transport.writes.isEmpty)
    }

    func testLoginErrorsPropagateToViewModel() {
        let harness = FakeDependencies()
        harness.login.error = ShellError.executionFailed("fake login denied")
        let viewModel = harness.makeViewModel()

        viewModel.launchAtLogin = true
        XCTAssertEqual(viewModel.errorMessage, "Failed to update launch at login: fake login denied")
        viewModel.errorMessage = nil
        viewModel.launchAtLogin = false
        XCTAssertEqual(viewModel.errorMessage, "Failed to update launch at login: fake login denied")
        XCTAssertEqual(harness.login.calls, ["register", "unregister"])
    }

    func testDiagnosticsAndTerminationUseInjectedCallbacks() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()

        viewModel.loadDiagnostics()
        XCTAssertTrue(viewModel.isLoadingDiagnostics)
        XCTAssertEqual(harness.diagnosticCalls, 0)
        await harness.runBackgroundQueue()
        XCTAssertEqual(harness.diagnosticCalls, 3)
        XCTAssertTrue(viewModel.isLoadingDiagnostics)
        harness.runMainQueue()
        XCTAssertEqual(harness.diagnosticCalls, 3)
        XCTAssertFalse(viewModel.isLoadingDiagnostics)
        viewModel.quit()
        XCTAssertEqual(harness.terminationCalls, 1)
        XCTAssertTrue(harness.transport.writes.isEmpty)
    }

    func testDiagnosticReaderPreservesFailureTimeoutAndIncompleteCapture() async {
        let reader = FakeReadCommandRunner()
        let service = DiagnosticService(reader: reader)
        for termination in [Termination.exited(1), .timedOut, .cancelled, .signaled(15), .launchFailed("fixture")] {
            reader.outcome = CommandOutcome(stdout: Data("{\"SPUSBDataType\":[]}".utf8), stderr: Data("fixture error".utf8), termination: termination, outputComplete: true, outputTruncated: false, directChildStopped: true)
            let result = await service.fetchUSBDevices()
            guard case .failure(.commandFailed(let outcome)) = result else { return XCTFail("Failed capture must not become empty success") }
            XCTAssertEqual(outcome.termination, termination)
            XCTAssertEqual(outcome.stderr, Data("fixture error".utf8))
        }
        for (complete, truncated) in [(false, false), (true, true)] {
            reader.outcome = CommandOutcome(stdout: Data("{\"SPUSBDataType\":[]}".utf8), stderr: Data(), termination: .exited(0), outputComplete: complete, outputTruncated: truncated, directChildStopped: true)
            let result = await service.fetchUSBDevices()
            guard case .failure(.incompleteCapture(let outcome)) = result else { return XCTFail("Partial capture must not become empty success") }
            XCTAssertEqual(outcome.outputComplete, complete)
            XCTAssertEqual(outcome.outputTruncated, truncated)
        }
    }

    func testDiagnosticReaderUsesOnlyFixedInjectedReadsAndRejectsInvalidUTF8() async throws {
        let reader = FakeReadCommandRunner()
        let service = DiagnosticService(reader: reader)
        reader.outcome = completeOutcome("2026-11-02 12:00:00 -0500 Assertions PID 42 Created UserIsActive")
        let sleep = try await service.fetchSleepData().get()
        XCTAssertTrue(sleep.sessions.isEmpty)
        reader.outcomes = [completeOutcome("Data Types:\n    SPUSBDataType"), completeOutcome("{\"SPUSBDataType\":[]}")]
        let usb = try await service.fetchUSBDevices().get()
        XCTAssertTrue(usb.isEmpty)
        reader.outcome = completeOutcome("hibernatemode 3")
        let settings = try await service.readObservedSettings().get()
        XCTAssertEqual(settings.first?.actualValue, "3")
        XCTAssertEqual(reader.calls, [.sleepLog, .profilerDataTypes, .usbDevices, .currentSettings])
        reader.outcome = CommandOutcome(stdout: Data([0xff]), stderr: Data(), termination: .exited(0), outputComplete: true, outputTruncated: false, directChildStopped: true)
        guard case .failure(.malformedFormat) = await service.readObservedSettings() else { return XCTFail("Invalid encoding is unavailable") }
    }

    func testUSBSupportedEmptyAndNestedDeviceFixtures() throws {
        XCTAssertTrue(try DiagnosticService.parseUSBDevices("{\"SPUSBDataType\":[]}").get().isEmpty)
        XCTAssertTrue(try DiagnosticService.parseUSBDevices("{\"SPUSBDataType\":[{\"_name\":\"USB Bus\",\"_items\":[]}]}").get().isEmpty)
        let devices = try DiagnosticService.parseUSBDevices("""
        {"SPUSBDataType":[{"_name":"USB Bus","_items":[
          {"_name":"Hub","vendor_id":"0x1234","_items":[
            {"_name":"Keyboard","manufacturer":"Fixture","bus_power_used":"100"}
          ]}
        ]}]}
        """).get()
        XCTAssertEqual(devices.map(\.name), ["Hub", "Keyboard"])
        XCTAssertEqual(devices.map(\.power), [nil, .requiredCurrent(milliamps: "100")])
    }

    func testUSBMalformedOrAbsentDatatypeNeverBecomesEmptyOrPartialSuccess() {
        for json in ["not json", "{}", "{\"SPUSBDataType\":{}}", "{\"SPUSBDataType\":[{}]}", """
        {"SPUSBDataType":[{"_name":"USB Bus","_items":[
          {"_name":"Valid","manufacturer":"Fixture"},
          {"vendor_id":"0x1234"}
        ]}]}
        """, """
        {"SPUSBDataType":[{"_name":"USB Bus","_items":[{"_name":"Unknown device"}]}]}
        """, """
        {"SPUSBDataType":[{"_name":"USB Bus","_items":"invalid"}]}
        """, """
        {"SPUSBDataType":[{"_name":"USB Bus","_items":[{"_name":"Device","vendor_id":12}]}]}
        """] {
            guard case .failure = DiagnosticService.parseUSBDevices(json) else { return XCTFail("Malformed or unsupported USB capture was accepted: \(json)") }
        }
    }

    func testUSBDiscoverySelectsAdvertisedFormatAndDoesNotGuessFromExitZero() async throws {
        for (listing, format) in [
            ("Data Types:\n    SPUSBDataType\n    SPHardwareDataType", USBReportFormat.legacy),
            ("Data Types:\n    SPUSBHostDataType", .host),
            ("Data Types:\n    SPUSBDataType\n    SPUSBHostDataType", .host),
        ] {
            let reader = FakeReadCommandRunner()
            reader.outcomes = [completeOutcome(listing), completeOutcome("{\"\(format.rawValue)\":[]}")]
            let devices = try await DiagnosticService(reader: reader).fetchUSBDevices().get()
            XCTAssertTrue(devices.isEmpty)
            XCTAssertEqual(reader.calls, [.profilerDataTypes, format.command])
            XCTAssertTrue(reader.outcomes.isEmpty)
        }
        for listing in ["", "Data Types:\n    SPHardwareDataType", "SPUSBDataTypeUnsupported", "SPUSBHostDataType is not supported"] {
            let reader = FakeReadCommandRunner()
            reader.outcome = completeOutcome(listing)
            guard case .failure(.unsupportedFormat) = await DiagnosticService(reader: reader).fetchUSBDevices() else {
                return XCTFail("Unadvertised USB report must be unavailable, never an empty inventory")
            }
            XCTAssertEqual(reader.calls, [.profilerDataTypes])
        }
    }

    func testUSBSelectedReportFailureAndPartialCaptureNeverFallBack() async {
        let goodDiscovery = completeOutcome("Data Types:\n    SPUSBHostDataType\n    SPUSBDataType")
        let payload = Data("{\"SPUSBHostDataType\":[]}".utf8)
        let outcomes = [
            CommandOutcome(stdout: payload, stderr: Data(), termination: .exited(1), outputComplete: true, outputTruncated: false, directChildStopped: true),
            CommandOutcome(stdout: payload, stderr: Data(), termination: .timedOut, outputComplete: true, outputTruncated: false, directChildStopped: true),
            CommandOutcome(stdout: payload, stderr: Data(), termination: .exited(0), outputComplete: false, outputTruncated: false, directChildStopped: true),
            CommandOutcome(stdout: payload, stderr: Data(), termination: .exited(0), outputComplete: true, outputTruncated: true, directChildStopped: true),
            CommandOutcome(stdout: Data([0xff]), stderr: Data(), termination: .exited(0), outputComplete: true, outputTruncated: false, directChildStopped: true),
            completeOutcome("{\"SPUSBDataType\":[]}"),
            completeOutcome("{\"SPUSBHostDataType\":[{}]}"),
        ]
        for (index, outcome) in outcomes.enumerated() {
            let reader = FakeReadCommandRunner()
            reader.outcomes = [goodDiscovery, outcome]
            let result = await DiagnosticService(reader: reader).fetchUSBDevices()
            switch (index, result) {
            case (0...1, .failure(.commandFailed)), (2...3, .failure(.incompleteCapture)),
                 (4, .failure(.malformedFormat)), (5, .failure(.unsupportedFormat)), (6, .failure(.malformedFormat)): break
            default: XCTFail("Selected report failure was changed or discarded at case \(index)")
            }
            XCTAssertEqual(reader.calls, [.profilerDataTypes, .usbHostDevices])
        }
    }

    func testUSBHostDevicesIncludeBuiltInHubsAndKeepAllocationDistinctFromCurrent() throws {
        let devices = try DiagnosticService.parseUSBDevices("""
        {"SPUSBHostDataType":[
          {"_name":"USB 3.1 Bus","Driver":"FixtureController","USBKeyHardwareType":"Built-in","_items":[
            {"_name":"Built-in hub","USBKeyHardwareType":"Built-in","USBDeviceKeyVendorID":"0x1234","USBDeviceKeyProductID":"0x0001","_items":[
              {"_name":"Audio interface","USBKeyHardwareType":"Removable","USBDeviceKeyVendorID":"0x1234","USBDeviceKeyProductID":"0x0002","USBDeviceKeyVendorName":"Fixture","USBDeviceKeyPowerAllocation":"2.5 W (500 mA)","FutureField":{"ignored":true}},
              {"_name":"Zero allocation","USBKeyHardwareType":"Non-removable","USBDeviceKeyVendorID":"0x1234","USBDeviceKeyProductID":"0x0003","USBDeviceKeyPowerAllocation":"0 W (0 mA)"}
            ]}
          ]},
          {"_name":"Empty bus","Driver":"FixtureController","USBKeyHardwareType":"Built-in","_items":[]}
        ]}
        """, expectedFormat: .host).get()
        XCTAssertEqual(devices.map(\.name), ["Built-in hub", "Audio interface", "Zero allocation"])
        XCTAssertEqual(devices.map(\.power), [nil, .allocatedPower("2.5 W (500 mA)"), .allocatedPower("0 W (0 mA)")])
        XCTAssertEqual(devices[1].power?.label, "Power allocated")
        XCTAssertEqual(devices[1].power?.value, "2.5 W (500 mA)")
        XCTAssertEqual(USBPowerReport.requiredCurrent(milliamps: "0").label, "Current required")
        XCTAssertEqual(USBPowerReport.requiredCurrent(milliamps: "0").value, "0 mA")
        XCTAssertTrue(try DiagnosticService.parseUSBDevices("{\"SPUSBHostDataType\":[]}", expectedFormat: .host).get().isEmpty)
        XCTAssertTrue(try DiagnosticService.parseUSBDevices("""
        {"SPUSBHostDataType":[{"_name":"Empty bus","Driver":"FixtureController","USBKeyHardwareType":"Built-in"}]}
        """).get().isEmpty)
    }

    func testUSBHostMalformedOrUnknownNodesNeverBecomePartialSuccess() {
        let goodDevice = "{\"_name\":\"Good device\",\"USBDeviceKeyVendorID\":\"0x1234\",\"USBDeviceKeyProductID\":\"0x0001\"}"
        let badNodes = [
            "{}",
            #"{"_name":" ","USBDeviceKeyVendorID":"0x1234","USBDeviceKeyProductID":"0x0001"}"#,
            "{\"_name\":\"Device\",\"USBDeviceKeyVendorID\":12,\"USBDeviceKeyProductID\":\"0x0001\"}",
            "{\"_name\":\"Device\",\"USBDeviceKeyVendorID\":\"0x1234\"}",
            "{\"_name\":\"Device\",\"USBDeviceKeyProductID\":\"0x0001\"}",
            "{\"_name\":\"Device\",\"USBDeviceKeyVendorID\":\"0x1234\",\"USBDeviceKeyProductID\":\"0x0001\",\"USBDeviceKeyPowerAllocation\":500}",
            "{\"_name\":\"Device\",\"USBDeviceKeyVendorID\":\"0x1234\",\"USBDeviceKeyProductID\":\"0x0001\",\"_items\":{}}",
            "{\"_name\":\"Unknown device\",\"USBKeyHardwareType\":\"Built-in\"}",
        ]
        for node in badNodes {
            guard case .failure = DiagnosticService.parseUSBDevices("{\"SPUSBHostDataType\":[\(goodDevice),\(node)]}") else {
                return XCTFail("Malformed or unknown host node must reject the whole capture")
            }
        }
        for json in [
            "{\"SPUSBHostDataType\":{}}",
            "{\"SPUSBHostDataType\":[],\"SPUSBDataType\":[]}",
            "{\"SPUSBHostDataType\":[{\"_name\":\"USB bus\",\"USBKeyHardwareType\":\"Built-in\"}]}",
            "{\"SPUSBHostDataType\":[{\"_name\":\"USB bus\",\"Driver\":\"Fixture\",\"USBKeyHardwareType\":\"Built-in\",\"_items\":[{\"_name\":\"Unknown child\"}]}]}",
        ] {
            guard case .failure = DiagnosticService.parseUSBDevices(json) else { return XCTFail("Unsupported host report was accepted") }
        }
        var nested = goodDevice
        for _ in 0..<66 {
            nested = "{\"_name\":\"Hub\",\"USBDeviceKeyVendorID\":\"0x1234\",\"USBDeviceKeyProductID\":\"0x0001\",\"_items\":[\(nested)]}"
        }
        guard case .failure(.malformedFormat) = DiagnosticService.parseUSBDevices("{\"SPUSBHostDataType\":[\(nested)]}") else {
            return XCTFail("Unbounded host nesting must be rejected")
        }
    }

    func testSleepHistorySeparatesLiveReportBeforeDecoding() async throws {
        let reader = FakeReadCommandRunner()
        let service = DiagnosticService(reader: reader)
        let record = "2026-11-02 12:00:00 -0500 Sleep Entering Sleep state"
        let report = "\n2026-11-02 12:10:00 -0500 : Showing all currently held IOKit power assertions\nAssertion status system-wide:\n"
        var bytes = Data((record + report + "Listed by owning process:\n pid 12(Audio): named: ").utf8)
        bytes.append(0x8e) // MacRoman é in the live assertion name.
        func capture(_ data: Data, truncated: Bool = false) -> CommandOutcome {
            CommandOutcome(stdout: data, stderr: Data(), termination: .exited(0),
                           outputComplete: true, outputTruncated: truncated, directChildStopped: true)
        }
        reader.outcome = capture(bytes)
        let history = try await service.fetchSleepData().get()
        XCTAssertEqual(history.sessions.count, 1)
        XCTAssertNil(history.sessions.first?.wake)
        reader.outcome = capture(bytes, truncated: true)
        guard case .failure(.incompleteCapture) = await service.fetchSleepData() else { return XCTFail("Truncated log") }
        for invalid in [Data(record.utf8) + Data([0x8e]) + Data(report.utf8),
                        Data((record + "\nAssertion status system-wide:\n").utf8) + Data([0x8e])] {
            reader.outcome = capture(invalid)
            guard case .failure(.malformedFormat) = await service.fetchSleepData() else { return XCTFail("Bad history bytes") }
        }
    }

    func testSleepLogMaintenanceBoundariesAndFullWakePromotion() throws {
        let data = try DiagnosticService.parseSleepLog("""
        2026-11-02 11:00:00 -0500 Sleep    Entering Sleep state
        2026-11-02 11:10:00 -0500 Sleep    Entering DarkWake state due to 'Clamshell Sleep'
        2026-11-02 11:20:00 -0500 Wake     DarkWake to FullWake from Deep Idle due to UserActivity
        2026-11-02 12:00:00 -0500 Sleep    Entering Sleep state
        2026-11-02 12:01:00 -0500 Start    powerd process is started
        2026-11-02 12:02:00 -0500 Wake     Wake from Normal Sleep
        2026-11-02 13:00:00 -0500 Sleep    Entering Sleep state Using BATT (Charge:63%)
        2026-11-02 13:01:00 -0500 Wake  Requests    [process=fixture]
        2026-11-02 13:02:00 -0500 Assertions   PID 42 Created "Charge:in progress"
        2026-11-02 13:03:00 -0500 Assertions   PID 42 Released UserIsActive Using AC(Charge: 100)
        2026-11-02 13:05:00 -0500 DarkWake    DarkWake from Deep Idle due to RTC
        2026-11-02 13:10:00 -0500 Wake     DarkWake to FullWake [CDNVA] due to HID Activity: Using AC (Charge:62%)
        """).get()
        XCTAssertEqual(data.sessions.count, 3)
        XCTAssertNil(data.sessions[2].pairedWake)
        XCTAssertNil(data.sessions[1].pairedWake)
        XCTAssertEqual(data.sessions[0].pairedWake?.reason, "HID Activity")
        XCTAssertEqual(data.sessions[0].batteryAtSleep, 63)
        XCTAssertEqual(data.sessions[0].batteryAtWake, 62)
    }

    func testSleepLogSupportedNoEventCaptureVersusUnsupportedOrMalformedCandidates() throws {
        let data = try DiagnosticService.parseSleepLog("""
        Time stamp                Domain                 Message
        2026-11-02 12:00:00 -0500 Assertions PID 42 Created UserIsActive
        2026-11-02 12:01:00 -0500 Wake Requests [process=fixture request=Maintenance]
        """).get()
        XCTAssertTrue(data.sessions.isEmpty)
        XCTAssertNil(data.lastWake)
        for log in ["", "unrecognized log format", "Time stamp Domain Message", """
        2026-11-02 12:00:00 -0500 Assertions PID 42 Created UserIsActive
        malformed timestamp Sleep Entering Sleep state
        """, """
        2026-11-02 12:00:00 -0500 Sleep Entering Sleep state Charge:invalid
        """, """
        2026-11-02 12:00:00 -0500 Sleep Unsupported new event format
        """, """
        2026-11-02 12:00:00 -0500\tSleep\tUnsupported new event format
        """, """
        2026-11-02 12:00:00 -0500\tWake\tUnsupported new event format
        """, """
        2026-11-02 12:00:00 -0500 Wake Wake from Normal Sleep Charge:101%
        """] {
            guard case .failure = DiagnosticService.parseSleepLog(log) else { return XCTFail("Unrecognized or malformed sleep capture must be unavailable") }
        }
        let mixedDomains = """
        2026-11-02 12:00:00 -0500 Sleep Entering Sleep state
        2026-11-02 12:01:00 -0500 SleepEvent Entering Sleep state
        2026-11-02 12:02:00 -0500 Wake Wake from Normal Sleep
        """
        guard case .failure(.unsupportedFormat) = DiagnosticService.parseSleepLog(mixedDomains) else {
            return XCTFail("An unfamiliar sleep event must not let a later wake pair across it")
        }
    }

    func testSleepLogKeepsEventsSeparateAcrossTruncatedRows() throws {
        for domain in ["Sleep", "Wake", "DarkWake"] {
            let data = try DiagnosticService.parseSleepLog("""
            2026-11-02 12:00:00 -0500 Sleep Entering Sleep state
            2026-11-02 12:01:00 \(domain)
            2026-11-02 12:02:00 -0500 Wake Wake from Normal Sleep due to RTC
            """).get()
            XCTAssertEqual(data.sessions.count, 1, domain)
            let session = try XCTUnwrap(data.sessions.first, domain)
            XCTAssertNil(session.wake, domain)
            XCTAssertNil(session.duration, domain)
            XCTAssertEqual(data.lastWake?.kind, .fullWake, domain)
            XCTAssertEqual(data.lastWake?.reason, "RTC", domain)
            XCTAssertNil(data.lastWake?.pairedSleepID, domain)
        }
    }

    func testSleepLogPreservesMissingBatteryAndWakeReason() throws {
        let data = try DiagnosticService.parseSleepLog("""
        2026-11-02 12:00:00 -0500 Sleep Entering Sleep state due to 'Software Sleep'
        2026-11-02 13:30:00 -0500 Wake Wake from Normal Sleep
        """).get()
        let session = try XCTUnwrap(data.sessions.first)
        XCTAssertEqual(data.sessions.count, 1)
        XCTAssertEqual(session.duration, 90 * 60)
        XCTAssertNil(session.batteryAtSleep)
        XCTAssertNil(session.batteryAtWake)
        XCTAssertNil(session.batteryDelta)
        XCTAssertNil(session.wakeReason)
        XCTAssertNil(data.lastWake?.reason)
        let tabData = try DiagnosticService.parseSleepLog("""
        2026-11-02 12:00:00 -0500\tSleep\tEntering Sleep state
        2026-11-02 13:30:00 -0500\tWake\tWake from Normal Sleep
        """).get()
        XCTAssertEqual(tabData.sessions.count, 1)
        XCTAssertEqual(tabData.sessions.first?.duration, 90 * 60)
    }

    func testSleepLogCapsFiveRecentSessionsAndRetainsExactWakeReason() throws {
        let log = (1...6).map { day in
            "2026-11-0\(day) 12:00:00 -0500 Sleep Entering Sleep state Charge:80%\n2026-11-0\(day) 13:00:00 -0500 Wake Wake from Normal Sleep due to UserActivity\tCharge:79%"
        }.joined(separator: "\n")
        let data = try DiagnosticService.parseSleepLog(log).get()
        XCTAssertEqual(data.sessions.count, 5)
        XCTAssertTrue(data.sessions[0].sleepTime > data.sessions[1].sleepTime)
        XCTAssertEqual(data.sessions.first?.batteryDelta, -1)
        XCTAssertEqual(data.lastWake?.reason, "UserActivity")
        XCTAssertEqual(data.sessions.first?.wakeReason, "UserActivity")
    }

    func testSleepLogPairsOnlyNearestSleepAndRetainsNewerIndependentWake() throws {
        let data = try DiagnosticService.parseSleepLog("""
        2026-11-02 22:00:00 -0500 Sleep Entering Sleep state
        2026-11-02 23:00:00 -0500 Sleep Entering Sleep state
        2026-11-03 00:30:00 -0500 Wake Wake from Normal Sleep due to RTC
        2026-11-03 01:00:00 -0500 Wake Wake from Normal Sleep due to XHC1: Using AC (Charge:82%)
        """).get()
        XCTAssertEqual(data.sessions.count, 2)
        XCTAssertEqual(data.sessions.first?.duration, 90 * 60)
        XCTAssertEqual(data.sessions.first?.wakeReason, "RTC")
        XCTAssertNil(data.sessions.last?.wake)
        let latestWake = try XCTUnwrap(data.lastWake)
        XCTAssertEqual(latestWake.reason, "XHC1")
        XCTAssertEqual(latestWake.kind, .fullWake)
        XCTAssertEqual(latestWake.battery, 82)
        XCTAssertEqual(latestWake.date.timeIntervalSince(try XCTUnwrap(data.sessions.first?.wakeTime)), 30 * 60)
        XCTAssertNil(latestWake.pairedSleepID)
    }

    func testSleepLogRetainsWakeOnlyAndNeverPairsDarkWake() throws {
        let maintenance = "2026-11-03 00:10:00 -0500 DarkWake DarkWake from Normal Sleep due to EC.DarkPME"
        let wakeOnly = try DiagnosticService.parseSleepLog(maintenance).get()
        XCTAssertTrue(wakeOnly.sessions.isEmpty)
        XCTAssertEqual(wakeOnly.lastWake?.kind, .darkWake)
        XCTAssertEqual(wakeOnly.lastWake?.reason, "EC.DarkPME")
        XCTAssertNil(wakeOnly.lastWake?.pairedSleepID)

        let sleep = "2026-11-02 23:00:00 -0500 Sleep Entering Sleep state"
        let withoutFullWake = try DiagnosticService.parseSleepLog([sleep, maintenance].joined(separator: "\n")).get()
        XCTAssertNil(withoutFullWake.sessions.first?.wake)
        XCTAssertEqual(withoutFullWake.lastWake?.kind, .darkWake)

        let data = try DiagnosticService.parseSleepLog("""
        \(sleep)
        \(maintenance)
        2026-11-03 01:00:00 -0500 Wake Wake from Normal Sleep due to User
        """).get()
        XCTAssertEqual(data.sessions.first?.duration, 2 * 3600)
        XCTAssertEqual(data.sessions.first?.wakeReason, "User")
        XCTAssertEqual(data.lastWake?.kind, .fullWake)
        XCTAssertEqual(data.lastWake?.pairedSleepID, data.sessions.first?.id)
    }

    func testSleepLogConsumesEqualTimeCandidateAndRejectsPairingAcrossClockRollback() throws {
        let equal = try DiagnosticService.parseSleepLog("""
        2026-11-02 12:00:00 -0500 Sleep Entering Sleep state
        2026-11-02 10:00:00 -07:00 Wake Wake from Normal Sleep due to RTC
        """).get()
        let equalWake = try XCTUnwrap(equal.lastWake)
        XCTAssertEqual(equal.sessions.first?.sleepTime, equalWake.date)
        XCTAssertNil(equal.sessions.first?.wake)
        XCTAssertNil(equalWake.pairedSleepID)
        let later = "2026-11-02 10:30:00 -0700 Wake Wake from Normal Sleep due to XHC"
        let consumed = try DiagnosticService.parseSleepLog("""
        2026-11-02 12:00:00 -0500 Sleep Entering Sleep state
        2026-11-02 10:00:00 -0700 Wake Wake from Normal Sleep due to RTC
        \(later)
        """).get()
        XCTAssertNil(consumed.sessions.first?.wake)
        XCTAssertEqual(consumed.lastWake?.reason, "XHC")

        let rollback = try DiagnosticService.parseSleepLog("""
        2026-11-02 12:00:00 -0500 Sleep Entering Sleep state
        2026-11-02 09:55:00 -0700 DarkWake DarkWake from Normal Sleep
        \(later)
        2026-11-02 10:31:00 -0700 Sleep Entering Sleep state
        2026-11-02 12:32:00 -0500 Wake Wake from Normal Sleep
        """).get()
        XCTAssertEqual(rollback.sessions.count, 2)
        XCTAssertNil(rollback.sessions.last?.wake)
        XCTAssertEqual(rollback.sessions.first?.duration, 60)
    }

    func testObservedSettingPresentationPreservesMissingAndUnknownValues() {
        let missing = ObservedSetting(key: "womp", actualValue: nil)
        XCTAssertEqual(missing.displayName, "Wake for network access")
        XCTAssertEqual(missing.displayValue, "Not reported")
        XCTAssertEqual(missing.rawDetail, "womp")
        for key in ["standby", "autopoweroff", "powernap", "proximitywake", "womp", "tcpkeepalive"] {
            XCTAssertEqual(ObservedSetting(key: key, actualValue: "0").displayValue, "Off")
            XCTAssertEqual(ObservedSetting(key: key, actualValue: "1").displayValue, "On")
            XCTAssertEqual(ObservedSetting(key: key, actualValue: "2").displayValue, "2")
        }
        for (raw, label) in [("0", "Standard sleep"), ("3", "Safe sleep"), ("25", "Hibernate"), ("99", "Mode 99")] {
            let setting = ObservedSetting(key: "hibernatemode", actualValue: raw)
            XCTAssertEqual(setting.displayValue, label)
            XCTAssertEqual(setting.rawDetail, "hibernatemode = \(raw)")
        }
        let unknown = ObservedSetting(key: "futurekey", actualValue: "1")
        XCTAssertEqual(unknown.displayName, "futurekey")
        XCTAssertEqual(unknown.displayValue, "1")
        XCTAssertEqual(unknown.rawDetail, "futurekey = 1")
    }

    func testObservedSettingsKeepMissingKeysAndRejectUnrecognizedOrMalformedData() throws {
        let settings = try DiagnosticService.parseObservedSettings("""
        System-wide power settings:
         hibernatemode 3
         standby\t1
        """).get()
        XCTAssertEqual(settings.map(\.key), SleepSetting.allCases.flatMap(\.pmsetKeys))
        XCTAssertEqual(settings.first?.actualValue, "3")
        XCTAssertEqual(settings.first?.id, "hibernatemode")
        XCTAssertNil(settings.first(where: { $0.key == "powernap" })?.actualValue)
        for output in ["", "unknownkey 1", "hibernatemode", "hibernatemode invalid", "hibernatemode 3\nhibernatemode 25"] {
            guard case .failure = DiagnosticService.parseObservedSettings(output) else { return XCTFail("Unsupported or malformed settings must be unavailable") }
        }
    }

    func testDiagnosticsPublishEachDatasetIndependently() async throws {
        let harness = FakeDependencies()
        harness.sleepResult = .failure(.unsupportedFormat)
        harness.usbResult = .success([USBDevice(name: "Fixture USB")])
        harness.settingsResult = .success([ObservedSetting(key: "hibernatemode", actualValue: "3")])
        let viewModel = harness.makeViewModel()
        viewModel.loadDiagnostics()
        let work = harness.backgroundQueue
        harness.backgroundQueue = []
        await work[0]()
        harness.runMainQueue()
        guard case .failure = viewModel.sleepData else { return XCTFail("Sleep failure must remain visible") }
        XCTAssertTrue(viewModel.usbDevices.isLoading)
        XCTAssertTrue(viewModel.observedSettings.isLoading)
        await work[1]()
        harness.runMainQueue()
        guard case .success(let devices) = viewModel.usbDevices else { return XCTFail("Independent USB result should publish") }
        XCTAssertEqual(devices.first?.name, "Fixture USB")
        XCTAssertTrue(viewModel.isLoadingDiagnostics)
        await work[2]()
        harness.runMainQueue()
        guard case .success(let settings) = viewModel.observedSettings else { return XCTFail("Independent settings should publish") }
        XCTAssertNotNil(viewModel.observedSettingsDate)
        XCTAssertEqual(settings.first?.actualValue, "3")
        guard case .failure = viewModel.sleepData else { return XCTFail("Other results must not erase the sleep failure") }
        XCTAssertFalse(viewModel.isLoadingDiagnostics)
        viewModel.closeDiagnostics()
        XCTAssertNil(viewModel.observedSettingsDate)
    }

    func testRetryingProfileReadPreservesDatedObservationAndProposal() async throws {
        let harness = FakeDependencies()
        let values = [ObservedSetting(key: "hibernatemode", actualValue: "3")]
        harness.settingsResult = .success(values)
        let vm = harness.makeViewModel()
        await vm.reconcile()
        let proposal = try XCTUnwrap(vm.proposedReview)
        vm.loadDiagnostics()
        await harness.runBackgroundQueue()
        harness.runMainQueue()
        let observedAt = try XCTUnwrap(vm.observedSettingsDate)

        harness.transport.captureError = RecoveryEvidenceError.invalid("Power source unavailable")
        let failed = try? await vm.readProfiles()
        XCTAssertNil(failed)
        guard case .success(let fallback) = vm.observedSettings else { return XCTFail("Missing fallback") }
        XCTAssertEqual(fallback, values)
        XCTAssertEqual(vm.observedSettingsDate, observedAt)

        harness.transport.captureError = nil
        _ = try await vm.readProfiles()
        XCTAssertEqual(vm.proposedReview, proposal)
        XCTAssertEqual(vm.observedSettingsDate, observedAt)
        XCTAssertEqual(harness.diagnosticCalls, 3)
        XCTAssertTrue(harness.transport.writes.isEmpty)
    }

    func testClosingDiagnosticsRejectsObsoleteResultsAcrossVisits() async {
        let harness = FakeDependencies()
        harness.sleepResult = .success(SleepReadPayload(sessions: [], lastWake: nil))
        harness.usbResult = .success([USBDevice(name: "Old USB")])
        harness.settingsResult = .success([ObservedSetting(key: "hibernatemode", actualValue: "25")])
        let viewModel = harness.makeViewModel()
        viewModel.showDiagnostics = true
        viewModel.loadDiagnostics()
        await harness.runBackgroundQueue()
        let obsolete = harness.mainQueue
        harness.mainQueue = []

        viewModel.showDiagnostics = false
        obsolete.forEach { $0() }
        guard case .idle = viewModel.sleepData else { return XCTFail("A closed visit must clear sleep history") }
        XCTAssertNil(viewModel.observedSettingsDate)
        XCTAssertFalse(viewModel.isLoadingDiagnostics)

        viewModel.showDiagnostics = true
        viewModel.loadDiagnostics()
        obsolete.forEach { $0() }
        XCTAssertTrue(viewModel.sleepData.isLoading)
        XCTAssertTrue(viewModel.usbDevices.isLoading)
        XCTAssertTrue(viewModel.observedSettings.isLoading)
        harness.sleepResult = .failure(.malformedFormat)
        harness.usbResult = .success([])
        harness.settingsResult = .success([ObservedSetting(key: "hibernatemode", actualValue: "3")])
        await harness.runBackgroundQueue()
        harness.runMainQueue()
        obsolete.reversed().forEach { $0() }
        guard case .failure(.malformedFormat) = viewModel.sleepData else { return XCTFail("Old completion overwrote new failure") }
        guard case .success(let devices) = viewModel.usbDevices else { return XCTFail("Expected new USB result") }
        XCTAssertTrue(devices.isEmpty)
        guard case .success(let settings) = viewModel.observedSettings else { return XCTFail("Expected new settings") }
        XCTAssertEqual(settings.first?.actualValue, "3")
        XCTAssertFalse(viewModel.isLoadingDiagnostics)
    }

    func testRefreshReadsOnlySleepHistoryAndRejectsObsoleteSameVisitResult() async {
        let harness = FakeDependencies()
        let viewModel = harness.makeViewModel()
        viewModel.loadDiagnostics()
        viewModel.loadDiagnostics()
        viewModel.refreshSleepHistory()
        XCTAssertEqual(harness.backgroundQueue.count, 3)
        await harness.runBackgroundQueue()
        let obsolete = harness.mainQueue.first
        harness.runMainQueue()

        harness.sleepResult = .failure(.unsupportedFormat)
        viewModel.refreshSleepHistory()
        viewModel.refreshSleepHistory()
        XCTAssertEqual(harness.backgroundQueue.count, 1)
        XCTAssertTrue(viewModel.sleepData.isLoading)
        obsolete?()
        XCTAssertTrue(viewModel.sleepData.isLoading)
        await harness.runBackgroundQueue()
        harness.runMainQueue()
        obsolete?()
        guard case .failure(.unsupportedFormat) = viewModel.sleepData else {
            return XCTFail("Obsolete read overwrote refreshed sleep data")
        }
        XCTAssertEqual(harness.diagnosticCalls, 4)
        XCTAssertTrue(harness.transport.writes.isEmpty)

        viewModel.closeDiagnostics()
        viewModel.refreshSleepHistory()
        XCTAssertTrue(harness.backgroundQueue.isEmpty)
    }

    func testObservedValuesDoNotFollowPreferencesOrActiveState() async {
        let harness = FakeDependencies()
        harness.settingsResult = .success([ObservedSetting(key: "hibernatemode", actualValue: "3")])
        let viewModel = harness.makeViewModel()
        viewModel.loadDiagnostics()
        await harness.runBackgroundQueue()
        harness.runMainQueue()
        await viewModel.reconcile()
        viewModel.toggleSetting(.disableTcpKeepAlive)
        await viewModel.toggleMaster()
        guard case .success(let settings) = viewModel.observedSettings else { return XCTFail("Observation disappeared") }
        XCTAssertEqual(settings, [ObservedSetting(key: "hibernatemode", actualValue: "3")])
        XCTAssertEqual(harness.diagnosticCalls, 3)
        XCTAssertTrue(viewModel.isActive)
        XCTAssertEqual(harness.transport.values["hibernatemode"], 25)
    }

    private func completeOutcome(_ output: String) -> CommandOutcome {
        CommandOutcome(stdout: Data(output.utf8), stderr: Data(), termination: .exited(0), outputComplete: true, outputTruncated: false, directChildStopped: true)
    }

}

extension BenzoCoreTests {
    func testReleaseComparisonUsesNumericStableVersionsAndFixedRepositoryLinks() async throws {
        let bytes = try releaseFixture()
        var requests: [URLRequest] = []
        let checker = ReleaseChecker(load: { request in
            requests.append(request)
            return (bytes, releaseResponse())
        })
        let result = try await checker.check(installed: AppVersion(shortVersion: "0.9.0", buildVersion: "1"))
        XCTAssertEqual(result, .available(version: "0.10.0", page: URL(string: "https://github.com/chrisrogers37/benzo/releases/tag/v0.10.0")!))
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests.first?.url?.absoluteString, "https://api.github.com/repos/chrisrogers37/benzo/releases/latest")
        XCTAssertNil(requests.first?.value(forHTTPHeaderField: "Authorization"))
        let equal = try await checker.check(installed: AppVersion(shortVersion: "0.10.0", buildVersion: "9"))
        XCTAssertEqual(equal, .current(version: "0.10.0"))
        let newerLocal = try await checker.check(installed: AppVersion(shortVersion: "1.0.0", buildVersion: "10"))
        XCTAssertEqual(newerLocal, .ahead)
    }

    func testUnknownLocalVersionsNeverFetchOrClaimCurrent() async {
        var calls = 0
        let checker = ReleaseChecker(load: { _ in calls += 1; return (Data(), releaseResponse()) })
        for value in [nil, "", "0.3", "v0.3.0", "0.3.0-beta.1", "0.3.0+dev", "0.٣.0", "01.2.3", "999999999999999999999.0.0"] as [String?] {
            do {
                _ = try await checker.check(installed: AppVersion(shortVersion: value, buildVersion: "1"))
                XCTFail("Invalid local version must not compare: \(value ?? "nil")")
            } catch { XCTAssertEqual(error as? ReleaseCheckError, .unknownVersion) }
        }
        XCTAssertEqual(calls, 0)
    }

    func testInvalidReleaseMetadataCannotClaimCurrentOrOfferAnUpdate() async throws {
        let fixtures: [[String: Any]] = [
            ["draft": true], ["prerelease": true], ["published_at": NSNull()],
            ["published_at": "not-a-date"], ["tag_name": "v0.10.0-beta.1"],
            ["tag_name": "v0.10.0/../../evil"], ["assets": []],
            ["assets": [["name": "Benzo-0.10.0.dmg", "state": "uploaded", "size": 0]]],
            ["assets": [["name": "Benzo-0.10.0.dmg", "state": "starter", "size": 5]]],
        ]
        for fixture in fixtures {
            let data = try releaseFixture(fixture)
            let checker = ReleaseChecker(load: { _ in (data, releaseResponse()) })
            do {
                _ = try await checker.check(installed: AppVersion(shortVersion: "0.10.0", buildVersion: "1"))
                XCTFail("Unpublished/incomplete/invalid release must not be reported current")
            } catch { XCTAssertEqual(error as? ReleaseCheckError, .unavailable) }
        }
    }

    func testHTTPFailuresAndMalformedOrOversizedBodiesRemainUnavailable() async throws {
        for status in [301, 403, 404, 429, 500] {
            let checker = ReleaseChecker(load: { _ in (try releaseFixture(), releaseResponse(status: status)) })
            do {
                _ = try await checker.check(installed: AppVersion(shortVersion: "0.9.0", buildVersion: "1"))
                XCTFail("HTTP \(status) must not succeed")
            } catch { XCTAssertEqual(error as? ReleaseCheckError, .unavailable) }
        }
        for data in [Data("not json".utf8), Data(repeating: 32, count: 1_048_577)] {
            let checker = ReleaseChecker(load: { _ in (data, releaseResponse()) })
            do {
                _ = try await checker.check(installed: AppVersion(shortVersion: "0.9.0", buildVersion: "1"))
                XCTFail("Invalid/oversized body must not succeed")
            } catch { XCTAssertEqual(error as? ReleaseCheckError, .unavailable) }
        }
    }

    func testStreamingBodyStopsAtLimitInsteadOfDrainingTheResponse() async throws {
        var received = 0
        let stream = AsyncStream<UInt8>(unfolding: {
            received += 1
            return received <= 1_048_600 ? 32 : nil
        })
        do {
            _ = try await ReleaseChecker.collect(stream)
            XCTFail("Oversized response must stop during receipt")
        } catch { XCTAssertEqual(error as? ReleaseCheckError, .unavailable) }
        XCTAssertEqual(received, 1_048_577)
    }

    func testUnexpectedResponseURLIsRejectedEvenWithValidMetadata() async throws {
        let response = HTTPURLResponse(url: URL(string: "https://attacker.invalid/releases/latest")!,
                                       statusCode: 200, httpVersion: nil, headerFields: nil)!
        let checker = ReleaseChecker(load: { _ in (try releaseFixture(), response) })
        do {
            _ = try await checker.check(installed: AppVersion(shortVersion: "0.9.0", buildVersion: "1"))
            XCTFail("Valid-looking metadata from another URL must not offer an update")
        } catch { XCTAssertEqual(error as? ReleaseCheckError, .unavailable) }
    }
}

extension BenzoCoreTests {
    @MainActor
    func testUpdateChecksAreExplicitAndOnlyOpenTheBrowserAfterASeparateAction() async throws {
        var requests = 0
        var opened: [URL] = []
        let model = UpdateViewModel(version: AppVersion(shortVersion: "0.9.0", buildVersion: "1"),
                                    checker: ReleaseChecker(load: { _ in
            requests += 1
            return (try releaseFixture(), releaseResponse())
        }), openURL: { opened.append($0); return true })
        XCTAssertEqual(requests, 0)
        XCTAssertEqual(model.state, .idle)
        await model.checkForUpdates()?.value
        XCTAssertEqual(requests, 1)
        XCTAssertTrue(opened.isEmpty)
        XCTAssertEqual(model.state, .checked(.available(version: "0.10.0", page: URL(string: "https://github.com/chrisrogers37/benzo/releases/tag/v0.10.0")!)))
        model.openReleasePage()
        XCTAssertEqual(opened.map(\.absoluteString), ["https://github.com/chrisrogers37/benzo/releases/tag/v0.10.0"])
    }

    @MainActor
    func testLeavingUpdatePanelDiscardsCompletedResultsWithoutCheckingAgain() async throws {
        for local in ["0.9.0", "0.10.0"] {
            var requests = 0
            let model = UpdateViewModel(version: AppVersion(shortVersion: local, buildVersion: "1"),
                                        checker: ReleaseChecker(load: { _ in
                requests += 1
                return (try releaseFixture(), releaseResponse())
            }), openURL: { _ in false })
            await model.checkForUpdates()?.value
            XCTAssertNotNil(model.message)
            model.openReleasePage()
            XCTAssertTrue(model.browserOpenFailed)
            model.cancelCheck()
            XCTAssertEqual(model.state, .idle)
            XCTAssertNil(model.message)
            XCTAssertNil(model.pageURL)
            XCTAssertFalse(model.browserOpenFailed)
            XCTAssertEqual(requests, 1)
        }
    }

    @MainActor
    func testCanceledCheckCannotReplaceNewerResultAndDuplicateClicksAreCoalesced() async throws {
        let started = expectation(description: "first request started")
        var first: CheckedContinuation<(Data, HTTPURLResponse), Error>?
        var calls = 0
        let model = UpdateViewModel(version: AppVersion(shortVersion: "0.10.0", buildVersion: "1"),
                                    checker: ReleaseChecker(load: { _ in
            calls += 1
            if calls == 1 {
                return try await withCheckedThrowingContinuation { first = $0; started.fulfill() }
            }
            throw URLError(.notConnectedToInternet)
        }), openURL: { _ in XCTFail("Checking must not open a browser"); return false })
        let abandoned = model.checkForUpdates()
        await fulfillment(of: [started], timeout: 1)
        XCTAssertNil(model.checkForUpdates())
        XCTAssertEqual(calls, 1)
        model.cancelCheck()
        await model.checkForUpdates()?.value
        XCTAssertEqual(model.state, .offline)
        first?.resume(returning: (try releaseFixture(), releaseResponse()))
        await abandoned?.value
        XCTAssertEqual(model.state, .offline)
        XCTAssertEqual(calls, 2)
    }

    @MainActor
    func testTransportCancellationClearsCheckingAndAllowsRetry() async {
        var calls = 0
        let model = UpdateViewModel(version: AppVersion(shortVersion: "0.3.0", buildVersion: "1"),
                                    checker: ReleaseChecker(load: { _ in
            calls += 1
            throw CancellationError()
        }), openURL: { _ in false })
        await model.checkForUpdates()?.value
        XCTAssertEqual(model.state, .idle)
        await model.checkForUpdates()?.value
        XCTAssertEqual(calls, 2)
        XCTAssertEqual(model.state, .idle)
    }

    @MainActor
    func testUpdateErrorsNeverBecomeCurrentAndBrowserFailureIsVisible() async {
        for (error, expected) in [(URLError(.timedOut) as Error, UpdateViewModel.State.offline),
                                  (URLError(.notConnectedToInternet), .offline),
                                  (ReleaseCheckError.unavailable, .unavailable)] {
            let model = UpdateViewModel(version: AppVersion(shortVersion: "0.3.0", buildVersion: "1"),
                                        checker: ReleaseChecker(load: { _ in throw error }), openURL: { _ in false })
            await model.checkForUpdates()?.value
            XCTAssertEqual(model.state, expected)
            XCTAssertEqual(model.pageURL, URL(string: "https://github.com/chrisrogers37/benzo/releases"))
            model.openReleasePage()
            XCTAssertTrue(model.browserOpenFailed)
        }
    }
}
