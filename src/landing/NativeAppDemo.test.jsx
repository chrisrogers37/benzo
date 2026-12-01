// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest'
import { act, cleanup, fireEvent, render, renderHook, screen, within } from '@testing-library/react'
import NativeAppDemo from './NativeAppDemo'
import { benzoDemoReducer, initialDemoState, sleepDisabledReason, useBenzoDemo } from '../demo/useBenzoDemo'

function Demo({ options } = {}) {
  const [state, dispatch] = useBenzoDemo(options)
  return <NativeAppDemo state={state} dispatch={dispatch} />
}

const click = (name) => fireEvent.click(screen.getByRole('button', { name, exact: true }))
function completeSetup() {
  click('Manage Power Access')
  click('Set Up Power Access')
  click('Done')
}
const panel = name => screen.getByRole('heading', { name, exact: true }).closest('.bn-panel')
const describedByText = element => (element.getAttribute('aria-describedby') ?? '')
  .split(/\s+/).filter(Boolean).map(id => document.getElementById(id)?.textContent ?? '').join(' ')
const success = value => ({ status: 'success', value })
const diagnosticFixture = overrides => ({
  running: true, open: true, view: 'diagnostics', active: false,
  sleepData: success({ sessions: [], lastWake: null }),
  usbDevices: success([]),
  observedSettings: success([{ key: 'hibernatemode', actualValue: '25' }, { key: 'womp', actualValue: null }]),
  ...overrides,
})
afterEach(() => { cleanup(); vi.useRealTimers() })

