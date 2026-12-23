import { appPresentation, settingOptions } from '../design/appPresentation'

const exampleVerifiedAt = 'Nov 4, 2026 at 9:01 AM (example)'
export const exampleClosedAt = 'Nov 4, 2026 at 9:10 AM (example)'

export const selectedDefaults = Object.freeze(Object.fromEntries(
  settingOptions.map(({ key, defaultEnabled }) => [key, defaultEnabled]),
))

// Buttons and reducer actions use the same eligibility checks.
function canChangeHelper(state) {
  return state.phase === 'off' && !state.hasSession && !state.operation &&
    !state.isPerformingHelperSetup && !state.sleepRequestInFlight && !state.quitPending
}

export const canReplaceHelper = state => canChangeHelper(state) &&
  ['ready', 'incompatible', 'connectionUnavailable'].includes(state.helperReadiness)

export const canRemoveHelper = state => canChangeHelper(state) &&
  ['ready', 'incompatible'].includes(state.helperReadiness)

export const hasSupportedSelection = state => settingOptions.some(option =>
  state.settings[option.key] && isAvailable(option, state.currentValues),
)

export const missingKeys = (option, values) => option.commands
  .map(([key]) => key)
  .filter(key => values[key] == null)

export const isAvailable = (option, values) => missingKeys(option, values).length === 0

export function targetValues(settings, captured) {
  const values = { ...captured }
  for (const option of settingOptions) {
    if (!settings[option.key] || !isAvailable(option, captured)) continue
    for (const [key, value] of option.commands) values[key] = value
  }
  return values
}

export const ownedSelectionValues = (settings, captured) => Object.fromEntries(
  Object.entries(targetValues(settings, captured)).filter(([key, value]) => value !== captured[key]),
)

export const observedSettingsFor = values => ({
  status: 'success',
  value: settingOptions.flatMap(({ commands }) =>
    commands.map(([key]) => ({ key, actualValue: values[key] ?? null })),
  ),
})

export function sessionRecords(originals, values) {
  return Object.fromEntries(Object.entries(values).map(([key, recorded]) => [key, { original: originals[key], recorded }]))
}

export function recordSessionValues(state, values, closed = false) {
  if (!state.settingsEvidence) return null
  return {
    ...state.settingsEvidence,
    cells: { ...state.settingsEvidence.cells, ...sessionRecords(state.originals, values) },
    closedAt: closed ? exampleClosedAt : null,
  }
}

export function projectLastChange(state) {
  const { phase, settingsEvidence, sleepRequestEvidence } = state
  const copy = appPresentation.diagnostics.lastChange
  const request = settingsEvidence && sleepRequestEvidence?.sessionId === settingsEvidence.id ? sleepRequestEvidence.outcome : null
  if (Object.hasOwn(copy.phase, phase)) return { status: copy.phase[phase], rows: [], request }
  if (!settingsEvidence) return { status: copy.none, rows: [] }
  const rows = Object.entries(settingsEvidence.cells).map(([key, cell]) => ({ key, ...cell }))
  if (rows.some(({ original, recorded }) => original == null || recorded == null)) {
    return { status: copy.phase.recoveryRequired, rows: [], request }
  }
  if (phase === 'activeVerified') return { status: copy.active, rows, verifiedAt: exampleVerifiedAt, request }
  if (!settingsEvidence.closedAt) return { status: copy.phase.recoveryRequired, rows: [], request }
  const status = rows.length === 0 ? copy.empty : rows.every(({ original, recorded }) => original === recorded) ? copy.match : copy.differences
  return { status, rows, closedAt: settingsEvidence.closedAt, request }
}
