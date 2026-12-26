# CLAUDE.md - Benzo

This file provides project-specific guidance for Claude Code. Update this file whenever Claude does something incorrectly so it learns not to repeat mistakes.

---

## Workflow Orchestration

### Plan Mode Default
- Enter plan mode for ANY non-trivial task (3+ steps or architectural decisions)
- If something goes sideways, STOP and re-plan immediately – don't keep pushing
- Use plan mode for verification steps, not just building
- Write detailed specs upfront to reduce ambiguity

### Subagent Strategy
- Use subagents liberally to keep main context window clean
- Offload research, exploration, and parallel analysis to subagents
- For complex problems, throw more compute at it via subagents
- One task per subagent for focused execution

### Verification Before Done
- Never mark a task complete without proving it works
- Diff behavior between main and your changes when relevant
- Ask yourself: "Would a staff engineer approve this?"
- Run tests, check logs, demonstrate correctness

### Core Principles
- **Simplicity First**: Make every change as simple as possible. Impact minimal code.
- **No Laziness**: Find root causes. No temporary fixes. Senior developer standards.
- **Minimal Impact**: Changes should only touch what's necessary. Avoid introducing bugs.
- **Demand Elegance** (Balanced):
  - For non-trivial changes: pause and ask "is there a more elegant way?"
  - If a fix feels hacky: "Knowing everything I know now, implement the elegant solution"
  - Skip this for simple, obvious fixes — don't over-engineer
  - Challenge your own work before presenting it

### Autonomous Bug Fixing
- When given a bug report: just fix it. Don't ask for hand-holding
- Go fix failing CI tests without being told how

---

## Project Overview

**Benzo** is a macOS menu bar utility for sleep and wake diagnostics and reversible power settings. The landing page is React/Vite on Vercel. See [PROJECT_MISSION.md](PROJECT_MISSION.md) for the proposed direction and [AGENTS.md](AGENTS.md) for contributor boundaries. The [remediation plan](documentation/planning/tech_debt/benzo-remediation_2026-11-02/00_TECH_DEBT.md) records the historical execution order and recovery contracts. The [sleep and timer follow-up](docs/sleep-timer.md) defines the current scope for sleep requests.

**Version**: 0.5.0 development (published release: 0.4.0)

### Architecture

