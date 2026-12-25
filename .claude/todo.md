# Benzo Open Work

## Power access status after the 8cc2ca4 MacBook test

- [x] Separate account permission from the settings switch in Power access.
- [x] Check granted, absent, unverified and pending states with local fakes.
- [x] Keep the MacBook result attached to 8cc2ca4 and record the UI delta for review.

### Review

The original offscreen Power access screen contained a disabled switch.
The revised access screens contain none. Done returned to Home with one
enabled Off switch. The active Power settings view kept its On switch.
23 targeted Swift assertion bodies passed under the CLT fallback. The
separate simulation patch passed 127 targeted interaction tests. No
helper, authorization or settings behavior changed. Include the display
fix in the next reviewed head, with full Xcode CI pending authorization.

## Power switch and legacy access

- [x] Identify the exact legacy rule boundary and the remaining owner decision.
- [x] Restore a persistent master control with a neutral locked state and guided preview.
- [x] Check the switch and administrator handoff with owned fixtures, without publishing or packaging.

### Review

Chris confirmed the old installation, completed the separate 0.3.0
recovery and tested 8cc2ca4 on the MacBook. Home, Diagnostics, preview
and cancellation passed. After account setup he applied Power Nap alone
on AC and Battery. Switching Off returned both displayed values to On.
See the [December 25 acceptance record](../docs/account-free-acceptance.md#recorded-observations).
Access removal remains unconfirmed. No repeat recovery or Power Nap test
is due. Full Xcode, XCTest, CI packaging and sleep/timer acceptance remain
open. No publishing or branch delivery is authorized.

## Read-only earlier settings review

- [x] Compare a lone, stable legacy backup on an older 0755 installation in the native popover.
- [x] Preserve incomplete evidence, old access and all current power values. Keep admission locked.
- [x] Exercise file and profile fixtures. Keep final DMG verification evidence with the private build.

### Review

At the c2efc9a review the six saved values matched on both reported sources.
The old rule path was present and the seventh original was unknown. No power
write was indicated. A read-only comparison shows matches, differences and
unavailable data separately. Keep current settings leaves admission locked.
The final CLT run passed 218 test bodies and 24 smoke checks. One earlier
fallback run stopped in an existing asynchronous assertion fixture. Both
subsequent runs passed. No XCTest or hardware acceptance is implied.

## Guided power review · local native candidate

- [x] Use managed values from the existing profile reader and keep Diagnostics independent of storage.
- [x] Put observation, optional suggestions and confirmation in separate views. No changes on navigation.
- [x] Compare the reviewed scope with fresh selected values before writing and preserve recovery checks.
- [x] Exercise distinct sources, changed or missing settings and restoration using injected fixtures. Review native renders.

### Review

A clean selection starts with Power Nap and network wake as suggestions.
An older saved selection stays editable. Current readings come only from macOS.
The review freezes both changed and matching values on each reported source.
A canceled or stale preview cannot authorize a write. A no-op leaves the last
real change intact. Storage failures keep recovery and proposals locked, with
a separate read-only startup snapshot and Diagnostics still available.

Swift 6.2 on the Command Line Tools linked arm64 macOS 13 debug and optimized
app and command targets. The fallback runner passed 215 test bodies and
24 smoke assertions. The offscreen renderer captured 25 synthetic views,
including clicks through both Keep and Apply with fake values. Full Xcode,
XCTest, keyboard and VoiceOver, and hardware acceptance remain open.
No installer, installed app, site, power control or existing recovery file
changed. Legacy migration remains outside this local candidate.

## Current settings and legacy review

- [x] Record the MacBook marker result and trace what the older backup proves.
- [x] Verify a single read-only developer check on offline fixtures.
- [x] Document ordinary startup, voluntary preview, recovery and verification in the product and contributor guidance.

### Review

The owner’s e938cdc check found an account-owned 0755 folder and the legacy
backup name. No listed modern or pending marker names were seen. The flat
snapshot and saved active flag cannot establish per-source ownership.
The one-time private developer comparison passed 29 offline fixture checks.
No MacBook data was read here. The [guided review](../docs/guided-power-review.md)
is a design for future implementation. The app, website and package remain
unchanged. The next evidence is the short MacBook comparison report.

## MacBook recovery investigation after e938cdc

- [x] Record the owner’s partial MacBook checks separately from fixture evidence.
- [x] Compare tagged backup paths with current first-run behavior under isolated creation masks.
- [x] Test that existing evidence, links and directory replacements cannot silently become fresh state.
- [x] Document the read-only decision path while the MacBook marker summary is outstanding.

### Evidence

The owner verified the warning icon, unknown status, locked controls and a
parsed sleep report on e938cdc. See [MacBook observations](../docs/account-free-acceptance.md).
The old backup lookup produced an empty 0755 folder under mask 022 in an
isolated reproduction. That result cannot identify the MacBook folder’s creator.
The current code created 0700 on a missing leaf. The fallback harness passed
181 test bodies under both 022 and 077, including link, replacement, pending
marker and temporary write fixtures. These are Swift assertions without XCTest.
No production change or replacement build. The metadata summary omits lock
and temporary files. Even three negative fields require further inspection
before proposing any permission change.

## MacBook follow-up on df93622

- [x] Trace the directory refusal and login check without reading host state. Retain every storage guard and the recovery interlock.
- [x] Explain unknown state on opening and in Last change. Keep the capsule plus a template warning and expose Diagnostics.
- [x] Preserve USB reports and tuck long assertions and raw settings into disclosures.
- [x] Check fresh and preexisting folders with isolated fixtures. Exercise sleep log variants, failure and pairing boundaries.
- [x] Review rendered panels and compile the production targets. Keep image verification with the private candidate.

### Local review of the MacBook follow-up

The app and command linked under Swift 6.2. The fallback harness passed 180 test
methods with Swift assertions, 24 smoke checks and 72 stub packaging checks.
Offscreen fixtures cover the revised warning, unknown history, four process
owners, long assertion detail, device requirements and read-only settings.
A missing leaf created private storage. Existing 0755 folders with and without
legacy evidence were refused without changes. Neither the MacBook folder nor
its log was inspected. See the private build evidence for mounted verification.
Full Xcode, XCTest and hardware acceptance remain open.

## Native Night Shift follow-up

- [x] Check main at #114, direction C, #113 and the native permission, data and recovery boundaries.
- [x] Render the current SwiftUI panels from manual-start fakes.
- [x] Bring the approved cover and type into the popover. Retain the capsule and existing actions.
- [x] Check timer, diagnostics, access and recovery for keyboard use, readable evidence and stable layout.
- [x] Compare light, dark, short and long fixtures, run available native and packaging checks, and prepare a local review.

### Local review

Swift 6.2 linked both arm64 targets with and without optimization. An isolated
harness ran 161 test methods using Swift assertions plus 24 smoke checks.
All 72 packaging checks used stubs. Offscreen SwiftUI fixtures covered 45 paired
states, timer selection and cancellation, Escape, Diagnostics and deferral.
Full Xcode, XCTest, a real DMG, installed keyboard and VoiceOver behavior,
permissions and physical sleep remain unverified. The site and its first-launch
capture stay at #114 for this native-only review.

## Live sleep assertions — November 16, 2026

- [x] Isolate from primary and sibling work; retain read-only host boundaries.
- [x] Add bounded assertion reader, strict model/parser and injected tests.
- [x] Add visible-only refresh ownership and compact Diagnostics section.
- [x] Mirror in active demo with lifecycle, error and independent dataset tests.
- [ ] Integrate after Diagnostics layout/USB sibling, review independently and pass CI.
- [ ] Merge reviewed final head; leave native installation/release/acceptance to original chat.

## Diagnostics layout and USB reporting — November 16, 2026

- [x] Refresh origin/main and isolate on `codex/diagnostics-layout-usb` from `5ddfa67`.
- [x] Align all Diagnostics sections to the full width with a 16-point inset;
  improve headings, wrapping and observed-setting labels without changing focus.
- [x] Discover the advertised USB report type and parse legacy/host schemas with
  bounded reads, truthful failure/empty states and distinct power allocation labels.
- [x] Mirror the active web demo and add injected native/web regressions.
- [x] Run local checks, browser inspection and independent source review.
- [x] Prepare delivery with required final-head full-Xcode/security CI and reviewed
  merge gates. The associated PR records remote CI and merge evidence.

Review: an independent source reviewer found no actionable findings and reran all
189 web tests under Node 24.22.1. Local build, moderate audit (zero vulnerabilities)
and compile-only typechecking of all 42 app-target sources passed. Browser checks
confirmed aligned sections, wrapped USB details and visible keyboard scroll focus.
Local CLT validation is not XCTest or native UI acceptance.

The installed app, power access/settings, login items and fleet stay untouched.
Physical sleep, native pixel/VoiceOver acceptance and the unexplained blue scroll
strip remain with the original sleep-testing chat. No native release or install.


## Complete engineering before paid enrollment — November 13, 2026

Owner clarified: finish the installable app and all engineering possible without
Apple Developer enrollment, signing credentials or notarization. Those remaining
distribution steps must not block source integration, packaging or ordinary tests.
This amendment integrates the existing draft work into the current recovery PR;
it does not open another dependent phase or modify the original worktrees.

- [x] Integrate manual update checker #103 and accessibility #105 with helper setup
  and recovery, preserving their tested behavior and active browser parity.
- [x] Adapt packaging #102 for a clearly labeled development DMG; validate both
  executable architectures, embedded daemon/plist, signatures and bundle metadata.
- [x] Prepare separate Developer ID signing and explicit notarization commands;
  no credential required or Apple upload during development packaging.
- [x] Run local web/packaging checks, independent review, full-Xcode CI and real
  development-DMG verification. Integration checkpoint `9d963d6` passed build
  run `43490604850` and security run `43490604908`; final artifact receipts belong
  in PR #104 and the local pre-enrollment handoff.
- [x] Remove the popover resize feedback loop observed in the old running app.
  A displayed, isolated SwiftUI/AppKit probe verified 180 → 360 → 420 (cap) → 140
  point sizing with settled frame-change counts. All app sources typecheck; the
  final layout commit must pass CI and artifact inspection before handoff.
- [x] Document install/setup/update/removal behavior, deferred signed acceptance,
  and a portable continuation before the eventual separately authorized reset.
- [x] Replace invented role entitlements with signed Info.plist markers after
  native launch rejected the otherwise verified development artifact. Preserve
  strict Developer ID/team/identifier admission. Parser tests, complete app/helper
  typechecks and a fresh metadata-signed GUI canary pass. The rebuilt Benzo
  artifact still requires final CI inspection and its own native walkthrough.

No relaxed helper identity check, automatic installer, public release, service
registration, enrollment purchase or host permission/power change is part of this
pre-enrollment work. The final signed artifact still needs native acceptance.

Review corrected a quit-admission race, guarded registration from read-only
distribution volumes, and made failed Git provenance inspection stop packaging.
Integration CI: 153 native tests, 120 web tests, Debug/universal Release builds,
67 packaging fixtures and actual development-DMG construction/read-only inspection
passed. Real Apple tools exposed two packaging assumptions: codesign needs
explicit XML output, and hdiutil reports canonical mount paths. Both are corrected
with regression coverage. Independent review also caught and corrected recursive
`@Published` preference rollback before push. Native UI/VoiceOver acceptance and
the eventual signed helper acceptance remain distinct from these checks.

## Lasting helper permission — November 13, 2026

- [x] Owner approved SMAppService direction and only the account completing setup
  (artemis on this Mac); enrollment in Apple Developer Program deferred.
- [x] Archive and remove the abandoned persistent-AppleScript prototype; retain
  the accepted recovery baseline and historical probe results.
- [x] Record scope, account policy and reset handoff requirements in
  [08_helper-authorization.md](../documentation/planning/tech_debt/benzo-remediation_2026-11-02/08_helper-authorization.md).
- [x] Implement and review authenticated helper enrollment, bounded operations,
  root-owned admission evidence, setup UX and active web parity.
- [x] Helper checkpoint 4f40b3b passed native/web tests, app/helper builds and security CI.
- [x] Integrate packaging, update checker and native accessibility in PR #104.
- [ ] Validate the signed artifact on approved hardware after credentials become
  available; retain the pending native UI/VoiceOver walkthrough as a separate gate.
- [ ] Verify remote source, accepted release assets and portable handoff before
  the user's later, separately performed factory reset.

## Website trust follow-through — 2026-11-04

- [x] Owner selected implementation of unowned website accessibility/trust work.
- [x] Isolate from main; exclude native/demo accessibility, updater, recovery and release owners.
- [x] Complete the [bounded website work](../documentation/planning/benzo-web-accessibility-trust_2026-11-04.md), including owner-approved MIT licensing and private reports to contact@benzo.work with best-effort handling.
- [x] Record independent review and local evidence. Owner subsequently authorized consolidation/merge through PR #98; its final checks, merge state and matching website deployment record delivery. No native execution or unrelated issue closures.

## Historical containment checkpoint — 2026-11-02

The pending-merge/check states in the two checkpoints below are historical.
P1/#95 and containment/reads/diagnostics #99–101 are merged. The
[current reconciliation](../documentation/planning/tech_debt/benzo-remediation_2026-11-02/07_backlog-reconciliation.md)
supersedes their queue: recovery/packaging/native acceptance remain with the
existing #104/#102 owner, update/installation with #103, and native/demo
accessibility with its separate session. This session's delivery is PR #98.

- [x] YAGNI scope amended and independently reviewed; user requested implementation.
- [x] Implement plan 03 on `implement/benzo-containment`, from `eed0a969b097142042dc4412424fbc71a04d2c0d`.
- [x] Verify web behavior, inspect native changes and complete independent review; fix dangling-parent evidence finding.
- [ ] Full-Xcode native checks and exact-head security CI; no native acceptance on this host.
- [x] Owner approved branch push, draft PR and automatic Vercel preview on 2026-11-03; merge/release remain held.

The current order is **03 → 01 → 04 → conditional 02**, as recorded in
`documentation/planning/tech_debt/benzo-remediation_2026-11-02/00_TECH_DEBT.md`.
Later dependent phases wait for user merge. This amendment supersedes the old
queue below; remaining manual recovery defects prevent an intermediate native release.

## Historical gated checkpoint — 2026-10-25

- [x] Phase 1 evaluation: `documentation/plans/00_benzo-evaluation_2026-10-25.md`.
- [x] Phase 2 plan and ironclad hardening: `documentation/plans/benzo-reorientation_2026-10-25/00_overview.md`; document corrections independently verified; recommended F1–F7 and Phase 3 approved with conditions on 2026-10-25.
- [ ] Phase 3 delivery: P1 PR #95 on `codex/benzo-build-foundation` has independent reviews and passing native/web/security CI at 0409b790, including the strengthened timer assertion. On October 26 the owner passed the manual visual/interaction check and explicitly waived before/after screenshots. This accepts regression parity, not conversion/design optimization. Required-check policy is applied; this documentation-only update still requires green PR-head checks, then user merge. P2 waits for that merge. See `documentation/plans/benzo-reorientation_2026-10-25/RUN_LOG.md`; one feature branch/PR per phase, user merges.

The Mac Mini is an always-on fleet host. Leave power settings, permission rules, login items and fleet processes untouched. Privileged/physical acceptance requires a separately approved test Mac. Outward and destructive actions retain their explicit approval gates.

## Historical backlog snapshot

The list below is retained as context. Its monetization, updater, release and hardware claims are not current authorization; the new plan records proposed issue dispositions.

Live tracker: **GitHub issues [#53–#82](https://github.com/chrisrogers37/benzo/issues?q=is%3Aissue+is%3Aopen+BZ-)**.
Archive + cross-reference: `documentation/planning/system-review_2026-07-07/04_github-issue-index.md`.

## Milestone 1 — Make the safety promise true

- [ ] #53 BZ-001 Restore on all termination paths
- [ ] #54 BZ-002 Robust pmset parsing + validate backup at save
- [ ] #72 BZ-020 Unit-test target with pmset fixtures
- [ ] #55 BZ-003 Deactivate refuses to fake success without backup
- [ ] #56 BZ-004 quit() surfaces restore failures
- [ ] #57 BZ-005 Rollback on partial pmset apply
- [ ] #61 #62 #63 #65 #66 #68 BZ-009/010/011/013/014/016 Settings-lifecycle fixes
- [ ] Kill-matrix verification (Cmd+Q, Force Quit, kill -9, logout, restart, crash)

## Milestone 2 — Frictionless, trustworthy install

- [ ] Apple Developer Program membership ($99/yr)
- [ ] #59 BZ-007 Hardened runtime + entitlements
- [ ] #58 BZ-006 Fix build-dmg.sh signing/notarization
- [ ] #71 BZ-019 CI compiles Swift + landing page
- [ ] #70 BZ-018 Release automation
- [ ] #69 BZ-017 Homebrew tap (or fix README)
- [ ] #64 #67 #74 BZ-012/015/022 Setup-flow correctness
- [ ] Retire "isn't notarized" copy (part of #81 umbrella)

## Milestone 3 — Monetization

- [ ] #60 BZ-008 License decision
- [ ] Merchant of record + offline license keys
- [ ] Trial + license UI
- [ ] #77 BZ-036 Sparkle auto-update
- [ ] #76 BZ-035 Logging + opt-in crash reporting
- [ ] #75 BZ-034 Clean uninstall flow
- [ ] #81 Landing page quality pass (includes #73 og-image, SEO, a11y)
- [ ] Privacy policy + terms page

## Backlog (umbrella issues)

- [ ] #78 Diagnostics correctness (BZ-024, 029, 030, 032, 050)
- [ ] #79 Sleep lifecycle & behavior (BZ-023, 025–028, 031)
- [ ] #80 Security hardening (BZ-033, 042)
- [ ] #82 Swift codebase debt (BZ-037, 044–049, 051, 052)

## Cleanup

- [ ] Close duplicate test issues #51, #52

## Recovery release continuation — November 3

- [x] Independently review and merge containment PR #99; merged-head build/security checks pass.
- [x] 01: PR #100 merged after independent review; full Xcode builds, 44 native tests, 39 web tests and security CI passed.
- [ ] 04: implementation, local checks, browser parity and independent review complete on `implement/benzo-diagnostics` from `a763f95`; full Xcode/required CI and merge pending.
- [ ] 02: settle dedicated target/authorization gates, implement recovery/quit, and verify on approved test hardware.
- [ ] Publish the native installer only after recovery fixes and native acceptance pass.

Owner requested reviewed merge then release and selected completing recovery fixes first. This supersedes earlier no-merge authority for this work; fleet host restrictions remain.