describe('source-matched browser simulation', () => {
  it('names the master switch for applying or restoring captured settings', () => {
    const dispatch = vi.fn()
    const { rerender } = render(<NativeAppDemo state={initialDemoState(false)} dispatch={dispatch} />)
    expect(screen.getByRole('switch', { name: 'Apply selected settings' }).getAttribute('aria-checked')).toBe('false')
    rerender(<NativeAppDemo state={initialDemoState(true)} dispatch={dispatch} />)
    expect(screen.getByRole('switch', { name: 'Restore captured settings' }).getAttribute('aria-checked')).toBe('true')
    expect(screen.queryByRole('switch', { name: 'Deep Sleep' })).toBeNull()
  })

  it.each(['main', 'setup'])('makes the %s controls keyboard reachable in their scroll region', view => {
    render(<NativeAppDemo state={{ ...initialDemoState(false), view }} dispatch={vi.fn()} />)
    const region = screen.getByRole('region', { name: 'Benzo controls' })
    expect(region.getAttribute('tabindex')).toBe('0')
    region.focus()
    expect(document.activeElement).toBe(region)
    expect(within(region).getAllByRole('button').length).toBeGreaterThan(0)
  })

  it('keeps originals immutable, freezes choices during apply, and unlocks only after verified restore', () => {
    const original = initialDemoState(false)
    let state = benzoDemoReducer(original, { type: 'setting', key: 'disableTcpKeepAlive' })
    state = benzoDemoReducer(state, { type: 'active' })
    expect(state.phase).toBe('applying')
    expect(benzoDemoReducer(state, { type: 'setting', key: 'disablePowerNap' }).settings).toEqual(state.settings)
    state = benzoDemoReducer(state, { type: 'applySucceeded' })
    expect(state.phase).toBe('activeVerified')
    expect(state.originals).not.toBe(original.originals)
    expect(state.originals).toEqual(original.originals)
    expect(state.currentValues.tcpkeepalive).toBe('0')
    state = benzoDemoReducer(state, { type: 'restore' })
    expect(state.phase).toBe('restoring')
    const capturedSettings = state.settings
    const capturedOriginals = state.originals
    state = benzoDemoReducer(state, { type: 'operationFailed', message: 'Restore did not verify.' })
    expect(state.phase).toBe('recoveryRequired')
    expect(state.settings).toBe(capturedSettings)
    expect(state.originals).toBe(capturedOriginals)
    state = benzoDemoReducer(state, { type: 'retry' })
    expect(state.phase).toBe('restoring')
    state = benzoDemoReducer(state, { type: 'restoreSucceeded' })
    expect(state.phase).toBe('off')
    expect(state.currentValues).toEqual(state.originals)
    expect(state.settings.disableTcpKeepAlive).toBe(true)
  })

  it('returns an all-no-op apply directly to Off without retaining a session', () => {
    let state = { ...initialDemoState(false), currentValues: { powernap: '0', womp: '0', tcpkeepalive: '1' } }
    state = benzoDemoReducer(state, { type: 'active' })
    state = benzoDemoReducer(state, { type: 'applySucceeded' })
    expect(state.phase).toBe('off')
    expect(state.hasSession).toBe(false)
    expect(state.ownedValues).toEqual({})
    expect(state.capturedAt).toBeNull()
  })

  it('refuses unsupported settings and preserves originals and selection after uncertain failure', () => {
    const off = initialDemoState(false)
    expect(benzoDemoReducer(off, { type: 'setting', key: 'hibernateMode' }).settings).toEqual(off.settings)
    expect(benzoDemoReducer(off, { type: 'setting', key: 'disableProximityWake' }).settings).toEqual(off.settings)
    let state = benzoDemoReducer(off, { type: 'active' })
    state = benzoDemoReducer(state, { type: 'operationFailed', uncertain: true })
    const selection = state.settings
    const captured = state.originals
    state = benzoDemoReducer(state, { type: 'retry' })
    expect(state.phase).toBe('recoveryRequired')
    expect(state.error).toContain('no new write is allowed')
    expect(state.settings).toBe(selection)
    expect(state.originals).toBe(captured)
    const midWrite = benzoDemoReducer(off, { type: 'active' })
    const quit = benzoDemoReducer(midWrite, { type: 'quit' })
    expect(quit.phase).toBe('applying')
    expect(quit.quitPending).toBe(true)
    const applied = benzoDemoReducer(quit, { type: 'applySucceeded' })
    expect(applied.phase).toBe('restoring')
    expect(applied.quitPending).toBe(true)
    expect(benzoDemoReducer(applied, { type: 'restoreSucceeded' }).running).toBe(false)
  })

  it('requires explicit conflict resolution and leaves legacy evidence requiring administrator help', () => {
    let state = benzoDemoReducer(initialDemoState(true), { type: 'conflict' })
    expect(state.phase).toBe('recoveryRequired')
    state = benzoDemoReducer(state, { type: 'deferConflict' })
    expect(state.phase).toBe('recoveryRequired')
    state = benzoDemoReducer(state, { type: 'keepCurrent' })
    expect(state.phase).toBe('recoveryRequired')
    expect(state.ownedValues).toEqual({ womp: '0' })
    expect(state.currentValues.powernap).toBe('0')
    state = benzoDemoReducer(state, { type: 'retry' })
    state = benzoDemoReducer(state, { type: 'restoreSucceeded' })
    expect(state.phase).toBe('off')
    expect(state.currentValues.powernap).toBe('0')
    expect(state.currentValues.womp).toBe('1')
    expect(state.currentValues.tcpkeepalive).toBe('1')

    let restoreConflict = benzoDemoReducer(initialDemoState(true), { type: 'conflict', conflict: { key: 'powernap', currentValue: '0', lastVerified: null } })
    restoreConflict = benzoDemoReducer(restoreConflict, { type: 'restoreRecordedOriginal' })
    restoreConflict = benzoDemoReducer(restoreConflict, { type: 'restoreSucceeded' })
    expect(restoreConflict.phase).toBe('recoveryRequired')
    expect(restoreConflict.currentValues.powernap).toBe('1')
    expect(restoreConflict.currentValues.womp).toBe('0')
    expect(restoreConflict.currentValues.tcpkeepalive).toBe('1')
    expect(restoreConflict.ownedValues).toEqual({ womp: '0' })
    restoreConflict = benzoDemoReducer(restoreConflict, { type: 'restore' })
    restoreConflict = benzoDemoReducer(restoreConflict, { type: 'restoreSucceeded' })
    expect(restoreConflict.currentValues.womp).toBe('1')

    state = benzoDemoReducer({ ...initialDemoState(true), phase: 'recoveryRequired' }, { type: 'operationFailed', message: 'Restore failed.' })
    const ownedBeforeRefresh = state.ownedValues
    const currentBeforeRefresh = state.currentValues
    state = benzoDemoReducer(state, { type: 'refreshRecovery' })
    expect(state.phase).toBe('checking')
    state = benzoDemoReducer(state, { type: 'checkingSucceeded' })
    expect(state.phase).toBe('recoveryRequired')
    expect(state.ownedValues).toBe(ownedBeforeRefresh)
    expect(state.currentValues).toBe(currentBeforeRefresh)

    const conflictAtQuit = benzoDemoReducer({ ...initialDemoState(true), phase: 'recoveryRequired', conflict: { key: 'powernap', currentValue: '0' } }, { type: 'quit' })
    const checkingQuit = benzoDemoReducer(conflictAtQuit, { type: 'checking' })
    const refreshedQuit = benzoDemoReducer(checkingQuit, { type: 'checkingSucceeded' })
    expect(refreshedQuit.phase).toBe('recoveryRequired')
    expect(refreshedQuit.running).toBe(true)
    expect(refreshedQuit.ownedValues).toBe(conflictAtQuit.ownedValues)

    state = benzoDemoReducer(state, { type: 'conflict', conflict: { key: 'powernap', currentValue: 0 } })
    state = benzoDemoReducer(state, { type: 'keepCurrent' })
    state = benzoDemoReducer(state, { type: 'retry' })
    state = benzoDemoReducer(state, { type: 'restoreSucceeded' })
    expect(state.phase).toBe('off')
    state = benzoDemoReducer(state, { type: 'active' })
    expect(state.originals.powernap).toBe('0')
    state = benzoDemoReducer(state, { type: 'applySucceeded' })
    expect(state.ownedValues).toEqual({ womp: '0' })

    state = benzoDemoReducer(state, { type: 'legacyUnknown' })
    const preserved = state.originals
    state = benzoDemoReducer(state, { type: 'retry' })
    expect(state.phase).toBe('recoveryRequired')
    expect(state.originals).toBe(preserved)
    expect(state.error).toContain('administrator')
  })

  it('offers stay open and explicit quit anyway when restoration cannot be verified', () => {
    let state = benzoDemoReducer(initialDemoState(true), { type: 'quit' })
    state = benzoDemoReducer(state, { type: 'operationFailed', message: 'Restore failed.' })
    expect(state.quitPending).toBe(true)
    state = benzoDemoReducer(state, { type: 'stayOpen' })
    expect(state.running).toBe(true)
    state = benzoDemoReducer({ ...state, quitPending: true }, { type: 'quitAnyway' })
    expect(state.running).toBe(false)
    expect(state.originals).toBe(initialDemoState(true).originals)
  })

  it('offers Retry, Stay Open, and Quit Anyway after a known failed quit restore', () => {
    const dispatch = vi.fn()
    const state = { ...initialDemoState(true), phase: 'recoveryRequired', quitPending: true, error: 'Restore failed.' }
    render(<NativeAppDemo state={state} dispatch={dispatch} />)
    for (const name of ['Retry', 'Stay Open', 'Quit Anyway']) expect(screen.getByRole('button', { name, exact: true })).toBeTruthy()
  })

  it('exposes busy and recovery status from the menu bar while the popover is closed', () => {
    const dispatch = vi.fn()
    const { rerender } = render(<NativeAppDemo state={{ ...initialDemoState(true), open: false, phase: 'applying' }} dispatch={dispatch} />)
    let menu = screen.getByRole('button', { name: 'Benzo menu' })
    expect(menu.getAttribute('aria-description')).toContain('Benzo: Applying Settings.')
    expect(menu.title).toContain('Applying your selected settings')
    expect(menu.querySelector('[data-status="busy"]')).toBeTruthy()
    expect(screen.queryByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ })).toBeNull()

    rerender(<NativeAppDemo state={{ ...initialDemoState(true), open: false, phase: 'recoveryRequired', error: 'Restore failed.' }} dispatch={dispatch} />)
    menu = screen.getByRole('button', { name: 'Benzo menu' })
    expect(menu.getAttribute('aria-description')).toContain('Benzo: Recovery Required.')
    expect(menu.title).toContain('Restore failed.')
    expect(menu.querySelector('[data-status="recovery"]')).toBeTruthy()
    expect(screen.queryByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ })).toBeNull()
  })

  it('disables the master without an available Off selection and disables restore without a session', () => {
    const emptySelection = { ...initialDemoState(false), settings: Object.fromEntries(Object.keys(initialDemoState(false).settings).map(key => [key, false])) }
    const { rerender } = render(<NativeAppDemo state={emptySelection} dispatch={vi.fn()} />)
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }).disabled).toBe(true)
    expect(screen.getByRole('button', { name: 'Restore Settings' }).disabled).toBe(true)

    rerender(<NativeAppDemo state={{ ...emptySelection, phase: 'recoveryRequired', legacyUnknown: true }} dispatch={vi.fn()} />)
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }).disabled).toBe(true)
    expect(screen.getByRole('button', { name: 'Restore Settings' }).disabled).toBe(true)
    expect(screen.getByText('Legacy or unknown recovery evidence needs administrator-assisted recovery and retirement. Preserve ~/Library/Application Support/Benzo/original-pmset.json and /private/etc/sudoers.d/benzo. This app cannot substantiate their profile ownership or mark them restored.')).toBeTruthy()
  })

  it('renders native recovery conflict evidence and requires conflict resolution before Restore Settings', () => {
    let state = benzoDemoReducer(initialDemoState(true), { type: 'conflict' })
    const dispatch = vi.fn()
    const { rerender } = render(<NativeAppDemo state={state} dispatch={dispatch} />)
    expect(screen.getByText('Captured Nov 4, 2026 at 9:00 AM (example)')).toBeTruthy()
    expect(screen.getByText('Disable Power Nap · AC Power (simulated Mac Mini)')).toBeTruthy()
    expect(screen.getByText('Recorded original: 1. Observed now: 0.')).toBeTruthy()
    expect(screen.getByText('Last verified Benzo value: none. Other tools can change settings after this observation.')).toBeTruthy()
    expect(screen.getByRole('button', { name: 'Restore Settings' }).disabled).toBe(true)
    expect(screen.queryByRole('button', { name: 'Retry' })).toBeNull()
    fireEvent.click(screen.getByRole('button', { name: 'Refresh Recovery Status' }))
    expect(dispatch).toHaveBeenLastCalledWith({ type: 'refreshRecovery' })

    state = benzoDemoReducer(state, { type: 'deferConflict' })
    rerender(<NativeAppDemo state={state} dispatch={dispatch} />)
    expect(screen.getByText('Conflict deferred; recovery evidence is retained.')).toBeTruthy()
    expect(screen.queryByText('Recorded original: 1. Observed now: 0.')).toBeNull()
    expect(screen.queryByRole('button', { name: 'Keep Current' })).toBeNull()
    fireEvent.click(screen.getByRole('button', { name: 'Review' }))
    expect(dispatch).toHaveBeenLastCalledWith({ type: 'reviewConflict' })

    const unavailable = benzoDemoReducer(initialDemoState(true), { type: 'conflict', conflict: { key: 'powernap', currentValue: '3' } })
    rerender(<NativeAppDemo state={unavailable} dispatch={dispatch} />)
    expect(screen.getByText('Recorded original: 1. Observed now: Not reported.')).toBeTruthy()
    expect(screen.getByRole('button', { name: 'Keep Current' }).disabled).toBe(true)
    expect(screen.getByRole('button', { name: 'Restore Recorded Original Anyway' }).disabled).toBe(true)
  })

  it('uses read-only Refresh Recovery Status in ordinary recovery', () => {
    const dispatch = vi.fn()
    render(<NativeAppDemo state={{ ...initialDemoState(true), phase: 'recoveryRequired', error: 'Restore failed.' }} dispatch={dispatch} />)
    fireEvent.click(screen.getByRole('button', { name: 'Refresh Recovery Status' }))
    expect(dispatch).toHaveBeenLastCalledWith({ type: 'refreshRecovery' })
    expect(screen.queryByRole('button', { name: 'Retry' })).toBeNull()
  })

  it('allows restore for an active no-op session even when it owns no changed cells', () => {
    const noOpSession = { ...initialDemoState(true), ownedValues: {}, hasSession: true }
    render(<NativeAppDemo state={noOpSession} dispatch={vi.fn()} />)
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }).disabled).toBe(false)
    expect(screen.getByRole('button', { name: 'Restore Settings' }).disabled).toBe(false)
  })

  it('starts in main with setup available and keeps diagnostics reachable before setup', () => {
    render(<Demo />)
    click('First launch')
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }).disabled).toBe(true)
    expect(screen.getByRole('button', { name: 'Manage Power Access' })).toBeTruthy()
    expect(screen.queryByText('Permission status')).toBeNull()
    click('View diagnostics')
    expect(screen.getByRole('heading', { name: 'Diagnostics', exact: true })).toBeTruthy()
    click('Benzo menu')
    fireEvent.click(screen.getByRole('button', { name: 'Benzo menu' }), { altKey: true })
    expect(screen.getByRole('heading', { name: 'Diagnostics', exact: true })).toBeTruthy()
    click('Back')
    click('Manage Power Access')
    click('Check Again')
    expect(screen.getByRole('heading', { name: 'Set Up Power Access' })).toBeTruthy()
    expect(screen.getByRole('status').textContent).toContain('No permission was requested or changed')
  })

  it('opens main after normally reopening setup even if diagnostics was previously requested', () => {
    render(<Demo />)
    click('First launch')
    click('View diagnostics')
    click('Benzo menu'); click('Benzo menu')
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ })).toBeTruthy()
    expect(screen.queryByRole('heading', { name: 'Diagnostics', exact: true })).toBeNull()
  })

  it('enables sleep only after applying settings and omits blocker controls', () => {
    render(<Demo />)
    expect(screen.getByRole('button', { name: 'Sleep Now' }).disabled).toBe(false)
    expect(screen.getByRole('button', { name: 'Sleep Now' }).title).toBe('Send a sleep request using your applied settings')
    expect(screen.getByRole('button', { name: 'Sleep timer' }).disabled).toBe(false)
    expect(screen.queryByText('caffeinate')).toBeNull()
    expect(screen.queryByText(/app may prevent sleep/)).toBeNull()
    click('First launch')
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }).getAttribute('aria-checked')).toBe('false')
    expect(screen.getByRole('button', { name: 'Sleep Now' }).disabled).toBe(true)
  })

  it.each([
    ['before activation', ['firstLaunch', 'back']],
    ['after Restore', ['restore']],
  ])('refuses direct sleep actions %s without changing state or queuing work', (_label, actions) => {
    vi.useFakeTimers()
    const { result } = renderHook(useBenzoDemo)
    for (const type of actions) act(() => result.current[1]({ type }))
    const before = result.current[0]
    act(() => result.current[1]({ type: 'sleep' }))
    expect(result.current[0]).toEqual({ ...before, error: sleepDisabledReason(before) })
    expect(vi.getTimerCount()).toBe(0)
    act(() => vi.advanceTimersByTime(3600000))
    expect(result.current[0]).toEqual({ ...before, error: sleepDisabledReason(before) })
  })

  it('allows only reported target choices while Off and unlocks after captured restore', () => {
    render(<Demo />)
    const initialSetting = screen.getByRole('checkbox', { name: 'Hibernate Mode' })
    expect(initialSetting.disabled).toBe(true)
    expect(describedByText(initialSetting)).toContain('Unavailable: AC Power does not report hibernatemode, autopoweroff.')
    click('First launch'); completeSetup(); click('Options')
    const setting = screen.getByRole('checkbox', { name: 'Disable TCP Keep-Alive' })
    expect(setting.disabled).toBe(false)
    expect(screen.queryByText('Resolve the current session or recovery before changing settings.')).toBeNull()
    fireEvent.click(setting)
    expect(setting.getAttribute('aria-checked')).toBe('true')
    fireEvent.click(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }))
    expect(setting.disabled).toBe(true)
    fireEvent.click(setting)
    expect(setting.getAttribute('aria-checked')).toBe('true')
    click('Restore Settings')
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }).getAttribute('aria-checked')).toBe('false')
    expect(setting.disabled).toBe(false)
    expect(setting.getAttribute('aria-checked')).toBe('true')
    fireEvent.click(setting)
    expect(setting.getAttribute('aria-checked')).toBe('false')
    expect(screen.getByRole('status').textContent).toContain('editable again')
    click('Options')
    expect(screen.queryByRole('checkbox')).toBeNull()
    click('Options')
    expect(screen.getByRole('checkbox', { name: 'Hibernate Mode' }).disabled).toBe(true)
  })

  it.each([
  ])('refuses direct setting actions %s and preserves the backup', (_label, actions) => {
    const { result } = renderHook(useBenzoDemo)
    for (const type of actions) act(() => result.current[1]({ type }))
    const before = result.current[0]
    expect(before.phase).not.toBe('off')
    act(() => result.current[1]({ type: 'setting', key: 'disableTcpKeepAlive' }))
    expect(result.current[0]).toEqual({ ...before, error: 'Resolve the current session or recovery before changing settings.' })
  })

  it('completes setup with one explicit simulated administrator approval for this account', () => {
    render(<Demo />)
    click('First launch')
    click('Manage Power Access')
    expect(screen.getByText('One administrator approval lets this Mac account apply and restore Benzo’s supported power settings and request sleep. These actions affect everyone using this Mac.')).toBeTruthy()
    expect(screen.queryByRole('button', { name: 'Open System Settings' })).toBeNull()
    click('Check Again')
    expect(screen.getByRole('heading', { name: 'Set Up Power Access' })).toBeTruthy()
    click('Set Up Power Access')
    expect(screen.getByText('Benzo Is Ready')).toBeTruthy()
    expect(screen.getByText('Power access is set up for this Mac account.')).toBeTruthy()
    expect(screen.getByRole('status').textContent).toContain('One administrator approval simulated for this Mac account')
    click('Done')
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }).disabled).toBe(false)
    expect(screen.getByRole('button', { name: 'Restore Settings' }).disabled).toBe(true)
    expect(screen.queryByRole('alert')).toBeNull()
  })

  it.each([
    ['differentAccount', 'Benzo Is Set Up for Another Account'],
    ['connectionUnavailable', 'Power Access Is Unavailable'],
    ['incompatible', 'Update Power Access'],
    ['signingUnavailable', 'Setup Is Unavailable in This Build'],
    ['executionUncertain', 'Power Settings Need Recovery'],
  ])('renders %s without offering unsupported enable actions', (helperReadiness, text) => {
    const dispatch = vi.fn()
    render(<NativeAppDemo state={{ ...initialDemoState(false), view: 'setup', helperReadiness }} dispatch={dispatch} />)
    expect(screen.getByText(text)).toBeTruthy()
    expect(screen.queryByRole('button', { name: 'Set Up Power Access', exact: true })).toBeNull()
    expect(screen.queryByRole('button', { name: 'Authorize This Account' })).toBeNull()
    click('Check Again')
    expect(dispatch).toHaveBeenLastCalledWith({ type: 'refreshHelper' })
    click('Back')
    expect(dispatch).toHaveBeenLastCalledWith({ type: 'back' })
  })

  it('keeps refresh and Back independent of settings, recovery evidence, and active state', () => {
    const { result } = renderHook(useBenzoDemo)
    act(() => result.current[1]({ type: 'firstLaunch' }))
    const before = result.current[0]
    act(() => result.current[1]({ type: 'refreshHelper' }))
    expect(result.current[0]).toEqual({ ...before, notice: 'Setup status refresh simulated. No permission was requested or changed.' })
    const refreshed = result.current[0]
    act(() => result.current[1]({ type: 'back' }))
    expect(result.current[0]).toEqual({ ...refreshed, view: 'main' })
    const returned = result.current[0]
    act(() => result.current[1]({ type: 'setup' }))
    expect(result.current[0]).toEqual({ ...returned, view: 'setup' })
  })

  it.each(['ready', 'incompatible', 'connectionUnavailable'])('offers explicit power access repair for %s while Off', helperReadiness => {
    const before = { ...initialDemoState(false), helperReadiness, view: 'setup' }
    const refreshed = benzoDemoReducer(before, { type: 'refreshHelper' })
    expect(refreshed.helperReadiness).toBe(helperReadiness)
    const dispatch = vi.fn()
    render(<NativeAppDemo state={refreshed} dispatch={dispatch} />)
    if (helperReadiness === 'ready') click('Advanced')
    const replace = screen.getByRole('button', { name: 'Repair / Update Power Access' })
    expect(replace.disabled).toBe(false)
    expect(screen.queryByText('Turn Benzo off and resolve any recovery before updating power access. If this copy cannot restore settings, use the previous Benzo release.')).toBeNull()
    fireEvent.click(replace)
    expect(dispatch).toHaveBeenLastCalledWith({ type: 'replaceHelper' })
    const replaced = benzoDemoReducer(refreshed, { type: 'replaceHelper' })
    expect(replaced.helperReadiness).toBe('ready')
    expect(replaced.currentValues).toBe(before.currentValues)
    expect(replaced.originals).toBe(before.originals)
    expect(replaced.hasSession).toBe(false)
  })

  it.each([
    { phase: 'activeVerified', hasSession: true },
    { phase: 'recoveryRequired', hasSession: true },
    { phase: 'recoveryRequired', hasSession: false, legacyUnknown: true },
    { phase: 'off', hasSession: true },
    { phase: 'off', operation: 'uncertain' },
    { phase: 'applying' },
  ])('blocks helper replacement and retains evidence for %j', overrides => {
    const state = { ...initialDemoState(false), helperReadiness: 'incompatible', view: 'setup', ...overrides }
    const dispatch = vi.fn()
    render(<NativeAppDemo state={state} dispatch={dispatch} />)
    expect(screen.getByRole('button', { name: 'Repair / Update Power Access' }).disabled).toBe(true)
    expect(screen.getByText('Turn Benzo off and resolve any recovery before updating power access. If this copy cannot restore settings, use the previous Benzo release.')).toBeTruthy()
    expect(benzoDemoReducer(state, { type: 'replaceHelper' })).toBe(state)
  })

  it('disables duplicate replacement while setup is busy', () => {
    const state = { ...initialDemoState(false), helperReadiness: 'incompatible', view: 'setup', isPerformingHelperSetup: true }
    render(<NativeAppDemo state={state} dispatch={vi.fn()} />)
    expect(screen.getByRole('button', { name: 'Repair / Update Power Access' }).disabled).toBe(true)
    expect(benzoDemoReducer(state, { type: 'replaceHelper' })).toBe(state)
  })

  it('blocks writes and ordinary quit during setup even if a concurrent status check reports ready', () => {
    const state = { ...initialDemoState(false), helperReadiness: 'ready', isPerformingHelperSetup: true }
    render(<NativeAppDemo state={state} dispatch={vi.fn()} />)
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }).disabled).toBe(true)
    for (const type of ['active', 'restore', 'retry', 'restoreRecordedOriginal', 'quit']) {
      const blocked = benzoDemoReducer(state, { type })
      expect(blocked).toEqual({ ...state, error: 'Finish power access setup before changing settings or quitting Benzo.' })
    }
  })

  it('requires confirmation to remove power access and allows explicit setup again', () => {
    render(<Demo />)
    click('Restore Settings')
    click('Manage Power Access')
    expect(screen.queryByRole('button', { name: 'Remove Power Access' })).toBeNull()
    click('Advanced')
    click('Remove Power Access')
    const confirmation = screen.getByRole('alertdialog', { name: 'Remove Benzo’s power access?' })
    expect(within(confirmation).getByText('This removes Benzo’s power tool and permission to run it. Setup will be needed to change settings again. Your account and recovery records are retained.')).toBeTruthy()
    expect(document.activeElement).toBe(screen.getByRole('button', { name: 'Cancel' }))
    click('Cancel')
    expect(screen.queryByRole('alertdialog')).toBeNull()
    expect(screen.getByText('Benzo Is Ready')).toBeTruthy()
    expect(document.activeElement).toBe(screen.getByRole('button', { name: 'Remove Power Access' }))
    click('Remove Power Access')
    fireEvent.keyDown(screen.getByRole('button', { name: 'Cancel' }), { key: 'Escape' })
    expect(screen.queryByRole('alertdialog')).toBeNull()
    expect(screen.getByText('Benzo Is Ready')).toBeTruthy()
    click('Remove Power Access')
    click('Remove Power Access')
    expect(screen.getByRole('heading', { name: 'Set Up Power Access' })).toBeTruthy()
    click('Set Up Power Access')
    expect(screen.getByText('Benzo Is Ready')).toBeTruthy()
    expect(screen.queryByRole('button', { name: 'Authorize This Account' })).toBeNull()
    click('Done')
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }).getAttribute('aria-checked')).toBe('false')
  })

  it.each(['ready', 'incompatible'])('removes a %s helper only after confirmation without changing captured data', helperReadiness => {
    const before = { ...initialDemoState(false), helperReadiness }
    expect(benzoDemoReducer(before, { type: 'removeHelper' })).toBe(before)
    const confirmation = benzoDemoReducer(before, { type: 'requestRemoveHelper' })
    expect(confirmation.helperRemovalConfirmation).toBe(true)
    const removed = benzoDemoReducer(confirmation, { type: 'removeHelper' })
    expect(removed.helperReadiness).toBe('notInstalled')
    expect(removed.helperAccountAuthorized).toBe(before.helperAccountAuthorized)
    expect(removed.originals).toBe(before.originals)
    expect(removed.currentValues).toBe(before.currentValues)
    expect(removed.ownedValues).toBe(before.ownedValues)
  })

  it.each([
    { phase: 'activeVerified', hasSession: true },
    { phase: 'recoveryRequired', hasSession: true },
    { phase: 'recoveryRequired', legacyUnknown: true },
    { phase: 'off', hasSession: true },
    { operation: 'uncertain' },
    { isPerformingHelperSetup: true },
  ])('blocks helper removal for unresolved or busy state %j', overrides => {
    const state = { ...initialDemoState(false), view: 'setup', ...overrides }
    render(<NativeAppDemo state={state} dispatch={vi.fn()} />)
    click('Advanced')
    expect(screen.getByRole('button', { name: 'Remove Power Access' }).disabled).toBe(true)
    expect(benzoDemoReducer(state, { type: 'requestRemoveHelper' })).toBe(state)
    const pending = { ...state, helperRemovalConfirmation: true }
    expect(benzoDemoReducer(pending, { type: 'removeHelper' })).toBe(pending)
  })

  it.each(['notInstalled', 'requiresApproval', 'needsOwnerAuthorization', 'differentAccount', 'connectionUnavailable', 'signingUnavailable', 'executionUncertain'])('does not offer helper removal for %s', helperReadiness => {
    const state = { ...initialDemoState(false), helperReadiness, view: 'setup' }
    render(<NativeAppDemo state={state} dispatch={vi.fn()} />)
    expect(screen.queryByRole('button', { name: 'Remove Power Access' })).toBeNull()
    expect(benzoDemoReducer(state, { type: 'requestRemoveHelper' })).toBe(state)
  })

  it.each(['notInstalled', 'requiresApproval', 'needsOwnerAuthorization', 'differentAccount', 'signingUnavailable', 'executionUncertain'])('never offers or performs replacement for %s', helperReadiness => {
    const state = { ...initialDemoState(false), helperReadiness, view: 'setup' }
    render(<NativeAppDemo state={state} dispatch={vi.fn()} />)
    expect(screen.queryByRole('button', { name: 'Repair / Update Power Access' })).toBeNull()
    expect(benzoDemoReducer(state, { type: 'replaceHelper' })).toBe(state)
  })

  it('matches native Option-click semantics and offers a touch-accessible diagnostic path', () => {
    render(<Demo />)
    fireEvent.click(screen.getByRole('button', { name: 'Benzo menu' }), { altKey: true })
    expect(screen.queryByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ })).toBeNull()
    fireEvent.click(screen.getByRole('button', { name: 'Benzo menu' }), { altKey: true })
    expect(screen.getByRole('heading', { name: 'Diagnostics', exact: true })).toBeTruthy()
    expect(screen.getByText('Current values reported by macOS.')).toBeTruthy()
    click('Back')
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ })).toBeTruthy()
    click('View diagnostics')
    click('Benzo menu'); click('Benzo menu')
    expect(screen.queryByRole('heading', { name: 'Diagnostics', exact: true })).toBeNull()
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ })).toBeTruthy()
  })

  it.each(['notInstalled', 'requiresApproval', 'needsOwnerAuthorization', 'differentAccount', 'connectionUnavailable', 'incompatible', 'signingUnavailable', 'executionUncertain'])('blocks writes with %s without erasing session evidence', helperReadiness => {
    const active = { ...initialDemoState(true), helperReadiness }
    for (const type of ['active', 'restore', 'retry', 'restoreRecordedOriginal']) {
      const blocked = benzoDemoReducer(active, { type })
      expect(blocked.phase).toBe('activeVerified')
      expect(blocked.ownedValues).toBe(active.ownedValues)
      expect(blocked.originals).toBe(active.originals)
      expect(blocked.currentValues).toBe(active.currentValues)
      expect(blocked.hasSession).toBe(true)
    }
    const quitting = benzoDemoReducer(active, { type: 'quit' })
    expect(quitting.quitPending).toBe(true)
    expect(quitting.running).toBe(true)
    expect(quitting.phase).toBe('activeVerified')
    render(<NativeAppDemo state={quitting} dispatch={vi.fn()} />)
    expect(screen.getByRole('button', { name: 'Retry' }).disabled).toBe(true)
    expect(screen.getByRole('button', { name: 'Stay Open' })).toBeTruthy()
    expect(screen.getByRole('button', { name: 'Quit Anyway' })).toBeTruthy()
    expect(screen.getByRole('button', { name: 'Manage Power Access' })).toBeTruthy()
    const quitAnyway = benzoDemoReducer(quitting, { type: 'quitAnyway' })
    expect(quitAnyway.running).toBe(false)
    expect(quitAnyway.originals).toBe(active.originals)
    expect(quitAnyway.ownedValues).toBe(active.ownedValues)
  })

  it('keeps conflict evidence and read-only recovery controls reachable without helper access', () => {
    const state = { ...benzoDemoReducer(initialDemoState(true), { type: 'conflict' }), helperReadiness: 'differentAccount' }
    render(<NativeAppDemo state={state} dispatch={vi.fn()} />)
    expect(screen.getByText('Recorded original: 1. Observed now: 0.')).toBeTruthy()
    expect(screen.getByRole('button', { name: 'Restore Recorded Original Anyway' }).disabled).toBe(true)
    expect(screen.getByRole('button', { name: 'Refresh Recovery Status' }).disabled).toBe(false)
    expect(screen.getByRole('button', { name: 'Keep Current' }).disabled).toBe(false)
    expect(screen.getByRole('button', { name: 'Defer' }).disabled).toBe(false)
  })

  it.each(['Authorization was cancelled.', 'Authorization was denied.'])('retains setup feedback after a status refresh: %s', message => {
    let state = { ...initialDemoState(false), view: 'setup', helperReadiness: 'needsOwnerAuthorization' }
    state = benzoDemoReducer(state, { type: 'helperSetupFailed', message })
    state = benzoDemoReducer(state, { type: 'refreshHelper' })
    render(<NativeAppDemo state={state} dispatch={vi.fn()} />)
    expect(screen.getByRole('alert').textContent).toBe(message)
    expect(state.helperReadiness).toBe('needsOwnerAuthorization')
  })

  it('does not start a pending quit restore when helper access is lost during an apply', () => {
    let state = benzoDemoReducer(initialDemoState(false), { type: 'active' })
    state = benzoDemoReducer(state, { type: 'quit' })
    state = benzoDemoReducer(state, { type: 'helperReadinessChanged', readiness: 'connectionUnavailable' })
    state = benzoDemoReducer(state, { type: 'applySucceeded' })
    expect(state.phase).toBe('activeVerified')
    expect(state.operation).toBeNull()
    expect(state.quitPending).toBe(true)
    expect(state.hasSession).toBe(true)
    expect(state.running).toBe(true)
  })

  it('refreshes observed settings after apply and restore without treating preferences as observations', () => {
    render(<Demo />)
    click('View diagnostics')
    const before = panel('Current Settings').textContent
    expect(before).toContain('tcpkeepalive = 1')
    expect(screen.queryByText('All settings verified')).toBeNull()
    expect(panel('Current Settings').querySelector('.bn-result, .bn-green, .bn-red, svg')).toBeNull()
    click('Back')
    click('First launch'); completeSetup(); click('Options')
    fireEvent.click(screen.getByRole('checkbox', { name: 'Disable TCP Keep-Alive' }))
    click('View diagnostics')
    expect(panel('Current Settings').textContent).toContain('tcpkeepalive = 1')
    click('Back')
    fireEvent.click(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }))
    click('View diagnostics')
    expect(panel('Current Settings').textContent).toContain('tcpkeepalive = 0')
    expect(screen.queryByText(/drifted|\(expected/)).toBeNull()
    click('Back')
    fireEvent.click(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }))
    click('View diagnostics')
    expect(panel('Current Settings').textContent).toContain('tcpkeepalive = 1')
    expect(panel('Current Settings').textContent).toContain('womp = 1')
  })

  it.each([['Diagnostics', 'internal'], ['View diagnostics', 'external']])('returns diagnostic focus to the %s invoker', (name) => {
    render(<Demo />)
    click(name)
    const back = screen.getByRole('button', { name: 'Back', exact: true })
    expect(document.activeElement).toBe(back)
    if (name === 'View diagnostics') {
      screen.getByRole('button', { name, exact: true }).focus()
      click(name)
      expect(document.activeElement).toBe(back)
    }
    click('Back')
    expect(document.activeElement).toBe(screen.getByRole('button', { name, exact: true }))
  })

  it('returns focus to the menu after Option-click diagnostic navigation', () => {
    render(<Demo />)
    click('Benzo menu')
    const menu = screen.getByRole('button', { name: 'Benzo menu' })
    fireEvent.click(menu, { altKey: true })
    expect(document.activeElement).toBe(screen.getByRole('button', { name: 'Back', exact: true }))
    click('Back')
    expect(document.activeElement).toBe(menu)
  })

  it('returns setup focus to Power Access after reviewing access', () => {
    render(<Demo />)
    click('First launch')
    click('Manage Power Access')
    expect(document.activeElement).toBe(screen.getByRole('button', { name: 'Set Up Power Access', exact: true }))
    click('Back')
    expect(document.activeElement).toBe(screen.getByRole('button', { name: 'Manage Power Access' }))
  })

  it.each(['main', 'setup', 'diagnostics'])('closes %s on Escape and preserves recovery state', view => {
    render(<Demo />)
    if (view === 'setup') click('Manage Power Access')
    if (view === 'diagnostics') click('Diagnostics')
    const target = view === 'main' ? screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ })
      : screen.getByRole('button', { name: view === 'setup' ? 'Done' : 'Back', exact: true })
    fireEvent.keyDown(target, { key: 'Escape' })
    const menu = screen.getByRole('button', { name: 'Benzo menu' })
    expect(menu.getAttribute('aria-expanded')).toBe('false')
    expect(document.activeElement).toBe(menu)
    click('Benzo menu')
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }).getAttribute('aria-checked')).toBe('true')
    expect(screen.getByRole('button', { name: 'Restore Settings' }).disabled).toBe(false)
  })

  it('associates descriptions and unavailable reasons without hiding frozen setting text', () => {
    render(<Demo />)
    for (const setting of screen.getAllByRole('checkbox')) {
      expect(describedByText(setting)).toContain(setting.querySelector('small').textContent)
      expect(describedByText(setting)).toContain('Resolve the current session or recovery before changing settings.')
    }
    expect(describedByText(screen.getByRole('checkbox', { name: 'Hibernate Mode' }))).toContain('Unavailable: AC Power')
    click('Restore Settings')
    for (const setting of screen.getAllByRole('checkbox')) {
      expect(describedByText(setting)).toContain(setting.querySelector('small').textContent)
      expect(describedByText(setting)).not.toContain('Resolve the current session')
    }
  })

  it('distinguishes supported empty results and missing observations from read failures', () => {
    const { rerender } = render(<NativeAppDemo state={diagnosticFixture()} dispatch={vi.fn()} />)
    expect(within(panel('Last Sleep')).getByText('No sleep sessions reported')).toBeTruthy()
    expect(screen.getByText('No USB devices reported')).toBeTruthy()
    expect(screen.getByText('No wake reported')).toBeTruthy()
    expect(within(panel('Current Settings')).getByText('Not reported')).toBeTruthy()
    expect(within(panel('Current Settings')).getByText('Hibernate')).toBeTruthy()
    expect(within(panel('Current Settings')).getByText('hibernatemode = 25')).toBeTruthy()
    expect(screen.queryByText(/Could not read/)).toBeNull()

    const failure = { status: 'failure' }
    rerender(<NativeAppDemo state={diagnosticFixture({ sleepData: failure, usbDevices: failure, observedSettings: failure })} dispatch={vi.fn()} />)
    expect(screen.getAllByText('Could not read sleep history')).toHaveLength(2)
    expect(screen.getByText('Could not read USB devices')).toBeTruthy()
    expect(screen.getByText('Could not read settings')).toBeTruthy()
    expect(screen.queryByText('No sleep sessions reported')).toBeNull()
    expect(screen.queryByText('No USB devices reported')).toBeNull()
    expect(screen.queryByText('No wake reported')).toBeNull()
    expect(screen.queryByText('Hibernate')).toBeNull()
    expect(screen.queryByText('Current values reported by macOS.')).toBeNull()
  })

  it.each(['idle', 'loading'])('shows %s without treating old payloads as current', status => {
    const stale = diagnosticFixture({
      sleepData: success({ sessions: [{ id: 'session', sleep: 'Old sleep', wake: 'Old wake', dur: '1h' }], lastWake: { time: 'Old wake', type: 'wake', reason: 'Old reason' } }),
      usbDevices: success([{ name: 'Old device', power: { kind: 'requiredCurrent', value: '100' } }]),
    })
    render(<NativeAppDemo state={{ ...stale, sleepData: { ...stale.sleepData, status }, usbDevices: { ...stale.usbDevices, status }, observedSettings: { ...stale.observedSettings, status } }} dispatch={vi.fn()} />)
    expect(screen.getAllByText('Loading...')).toHaveLength(4)
    expect(screen.queryByText(/Old/)).toBeNull()
    expect(screen.queryByText('hibernatemode')).toBeNull()
    expect(screen.queryByText(/No .* reported|Could not read/)).toBeNull()
  })

  it('keeps independent fresh results when another dataset fails or is still loading', () => {
    render(<NativeAppDemo state={diagnosticFixture({
      sleepData: { status: 'failure' },
      usbDevices: success([{ name: 'Example keyboard', power: { kind: 'requiredCurrent', value: '100' } }]),
      observedSettings: { status: 'loading' },
    })} dispatch={vi.fn()} />)
    expect(screen.getAllByText('Could not read sleep history')).toHaveLength(2)
    expect(screen.getByText('Example keyboard')).toBeTruthy()
    expect(within(panel('Current Settings')).getByText('Loading...')).toBeTruthy()
    expect(screen.queryByText('Could not read USB devices')).toBeNull()
  })

  it('renders a supported session without inventing missing battery or wake-reason values', () => {
    render(<NativeAppDemo state={diagnosticFixture({
      sleepData: success({ sessions: [{ id: 'session', sleep: 'Nov 2, 11:30 PM', wake: 'Nov 3, 2026 at 7:15 AM', dur: '7h 45m' }], lastWake: null }),
    })} dispatch={vi.fn()} />)
    expect(within(panel('Recent Sleep Sessions')).getByText('7h 45m')).toBeTruthy()
    expect(panel('Recent Sleep Sessions').textContent).not.toContain('%')
    expect(screen.getByText('No wake reported')).toBeTruthy()
  })

  it('omits unavailable wake and USB power details while retaining reported zero power', () => {
    render(<NativeAppDemo state={diagnosticFixture({
      sleepData: success({ sessions: [{ id: 'session', sleep: 'Nov 2, 11:30 PM' }], lastWake: null }),
      usbDevices: success([{ name: 'Unknown power device' }, { name: 'Zero power device', power: { kind: 'requiredCurrent', value: '0' } }]),
    })} dispatch={vi.fn()} />)
    expect(panel('Recent Sleep Sessions').textContent).not.toContain('→')
    expect(within(panel('Recent Sleep Sessions')).getByText('Wake not paired in this report')).toBeTruthy()
    expect(screen.getByText('Unknown power device').parentElement.textContent).toBe('Unknown power device')
    expect(screen.getByText('Zero power device').parentElement.textContent).toBe('Zero power deviceCurrent required: 0 mA')
  })

  it('labels USB allocation separately from current requirements and supports repeated names', () => {
    render(<NativeAppDemo state={diagnosticFixture({ usbDevices: success([
      { name: 'USB hub', power: { kind: 'allocatedPower', value: '2.5 W (500 mA)' } },
      { name: 'USB hub', power: { kind: 'requiredCurrent', value: '500' } },
      { name: 'Long device name with no reported power allocation or current requirement' },
    ]) })} dispatch={vi.fn()} />)
    expect(screen.getAllByText('USB hub')).toHaveLength(2)
    expect(screen.getByText('Power allocated: 2.5 W (500 mA)')).toBeTruthy()
    expect(screen.getByText('Current required: 500 mA')).toBeTruthy()
    expect(screen.getByText('Reported requirements or allocations, not measured power use.')).toBeTruthy()
    expect(panel('Connected USB Devices').textContent).not.toContain('mA) mA')
  })

  it.each([
    ['unsupportedFormat', 'USB reporting is unavailable on this Mac'],
    ['malformedFormat', 'Could not interpret the USB report'],
    ['incompleteCapture', 'The USB report was incomplete'],
    ['commandFailed', 'Could not read USB devices'],
  ])('keeps %s USB reports distinct from a supported empty report', (error, message) => {
    render(<NativeAppDemo state={diagnosticFixture({ usbDevices: { status: 'failure', error, value: [{ name: 'Stale USB device' }] } })} dispatch={vi.fn()} />)
    expect(screen.getByText(message)).toBeTruthy()
    expect(screen.queryByText('No USB devices reported')).toBeNull()
    expect(screen.queryByText('Stale USB device')).toBeNull()
    expect(within(panel('Last Sleep')).getByText('No sleep sessions reported')).toBeTruthy()
  })

  it('names settings clearly while preserving absent and unfamiliar reported values', () => {
    render(<NativeAppDemo state={diagnosticFixture({ observedSettings: success([
      { key: 'womp', actualValue: '0' }, { key: 'powernap', actualValue: '1' },
      { key: 'standby', actualValue: null }, { key: 'proximitywake', actualValue: '2' },
      { key: 'hibernatemode', actualValue: '99' }, { key: 'futurekey', actualValue: '7' },
    ]) })} dispatch={vi.fn()} />)
    const row = label => screen.getByText(label).parentElement.parentElement
    expect(within(row('Wake for network access')).getByText('Off')).toBeTruthy()
    expect(within(row('Wake for network access')).getByText('womp = 0')).toBeTruthy()
    expect(within(row('Power Nap')).getByText('On')).toBeTruthy()
    expect(within(row('Standby')).getByText('Not reported')).toBeTruthy()
    expect(within(row('Proximity wake')).getByText('2')).toBeTruthy()
    expect(within(row('Hibernation mode')).getByText('Mode 99')).toBeTruthy()
    expect(within(row('futurekey')).getByText('7')).toBeTruthy()
    expect(screen.getByText('Current values reported by macOS.')).toBeTruthy()
    expect(screen.getByRole('region', { name: 'Example diagnostic results' }).tabIndex).toBe(0)
  })

  it('refreshes diagnostic observations from the simulated settings on both entry paths', () => {
    const read = state => Object.fromEntries(state.observedSettings.value.map(s => [s.key, s.actualValue]))
    let state = initialDemoState(false)
    expect(read(state).hibernatemode).toBeNull()
    expect(state.sleepData.value.sessions).toEqual([])
    state = benzoDemoReducer(state, { type: 'active' })
    state = benzoDemoReducer(state, { type: 'applySucceeded' })
    state = benzoDemoReducer(state, { type: 'diagnostics' })
    expect(read(state).womp).toBe(state.currentValues.womp)
    expect(read(state).powernap).toBe(state.currentValues.powernap)
    state = { ...state, open: false, currentValues: { ...state.currentValues, womp: '1' } }
    state = benzoDemoReducer(state, { type: 'pill', alt: true })
    expect(read(state).womp).toBe('1')
  })

  it('quits and resets the login preference', () => {
    render(<Demo />)
    fireEvent.click(screen.getByRole('switch', { name: 'Launch at Login' }))
    expect(screen.getByRole('status').textContent).toContain('only in this demo')
    click('Quit')
    expect(screen.queryByRole('button', { name: 'Benzo menu' })).toBeNull()
    fireEvent.click(screen.getAllByRole('button', { name: /Restart demo/ })[0])
    expect(screen.getByRole('button', { name: 'Sleep Now' }).disabled).toBe(false)
    expect(screen.getByRole('switch', { name: 'Launch at Login' }).getAttribute('aria-checked')).toBe('false')
  })
})