```
Benzo/Benzo/                     — Swift macOS menubar app
├── App/
│   ├── BenzoApp.swift           — SwiftUI entry point, creates AppDelegate
│   └── AppDelegate.swift        — NSStatusItem, popover, ⌥-click diagnostics, dynamic icon
├── Models/
│   ├── SleepSetting.swift       — managed settings and exact key/value domains
│   ├── PMSetState.swift         — flat diagnostic parser and strict profile capture
│   ├── ControlState.swift       — checking, off, applying, verified, restoring, recovery
│   ├── RecoveryJournal.swift    — per-profile captured originals and operation evidence
│   ├── SettingsSessionSummary.swift — read-only recap of the latest settings session
│   ├── SleepIntent.swift        — durable evidence for a dispatched sleep request
│   ├── OriginalSettingsBackup.swift — legacy flat-backup decoder
│   ├── SleepSession.swift       — sleep/wake event with duration, battery delta, wake reason
│   ├── SleepAssertions.swift    — strict pmset assertion observation and classification
│   └── USBDevice.swift          — USB names and reported power requirements/allocations
├── Services/
│   ├── PMSetService.swift       — fixed pmset capture request and target mapping
│   ├── RecoveryTransport.swift  — unprivileged reads and exact-cell one-shot command writes
│   ├── CommandToolClient.swift  — explicit account setup, readiness, repair and removal
│   ├── CommandToolSetup.swift   — explicit one-prompt installation of the finite account grant
│   ├── CommandToolIdentity.swift — installed tool checks and local UID/GeneratedUID
│   ├── CommandRunner.swift      — bounded process transport and owned-fixture tests
│   ├── OperationCoordinator.swift — serialized apply, restore, conflict and admission
│   ├── SleepCountdown.swift     — app-lifetime countdown and cancellation
│   ├── DurableJournal.swift    — checked account-local recovery evidence and lock
│   ├── ExecutionFenceStore.swift — persistent potentially-executed request fence
│   ├── BootIdentityProvider.swift — validated kernel boot identity
│   ├── PermissionObservation.swift — metadata-only legacy-rule evidence, never readiness
│   ├── ReleaseChecker.swift     — explicit update check using GitHub release metadata
│   ├── BackupService.swift      — legacy flat-backup decoding only
│   └── DiagnosticService.swift  — bounded injected reads for logs, USB, assertions and settings
├── ViewModels/
│   ├── BenzoViewModel.swift     — frozen selection, control/recovery state and diagnostics
│   └── SleepAssertionsViewModel.swift — visible-only, memory-only sleep activity refresh
├── Views/
│   ├── PopoverContentView.swift — home report, panel navigation and power setup entry points
│   ├── MasterToggleView.swift   — power controls, Restore settings and recovery choices
│   ├── SleepNowButton.swift     — split sleep action, timer presets and cancelable countdown
│   ├── SettingRowView.swift     — individual setting checkbox row
│   ├── FooterView.swift         — Benzo menu and update results
│   ├── SetupView.swift          — explicit power access setup, repair, removal and readiness
│   ├── DiagnosticView.swift     — reported sleep sessions, wake reasons, USB and current settings
│   └── SleepAssertionsPanel.swift — live sleep observations and assertion details
└── Theme/
    └── BenzoTheme.swift         — Night Shift colors, typography, dimensions and button styles

src/BenzoHybrid.jsx              — unbundled historical page; legacy layout/copy only
src/components/BenzoMockup.jsx   — unbundled historical mockup and tests
src/landing/NativeAppDemo.jsx      — source-based interactive reproduction; original mockup retained as historical source
src/landing/BenzoLanding.jsx         — public landing page; single owner of interactive demo state
src/design/                     — core web tokens, CSS, copy, metadata, icons and app presentation
src/demo/                       — browser state/hooks and legacy compatibility fixture exports
Benzo/BenzoCommand/              — one-shot root command, finite protocol, installer and private authority store
Benzo/BenzoHelper/               — historical daemon source; not shipped or used by the command app
Benzo/BenzoTests/                — unhosted injected tests plus owned read-child/storage fixtures
scripts/build-dmg.sh             — archive, sign, notarize, and package as DMG
Casks/benzo.rb                   — Homebrew cask formula
```

### Key Principles

- **Power settings direction.** Follow the [guided power review](docs/guided-power-review.md) for future work. Read each actual power source at app startup. Recommendations are optional and differences from them are normal. Preview the exact requested changes, recapture before writing, verify readback and restore only owned changes. Keep Diagnostics available without power access.

- **Sleep observations**: Diagnostics polls the bounded unprivileged assertion reader only while visible. Failed refreshes retain explicitly stale observations; close discards process data. An unsettled child pauses further reads for the app session. This reader never changes sleep admission or power settings. See `docs/live-sleep-assertions.md`.

