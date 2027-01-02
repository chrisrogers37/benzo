# Benzo

**Understand your Mac’s sleep and wake activity. Change power settings from the menu bar and restore the values you started with.**

Benzo adjusts selected `pmset` sleep and wake settings. A configured value does not prove physical hibernation, USB power behavior or battery savings on a particular Mac.

## Current behavior

- **Published v0.4.0** supports manual apply and restore, Diagnostics and a manual
  update check. Its panel opens on the settings switch, with **Manage Power Access**
  below the disabled **Sleep Now** button. [Install v0.4.0](#install) or see
  [recovery and removal](#recovery-and-removal).
- **0.5.0 development source** adds Sleep Now and a cancelable 5/15/30/60-minute
  countdown for a verified active session. Diagnostics adds the Last Sleep and
  Last Change recap, live sleep activity and updated USB reporting. An installed
  v0.4.0 power command still supports apply and restore. An explicit power-access
  update adds sleep authority. Fresh 0.5.0 setup includes that authority.
  See the [sleep and timer scope](docs/sleep-timer.md),
  [live sleep observations](docs/live-sleep-assertions.md) and
  [USB reporting](docs/diagnostics-readback.md) for validation details.

### Using the 0.5.0 development preview

Click the pill in the menu bar. Choose **View diagnostics** or Option-click the
pill to see what macOS reported, without setting up power access. Choose **Back**
to see the latest sleep on the home screen if one was reported. The report clears
when you close the panel. **Awake now** shows current requests to delay sleep.
Expand **Activity details** for the individual processes. **Last change** shows
the separate record of your power settings.

Choose **View current settings**, then **Explore suggestions** and **Preview
changes** to see the proposed values for each power source. Turning the home
switch on also starts a review. You can choose **Keep my settings** to leave
without applying anything. If prompted, approve power access separately, then
return to the preview to decide whether to apply. The **…** menu includes
Manage power access, Launch at login, Check for updates and Quit. If a settings
session or recovery is active, clicking the pill takes you directly to it. A
countdown keeps running when you close the panel. Reopen it and choose **Cancel
timer** to stop the countdown.

The current source implements a manual apply-and-restore workflow. Choices are
editable only when no unresolved session or recovery evidence exists. Apply
rechecks the proposal and captures the per-profile originals before writing.
If the readings changed, Benzo asks you to review again. Applying freezes the
selection. Switching Off, choosing **Restore settings**, or quitting attempts
to restore the values Benzo changed. If everything
already matches the selected values, Benzo stays Off because there is nothing to
restore.

If a setting changes unexpectedly, choose **Keep current value** to stop managing
that value, **Restore original…** to review and confirm an overwrite, or **Decide
later** to leave the conflict open with its evidence intact. A same-boot
uncertain command blocks further writes even when a later read matches. A
verified later boot permits reconciliation of the evidence without issuing a new
power command to change settings or request sleep. If quit-time restoration fails,
the app offers Retry, Stay Open or Quit Anyway. Quit Anyway preserves recovery
evidence. Legacy flat backups cannot prove per-profile originals. Their recovery
and any old permission-rule retirement require administrator-assisted review
outside the app. Benzo leaves the old rule in place. Account-free setup,
apply/restore, apply/quit and relaunch were checked on an Apple silicon Mac Mini
with macOS 26.1 using source
`09ce88f` (0.3.0 build 1). That evidence does not cover the final v0.4.0 package or
every native acceptance case; see the [acceptance record](docs/account-free-acceptance.md),
[remediation plan](documentation/planning/tech_debt/benzo-remediation_2026-11-02/00_TECH_DEBT.md)
and [recovery plan](documentation/planning/tech_debt/benzo-remediation_2026-11-02/02_recovery-engine.md).

**Manage power access** opens setup for the Mac account using Benzo.
**Set up power access** requests one administrator
approval. It installs a finite, one-shot power command and a rule for that account; no daemon or background service is installed. Ordinary On, Off and
quit use the retained grant without another administrator prompt. Programs running
as that account can invoke the same limited commands; this is account-level
access, not an app-exclusive privilege. The separate legacy-rule observation never
installs, repairs or retires the old `/private/etc/sudoers.d/benzo` rule. To remove
that rule, see [access from earlier versions](#access-from-earlier-versions).

## Install

**Download** `Benzo-0.4.0.dmg` from [Releases](https://github.com/chrisrogers37/benzo/releases).

The v0.4.0 download contains **Benzo Development.app**. The name is intentional.
The public DMG uses the same bytes as the CI development DMG. No Apple Developer
membership is needed to build Benzo or use its power controls after setup.

Before replacing an older copy, switch it Off, let it restore settings, and quit.
Do not run the old and new apps together. If that copy is older than 0.4.0, also
remove the [access it installed](#access-from-earlier-versions).

An ad-hoc build is unnotarized. After a trusted browser download, copy the app to
Applications. If macOS blocks opening it and you choose to trust that exact copy,
use **System Settings → Privacy & Security → Open Anyway**, then confirm Open.
This is a per-app decision; keep Gatekeeper enabled and preserve quarantine.
See [Apple’s opening guidance](https://support.apple.com/en-us/102445). Signing
and notarization are optional distribution improvements, separate from power setup.

**Homebrew** can use the cask in this repository via an [explicit tap URL](https://docs.brew.sh/Taps).

```sh
brew tap chrisrogers37/benzo https://github.com/chrisrogers37/benzo
brew install --cask chrisrogers37/benzo/benzo
```

### First launch in v0.4.0

1. Open **Benzo Development** from Applications and click the pill in the menu bar.
   Choose **Diagnostics** to review sleep and wake events without granting power access.
2. To change settings for the whole Mac, choose **Manage Power Access** below the
   disabled **Sleep Now** button. Choose **Set Up Power Access** for your account.
   An administrator approves the limited commands once. Other programs in the
   same account can also use them.
3. Expand **Options**, select your settings and turn Benzo on. Turning it off
   attempts to restore the captured values. See [recovery and removal](#recovery-and-removal)
   if the restore fails or before uninstalling.

The [website demo](https://benzo.work/#preview) shows the v0.5.0 development
interface. Its home report, **Awake now**, **Sleep now** action and timer are
preview features.

## What it does

Benzo lives in your menu bar. It captures the available AC, battery and UPS
profiles, then applies only selected settings and profile/key values that are
reported and supported. **Set Up Power Access** asks once for administrator
approval and names the local account receiving access. The selected power settings
affect everyone using this Mac. Normal apply, restore, quit and relaunch reuse the
grant. **Repair / Update Power Access** is an explicit administrative action when
the installed tool needs attention; ordinary app updates keep working with a
compatible installed tool. Repair and removal are under **Manage Power Access →
Advanced** when access is ready. Readback checks reported values; hardware sleep
behavior is a separate outcome.

A setting is unavailable when any required key is absent from a reported
profile. Benzo disables that control and reports the missing profile/key; it
does not invent profiles or values.

See the [privacy notes](PRIVACY.md) for
what Benzo stores on your Mac and what the website does.

### Features

- **Manual settings** — choose available settings before applying; selections freeze for the session
- **Captured originals** — Off, Restore Settings and quit attempt to restore the exact pre-Benzo values recorded per profile
- **Conflict recovery** — keep the current value, restore the recorded original or defer the decision
- **Sleep Now and countdown** — the 0.5.0 preview requires an active, verified settings session and sleep-capable power access. A countdown can be canceled and never rearms on restart.
- **Diagnostics** — open Diagnostics or Option-click the menu bar icon to inspect reported sleep sessions, wake reasons, USB devices and current settings. Diagnostics is available before power setup. The 0.5.0 preview also shows active sleep assertions from apps and system services while Diagnostics is visible. These observations have no effect on power settings or Sleep Now.
- **Sleep and settings recap (0.5.0 preview)** — Last Sleep shows the latest macOS-reported interval and flags missing or independent wake evidence. Last Change shows the recorded values for the latest Benzo settings session, alongside a saved sleep-request outcome for that session when available. A recorded value describes the session evidence. Current Settings shows the separate macOS readback.
- **Account-specific setup** — the command checks the setup account's UID and persistent local account identity; another account cannot inherit access by reusing a user ID
- **Manual update check** — Check for Updates validates stable release metadata from
  the fixed GitHub repository. View Release opens that release’s page for manual
  installation. The check does not download or verify the DMG, and results clear
  when the popover closes.

### Recovery and removal

Before you remove or replace Benzo, switch it off and verify that your settings
have been restored. If a value changed outside Benzo, review the conflict.
In v0.4.0, **Keep Current** leaves that value alone. **Restore Recorded Original
Anyway** asks Benzo to overwrite it with the captured value. **Defer** leaves
the decision open. If you’re unsure, preserve the app and its recovery records.

Once the session is resolved and Benzo is off, you can revoke access through
**Manage Power Access → Advanced → Remove Power Access**. Confirm removal to
delete the recognized rule and installed command. The account ownership and
recovery records remain. Deleting the app alone leaves settings and permissions
in place.

#### What stays after uninstalling

Moving the app to the Trash or uninstalling the Homebrew cask removes the app
and nothing else. These stay on the Mac:

| What stays | Where |
| --- | --- |
| The power command | `/Library/PrivilegedHelperTools/com.chrisrogers37.benzo-command` |
| The rule that lets the setup account run it | `/private/etc/sudoers.d/benzo-command` |
| Account and execution records | `/private/var/db/com.benzo.command` |
| Recovery records and any earlier backup | `~/Library/Application Support/Benzo` |
| Preferences | `~/Library/Preferences/com.benzo.app.plist` |

While the command and its rule are there, programs in the setup account can still
run Benzo’s limited power commands. Choose **Remove Power Access** before you
uninstall to take both away. The records and preferences grant no access. A rule
from a version before 0.4.0 stays too; see
[access from earlier versions](#access-from-earlier-versions).

If the app is already gone, or a rule or backup from an earlier version keeps
**Remove Power Access** unavailable, an administrator can remove both files in
Terminal. If it’s unavailable for another reason, switch Benzo off and resolve any
open recovery first. Benzo needs the command to finish a recovery, and setup may
refuse to install it again.

First compare the output of `pmset -g custom` with the values you want. Benzo
changes only `hibernatemode`, `standby`, `autopoweroff`, `powernap`, `tcpkeepalive`,
`proximitywake` and `womp`. If its settings are still active, switch it off before you
go on, and install it again in the same account for that if necessary. Then remove the
files in this order:

```sh
sudo rm -i /private/etc/sudoers.d/benzo-command
sudo rm -i /Library/PrivilegedHelperTools/com.chrisrogers37.benzo-command
sudo visudo -c
```

The last command should report that the files parsed OK. Remove both files: if only
one is left, a later setup stops and asks for administrator recovery.

#### Access from earlier versions

Versions before 0.4.0 installed a different rule, `/private/etc/sudoers.d/benzo`.
It lets any program in any administrator account change power settings and put the
Mac to sleep without a password. Current versions don’t use this rule and don’t
remove it. An administrator can check for it and take it away in Terminal. The
current rule, `benzo-command`, has a similar name and isn’t part of these steps.

1. Check every account that used an earlier version. If that version is running,
   switch it off, wait until it shows Off without an error, and quit it. If it isn’t
   running, its settings can still be active, so compare the output of
   `pmset -g custom` with the values you want. Benzo changed only `hibernatemode`,
   `standby`, `autopoweroff`, `powernap`, `tcpkeepalive`, `proximitywake` and `womp`.
   For reference, `~/Library/Application Support/Benzo/original-pmset.json` has the
   values from before Benzo’s first change. It’s a single reading and doesn’t say which
   power source it belongs to. If the values are wrong, leave the rule in place and read
   [recovery records](#recovery-records) first. Once they’re right, move the earlier
   version to the Trash, because it can install the rule again. It’s named `Benzo.app`;
   version 0.4.0 is `Benzo Development.app`.
2. List the folder. If no entry is named exactly `benzo`, there is nothing to remove.

   ```sh
   sudo ls -l /private/etc/sudoers.d
   ```

3. Read the rule.

   ```sh
   sudo cat /private/etc/sudoers.d/benzo
   ```

   Versions 0.2.0 and 0.2.1 wrote `%admin ALL=(root) NOPASSWD: /usr/bin/pmset` and
   an empty line. Version 0.3.0 wrote a line that starts with `Cmnd_Alias BENZO_PMSET =`, then
   `%admin ALL=(root) NOPASSWD: BENZO_PMSET`. If the file says anything else, leave
   it in place and ask whoever manages the Mac.
4. Move the rule to your home folder. It has no effect there, and you keep the copy
   that Benzo asks you to preserve.

   ```sh
   sudo mv -i /private/etc/sudoers.d/benzo ~/benzo-old-rule.txt
   ```

5. Check the result. The first command should report that the files parsed OK. The
   second lists what your account may run. If an entry still names `pmset`, another
   rule grants it, so ask whoever manages the Mac.

   ```sh
   sudo visudo -c
   sudo -l
   ```

Keep `~/Library/Application Support/Benzo`. If it contains a backup from an earlier
version, power controls stay locked after the rule is gone.

#### Recovery records

Legacy recovery is administrator-assisted: historical flat originals do not
establish profile identity, and the app will not infer or adopt those values.
Review the prior controller and exact affected settings with an administrator;
preserve the original evidence and existing rule. Rule retirement is a separate
administrator action after recovery and verification; the steps are under
[access from earlier versions](#access-from-earlier-versions). Removing the app is not
verified restoration or permission-rule retirement. The cask preserves the
backup and existing rule during removal. Do not delete invalid or unreadable
evidence to reactivate the app. Seek help through
[GitHub issues](https://github.com/chrisrogers37/benzo/issues). Share only
redacted details. Keep private backups and full logs off public issues.

Legacy backup bytes, an unretired rule, or saved legacy-active state without a
final journal keep normal controls unavailable. This version has no in-app legacy acknowledgement or
migration; administrator review alone does not clear those gates. Preserve the
evidence while arranging recovery and retirement outside the app.

Recovery storage requires an account-owned private directory (0700) and regular
private files (0600). Older installations may have different permissions. An
interrupted save may also leave `.benzo-*.tmp` evidence in
`~/Library/Application Support/Benzo`. For either storage error, preserve the
entire directory and ask an administrator to inspect its ownership, permissions,
and recovery generations together with execution evidence. Do not automatically
change permissions or remove temporary files to bypass Recovery Required.

The one-shot command is installed at
`/Library/PrivilegedHelperTools/com.chrisrogers37.benzo-command`; its exact policy is
`/private/etc/sudoers.d/benzo-command`. The policy grants only fixed commands with
the installed binary’s digest to the setup account, not arbitrary shell commands
or unrestricted `pmset`. The command rechecks the account’s UID and persistent
GeneratedUID and accepts bounded, typed requests. Root-owned account and execution
evidence stays in `/private/var/db/com.benzo.command` (0700, files 0600). Missing,
corrupt or interrupted evidence fails closed; no administrator credentials are stored.

Before repair, restore or resolve the settings session. Reinstallation requires
explicit setup and retains the original owner. If revocation or a missing tool
prevents restoration, preserve the app and records for administrator-assisted
recovery. Do not delete evidence to bypass the gate.

Historical daemon builds may leave a service and `/private/var/db/com.benzo.helper`
state. Restore with the old build and resolve those artifacts explicitly before
switching to the command architecture. The new app does not adopt or erase old
daemon authority, legacy flat backups, or old sudoers rules automatically.
The remaining installation and native checks are in the
[account-free acceptance checklist](docs/account-free-acceptance.md).

## Native command execution

The read runner has bounded time and output, with separate stdout/stderr capture.
The recovery transport uses unprivileged per-profile reads and the installed
one-shot command through noninteractive `sudo` for exact-cell writes. The command
invokes fixed `/usr/bin/pmset` argument arrays, serializes admission, checks expected
values and durable revisions, and preserves uncertain execution across invocations.
AppleScript requests administrator approval only for explicit setup, repair/update
or removal; ordinary controls never fall back to an authorization prompt.
Request completion and subsequent readback are separate evidence; neither
establishes physical sleep behavior.

## Requirements

- macOS Ventura (13.0) or later
- Intel or Apple Silicon
- One administrator approval for initial power-access setup, limited to the account using Benzo
- No Apple Developer account, Developer ID signature, notarization or background-service approval is required for the power controls
- App opening remains subject to macOS security policy; the account-free artifact is explicitly unnotarized

## Build from source

Native builds require macOS and full Xcode; Command Line Tools alone cannot build
the project or its XCTest bundle. These commands compile the app without launching
it, then run the unhosted core tests with injected fakes:

```sh
export BENZO_TEST_DERIVED="$(mktemp -d "${TMPDIR:-/tmp}/benzo-derived.XXXXXX")"
xcodebuild -version
xcodebuild -project Benzo/Benzo.xcodeproj -scheme Benzo -configuration Debug -derivedDataPath "$BENZO_TEST_DERIVED" CODE_SIGNING_ALLOWED=NO build
xcodebuild -project Benzo/Benzo.xcodeproj -scheme Benzo -configuration Release -derivedDataPath "$BENZO_TEST_DERIVED" CODE_SIGNING_ALLOWED=NO build
xcodebuild -project Benzo/Benzo.xcodeproj -scheme BenzoCoreTests -destination 'platform=macOS' -derivedDataPath "$BENZO_TEST_DERIVED" CODE_SIGNING_ALLOWED=NO test
```

`BenzoCoreTests` does not host or launch the app. Its source list excludes the live
command and login adapters. Tests use injected commands, clocks and temporary
storage. The bounded read runner's fixture exception does not exercise privileged
execution. Full-Xcode Debug/Release builds and unhosted XCTest are required; a
Command Line Tools-only Swift check is not an XCTest pass. The
[native acceptance checklist](docs/account-free-acceptance.md) records the observed
account-free flow and remaining cases. Run relevant checks on an approved test Mac
after code and artifact checks are complete. Never
run privileged acceptance, sleep/reboot or unrelated fleet operations on the
always-on host without the owner’s explicit authorization. These checks do not
establish physical sleep or USB behavior.

## Package a functional account-free build

The compatibility flag remains `--mode development`. It produces a functional
account-free build with no Apple Developer membership or signing credentials:

```sh
./scripts/build-dmg.sh --mode development --output-dir /absolute/new/benzo-development
```

Full Xcode is required. The output directory must be new and its parent must
already exist. The resulting development DMG contains `Benzo Development.app`
and an Applications shortcut, with checksums and source provenance alongside it.
It is ad-hoc signed and unnotarized, with power controls available after explicit
setup. For v0.4.0, the public `Benzo-0.4.0.dmg` is a byte-identical alias of the
CI `Benzo-0.4.0-development.dmg`; both contain `Benzo Development.app`. It shares
Benzo’s bundle identifier and recovery storage with earlier builds; do not run two
copies together. CI builds and inspects the real DMG without installing, launching or granting power access.

The [release preparation guide](docs/release-preparation.md) covers artifact
checks and optional Developer ID signing/notarization. The
[native acceptance checklist](docs/account-free-acceptance.md) collects the
remaining user-involved checks. No packaging command publishes a release.

## Landing page

[benzo.work](https://benzo.work/) — built with React/Vite, with an interactive
preview of the development interface. Demo readings and power actions are simulated.

Use Node 24 LTS (24.15.0 or newer in the 24.x line); `.nvmrc` pins the version used
in CI. With nvm installed, run `nvm install` and `nvm use` first.

```sh
npm ci
npm test
npm run build
npm audit --audit-level=moderate
npm run dev
```

`npm test` runs Vitest, React Testing Library and jsdom interaction tests.
`src/landing/BenzoLanding.jsx` owns one `src/demo/useBenzoDemo.js` state and passes
it to `src/landing/NativeAppDemo.jsx`; `src/design/appPresentation.js` owns its
native presentation reference. Native UI changes must match this active demo.
Unbundled `BenzoHybrid`, `BenzoMockup` and their historical tests remain unchanged.

## Continuous integration and delivery

The `build` workflow runs web tests/build, full-Xcode Debug/Release builds and core tests, and
uploads a seven-day universal `.xcarchive` with distribution signing disabled plus
a functional account-free DMG with packaging evidence. These are
not Developer ID signing, notarization or native permission acceptance. The
separate `security` workflow retains npm audit and Gitleaks. The connected Vercel
Git integration can deploy previews on branch pushes and the site on main;
inspect and authorize deployment before push.

The [project mission](PROJECT_MISSION.md) describes where Benzo is headed. The
[remediation plan](documentation/planning/tech_debt/benzo-remediation_2026-11-02/00_TECH_DEBT.md)
and older reorientation plans record past decisions and recovery safety contracts.

## License

Benzo is licensed under the [MIT License](LICENSE). Third-party dependencies remain
under their own licenses.

## Security

To report a vulnerability, follow the [security policy](SECURITY.md). Send private
reports to contact@benzo.work; do not open a public issue for a suspected
vulnerability.