describe('Diagnostics recap', () => {
  it('refreshes just fictional sleep history before setup and keeps the independently reported maintenance wake separate', async () => {
    vi.useFakeTimers()
    const assertionRead = vi.fn(async () => ({ status: 'success', value: { processes: [], kernelDetails: [], sleepPreventers: [] } }))
    render(<Demo options={{ assertionRead }} />)
    click('First launch')
    await act(async () => click('View diagnostics'))
    expect(document.activeElement).toBe(screen.getByRole('button', { name: 'Back' }))
    const refresh = screen.getByRole('button', { name: 'Refresh sleep history' })
    expect(refresh.disabled).toBe(true)
    act(() => vi.advanceTimersByTime(150))
    expect(within(panel('Last Sleep')).getByText('No wake reported')).toBeTruthy()
    expect(within(panel('Last Change')).getByText('No settings session recorded')).toBeTruthy()
    expect(assertionRead).toHaveBeenCalledTimes(1)
    click('Refresh sleep history')
    expect(refresh.disabled).toBe(true)
    expect(within(panel('Last Sleep')).queryByText('No wake reported')).toBeNull()
    act(() => vi.advanceTimersByTime(150))
    const lastSleep = within(panel('Last Sleep'))
    const history = within(panel('Recent Sleep Sessions'))
    expect(lastSleep.getByText('Sleep reported: Nov 4, 2026 at 11:30 PM')).toBeTruthy()
    expect(lastSleep.getByText('Wake not paired in this report')).toBeTruthy()
    expect(lastSleep.getByText('DarkWake (maintenance wake) · Nov 5, 2026 at 2:08 AM')).toBeTruthy()
    expect(lastSleep.getByText('macOS wake reason: RTC')).toBeTruthy()
    expect(lastSleep.queryByText('macOS wake reason: EC.LidOpen')).toBeNull()
    expect(history.getByText('Sleep reported: Nov 3, 2026 at 11:30 PM')).toBeTruthy()
    expect(history.getByText('Wake reported: Nov 4, 2026 at 7:15 AM')).toBeTruthy()
    expect(history.getByText('macOS wake reason: EC.LidOpen')).toBeTruthy()
    expect(assertionRead).toHaveBeenCalledTimes(1)
    expect(refresh.disabled).toBe(false)
  })

  it('reports a wake-only observation with a date and missing reason, and distinguishes unsupported history', () => {
    const wakeOnly = diagnosticFixture({
      sleepData: success({ sessions: [], lastWake: { type: 'wake', time: 'Nov 5, 2026 at 2:08 AM', pairedSessionId: null } }),
    })
    const dispatch = vi.fn()
    const { rerender } = render(<NativeAppDemo state={wakeOnly} dispatch={dispatch} />)
    const lastSleep = within(panel('Last Sleep'))
    expect(lastSleep.getByText('No sleep sessions reported')).toBeTruthy()
    expect(lastSleep.getByText('Wake · Nov 5, 2026 at 2:08 AM')).toBeTruthy()
    expect(lastSleep.getByText('Sleep not paired in this report')).toBeTruthy()
    expect(lastSleep.getByText('Wake reason not reported')).toBeTruthy()
    rerender(<NativeAppDemo state={{ ...wakeOnly, sleepData: { ...wakeOnly.sleepData, status: 'failure', error: 'unsupportedFormat' } }} dispatch={dispatch} />)
    expect(lastSleep.getByText('Sleep history format is unsupported')).toBeTruthy()
    expect(lastSleep.queryByText(/Nov 5/)).toBeNull()
  })

  it('shows a distinct wake paired with an earlier sleep and avoids repeating the latest interval’s own end', () => {
    const ended = { id: 'ended', sleep: 'Nov 3 at 11:30 PM', wake: 'Nov 4 at 7:15 AM', wakeReason: 'EC.LidOpen' }
    const lastWake = { type: 'wake', time: ended.wake, reason: ended.wakeReason, pairedSessionId: ended.id }
    const dispatch = vi.fn()
    const { rerender } = render(<NativeAppDemo state={diagnosticFixture({ sleepData: success({ sessions: [ended], lastWake }) })} dispatch={dispatch} />)
    const lastSleep = within(panel('Last Sleep'))
    expect(lastSleep.getByText('Wake reported: Nov 4 at 7:15 AM')).toBeTruthy()
    expect(lastSleep.getAllByText('macOS wake reason: EC.LidOpen')).toHaveLength(1)
    expect(lastSleep.queryByText('Last reported wake')).toBeNull()
    const sessions = [{ id: 'unpaired', sleep: 'Nov 4 at 11:30 PM' }, ended]
    rerender(<NativeAppDemo state={diagnosticFixture({ sleepData: success({ sessions, lastWake }) })} dispatch={dispatch} />)
    expect(lastSleep.getByText('Paired with an earlier sleep in this report')).toBeTruthy()
    expect(lastSleep.getByText('Wake · Nov 4 at 7:15 AM')).toBeTruthy()
  })

  it.each([
    ['sent', 'Sent'], ['failed', 'Failed'], ['notRun', 'Not run'], ['unknown', 'Unknown'],
  ])('shows pending and %s after the regular Sleep Now action without filling in wake evidence', (simulatedSleepOutcome, label) => {
    vi.useFakeTimers()
    render(<Demo options={{ simulatedSleepOutcome }} />)
    click('Sleep Now')
    click('View diagnostics')
    const change = within(panel('Last Change'))
    expect(change.getByText('Sleep request: Pending')).toBeTruthy()
    expect(change.getByText(/Last verified:/)).toBeTruthy()
    const networkWake = change.getByText('AC Power · Wake for network access').parentElement
    expect(within(networkWake).getByText('Original: 1 · Last recorded: 0')).toBeTruthy()
    act(() => vi.advanceTimersByTime(400))
    expect(change.getByText(`Sleep request: ${label}`)).toBeTruthy()
    expect(change.queryByText('Sleep request: Pending')).toBeNull()
    expect(within(panel('Last Sleep')).getByText('No wake reported')).toBeTruthy()
    click('Back')
    click('Restore Settings')
    click('View diagnostics')
    const restored = within(panel('Last Change'))
    expect(restored.getByText(/Session closed:/)).toBeTruthy()
    expect(restored.getByText('Recorded values match originals')).toBeTruthy()
    const restoredWake = restored.getByText('AC Power · Wake for network access').parentElement
    expect(within(restoredWake).getByText('Original: 1 · Last recorded: 1')).toBeTruthy()
    expect(restored.getByText(`Sleep request: ${label}`)).toBeTruthy()
    click('Back')
    fireEvent.click(screen.getByRole('switch', { name: 'Apply selected settings' }))
    click('View diagnostics')
    expect(within(panel('Last Change')).queryByText(/Sleep request:/)).toBeNull()
  })

  it('keeps a recorded divergence after Keep Current and after later simulated drift', () => {
    const reduce = (state, type) => benzoDemoReducer(state, { type })
    let state = initialDemoState(true)
    const dispatch = vi.fn()
    const { rerender } = render(<NativeAppDemo state={{ ...state, view: 'diagnostics' }} dispatch={dispatch} />)
    state = benzoDemoReducer(state, { type: 'conflict', conflict: { key: 'womp', currentValue: '0' } })
    rerender(<NativeAppDemo state={{ ...state, view: 'diagnostics' }} dispatch={dispatch} />)
    expect(within(panel('Last Change')).getByText('Review required')).toBeTruthy()
    expect(within(panel('Last Change')).queryByText(/Original:/)).toBeNull()
    for (const action of ['keepCurrent', 'retry', 'restoreSucceeded']) state = reduce(state, action)
    state = { ...state, currentValues: { ...state.currentValues, womp: '1' } }
    state = reduce(state, 'diagnostics')
    rerender(<NativeAppDemo state={state} dispatch={dispatch} />)
    expect(within(panel('Last Change')).getByText('Recorded differences')).toBeTruthy()
    const wake = within(panel('Last Change')).getByText('AC Power · Wake for network access').parentElement
    expect(within(wake).getByText('Original: 1 · Last recorded: 0')).toBeTruthy()
    expect(within(panel('Current Settings')).getByText('womp = 1')).toBeTruthy()
  })
})

