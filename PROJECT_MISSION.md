# Benzo project mission

## What Benzo is today

Benzo is a macOS menu bar utility for people who want to understand unexpected sleep or wake behavior and make reversible changes to their Mac’s power settings. It records the original settings before applying changes and shows what macOS reports about sleep, wake and connected devices. See the [README](README.md) for the capabilities of the released app and the development preview.

## North Star

**When you come back to your Mac, know whether it stayed asleep, understand why it woke when the evidence allows, and see whether Benzo restored any power settings it changed.**

The [October 2026 evaluation](documentation/plans/00_benzo-evaluation_2026-10-25.md#capability-grounded-direction-and-phase-1-gate) centered on one action: request sleep, understand the result and restore the prior settings. The longer-term goal covers the whole time away, including sleep initiated by macOS or the user outside Benzo. For someone whose docked Mac wakes overnight, success means opening the menu bar the next morning and seeing the reported wake event, any recorded reason, and whether there is enough evidence to explain it.

## Guiding principles

- **Start with this Mac.** At app startup read and explain the actual settings for each reported power source. A difference from a suggestion is normal. Keep Diagnostics usable without setup. Offer changes only by choice, preview the exact differences and capture the immediate baseline before writing. On restore, touch only values Benzo changed and protect subsequent user or macOS edits. See the [guided power review design](docs/guided-power-review.md).
- **Show what the Mac can establish.** A sleep request, macOS sleep and wake observations, verified settings, and physical outcomes each need their own evidence. Show gaps and timestamp observations so users can judge what the Mac reported and when.
- **Keep power changes explicit and reversible.** Capture the reported originals per profile, preserve recovery evidence, and require a user decision when settings conflict or execution is uncertain.
- **Keep the explanation local.** Use on-demand macOS observations first. New retention or sharing needs a clear user benefit, a defined scope, and explicit consent.
- **Keep everyday use in the menu bar.** Give users a plain-language answer first, with supporting details available when they need them.

## Current foundation

- **Why is my Mac awake?** Open Diagnostics before granting power access to see [current sleep assertions](docs/live-sleep-assertions.md) and when they were observed.
- **Last Sleep and Last Change.** The development recap shows the latest sleep and wake events reported by macOS and the latest recorded Benzo settings session. Each keeps its own evidence. A saved sleep-request outcome appears only for the settings session it belongs to.

## What to learn next

Start with one real unexpected-wake case and one recoverable settings change. A user should be able to tell what they asked Benzo to do, what macOS reported, and what still needs action from the menu bar. Once that works for one interval, explore opt-in comparisons across recurring conditions, such as the same Mac on battery, on AC, or with a dock attached. A useful comparison would show which wake patterns recur, what is missing, and what the user can change and check on the next attempt.

The [contributor boundaries](AGENTS.md#host-safety-and-delivery) and [sleep and timer scope](docs/sleep-timer.md) govern current work. Changes to automation, power authority, data retention or sharing, and release behavior need separate decisions.
