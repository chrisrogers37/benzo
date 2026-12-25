# Account-free native acceptance

Run this checklist on an explicitly approved test Mac after source tests and DMG
inspection are complete. It collects the remaining user-involved checks in one
place. Passing CI or signing verification does not check any box below. No Apple
Developer account is required. Physical sleep, hibernation, USB power behavior and
battery savings are outside these checks. The v0.4.0 release is authorized with
Sleep Now and its timer disabled. No sleep/reboot or further privileged acceptance
is authorized while the owner is AFK.

## Recorded observations

### December 25, 2026 · Night Shift 8cc2ca4 · MacBook Power Nap round trip passed

Chris opened the private **0.5.0 build 3** candidate from
`8cc2ca4fbabbe6ca5417cfdeb924acfe41499513`. The verified package identified
the DMG by SHA-256
`0417b260a6e94dd2aca35ada5a3736bf9ffe60747eff0423aabcdde6ebfc9ea9`.
These results come from Chris’s MacBook reports and screenshots of the
initial read-only visit and subsequent Power Nap test. The running executable
and installed command were not independently hashed on the MacBook.

After quitting the earlier app normally, Chris completed the one-time
recovery. The tool reported that it accepted the current settings, verified
unchanged Battery and AC profiles, archived the 0.3.0 rule, verified the
remaining policy, retained the original folder and verified private storage.
The seventh historical value remains unknown. Recovery is complete on this
MacBook. No repeat inspection or retirement is needed.

| Surface | Observed result |
| --- | --- |
| Home and menu · passed | Normal capsule, no legacy warning and a visible **Off** switch beside the ellipsis. The menu showed v0.5.0, Manage power access and Launch at login. |
| Diagnostics · passed | Off, **No changes recorded**, Sharing/Handoff under idle sleep, no system sleep assertions, and connected devices visible. These observations do not establish a cause for any past wake. |
| Current settings · passed | The combined AC and Battery view reported Safe Sleep, standby, Power Nap, TCP keep-alive, proximity wake and network wake enabled. Automatic power-off was unreported. |
| History · displayed, pairing unconfirmed | The Dec 24 9:16 PM sleep and Dec 25 2:58 PM wake appeared separately. The reported wake reason was `EC.RTC/UserActivity Assertion`. Two earlier entries showed 8:35 PM at minute precision. Neither a shared interval nor a duplicate record is established. |

#### Power Nap only · observed on the MacBook

| Step | Observed result |
| --- | --- |
| Preview and cancel · passed | Chris opened the proposal from Home and cancelled. The switch returned to **Off**. |
| Select and review · passed | Three suggestions appeared selected on this Mac. Chris deselected **Disable Network Wake** and **Disable Proximity Wake**, leaving **Disable Power Nap** alone. The preview showed exactly two changes, Power Nap **On → Off** on AC and Battery. |
| Account setup · observed | Chris approved the native administrator prompt for the local account. Benzo returned to the same proposal with **Apply 2 changes**. Setup alone did not apply the proposal. |
| Apply · passed | After explicit Apply the switch showed **On**, the menu icon turned pink and Power settings showed **Settings applied** and **Selected settings verified**. Both source rows showed only Power Nap **On → Off**. |
| Restore · passed | Chris switched Benzo Off. At 3:55 PM ET the switch showed **Off** and Current settings showed Power Nap **On** again for both AC and Battery. Safe Sleep, standby, TCP keep-alive, proximity wake and network wake matched the earlier display. Automatic power-off remained unreported. |

The evidence covers the displayed values only. No separate raw `pmset`
comparison was made. The initial selection on this account does not establish
fresh-install defaults. Switching Off restores settings and leaves the
account grant in place. **Removal of the test grant is unconfirmed.**

#### Power access display issue in 8cc2ca4

The owner saw **Benzo Is Ready** alongside a disabled **Off** switch
on Power access. That switch described the settings session, which made
the account grant look disabled. The follow-up removes the switch from
this screen and labels the account status explicitly. The MacBook test
above covers 8cc2ca4. The revised screen has only local fixture coverage.

#### Release readiness

This private universal Command Line Tools candidate passed the bounded
MacBook workflow above. The app and command are ad-hoc signed and
unnotarized. The DMG is unsigned. No pull request or push workflow runs
were found for this commit at handoff. Full Xcode builds, unhosted XCTest
and CI packaging remain open. The private recovery script is separate
from the app and outside the release artifact.