- **Mockup sync**: Any UI or behavioral change to the native app must also be reflected in `src/landing/NativeAppDemo.jsx`, `src/demo/useBenzoDemo.js` and `src/design/appPresentation.js`. `BenzoLanding` owns the single state. Preserve historical `BenzoHybrid`/`BenzoMockup` sources, reducer and tests.
- **Draft fidelity**: Marketing redesigns must preserve the native UI and interactive controls in `src/landing/NativeAppDemo.jsx`; keep demo navigation/disclosures outside the app panel. Verify against current Swift source, and reserve pixel-parity claims for comparison with an approved native screenshot.
- **Core web design**: Import redesigned page/demo presentation from `src/design/`. Keep one `useBenzoDemo` state in `BenzoLanding` for panel and page theme; never mirror the master switch in a second state. Marketing copy and native UI copy have separate owners inside the module. See `src/design/README.md`.
- **Recovery scope**: Manual apply captures immutable originals per reported profile and freezes selections. A setting is unavailable if any required key is absent from a reported profile. Off, Restore Settings and quit attempt to restore the exact captured pre-Benzo values. The [sleep and timer follow-up](docs/sleep-timer.md) requires verified active settings and a sleep-capable grant for Sleep Now and the app-lifetime countdown. Countdown scheduling stays in memory. Dispatched requests have separate durable intent and execution evidence. No timer rearm, hidden activation or blocker termination is permitted. Configuration readback, request completion and physical outcomes each require their own evidence. Conflicts offer Keep current value, Restore original… with confirmation, or Decide later. Same-boot execution uncertainty blocks further writes even if reads match. A verified later boot can allow reconciliation of evidence without making new power-setting writes or sleep requests. Legacy recovery and rule retirement require administrator-assisted steps outside the app. Flat backups cannot establish profile identity.
- **Power authorization**: The current account-free command architecture supersedes the old daemon amendment `08_helper-authorization.md`. `Contents/MacOS/BenzoCommand` is embedded in the app. Explicit Set Up Power Access installs it at `/Library/PrivilegedHelperTools/com.chrisrogers37.benzo-command` and creates only its exact digest-bound rule at `/private/etc/sudoers.d/benzo-command`. One administrator prompt names the initiating Mac account; the account is bound by UID plus GeneratedUID. Programs in that account can invoke the same finite commands. No daemon, XPC connection, custom signed role, Developer ID, paid Apple account or background-service approval is required. The tool accepts no client-supplied paths, shell, argv or environment. Root-owned authority/revisions/fences in `/private/var/db/com.benzo.command` supplement the GUI recovery journal; lost replies never permit replay. Normal On, Off, quit, startup and readiness checks never request elevation. App updates accept a compatible installed protocol without replacing the tool or comparing it to the new bundled hash. Repair/update is explicit, requires resolved settings and requests administrator approval. Preserve old daemon/flat-backup evidence; never silently migrate ownership or erase records.
- **Removal**: Explicit Remove Power Access requires resolved Off and no unresolved execution. It revokes the exact recognized command rule and removes the installed binary, retaining account ownership and recovery records. Failure retains evidence for explicit follow-up.
- **Updates**: Check for Updates performs one bounded, ephemeral GitHub metadata
  request after a user action. Release navigation uses the fixed repository and
  validated numeric version; no automatic download, polling or installation.
  Cancel requests and clear results on popover close/navigation. The canonical
  public DMG remains `Benzo-<version>.dmg` for the checker and Homebrew cask.
- **Privilege boundary**: Diagnostics and recovery reads run without elevation. Power-setting changes and sleep requests use the one-shot root command. Benzo distributes outside the Mac App Store.

---

## Development Workflow

1. Make changes
2. Compile Debug and Release with full Xcode; CI must run unhosted `BenzoCoreTests`. Command Line Tools-only checks are not XCTest. Native acceptance on this host is limited to the user's scoped task authorization.
3. Use Node 24 from `.nvmrc`; run `npm ci`, `npm test`, `npm run build`, and authorized browser checks with `npm run dev`.
4. Before declaring a PR ready, verify both app configurations, core tests, site tests/build and browser parity. Record blocked checks explicitly.

PRs run web/native build and test checks (`.github/workflows/build.yml`) plus `npm audit --audit-level=moderate` and Gitleaks (`.github/workflows/security.yml`). All required checks and independent review must pass before merge.

