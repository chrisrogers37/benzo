# Guided power review

**Native candidate.** The guided preview and read-only comparison are implemented
locally. A lone, readable backup in an account-owned 0755 folder can be compared
under **Review earlier settings**. **Keep current settings** returns home without
granting access, changing files or persisting a recovery decision. Folder repair,
legacy rule retirement and automatic migration remain outside this version.
The private e938cdc build still uses the
existing [recovery and removal rules](../README.md#recovery-and-removal).
It has no in-app legacy migration. This design adds no new authority.

## Start with this Mac

When Benzo starts, read the current settings for every power source macOS
reports. Use the bounded, unprivileged `PMSetService.captureRequest` and
`ProfileSnapshot` parser independently of access setup and recovery admission.
Show the source and observation time. A failed read means **Unavailable** with
**Refresh**. Keep the rest of Diagnostics usable. Never fill missing values
with a suggestion, a saved selection or another source’s value.

In the normal popover, lead with sleep and activity evidence and **View
diagnostics**. In **Current settings**, show one plain-language row per
setting. Group equal values across sources. Show differences inline or by
switching between Battery, Power Adapter and UPS where available. Keep raw
keys behind **Technical details**. Ordinary variation is expected, including
differences from a Benzo suggestion. No warning, setup prompt or automatic
change follows from those differences.

## Offer a change

Keep the power switch in the header. A settled session can show On or Off.
During verification or recovery, replace the thumb with progress or a
lock. Turning on opens review without applying anything. Turning off uses
the existing guarded restore of the verified session's changes.

Omit the session switch on **Power access**. The account can retain its
grant while the session is Off. Show **Access granted**, **Access not
granted** or **Access unverified** for this account and keep the specific
reason visible. Show progress while checking or updating access.

Use **Explore suggestions** in a separate area. Explain what each option
does, why someone might want it and what they could lose. For example, a Mac
used away from the desk might benefit from fewer network wake requests, while
remote access to a sleeping Mac may matter at the desk. A request alone
cannot establish the cause of a wake.

An illustrative **Review changes** screen for a user who chose to disable
network wake could show the following.

| Power source | Wake for network access now | Proposed | Effect |
| --- | --- | --- | --- |
| Battery | Off | Off | Already matches |
| Power Adapter | On | Off | One change |

**Keep my settings** leaves the Mac alone. **Apply 1 change** is available only
after a deliberate selection and a complete preview. Show each underlying
key for a grouped choice. Explain the affected sources and any separate
access approval before proceeding. If nothing would change, report that and
end the review without a write or a newly claimed setting.

Build preview and apply from the same target calculation in
`OperationCoordinator`. After access approval, under existing admission,
capture the actual values again immediately before committing intent. If
the sources, selected values, available keys or proposed changes differ,
refresh the preview and require confirmation again. Never silently expand
scope. A saved selection or `SleepSetting.defaultEnabled` can never stand in
for the current value or for consent. Preserve unrelated edits. Journal the fresh originals and only the
selected differences. Retain per-cell preconditions, execution fencing,
receipts and readback. Report success only for verified results.

On restore, compare only cells Benzo owns with its last verified write.
Leave already-original and unrelated values alone. If a user or macOS has
edited an owned cell, show original, last write and current value with
**Keep current**, **Decide later** or an explicitly confirmed restore of
that cell. A failed or stale read cannot authorize a choice. Keep sleep
request admission separate.

## Review an older installation

Use one **Review earlier settings** action in the popover. Keep **View
diagnostics** available at every step. No Terminal steps belong in normal
setup. Begin with a read-only comparison in the existing popover.

> An earlier Benzo saved one set of values. We can compare them with this Mac
> today. The backup doesn’t say which power source it came from or which
> changes were completed.

1. **Inspect.** Reuse the no-follow directory checks in `DurableJournal`.
   Inspect without creating the folder or lock. Verify owner, parent chain,
   type, identity, permissions and access controls. Bound reads and reject
   links, multiple file links, replacements, unknown records and incomplete
   writes. Treat a nonprivate historical file as untrusted comparison data
   only. Never pass it to a command or grant normal storage admission.
2. **Compare.** Show saved, Battery, Adapter and UPS values only for known
   keys and reported sources. Distinguish missing data from matching values.
   Check legacy active state, old rule metadata and available journal,
   execution and sleep evidence independently. Preserve the originals.
3. **Choose the next action.** Offer only actions supported by the evidence.
   Explain the next step in plain language. Dismissal keeps the review
   available without repeated permission prompts.

| Evidence | Show and offer |
| --- | --- |
| No recovery signal, valid private storage or a genuinely new installation | Normal Diagnostics and optional suggestions. Follow the existing private creation path for a missing folder. |
| Confirmed empty, stable, account-owned folder with wider access and no other recovery signal | Explain the scope of **Make folder private**. Obtain separate consent, revalidate identity and exclusive access, restrict only that directory, then verify identity and mode. Run normal admission again. |
| Historical snapshot only | **Keep current settings** leaves power and evidence untouched. Matching values do not prove a prior restore. Differences do not prove Benzo made them. Never offer a bulk restore from this file. |
| Valid, same-account, same-host evidence proves specific owned changes and execution is settled | Use the normal recovery preview for those cells only. Require fresh comparison, explicit confirmation and verified readback. Preserve conflicts and unrelated edits. |
| Ambiguous identity or ownership, unresolved old rule, mixed records, damaged data, pending or uncertain execution | Explain the exact gap. Preserve all records. Keep power controls locked and provide a short, redacted review summary for assisted recovery. |

Folder privacy, legacy retirement and restoring power settings require
separate decisions. A populated folder cannot take the empty-folder route.
Only after an independently supported resolution of legacy ownership and
authorization could a future migration accept a current baseline with
explicit consent. Record that as **Current settings accepted**, never as
**Restored**. Retain the historical bytes, verify the result and rerun the
existing gates. Until that transition is implemented and tested, keeping the
current values or changing permissions alone cannot clear `checkLegacy`.

### Identify the earlier rule

The old installers targeted `/private/etc/sudoers.d/benzo`. Both granted
access to the admin group. The 0.2.0 and 0.2.1 templates named
`/usr/bin/pmset` directly. The 0.3.0 template named `BENZO_PMSET` with
sleep and setting patterns. A path observation cannot distinguish either
template from a custom file. **Remove power access** manages the separate
`benzo-command` rule. Leave that action alone during this review.

Under **Review old access**, explain why an administrator must identify
the old rule. Keep Diagnostics available. Follow the
[legacy boundary](../documentation/planning/tech_debt/benzo-remediation_2026-11-02/02_recovery-engine.md#g3--same-account-recovery-and-explicit-legacy-boundary).
Only a verified historical installation with a known prior controller,
settled execution and no other account relying on it can proceed to an
explicit decision to accept today's observed values. Preserve unknown
originals as unknown. No power write follows from that decision.

Any later retirement needs separate approval. Preserve the exact rule
privately, recheck its identity and contents immediately before retirement
and validate the remaining policy. Preserve the entire original folder
and backup privately before returning to normal private storage. Require
fresh admission checks. An unexpected entry, uncertain identity, missing
consent or failed verification keeps power locked. This is a recovery
contract. No automatic retirement or archival is implemented.

## What to test

- A Mac already configured differently gets an explanation and zero writes.
  Missing setup or a failed settings read leaves other Diagnostics available.
- The example above writes one adapter cell. A changed preview returns to
  review. A later unrelated edit survives restore. A conflicting edit waits
  for a decision.
- An empty older folder, legacy snapshot, symlink, renamed folder, hidden
  temporary file, uncertain operation and valid journal all take distinct
  paths. Test cancellation and failed readback without losing evidence.
- Use injected snapshots and storage fixtures first. Mirror any implemented
  flow in the web simulation under its own authorized scope. Keep native
  and hardware acceptance separate.