Sleep Now, timer operation, physical sleep and wake, VoiceOver, other
setting changes, restore on Quit, relaunch and access removal were not
demonstrated on this candidate. No further run of the completed Power Nap
test is requested. Keep the broader checklist below open. For release,
use the [packaging guide](release-preparation.md) and the
[sleep and timer checks](sleep-timer.md#verification) on the exact proposed
distribution artifact with separate authorization.

### Night Shift c2efc9a · MacBook legacy review, partial

The owner reported that **Review earlier settings** showed six saved keys
out of seven. All six matched on both AC and Battery. The saved active flag
was off. Benzo reported the old rule path present. **Keep current settings**
returned Home with the backup retained message, warning icon and power lock.
Home lacked the master switch in this build. No successful unlock, rule
identification, migration, restore or power change was demonstrated.
The subsequent 8cc2ca4 observations above cover the visible header switch.

### December 23, 2026 · Night Shift on MacBook, partial

The owner opened the private **0.5.0 build 3** candidate from
`e938cdce79a165329e1ff472b658093f35925050`. The following observations come
from the owner’s MacBook screenshots and feedback. The packaged DMG SHA-256 was
`d60ea827c271974a7af216e93e86332cb3e90e80691dd02cc559c073080eaa30`.
The copied executable was not independently hashed on that MacBook. This was
the ad-hoc Swift Command Line Tools build. Full Xcode and XCTest remain open.

| Surface | Observed result |
| --- | --- |
| Menu bar | The capsule with an exclamation mark was legible against the MacBook’s menu bar. |
| Home and Last change | Home reported an unknown last change, explained the lock and offered Diagnostics. Last change and Recovery folder both reported 0755 for the account’s Benzo folder. The required mode is 0700. Power controls remained locked. |
| History | Diagnostics displayed a December 23 sleep at 11:23 and wake at 11:33, a reported 9-minute interval, reason `EC.PowerButton/User` and battery from 96% to 96%. The displayed times are minute labels. Exact timestamps and the physical cause were not independently verified. |
| Awake now | The snapshot showed three idle-sleep prevention processes and no system-sleep assertions. These describe current requests only. |

At 12:35 ET the owner reported that every entry in the original e938cdc package
manifest passed. The read-only folder check reported account ownership, mode
0755 and the legacy backup name. It saw no listed modern recovery, execution or
pending marker names. The check does not open the backup or enumerate every
entry. The installed copy was not separately verified by that check.

The owner subsequently ran a separate read-only comparison. The only entry
seen was the earlier snapshot. The saved active flag was off and the old rule
path was present. All six saved keys matched both Battery and AC power.
The seventh original is unknown. No difference supports a power write.
The rule’s contents and effective permissions remain unverified.

**At the time of this test** the directory check failed before reading recovery records.
Preserve the folder, all records and the current session. An older release kept
the flat backup after switching off. Its presence establishes neither an active
settings change nor verified restoration. See the [legacy review](guided-power-review.md#review-an-older-installation).
No repair, permission change, power operation, physical sleep test or studio
equipment test was part of this acceptance. No checklist item below is closed by this report.

### November 15, 2026 · Account-free development artifact

On November 15, 2026, the owner exercised source
`09ce88f285dd73138763a7e5f35b5a0c80f1a392`, version **0.3.0 build 1**, on an
Apple silicon Mac Mini (`Mac16,10`), macOS **26.1 (25B78)**. This was the
account-free development artifact, distinct from the older public v0.3.0 release.
Its DMG SHA256 was
`89ca02e437b2e4859437a951e0347e3fde9e740017a3fbfad0b87b34632506f4`.

| Case | Observed result |
| --- | --- |
| Download and launch | Baseline evidence recorded a browser download with quarantine intact; later checks found the app running from Applications. The precise Gatekeeper interaction was not recorded. |
| Initial setup | The owner reported one setup approval. A noninteractive `version-v1` command returned the bound account identity successfully. |
| Apply | Disable Network Wake changed the reported AC `womp` value from 1 to 0; the journal recorded the original and successful readback. |
| Off | All reported settings matched the full baseline; the journal was resolved and its receipt matched. The owner reported no administrator prompt. |
| Second On → Quit | All reported settings again matched the full baseline, the journal and receipt agreed, execution sequence 4 was acknowledged and completed, and no Benzo process remained. The owner reported no administrator prompt. |
| Relaunch | The app ran from Applications, the full baseline still matched, and the owner reported Off with no new prompt. |

The evidence is retained locally in the
`benzo-account-free-acceptance-20261115-002657/` bundle:
`00-baseline.json`, `04-applied-system-check.json`, `05-off-system-check.json`,
`06-quit-system-check.json` and `07-relaunch-check.json`. Keep the original bundle
local; redact account and machine identifiers before sharing its contents.

These observations do **not** cover the final v0.4.0 build 2 UI/package. Native
other-account/UID-reuse checks, cancellation and failure paths, missing-tool
recovery, repair/removal/reinstall, compatible upgrades, legacy combined flows
and VoiceOver remain untested. Physical sleep was not exercised. The complete
checklist below remains open; source and CI tests do not fill those gaps.

## Checklist for an exact artifact

Record the source commit, version/build, app and DMG SHA256, macOS version, hardware,
account name/UID/GeneratedUID, chosen settings, initial profile values and outcome
for each case. Record prompt counts and what each prompt approved; distinguish
macOS’s initial per-app opening decision from Benzo’s power-access setup grant.
Preserve recovery evidence and stop privileged changes if a case becomes uncertain.

- [ ] **Existing installation.** If another Benzo is running, use that build to
  restore its captured settings, verify Settings Are Off, then quit before
  replacing the app. Keep its recovery records; do not remove evidence to get
  past a setup or recovery warning.
- [ ] **Downloaded artifact and opening.** Browser-download the exact DMG with
  quarantine intact; verify `SHA256SUMS`, mount and copy the app to Applications.
  Observe normal Gatekeeper handling. If the owner trusts this unnotarized copy,
  use its per-app Open Anyway option and confirm Open. Do not strip quarantine or
  disable Gatekeeper. Record any macOS policy restriction that prevents this.
- [ ] **One named-account setup.** With no unresolved legacy/session evidence,
  launch from Applications. Confirm startup, diagnostics and Check Again request
  no elevation. Choose Set Up Power Access once. The administrator prompt must
  identify the account receiving the finite grant and disclose Mac-wide power
  effects. Confirm one Benzo setup prompt, readiness only after verification, the
  exact installed command/rule, and no daemon/background-service registration.
  A different account must not gain access; recreated/reused UID must not inherit
  the original GeneratedUID-bound grant. The grant intentionally covers programs
  in the setup account, not only this app.
- [ ] **On → Off → On → Quit → relaunch.** Capture the full baseline; select only
  reported supported settings. Check each apply readback and exact captured-value
  restoration. Count no further administrator prompts across On, Off, second On,
  restore-on-Quit and relaunch. A successful readback is configuration evidence only.
- [ ] **Cancellation, denial and failures.** Cancel or deny initial setup on a
  clean test account and verify actionable feedback with controls disabled and
  evidence preserved. Exercise approved read/write/lost-reply failure cases with
  injected fixtures first; native failure testing must not introduce uncontrolled
  commands. Verify Retry/Stay Open/Quit Anyway, preserved originals/fences and no
  automatic replay or surprise elevation after a failed operation.
- [ ] **Revocation and missing tool.** From resolved Off, revoke access using the
  explicit removal flow and confirm later controls cannot write or automatically
  request approval. In an approved controlled missing/changed-tool case, retain
  records and verify actionable failure. If restoration becomes blocked, preserve
  the app/state and use administrator-assisted recovery; do not erase evidence.
- [ ] **Compatible app upgrade and explicit tool update.** Restore to Off and
  replace only the app with a compatible-protocol build. Relaunch, On, Off and Quit
  must reuse the existing grant without a new setup prompt. A tool update must use
  explicit Repair / Update Power Access with one approval. Active sessions or
  unresolved execution must block repair/removal. Failed update preserves owner
  and recovery records and must not silently grant another account access.
- [ ] **Removal and reinstall.** From resolved Off, open Manage Power Access,
  expand Advanced and confirm Remove Power Access.
  Verify only the exact recognized command rule and installed binary are removed;
  account/recovery records stay. Quit and remove the app. Reinstall, explicitly
  set up again and verify the original owner remains bound. A cancelled/failed
  removal must preserve usable recovery evidence and report the actual result.
- [ ] **Legacy and combined UI.** Where historical flat backups, old sudoers rules
  or daemon state exist, confirm they block unsafe adoption and are not erased.
  Restore with the prior build or arrange explicit manual resolution. Check the
  installed app with keyboard, spoken VoiceOver, menu entry/return, Reduce Motion,
  larger text/display and constrained placement. Check manual update navigation,
  stale-result clearing and recovery/setup interaction.

Mark each result observed, failed, or not run with evidence. Do not mark the whole
checklist accepted while any required case is unresolved. Source completion,
artifact creation, native acceptance and public release are separate outcomes.