This Mac Mini is an always-on fleet host. Follow [AGENTS.md](AGENTS.md#host-safety-and-delivery) for task authorization, host safety and delivery. Keep source, CI, packaging, installed behavior and physical results distinct. See the [account-free acceptance record](docs/account-free-acceptance.md) for the tested flow and the cases still awaiting native acceptance. Use a branch for changes to main.

## Commands Reference

Use the [README’s native build and XCTest commands](README.md#build-from-source) for a task-owned derived-data directory and builds with signing disabled.

```sh
# Landing page
npm ci               # Exact lockfile install on Node 24 (.nvmrc)
npm test             # Vitest / React Testing Library / jsdom
npm run dev          # Dev server
npm run build        # Production build

# Distribution
./scripts/build-dmg.sh --mode development --output-dir /absolute/new/output
# Developer ID signing and explicit --notarize are separate stages; see docs/release-preparation.md.
```

## Code Style & Conventions

- SwiftUI for all views, `@ObservedObject`/`@Published` for state
- Use `BenzoTheme.swift` for the native light and dark appearances. The website uses the Night Shift palette and system fonts in `src/design/`. Keep the historical color exports for older fixtures.
- The public `/` route uses the approved design and system fonts; `/draft` redirects to it. Historical page files remain unbundled, and their old copy is not approved product guidance. Site publication does not complete broader P8/native acceptance.
- New `.swift` files must be registered in `project.pbxproj` in 4 places:
  1. `PBXBuildFile` section
  2. `PBXFileReference` section
  3. `PBXGroup` section (appropriate group: Views, Models, etc.)
  4. `PBXSourcesBuildPhase` section

## Things Claude Should NOT Do

- Don't add Swift files without registering them in `project.pbxproj` (4 sections)
- Don't change native app UI without updating the landing page mockup
- Don't use `womp` for USB wake — it's Wake-on-LAN (network wake) only
- Do not infer physical USB power behavior or hibernation from a pmset value; use declared hardware/OS evidence.

## Project-Specific Patterns

### pmset Learnings

- `womp` = Wake-on-LAN (network wake), NOT physical USB device wake. Labeled "Disable Network Wake" in the app.
- Do not promise USB wake prevention or zero power drain from `hibernatemode 25`; supported hardware/OS behavior must be observed separately.
- Existing releases installed a legacy rule at `/etc/sudoers.d/benzo`. The command app only observes that old rule at `/private/etc/sudoers.d/benzo`; presence never proves authorization or safe scope. Its new installer owns only `/private/etc/sudoers.d/benzo-command`. Preserve legacy rule, old daemon/root state and recovery evidence until prior restoration and explicit retirement; never treat the new grant as a migration.

### Distribution

- **Account-free distribution** — `--mode development` produces a functional ad-hoc-signed, unnotarized app with power controls available after one explicit setup approval. The v0.4.0 public `Benzo-0.4.0.dmg` is a byte-identical alias of CI's `Benzo-0.4.0-development.dmg`; retain the embedded `Benzo Development.app` name and label its trust state. Paid membership and notarization are optional distribution improvements, not gates on core functionality. Native acceptance remains distinct from source, CI or packaging success.
- **Optional signing** — `--mode developer-id` and explicit `--notarize` are retained for a later publisher-controlled distribution step. Do not upload, sign with credentials, publish or update the cask as an implicit part of a local build.
- **Opening** — users may choose the normal per-app Open Anyway flow for a trusted unnotarized download. Never disable Gatekeeper or strip quarantine. Follow `docs/release-preparation.md` and the single native checklist in `docs/account-free-acceptance.md`.
- Vercel Git integration can deploy previews on branch pushes and production on main; deployment remains separately approved.

---

## Self-Improvement Loop

After ANY correction from the user:
1. Acknowledge the correction
2. Update `.claude/lessons.md` with the pattern
3. Write rules that prevent the same mistake
4. Review lessons at session start for this project

## Task Management

1. **Plan First**: Write plan to `.claude/todo.md` with checkable items
2. **Verify Plan**: Check in before starting implementation
3. **Track Progress**: Mark items complete as you go
4. **Explain Changes**: High-level summary at each step
5. **Document Results**: Add review section to `.claude/todo.md`
6. **Capture Lessons**: Update `.claude/lessons.md` after corrections

---

_Update this file continuously. Every mistake Claude makes is a learning opportunity._
_After corrections, also update `.claude/lessons.md`._
