// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest'
import { act, cleanup, fireEvent, render, renderHook, screen, within } from '@testing-library/react'
import NativeAppDemo from './NativeAppDemo'
import { benzoDemoReducer, initialDemoState, sleepDisabledReason } from '../demo/benzoDemoReducer'
import { useBenzoDemo } from '../demo/useBenzoDemo'

function Demo({ options } = {}) {
  const [state, dispatch] = useBenzoDemo({ initial: initialDemoState, ...options })
  return <>
    <NativeAppDemo state={state} dispatch={dispatch} />
    <button onClick={() => dispatch({ type: 'firstLaunch' })}>First launch</button>
    <button onClick={() => dispatch({ type: 'recovery' })}>Recovery</button>
  </>
}

const click = (name) => fireEvent.click(screen.getByRole('button', { name, exact: true }))
function completeSetup() {
  click('Review power access')
  click('Set up power access')
  click('Done')
  click('Power settings')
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
    expect(menu.getAttribute('aria-description')).toContain('Benzo: Recovery required.')
    expect(menu.title).toContain('Restore failed.')
    expect(menu.querySelector('[data-status="recovery"]')).toBeTruthy()
    expect(screen.queryByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ })).toBeNull()
  })

  it('disables the master without an available Off selection and disables restore without a session', () => {
    const emptySelection = { ...initialDemoState(false), settings: Object.fromEntries(Object.keys(initialDemoState(false).settings).map(key => [key, false])) }
    const { rerender } = render(<NativeAppDemo state={emptySelection} dispatch={vi.fn()} />)
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }).disabled).toBe(true)
    expect(screen.queryByRole('button', { name: 'Restore settings' })).toBeNull()

    rerender(<NativeAppDemo state={{ ...emptySelection, phase: 'recoveryRequired', legacyUnknown: true }} dispatch={vi.fn()} />)
    expect(screen.queryByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ })).toBeNull()
    expect(screen.queryByRole('button', { name: 'Restore settings' })).toBeNull()
    expect(screen.getByText('Legacy or unknown recovery evidence needs administrator-assisted recovery and retirement. Preserve ~/Library/Application Support/Benzo/original-pmset.json and /private/etc/sudoers.d/benzo. This app cannot substantiate their profile ownership or mark them restored.')).toBeTruthy()
  })

  it('renders native recovery conflict evidence and requires conflict resolution before Restore settings', () => {
    let state = benzoDemoReducer(initialDemoState(true), { type: 'conflict' })
    const dispatch = vi.fn()
    const { rerender } = render(<NativeAppDemo state={state} dispatch={dispatch} />)
    expect(screen.getByText('Captured Nov 4, 2026 at 9:00 AM (example)')).toBeTruthy()
    expect(screen.getByText('Power Nap · AC power')).toBeTruthy()
    expect(screen.getByText('Original').nextElementSibling.textContent).toBe('On · 1')
    expect(screen.getByText('Now').nextElementSibling.textContent).toBe('Off · 0')
    expect(screen.getByText('Last verified by Benzo').nextElementSibling.textContent).toBe('Not recorded')
    expect(screen.getByText('Check again before choosing. Other tools can change this value.')).toBeTruthy()
    expect(screen.queryByRole('button', { name: 'Restore settings' })).toBeNull()
    expect(screen.queryByRole('button', { name: 'Retry' })).toBeNull()
    fireEvent.click(screen.getByRole('button', { name: 'Check again' }))
    expect(dispatch).toHaveBeenLastCalledWith({ type: 'refreshRecovery' })

    state = benzoDemoReducer(state, { type: 'deferConflict' })
    rerender(<NativeAppDemo state={state} dispatch={dispatch} />)
    expect(screen.getByText('Decision deferred. Benzo keeps the recovery record.')).toBeTruthy()
    expect(screen.queryByText('Original')).toBeNull()
    expect(screen.queryByRole('button', { name: 'Keep current value' })).toBeNull()
    fireEvent.click(screen.getByRole('button', { name: 'Review change' }))
    expect(dispatch).toHaveBeenLastCalledWith({ type: 'reviewConflict' })

    const unavailable = benzoDemoReducer(initialDemoState(true), { type: 'conflict', conflict: { key: 'powernap', currentValue: '3' } })
    rerender(<NativeAppDemo state={unavailable} dispatch={dispatch} />)
    expect(screen.getByText('Now').nextElementSibling.textContent).toBe('Unavailable')
    expect(screen.getByRole('button', { name: 'Keep current value' }).disabled).toBe(true)
    expect(screen.getByRole('button', { name: 'Restore original…' }).disabled).toBe(true)
  })

  it('uses read-only Check again in ordinary recovery', () => {
    const dispatch = vi.fn()
    render(<NativeAppDemo state={{ ...initialDemoState(true), phase: 'recoveryRequired', error: 'Restore failed.' }} dispatch={dispatch} />)
    fireEvent.click(screen.getByRole('button', { name: 'Check again' }))
    expect(dispatch).toHaveBeenLastCalledWith({ type: 'refreshRecovery' })
    expect(screen.queryByRole('button', { name: 'Retry' })).toBeNull()
  })

  it('allows restore for an active no-op session even when it owns no changed cells', () => {
    const noOpSession = { ...initialDemoState(true), ownedValues: {}, hasSession: true }
    render(<NativeAppDemo state={noOpSession} dispatch={vi.fn()} />)
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }).disabled).toBe(false)
    expect(screen.getByRole('button', { name: 'Restore settings' }).disabled).toBe(false)
  })

  it('starts in main with setup available and keeps diagnostics reachable before setup', () => {
    render(<Demo />)
    click('First launch')
    expect(screen.queryByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ })).toBeNull()
    expect(screen.getByRole('button', { name: 'Review power access' })).toBeTruthy()
    expect(screen.queryByText('Permission status')).toBeNull()
    click('View diagnostics')
    expect(screen.getByRole('heading', { name: 'Diagnostics', exact: true })).toBeTruthy()
    click('Benzo menu')
    fireEvent.click(screen.getByRole('button', { name: 'Benzo menu' }), { altKey: true })
    expect(screen.getByRole('heading', { name: 'Diagnostics', exact: true })).toBeTruthy()
    click('Back')
    click('Review power access')
    click('Check again')
    expect(screen.getByRole('heading', { name: 'One approval for this account' })).toBeTruthy()
    expect(screen.getByRole('status').textContent).toContain('No permission was requested or changed')
  })

  it('opens main after normally reopening setup even if diagnostics was previously requested', () => {
    render(<Demo />)
    click('First launch')
    click('View diagnostics')
    click('Benzo menu'); click('Benzo menu')
    expect(screen.getByRole('heading', { name: 'How did your Mac sleep?' })).toBeTruthy()
    expect(screen.queryByRole('heading', { name: 'Diagnostics', exact: true })).toBeNull()
  })

  it('enables sleep only after applying settings and omits blocker controls', () => {
    render(<Demo />)
    expect(screen.getByRole('button', { name: 'Sleep now' }).disabled).toBe(false)
    expect(screen.getByRole('button', { name: 'Sleep now' }).title).toBe('Send a sleep request using your applied settings')
    expect(screen.getByRole('button', { name: 'Sleep timer' }).disabled).toBe(false)
    expect(screen.queryByText('caffeinate')).toBeNull()
    expect(screen.queryByText(/app may prevent sleep/)).toBeNull()
    click('First launch')
    click('Power settings')
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }).getAttribute('aria-checked')).toBe('false')
    expect(screen.queryByRole('button', { name: 'Sleep now' })).toBeNull()
  })

  it.each([
    ['before activation', ['firstLaunch', 'back']],
    ['after Restore', ['restore']],
  ])('refuses direct sleep actions %s without changing state or queuing work', (_label, actions) => {
    vi.useFakeTimers()
    const { result } = renderHook(() => useBenzoDemo({ initial: initialDemoState }))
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
    click('Restore settings')
    const initialSetting = screen.getByRole('checkbox', { name: 'Hibernate Mode' })
    expect(initialSetting.disabled).toBe(true)
    expect(describedByText(initialSetting)).toContain('Unavailable: AC Power does not report hibernatemode, standby, autopoweroff.')
    click('First launch'); completeSetup()
    let setting = screen.getByRole('checkbox', { name: 'Disable TCP Keep-Alive' })
    expect(setting.disabled).toBe(false)
    expect(screen.queryByText('Resolve the current session or recovery before changing settings.')).toBeNull()
    fireEvent.click(setting)
    expect(setting.getAttribute('aria-checked')).toBe('true')
    fireEvent.click(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }))
    expect(screen.queryByRole('checkbox')).toBeNull()
    expect(screen.getByText('TCP keep-alive').nextElementSibling.textContent).toBe('On → Off')
    click('Restore settings')
    setting = screen.getByRole('checkbox', { name: 'Disable TCP Keep-Alive' })
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }).getAttribute('aria-checked')).toBe('false')
    expect(setting.disabled).toBe(false)
    expect(setting.getAttribute('aria-checked')).toBe('true')
    fireEvent.click(setting)
    expect(setting.getAttribute('aria-checked')).toBe('false')
    expect(screen.getByRole('status').textContent).toContain('editable again')
    click('Back')
    expect(screen.queryByRole('checkbox')).toBeNull()
    click('Power settings')
    expect(screen.getByRole('checkbox', { name: 'Hibernate Mode' }).disabled).toBe(true)
  })

  it.each([['while applied', []]])('refuses direct setting actions %s and preserves the backup', (_label, actions) => {
    const { result } = renderHook(() => useBenzoDemo({ initial: initialDemoState }))
    for (const type of actions) act(() => result.current[1]({ type }))
    const before = result.current[0]
    expect(before.phase).not.toBe('off')
    act(() => result.current[1]({ type: 'setting', key: 'disableTcpKeepAlive' }))
    expect(result.current[0]).toEqual({ ...before, error: 'Resolve the current session or recovery before changing settings.' })
  })

  it('completes setup with one explicit simulated administrator approval for this account', () => {
    render(<Demo />)
    click('First launch')
    click('Review power access')
    expect(screen.getByText('Administrator approval installs a limited command to apply and restore settings and request sleep.')).toBeTruthy()
    expect(screen.getByText('Other programs in this account can also run those commands. Changes affect everyone on this Mac.')).toBeTruthy()
    expect(screen.queryByRole('button', { name: 'Open System Settings' })).toBeNull()
    click('Check again')
    expect(screen.getByRole('heading', { name: 'One approval for this account' })).toBeTruthy()
    click('Set up power access')
    expect(screen.getByText('Benzo Is Ready')).toBeTruthy()
    expect(screen.getByText('Power access is set up for this Mac account.')).toBeTruthy()
    expect(screen.getByRole('status').textContent).toContain('One administrator approval simulated for this Mac account')
    click('Done')
    click('Power settings')
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }).disabled).toBe(false)
    expect(screen.queryByRole('button', { name: 'Restore settings' })).toBeNull()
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
    expect(screen.queryByRole('button', { name: 'Set up power access', exact: true })).toBeNull()
    expect(screen.queryByRole('button', { name: 'Authorize This Account' })).toBeNull()
    click('Check again')
    expect(dispatch).toHaveBeenLastCalledWith({ type: 'refreshHelper' })
    click('Back')
    expect(dispatch).toHaveBeenLastCalledWith({ type: 'back' })
  })

  it('keeps refresh and Back independent of settings, recovery evidence, and active state', () => {
    const { result } = renderHook(() => useBenzoDemo({ initial: initialDemoState }))
    act(() => result.current[1]({ type: 'firstLaunch' }))
    const before = result.current[0]
    act(() => result.current[1]({ type: 'refreshHelper' }))
    expect(result.current[0]).toEqual({ ...before, notice: 'Setup status refresh simulated. No permission was requested or changed.' })
    const refreshed = result.current[0]
    act(() => result.current[1]({ type: 'back' }))
    expect(result.current[0]).toEqual({ ...refreshed, view: 'home' })
    const returned = result.current[0]
    act(() => result.current[1]({ type: 'setup' }))
    expect(result.current[0]).toEqual({ ...returned, view: 'setup', setupFrom: 'home' })
  })

  it.each(['ready', 'incompatible', 'connectionUnavailable'])('offers explicit power access repair for %s while Off', helperReadiness => {
    const before = { ...initialDemoState(false), helperReadiness, view: 'setup' }
    const refreshed = benzoDemoReducer(before, { type: 'refreshHelper' })
    expect(refreshed.helperReadiness).toBe(helperReadiness)
    const dispatch = vi.fn()
    render(<NativeAppDemo state={refreshed} dispatch={dispatch} />)
    if (helperReadiness === 'ready') click('Advanced')
    const replace = screen.getByRole('button', { name: 'Repair / update power access' })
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
    expect(screen.getByRole('button', { name: 'Repair / update power access' }).disabled).toBe(true)
    expect(screen.getByText('Turn Benzo off and resolve any recovery before updating power access. If this copy cannot restore settings, use the previous Benzo release.')).toBeTruthy()
    expect(benzoDemoReducer(state, { type: 'replaceHelper' })).toBe(state)
  })

  it('disables duplicate replacement while setup is busy', () => {
    const state = { ...initialDemoState(false), helperReadiness: 'incompatible', view: 'setup', isPerformingHelperSetup: true }
    render(<NativeAppDemo state={state} dispatch={vi.fn()} />)
    expect(screen.getByRole('button', { name: 'Repair / update power access' }).disabled).toBe(true)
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
    click('Restore settings')
    click('More options')
    click('Manage power access')
    expect(screen.queryByRole('button', { name: 'Remove power access…' })).toBeNull()
    click('Advanced')
    click('Remove power access…')
    const confirmation = screen.getByRole('alertdialog', { name: 'Remove Benzo’s power access?' })
    expect(within(confirmation).getByText('This removes Benzo’s power tool and permission to run it. Setup will be needed to change settings again. Your account and recovery records are retained.')).toBeTruthy()
    expect(document.activeElement).toBe(screen.getByRole('button', { name: 'Cancel' }))
    click('Cancel')
    expect(screen.queryByRole('alertdialog')).toBeNull()
    expect(screen.getByText('Benzo Is Ready')).toBeTruthy()
    expect(document.activeElement).toBe(screen.getByRole('button', { name: 'Remove power access…' }))
    click('Remove power access…')
    fireEvent.keyDown(screen.getByRole('button', { name: 'Cancel' }), { key: 'Escape' })
    expect(screen.queryByRole('alertdialog')).toBeNull()
    expect(screen.getByText('Benzo Is Ready')).toBeTruthy()
    click('Remove power access…')
    click('Remove power access')
    expect(screen.getByRole('heading', { name: 'One approval for this account' })).toBeTruthy()
    click('Set up power access')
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
    expect(screen.getByRole('button', { name: 'Remove power access…' }).disabled).toBe(true)
    expect(benzoDemoReducer(state, { type: 'requestRemoveHelper' })).toBe(state)
    const pending = { ...state, helperRemovalConfirmation: true }
    expect(benzoDemoReducer(pending, { type: 'removeHelper' })).toBe(pending)
  })

  it.each(['notInstalled', 'requiresApproval', 'needsOwnerAuthorization', 'differentAccount', 'connectionUnavailable', 'signingUnavailable', 'executionUncertain'])('does not offer helper removal for %s', helperReadiness => {
    const state = { ...initialDemoState(false), helperReadiness, view: 'setup' }
    render(<NativeAppDemo state={state} dispatch={vi.fn()} />)
    expect(screen.queryByRole('button', { name: 'Remove power access…' })).toBeNull()
    expect(benzoDemoReducer(state, { type: 'requestRemoveHelper' })).toBe(state)
  })

  it.each(['notInstalled', 'requiresApproval', 'needsOwnerAuthorization', 'differentAccount', 'signingUnavailable', 'executionUncertain'])('never offers or performs replacement for %s', helperReadiness => {
    const state = { ...initialDemoState(false), helperReadiness, view: 'setup' }
    render(<NativeAppDemo state={state} dispatch={vi.fn()} />)
    expect(screen.queryByRole('button', { name: 'Repair / update power access' })).toBeNull()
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
    expect(screen.getByRole('button', { name: 'Power settings' })).toBeTruthy()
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
    const { rerender } = render(<NativeAppDemo state={quitting} dispatch={vi.fn()} />)
    expect(screen.getByRole('button', { name: 'Retry' }).disabled).toBe(true)
    expect(screen.getByRole('button', { name: 'Stay Open' })).toBeTruthy()
    expect(screen.getByRole('button', { name: 'Quit Anyway' })).toBeTruthy()
    expect(screen.queryByRole('button', { name: 'Review power access' })).toBeNull()
    rerender(<NativeAppDemo state={benzoDemoReducer(quitting, { type: 'stayOpen' })} dispatch={vi.fn()} />)
    expect(screen.getByRole('button', { name: 'Review power access' })).toBeTruthy()
    const quitAnyway = benzoDemoReducer(quitting, { type: 'quitAnyway' })
    expect(quitAnyway.running).toBe(false)
    expect(quitAnyway.originals).toBe(active.originals)
    expect(quitAnyway.ownedValues).toBe(active.ownedValues)
  })

  it('keeps conflict evidence and read-only recovery controls reachable without helper access', () => {
    const state = { ...benzoDemoReducer(initialDemoState(true), { type: 'conflict' }), helperReadiness: 'differentAccount' }
    render(<NativeAppDemo state={state} dispatch={vi.fn()} />)
    expect(screen.getByText('Original').nextElementSibling.textContent).toBe('On · 1')
    expect(screen.getByText('Now').nextElementSibling.textContent).toBe('Off · 0')
    expect(screen.getByRole('button', { name: 'Restore original…' }).disabled).toBe(true)
    expect(screen.getByRole('button', { name: 'Check again' }).disabled).toBe(false)
    expect(screen.getByRole('button', { name: 'Keep current value' }).disabled).toBe(false)
    expect(screen.getByRole('button', { name: 'Decide later' }).disabled).toBe(false)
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
    click('Back'); click('View diagnostics')
    const before = panel('Current settings').textContent
    expect(before).toContain('tcpkeepalive = 1')
    expect(screen.queryByText('All settings verified')).toBeNull()
    expect(panel('Current settings').querySelector('.bn-result, .bn-green, .bn-red, .bn-observed-setting svg')).toBeNull()
    click('Back')
    click('First launch'); completeSetup()
    fireEvent.click(screen.getByRole('checkbox', { name: 'Disable TCP Keep-Alive' }))
    click('Back'); click('View diagnostics')
    expect(panel('Current settings').textContent).toContain('tcpkeepalive = 1')
    click('Back'); click('Power settings')
    fireEvent.click(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }))
    click('Back'); click('View diagnostics')
    expect(panel('Current settings').textContent).toContain('tcpkeepalive = 0')
    expect(screen.queryByText(/drifted|\(expected/)).toBeNull()
    click('Back'); click('Power settings')
    fireEvent.click(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }))
    click('Back'); click('View diagnostics')
    expect(panel('Current settings').textContent).toContain('tcpkeepalive = 1')
    expect(panel('Current settings').textContent).toContain('womp = 1')
  })

  it.each(['Open diagnostics', 'View diagnostics'])('returns diagnostic focus to the %s invoker', async name => {
    vi.useFakeTimers()
    render(<Demo options={{ initial: undefined }} />)
    if (name === 'View diagnostics') click('First launch')
    await act(async () => click(name))
    expect(document.activeElement).toBe(screen.getByRole('button', { name: 'Back' }))
    act(() => vi.advanceTimersByTime(150))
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
    click('Review power access')
    expect(document.activeElement).toBe(screen.getByRole('button', { name: 'Set up power access', exact: true }))
    click('Back')
    expect(document.activeElement).toBe(screen.getByRole('button', { name: 'Review power access' }))
  })

  it.each(['main', 'setup', 'diagnostics'])('closes %s on Escape and preserves recovery state', view => {
    render(<Demo />)
    if (view === 'setup') { click('More options'); click('Manage power access') }
    if (view === 'diagnostics') { click('Back'); click('View diagnostics') }
    const target = view === 'main' ? screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ })
      : screen.getByRole('button', { name: view === 'setup' ? 'Done' : 'Back', exact: true })
    fireEvent.keyDown(target, { key: 'Escape' })
    const menu = screen.getByRole('button', { name: 'Benzo menu' })
    expect(menu.getAttribute('aria-expanded')).toBe('false')
    expect(document.activeElement).toBe(menu)
    click('Benzo menu')
    expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }).getAttribute('aria-checked')).toBe('true')
    expect(screen.getByRole('button', { name: 'Restore settings' }).disabled).toBe(false)
  })

  it('associates descriptions and unavailable reasons without hiding frozen setting text', () => {
    const locked = { ...initialDemoState(false), legacyUnknown: true }
    const { rerender } = render(<NativeAppDemo state={locked} dispatch={vi.fn()} />)
    for (const setting of screen.getAllByRole('checkbox')) {
      expect(describedByText(setting)).toContain(setting.querySelector('small').textContent)
      expect(describedByText(setting)).toContain('Resolve the current session or recovery before changing settings.')
    }
    expect(describedByText(screen.getByRole('checkbox', { name: 'Hibernate Mode' }))).toContain('Unavailable: AC Power')
    rerender(<NativeAppDemo state={initialDemoState(false)} dispatch={vi.fn()} />)
    for (const setting of screen.getAllByRole('checkbox')) {
      expect(describedByText(setting)).toContain(setting.querySelector('small').textContent)
      expect(describedByText(setting)).not.toContain('Resolve the current session')
    }
  })

  it('distinguishes supported empty results and missing observations from read failures', () => {
    const { rerender } = render(<NativeAppDemo state={diagnosticFixture()} dispatch={vi.fn()} />)
    expect(within(panel('Last sleep')).getByText('No sleep sessions reported')).toBeTruthy()
    expect(screen.getByText('No USB devices reported')).toBeTruthy()
    expect(screen.getByText('No wake reported')).toBeTruthy()
    expect(within(panel('Current settings')).getByText('Not reported')).toBeTruthy()
    expect(within(panel('Current settings')).getByText('Hibernate')).toBeTruthy()
    expect(within(panel('Current settings')).getByText('hibernatemode = 25')).toBeTruthy()
    expect(screen.queryByText(/Could not read/)).toBeNull()

    const failure = { status: 'failure' }
    rerender(<NativeAppDemo state={diagnosticFixture({ sleepData: failure, usbDevices: failure, observedSettings: failure })} dispatch={vi.fn()} />)
    expect(screen.getAllByText('Could not read sleep history')).toHaveLength(1)
    expect(screen.queryByText('Sleep history')).toBeNull()
    expect(screen.getByText('Could not read USB devices')).toBeTruthy()
    expect(screen.getByText('Could not read settings')).toBeTruthy()
    expect(screen.queryByText('No sleep sessions reported')).toBeNull()
    expect(screen.queryByText('No USB devices reported')).toBeNull()
    expect(screen.queryByText('No wake reported')).toBeNull()
    expect(screen.queryByText('Hibernate')).toBeNull()
    expect(screen.queryByText('Current values reported by macOS.')).toBeNull()
  })

  it('retries only the failed settings read and keeps the power session intact', () => {
    const dispatch = vi.fn()
    const session = initialDemoState(true)
    const state = { ...session, view: 'diagnostics', observedSettings: { status: 'failure' } }
    const { rerender } = render(<NativeAppDemo state={state} dispatch={dispatch} />)
    fireEvent.click(panel('Current settings').querySelector('summary'))
    click('Refresh settings')
    expect(dispatch).toHaveBeenCalledWith({ type: 'refreshSettings' })
    const result = benzoDemoReducer(state, { type: 'refreshSettings' })
    expect(result).toEqual({ ...state, observedSettings: session.observedSettings })
    rerender(<NativeAppDemo state={result} dispatch={dispatch} />)
    expect(screen.queryByText('Could not read settings')).toBeNull()
    expect(screen.queryByRole('button', { name: 'Refresh settings' })).toBeNull()
  })

  it.each(['idle', 'loading'])('shows %s without treating old payloads as current', status => {
    const stale = diagnosticFixture({
      sleepData: success({ sessions: [{ id: 'session', sleep: 'Old sleep', wake: 'Old wake', dur: '1h' }], lastWake: { time: 'Old wake', type: 'wake', reason: 'Old reason' } }),
      usbDevices: success([{ name: 'Old device', power: { kind: 'requiredCurrent', value: '100' } }]),
    })
    render(<NativeAppDemo state={{ ...stale, sleepData: { ...stale.sleepData, status }, usbDevices: { ...stale.usbDevices, status }, observedSettings: { ...stale.observedSettings, status } }} dispatch={vi.fn()} />)
    expect(screen.getAllByText('Loading...')).toHaveLength(3)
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
    expect(screen.getAllByText('Could not read sleep history')).toHaveLength(1)
    expect(screen.queryByText('Sleep history')).toBeNull()
    expect(screen.getByText('Example keyboard')).toBeTruthy()
    expect(within(panel('Current settings')).getByText('Loading...')).toBeTruthy()
    expect(screen.queryByText('Could not read USB devices')).toBeNull()
  })

  it('renders a supported session without inventing missing battery or wake-reason values', () => {
    render(<NativeAppDemo state={diagnosticFixture({
      sleepData: success({ sessions: [{ id: 'session', sleep: 'Nov 2, 11:30 PM', wake: 'Nov 3, 2026 at 7:15 AM', dur: '7h 45m' }], lastWake: null }),
    })} dispatch={vi.fn()} />)
    expect(within(panel('Last sleep')).getByText('7h 45m')).toBeTruthy()
    expect(panel('Last sleep').textContent).not.toContain('%')
    expect(screen.getByText('No wake reported')).toBeTruthy()
  })

  it('omits unavailable wake and USB power details while retaining reported zero power', () => {
    render(<NativeAppDemo state={diagnosticFixture({
      sleepData: success({ sessions: [{ id: 'session', sleep: 'Nov 2, 11:30 PM' }], lastWake: null }),
      usbDevices: success([{ name: 'Unknown power device' }, { name: 'Zero power device', power: { kind: 'requiredCurrent', value: '0' } }]),
    })} dispatch={vi.fn()} />)
    expect(panel('Last sleep').textContent).not.toContain('→')
    expect(within(panel('Last sleep')).getByText('No matching wake reported.')).toBeTruthy()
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
    expect(panel('Connected devices').textContent).not.toContain('mA) mA')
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
    expect(within(panel('Last sleep')).getByText('No sleep sessions reported')).toBeTruthy()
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
    click('More options')
    fireEvent.click(screen.getByRole('switch', { name: 'Launch at login' }))
    expect(screen.getByRole('status').textContent).toContain('only in this demo')
    click('Quit Benzo')
    expect(screen.queryByRole('button', { name: 'Benzo menu' })).toBeNull()
    click('Restart demo')
    expect(screen.getByRole('button', { name: 'Open diagnostics' })).toBeTruthy()
    click('More options')
    expect(screen.getByRole('switch', { name: 'Launch at login' }).getAttribute('aria-checked')).toBe('false')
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
    expect(within(panel('Last sleep')).getByText('No wake reported')).toBeTruthy()
    expect(within(panel('Last change')).getByText('No changes recorded')).toBeTruthy()
    expect(assertionRead).toHaveBeenCalledTimes(1)
    click('Refresh sleep history')
    expect(refresh.disabled).toBe(true)
    expect(within(panel('Last sleep')).queryByText('No wake reported')).toBeNull()
    act(() => vi.advanceTimersByTime(150))
    const lastSleep = within(panel('Last sleep'))
    const history = within(panel('Sleep history'))
    expect(lastSleep.getByText('Nov 4, 2026 at 11:30 PM')).toBeTruthy()
    expect(lastSleep.getByText('No matching wake reported.')).toBeTruthy()
    expect(lastSleep.getByText('Nov 5, 2026 at 2:08 AM').previousElementSibling.textContent).toBe('DarkWake (maintenance wake)')
    expect(lastSleep.getByText('RTC')).toBeTruthy()
    expect(lastSleep.queryByText('EC.LidOpen')).toBeNull()
    expect(history.getByText('Nov 3, 2026 at 11:30 PM')).toBeTruthy()
    expect(history.getByText('Nov 4, 2026 at 7:15 AM')).toBeTruthy()
    expect(history.getByText('EC.LidOpen')).toBeTruthy()
    expect(assertionRead).toHaveBeenCalledTimes(1)
    expect(refresh.disabled).toBe(false)
  })

  it('reports a wake-only observation with a date and missing reason, and distinguishes unsupported history', () => {
    const wakeOnly = diagnosticFixture({
      sleepData: success({ sessions: [], lastWake: { type: 'wake', time: 'Nov 5, 2026 at 2:08 AM', pairedSessionId: null } }),
    })
    const dispatch = vi.fn()
    const { rerender } = render(<NativeAppDemo state={wakeOnly} dispatch={dispatch} />)
    const lastSleep = within(panel('Last sleep'))
    expect(lastSleep.getByText('No sleep sessions reported')).toBeTruthy()
    expect(lastSleep.getByText('Nov 5, 2026 at 2:08 AM')).toBeTruthy()
    expect(lastSleep.getByText('Sleep not paired in this report')).toBeTruthy()
    expect(lastSleep.getByText('Not reported')).toBeTruthy()
    rerender(<NativeAppDemo state={{ ...wakeOnly, sleepData: { ...wakeOnly.sleepData, status: 'failure', error: 'unsupportedFormat' } }} dispatch={dispatch} />)
    expect(lastSleep.getByText('Sleep history format is unsupported')).toBeTruthy()
    expect(lastSleep.queryByText(/Nov 5/)).toBeNull()
  })

  it('shows a distinct wake paired with an earlier sleep and avoids repeating the latest interval’s own end', () => {
    const ended = { id: 'ended', sleep: 'Nov 3 at 11:30 PM', wake: 'Nov 4 at 7:15 AM', wakeReason: 'EC.LidOpen' }
    const lastWake = { type: 'wake', time: ended.wake, reason: ended.wakeReason, pairedSessionId: ended.id }
    const dispatch = vi.fn()
    const { rerender } = render(<NativeAppDemo state={diagnosticFixture({ sleepData: success({ sessions: [ended], lastWake }) })} dispatch={dispatch} />)
    const lastSleep = within(panel('Last sleep'))
    expect(lastSleep.getByText('Nov 4 at 7:15 AM')).toBeTruthy()
    expect(lastSleep.getAllByText('EC.LidOpen')).toHaveLength(1)
    expect(lastSleep.queryByText('Last reported wake')).toBeNull()
    const sessions = [{ id: 'unpaired', sleep: 'Nov 4 at 11:30 PM' }, ended]
    rerender(<NativeAppDemo state={diagnosticFixture({ sleepData: success({ sessions, lastWake }) })} dispatch={dispatch} />)
    expect(lastSleep.getByText('Paired with an earlier sleep in this report')).toBeTruthy()
    expect(lastSleep.getByText('Nov 4 at 7:15 AM')).toBeTruthy()
  })

  it.each([
    ['sent', 'Sent'], ['failed', 'Failed'], ['notRun', 'Not run'], ['unknown', 'Unknown'],
  ])('shows pending and %s after the regular Sleep now action without filling in wake evidence', (simulatedSleepOutcome, label) => {
    vi.useFakeTimers()
    render(<Demo options={{ simulatedSleepOutcome }} />)
    click('Sleep now')
    click('Back'); click('View diagnostics')
    const change = within(panel('Last change'))
    expect(change.getByText('Sleep request: Pending')).toBeTruthy()
    expect(change.getByText(/Last verified:/)).toBeTruthy()
    const networkWake = change.getByText('Wake for network access · AC power').parentElement
    expect(within(networkWake).getByText('Original').nextElementSibling.textContent).toBe('On · 1')
    expect(within(networkWake).getByText('Last recorded').nextElementSibling.textContent).toBe('Off · 0')
    act(() => vi.advanceTimersByTime(400))
    expect(change.getByText(`Sleep request: ${label}`)).toBeTruthy()
    expect(change.queryByText('Sleep request: Pending')).toBeNull()
    expect(within(panel('Last sleep')).getByText('No wake reported')).toBeTruthy()
    click('Back'); click('Power settings')
    click('Restore settings')
    click('Back'); click('View diagnostics')
    const restored = within(panel('Last change'))
    expect(restored.getByText(/Session closed:/)).toBeTruthy()
    expect(restored.getByText('2 values match originals')).toBeTruthy()
    const restoredWake = restored.getByText('Wake for network access · AC power').parentElement
    expect(within(restoredWake).getByText('Original').nextElementSibling.textContent).toBe('On · 1')
    expect(within(restoredWake).getByText('Last recorded').nextElementSibling.textContent).toBe('On · 1')
    expect(restored.getByText(`Sleep request: ${label}`)).toBeTruthy()
    click('Back'); click('Power settings')
    fireEvent.click(screen.getByRole('switch', { name: 'Apply selected settings' }))
    click('Back'); click('View diagnostics')
    expect(within(panel('Last change')).queryByText(/Sleep request:/)).toBeNull()
  })

  it('keeps a recorded divergence after Keep current value and after later simulated drift', () => {
    const reduce = (state, type) => benzoDemoReducer(state, { type })
    let state = initialDemoState(true)
    const dispatch = vi.fn()
    const { rerender } = render(<NativeAppDemo state={{ ...state, view: 'diagnostics' }} dispatch={dispatch} />)
    state = benzoDemoReducer(state, { type: 'conflict', conflict: { key: 'womp', currentValue: '0' } })
    rerender(<NativeAppDemo state={{ ...state, view: 'diagnostics' }} dispatch={dispatch} />)
    expect(within(panel('Last change')).getByText('Review required')).toBeTruthy()
    expect(within(panel('Last change')).queryByText(/Original:/)).toBeNull()
    for (const action of ['keepCurrent', 'retry', 'restoreSucceeded']) state = reduce(state, action)
    state = { ...state, currentValues: { ...state.currentValues, womp: '1' } }
    state = reduce(state, 'diagnostics')
    rerender(<NativeAppDemo state={state} dispatch={dispatch} />)
    expect(within(panel('Last change')).getByText('Recorded differences')).toBeTruthy()
    const wake = within(panel('Last change')).getByText('Wake for network access · AC power').parentElement
    expect(within(wake).getByText('Original').nextElementSibling.textContent).toBe('On · 1')
    expect(within(wake).getByText('Last recorded').nextElementSibling.textContent).toBe('Off · 0')
    expect(within(panel('Current settings')).getByText('womp = 1')).toBeTruthy()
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
      click('More options')
      const check = screen.getByRole('button', { name: 'Check for updates…' })
      expect(screen.queryByText(/No newer stable release found/)).toBeNull()
      fireEvent.click(check)
      click('More options')
      expect(screen.getByRole('button', { name: 'Checking…' }).disabled).toBe(true)
      expect(screen.getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }).getAttribute('aria-checked')).toBe('true')
      act(() => vi.advanceTimersByTime(400))
      expect(screen.getByText(/No newer stable release found/)).toBeTruthy()
      expect(screen.queryByText(/this would open/)).toBeNull()
      click('View releases')
      expect(screen.getByText(/this would open.*releases/i)).toBeTruthy()
      expect(fetch).not.toHaveBeenCalled()
      expect(screen.queryByRole('button', { name: /install|download/i })).toBeNull()
    } finally { vi.unstubAllGlobals() }
  })

  it('cancels checking on close and preserves Back navigation without moving footer controls', () => {
    vi.useFakeTimers()
    render(<Demo />)
    click('More options'); click('Check for updates…')
    click('Benzo menu')
    act(() => vi.advanceTimersByTime(400))
    click('Benzo menu')
    expect(screen.queryByText(/No newer stable release found/)).toBeNull()
    click('More options')
    expect(screen.getByRole('button', { name: 'Check for updates…' }).disabled).toBe(false)
    click('First launch')
    click('Review power access')
    expect(screen.queryByRole('button', { name: 'Check for updates…' })).toBeNull()
    expect(screen.queryByRole('button', { name: 'Restore settings' })).toBeNull()
    click('Back')
    click('More options')
    expect(screen.getByRole('button', { name: 'Check for updates…' })).toBeTruthy()
    click('View diagnostics')
    expect(screen.queryByRole('button', { name: 'Check for updates…' })).toBeNull()
    click('Back')
    click('More options')
    expect(screen.getByRole('button', { name: 'Check for updates…' })).toBeTruthy()
  })

  it('discards completed update results on close, diagnostics, or setup without automatically rechecking', () => {
    vi.useFakeTimers()
    render(<Demo />)
    for (const leave of ['Benzo menu', 'View diagnostics', 'Manage power access']) {
      if (leave === 'View diagnostics') click('Back')
      click('More options'); click('Check for updates…')
      act(() => vi.advanceTimersByTime(400))
      expect(screen.getByText(/No newer stable release found/)).toBeTruthy()
      if (leave === 'Manage power access') click('More options')
      click(leave)
      click(leave === 'Benzo menu' ? 'Benzo menu' : leave === 'Manage power access' ? 'Done' : 'Back')
      expect(screen.queryByText(/No newer stable release found/)).toBeNull()
      expect(screen.queryByRole('button', { name: 'View releases' })).toBeNull()
      // Focus changes also schedule DOM work; assert the updater's observable
      // contract rather than counting unrelated browser timers.
      act(() => vi.advanceTimersByTime(60_000))
      expect(screen.queryByText(/No newer stable release found/)).toBeNull()
      click('More options')
      expect(screen.getByRole('button', { name: 'Check for updates…' }).disabled).toBe(false)
      click('More options')
    }
  })

  it.each([
    [{ status: 'available', version: '0.4.0' }, /Benzo 0\.4\.0 is available/, 'View release'],
    [{ status: 'offline' }, /Couldn't check for updates/, 'View releases'],
    [{ status: 'unavailable' }, /Update check unavailable/, 'View releases'],
    [{ status: 'unknownVersion' }, /Couldn't compare this build/, 'View releases'],
    [{ status: 'ahead' }, /No newer stable release found/, 'View releases'],
  ])('shows informational result %j without installing', (update, message, action) => {
    const { result } = renderHook(() => useBenzoDemo({ initial: initialDemoState }))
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

describe('Night Shift report and recovery', () => {
  it('only retains a requested report during the open visit, separate from process data', async () => {
    vi.useFakeTimers()
    const read = vi.fn(async () => ({ status: 'success', value: { processes: [], kernelDetails: [], sleepPreventers: [] } }))
    render(<Demo options={{ initial: undefined, assertionRead: read }} />)
    expect(screen.getByText('Lid opened')).toBeTruthy()
    fireEvent.click(screen.getByRole('button', { name: /Last change/ }))
    expect(screen.getByText('2 values match originals')).toBeTruthy()
    expect(read).not.toHaveBeenCalled()
    click('Done')
    await act(async () => click('Open diagnostics'))
    act(() => vi.advanceTimersByTime(150))
    expect(screen.getByText('EC.LidOpen')).toBeTruthy()
    const activity = screen.getByText('Activity details')
    expect(activity.closest('details').open).toBe(false)
    fireEvent.click(activity)
    expect(activity.closest('details').open).toBe(true)
    expect(screen.getByRole('heading', { name: 'System sleep' })).toBeTruthy()
    click('Refresh sleep history')
    act(() => vi.advanceTimersByTime(150))
    expect(screen.getByText('Lid opened')).toBeTruthy()
    click('Back')
    expect(screen.getByText('Lid opened')).toBeTruthy()
    expect(screen.queryByText('Activity details')).toBeNull()
    click('Benzo menu'); click('Benzo menu')
    expect(screen.queryByText('Lid opened')).toBeNull()
    expect(screen.getByText('How did your Mac sleep?')).toBeTruthy()
    expect(read).toHaveBeenCalledTimes(1)
  })

  it('lets a first-time user leave setup for Diagnostics without granting anything', async () => {
    render(<Demo />)
    click('First launch')
    click('Review power access')
    await act(async () => click('Use diagnostics only'))
    expect(screen.getByRole('heading', { name: 'Diagnostics' })).toBeTruthy()
    click('Back')
    click('Power settings')
    expect(screen.getByRole('switch', { name: 'Apply selected settings' }).disabled).toBe(true)
    expect(screen.queryByText('Benzo Is Ready')).toBeNull()
  })

  it('cancels a timer on Home, announces the outcome and restores keyboard focus', () => {
    render(<Demo />)
    click('Sleep timer'); click('Sleep in 15 minutes'); click('Back')
    expect(screen.getByText('15:00')).toBeTruthy()
    click('Cancel timer')
    expect(screen.getByText('Sleep timer canceled.').getAttribute('aria-live')).toBe('polite')
    expect(document.activeElement).toBe(screen.getByRole('button', { name: 'Power settings' }))
    click('Power settings')
    expect(screen.getByRole('button', { name: 'Sleep timer' }).disabled).toBe(false)
  })

  it.each(['Power settings', 'Home'])('leaves focus outside the demo when a timer is interrupted on %s', view => {
    render(<Demo />)
    click('Sleep timer'); click('Sleep in 15 minutes')
    if (view === 'Home') click('Back')
    const outside = screen.getByRole('button', { name: 'First launch' })
    outside.focus()
    act(() => window.dispatchEvent(new Event('pagehide')))
    expect(screen.queryByRole('button', { name: 'Cancel timer' })).toBeNull()
    expect(document.activeElement).toBe(outside)
  })

  it('limits Home sleep feedback to active settings and keeps the result in Last change', () => {
    vi.useFakeTimers()
    render(<Demo />)
    click('Sleep now')
    act(() => vi.advanceTimersByTime(400))
    click('Back')
    expect(screen.getByText('Sleep request sent.')).toBeTruthy()
    click('Power settings'); click('Restore settings'); click('Back')
    expect(screen.queryByText('Sleep request sent.')).toBeNull()
    click(/Last change/)
    expect(screen.getByText('Sleep request: Sent')).toBeTruthy()
  })

  it('reopens the unresolved record after Quit Anyway until an explicit reset', () => {
    render(<Demo />)
    click('Recovery'); click('Decide later')
    click('More options'); click('Quit Benzo'); click('Quit Anyway')
    click('Restart demo')
    expect(screen.queryByRole('alertdialog')).toBeNull()
    expect(screen.getByText('Safe sleep · 3')).toBeTruthy()
    expect(screen.getByText('Hibernate · 25')).toBeTruthy()
    expect(screen.getByText('Standard sleep · 0')).toBeTruthy()
    click('Reset demo')
    expect(screen.getByRole('button', { name: 'Open diagnostics' })).toBeTruthy()
    expect(screen.getByText('Lid opened')).toBeTruthy()
  })

  it.each(['Home', 'Last change'])('keeps a failed quit decision focused and actionable from %s', origin => {
    render(<Demo />)
    click('Recovery')
    click('Back')
    if (origin === 'Last change') fireEvent.click(screen.getByRole('button', { name: /Last change/ }))
    click('More options')
    click('Quit Benzo')
    expect(screen.getByRole('alertdialog', { name: 'Quit Benzo?' })).toBeTruthy()
    expect(document.activeElement).toBe(screen.getByRole('button', { name: 'Stay Open' }))
    expect(screen.queryByRole('button', { name: 'Keep current value' })).toBeNull()
    click('Retry')
    expect(screen.getByRole('button', { name: 'Quit Anyway' })).toBeTruthy()
    click('Stay Open')
    click('Keep current value')
    expect(screen.getByRole('status').textContent).toContain('No settings remain to restore.')
    expect(screen.getByRole('switch', { name: 'Apply selected settings' })).toBeTruthy()
  })

  it('resets open menus and pending confirmations when an example restarts', () => {
    render(<Demo />)
    click('Reset demo'); click('More options')
    expect(screen.getByText('Quit Benzo')).toBeTruthy()
    click('Reset demo')
    expect(screen.queryByText('Quit Benzo')).toBeNull()
    click('Recovery'); click('Restore original…')
    expect(screen.getByRole('alertdialog')).toBeTruthy()
    click('Recovery')
    expect(screen.queryByRole('alertdialog')).toBeNull()
  })

  it('requires a second decision before restoring a conflicting value', () => {
    const state = benzoDemoReducer(initialDemoState(), { type: 'recovery' })
    const dispatch = vi.fn()
    render(<NativeAppDemo state={state} dispatch={dispatch} />)
    expect(screen.getByText('Safe sleep · 3')).toBeTruthy()
    expect(screen.getByText('Hibernate · 25')).toBeTruthy()
    expect(screen.getByText('Standard sleep · 0')).toBeTruthy()
    click('Restore original…')
    expect(document.activeElement).toBe(screen.getByRole('button', { name: 'Cancel' }))
    click('Cancel')
    expect(dispatch).not.toHaveBeenCalled()
    click('Restore original…'); click('Restore original')
    expect(dispatch).toHaveBeenCalledExactlyOnceWith({ type: 'restoreRecordedOriginal' })
    const restore = benzoDemoReducer(state, { type: 'restoreRecordedOriginal' })
    const resolved = benzoDemoReducer(restore, { type: 'restoreSucceeded' })
    expect(resolved.currentValues.hibernatemode).toBe('3')
    expect(benzoDemoReducer(state, { type: 'keepCurrent' }).currentValues.hibernatemode).toBe('0')
    expect(benzoDemoReducer(resolved, { type: 'reset' }).currentValues.hibernatemode).toBeUndefined()
  })

  it('withholds conflict resolutions during a check and after failed reads', () => {
    const state = benzoDemoReducer(initialDemoState(), { type: 'recovery' })
    const checking = benzoDemoReducer(state, { type: 'refreshRecovery' })
    const failed = benzoDemoReducer(checking, { type: 'operationFailed', message: 'Could not verify.' })
    for (const type of ['keepCurrent', 'restoreRecordedOriginal']) {
      expect(benzoDemoReducer(checking, { type })).toBe(checking)
      expect(benzoDemoReducer(failed, { type })).toBe(failed)
    }
    render(<NativeAppDemo state={failed} dispatch={vi.fn()} />)
    expect(screen.getByRole('alert').textContent).toBe('Could not verify.')
    expect(screen.getByRole('button', { name: 'Keep current value' }).disabled).toBe(true)
    expect(screen.getByRole('button', { name: 'Restore original…' }).disabled).toBe(true)
    expect(screen.getByRole('button', { name: 'Check again' }).disabled).toBe(false)
  })
})