describe('manual update check simulation', () => {
  it('checks only on request, then requires a separate release-page action', () => {
    vi.useFakeTimers()
    const fetch = vi.fn()
    vi.stubGlobal('fetch', fetch)
    try {
      render(<Demo />)
      expect(vi.getTimerCount()).toBe(0)
      const check = screen.getByRole('button', { name: 'Check for Updates…' })
      expect(screen.queryByText(/No newer stable release found/)).toBeNull()
      fireEvent.click(check)
      expect(screen.getByRole('button', { name: 'Checking…' }).disabled).toBe(true)
      expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }).getAttribute('aria-checked')).toBe('true')
      act(() => vi.advanceTimersByTime(400))
      expect(screen.getByText(/No newer stable release found/)).toBeTruthy()
      expect(screen.queryByText(/this would open/)).toBeNull()
      click('View Releases')
      expect(screen.getByText(/this would open.*releases/i)).toBeTruthy()
      expect(fetch).not.toHaveBeenCalled()
      expect(screen.queryByRole('button', { name: /install|download/i })).toBeNull()
    } finally { vi.unstubAllGlobals() }
  })

  it('cancels checking on close and preserves Back navigation without moving footer controls', () => {
    vi.useFakeTimers()
    render(<Demo />)
    click('Check for Updates…')
    click('Benzo menu')
    act(() => vi.advanceTimersByTime(400))
    click('Benzo menu')
    expect(screen.queryByText(/No newer stable release found/)).toBeNull()
    expect(screen.getByRole('button', { name: 'Check for Updates…' }).disabled).toBe(false)
    click('First launch')
    click('Manage Power Access')
    expect(screen.queryByRole('button', { name: 'Check for Updates…' })).toBeNull()
    expect(screen.queryByRole('button', { name: 'Restore Settings' })).toBeNull()
    click('Back')
    expect(screen.getByRole('button', { name: 'Check for Updates…' })).toBeTruthy()
    click('View diagnostics')
    expect(screen.queryByRole('button', { name: 'Check for Updates…' })).toBeNull()
    click('Back')
    expect(screen.getByRole('button', { name: 'Check for Updates…' })).toBeTruthy()
  })

  it('discards completed update results on close, diagnostics, or setup without automatically rechecking', () => {
    vi.useFakeTimers()
    render(<Demo />)
    for (const leave of ['Benzo menu', 'View diagnostics', 'Manage Power Access']) {
      click('Check for Updates…')
      act(() => vi.advanceTimersByTime(400))
      expect(screen.getByText(/No newer stable release found/)).toBeTruthy()
      click(leave)
      click(leave === 'Benzo menu' ? 'Benzo menu' : leave === 'Manage Power Access' ? 'Done' : 'Back')
      expect(screen.queryByText(/No newer stable release found/)).toBeNull()
      expect(screen.queryByRole('button', { name: 'View Releases' })).toBeNull()
      // Focus changes also schedule DOM work; assert the updater's observable
      // contract rather than counting unrelated browser timers.
      act(() => vi.advanceTimersByTime(60_000))
      expect(screen.queryByText(/No newer stable release found/)).toBeNull()
      expect(screen.getByRole('button', { name: 'Check for Updates…' }).disabled).toBe(false)
    }
  })

  it.each([
    [{ status: 'available', version: '0.4.0' }, /Benzo 0\.4\.0 is available/, 'View Release'],
    [{ status: 'offline' }, /Couldn't check for updates/, 'View Releases'],
    [{ status: 'unavailable' }, /Update check unavailable/, 'View Releases'],
    [{ status: 'unknownVersion' }, /Couldn't compare this build/, 'View Releases'],
    [{ status: 'ahead' }, /No newer stable release found/, 'View Releases'],
  ])('shows informational result %j without installing', (update, message, action) => {
    const { result } = renderHook(useBenzoDemo)
    render(<NativeAppDemo state={{ ...result.current[0], update }} dispatch={() => {}} />)
    expect(screen.getByText(message)).toBeTruthy()
    expect(screen.getByRole('button', { name: action, exact: true })).toBeTruthy()
    if (update.status === 'available') {
      expect(screen.getByText(/Compatibility isn't verified/)).toBeTruthy()
      expect(screen.getByText(/Resolve any recovery/)).toBeTruthy()
    }
    expect(screen.queryByRole('button', { name: /install|download/i })).toBeNull()
  })
})
