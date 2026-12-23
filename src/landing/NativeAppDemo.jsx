import { useEffect, useId, useRef, useState } from 'react'
import { appPresentation as app, settingOptions, siteCopy, AppSymbol, MenuPill } from '../design'
import { canSleep, isAvailable, needsQuitDecision, projectLastChange, sleepDisabledReason, sleepPresets } from '../demo/useBenzoDemo'
import { formatCountdown, presentObservedSetting, recordedValue } from '../design/appPresentation'

import { Diagnostics, Home, LastChange } from './NativeAppReports'

const copy = siteCopy.demo

function Setup({ readiness, error, recoveryMessage, needsSleepAccessUpdate, canReplaceHelper, canRemoveHelper, removalConfirmation, setupBusy, actionRef, onBack, dispatch }) {
  const status = app.setup.states[readiness] ?? app.setup.states.connectionUnavailable
  const initial = ['notInstalled', 'requiresApproval', 'needsOwnerAuthorization'].includes(readiness)
  const [managementOpen, setManagementOpen] = useState(needsSleepAccessUpdate)
  const managementId = useId()
  const primaryDisabled = setupBusy || (status.event === 'replaceHelper' && !canReplaceHelper)
  const removalTitleId = useId()
  const removalReasonId = useId()
  const cancelRef = useRef(null)
  const removeRef = useRef(null)
  const wasConfirmingRemoval = useRef(false)
  useEffect(() => {
    if (removalConfirmation) cancelRef.current?.focus()
    else if (wasConfirmingRemoval.current) removeRef.current?.focus()
    wasConfirmingRemoval.current = removalConfirmation
  }, [removalConfirmation])
  if (removalConfirmation) return <div className="bn-setup" role="alertdialog" aria-labelledby={removalTitleId} aria-describedby={removalReasonId}>
    <h3 id={removalTitleId}>{app.setup.removeTitle}</h3><p id={removalReasonId}>{app.setup.removalConfirmation}</p>
    <button disabled={!canRemoveHelper} onClick={() => dispatch({ type: 'removeHelper' })}>{app.setup.remove}</button>
    <button ref={cancelRef} onClick={() => dispatch({ type: 'cancelRemoveHelper' })}>{app.setup.cancel}</button>
  </div>
  return <div className="bn-setup">
    <svg className="bn-lock" aria-hidden="true" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7">
      <rect x="5" y="10" width="14" height="12" rx="2" /><path d="M8 10V6a4 4 0 0 1 8 0v4" />
    </svg>
    {initial ? <>
      <h3>One approval for this account</h3>
      <p>Administrator approval installs a limited command to apply and restore settings and request sleep.</p>
      <p>Other programs in this account can also run those commands. Changes affect everyone on this Mac.</p>
      <p>You can remove access after restoring your settings.</p>
    </> : <><h3>{status.title}</h3><p>{status.message}</p></>}
    {recoveryMessage && <p>{recoveryMessage}</p>}
    {needsSleepAccessUpdate && <p>{app.sleep.requiresUpdate}</p>}
    {error && <p className="bn-error" role="alert">{error}</p>}
    {readiness === 'ready' && <button className="bn-management-toggle" aria-expanded={managementOpen} aria-controls={managementId} onClick={() => setManagementOpen(open => !open)}>{app.setup.manage}</button>}
    <div className="bn-setup-actions" id={managementId} hidden={readiness === 'ready' && !managementOpen}>
    {status.event === 'replaceHelper' && !canReplaceHelper && !setupBusy && <p>{app.setup.replacementBlocked}</p>}
    {status.action && <button ref={!primaryDisabled && readiness !== 'ready' ? actionRef : undefined} disabled={primaryDisabled} onClick={() => dispatch({ type: status.event })}>{status.action}</button>}
    {['ready', 'incompatible'].includes(readiness) && <>
      {!canRemoveHelper && !setupBusy && <p>{app.setup.removalBlocked}</p>}
      <button ref={removeRef} disabled={!canRemoveHelper} onClick={() => dispatch({ type: 'requestRemoveHelper' })}>{app.setup.remove}…</button>
    </>}
    </div>
    {setupBusy && <p>Checking power access…</p>}
    <button className="bn-link" ref={(!status.action || primaryDisabled) && readiness !== 'ready' && !setupBusy ? actionRef : undefined} disabled={setupBusy} onClick={() => dispatch({ type: 'refreshHelper' })}>{app.setup.refresh}</button>
    {readiness === 'ready' && <button className="bn-primary" ref={actionRef} onClick={onBack}>{app.setup.done}</button>}
    {initial && <button className="bn-link" disabled={setupBusy} onClick={() => dispatch({ type: 'diagnostics' })}>Use diagnostics only</button>}
  </div>
}

function SleepControls({ state, dispatch, homeFocus }) {
  const eligible = canSleep(state)
  const reason = sleepDisabledReason(state)
  const remaining = state.sleepTimer?.remainingSeconds
  const scheduled = remaining != null
  const countdown = scheduled ? formatCountdown(remaining) : ''
  const [pickerOpen, setPickerOpen] = useState(false)
  const pickerId = useId()
  const sleepRef = useRef(null)
  const timerRef = useRef(null)
  const cancelRef = useRef(null)
  const presetRef = useRef(null)
  const wasScheduled = useRef(scheduled)
  const canceledHere = useRef(false)
  useEffect(() => {
    if (!eligible || scheduled) setPickerOpen(false)
    if (scheduled && !wasScheduled.current) cancelRef.current?.focus()
    if (!scheduled && canceledHere.current && eligible) (homeFocus ?? sleepRef).current?.focus()
    canceledHere.current = false
    wasScheduled.current = scheduled
  }, [eligible, scheduled, homeFocus])
  useEffect(() => { if (pickerOpen) presetRef.current?.focus() }, [pickerOpen])
  if (homeFocus && !scheduled) return <div className="bn-home-message" aria-live="polite">{state.phase === 'activeVerified' && state.sleepMessage}</div>
  return <div className="bn-sleep-wrap" onKeyDown={event => {
    if (event.key === 'Escape' && pickerOpen) {
      event.stopPropagation()
      setPickerOpen(false)
      timerRef.current?.focus()
    }
  }}>
    {scheduled ? <div className="bn-timer">
      <AppSymbol name="clock" size={24} />
      <strong>Sleep in <span className="bn-countdown">{countdown}</span></strong>
      <button ref={cancelRef} className="bn-secondary" aria-label={app.sleep.cancel} aria-description={`${countdown} remaining`} onClick={() => {
        canceledHere.current = true
        dispatch({ type: 'cancelScheduledSleep' })
      }}>
        Cancel timer
      </button>
    </div> : <div className={`bn-sleep-capsule${eligible ? ' bn-sleep-enabled' : ''}`}>
        <button ref={sleepRef} className="bn-sleep-now" disabled={!eligible} title={reason ?? app.sleep.help} onClick={() => dispatch({ type: 'sleep' })}><AppSymbol name="moon" size={11} />{state.sleepRequestInFlight ? app.sleep.requesting : app.sleep.action}</button>
        <span className="bn-sleep-divider" aria-hidden="true" />
        <button ref={timerRef} className="bn-sleep-timer" disabled={!eligible} aria-label={app.sleep.timer} aria-expanded={pickerOpen} aria-controls={pickerId} title={reason ?? app.sleep.timerHelp} onClick={() => setPickerOpen(open => !open)}><AppSymbol name="clock" size={16} /><AppSymbol name="chevron" size={11} /></button>
    </div>}
    {pickerOpen && eligible && !scheduled && <div id={pickerId} className="bn-sleep-presets" role="group" aria-label="Sleep timer duration">
      {sleepPresets.map((minutes, index) => <button key={minutes} ref={index === 0 ? presetRef : undefined} aria-label={`Sleep in ${minutes} minutes`} onClick={() => { setPickerOpen(false); dispatch({ type: 'scheduleSleep', minutes }) }}>{minutes} min</button>)}
    </div>}
    <div className="bn-control-reason" aria-live="polite" aria-atomic="true">{state.sleepMessage}</div>
    {!eligible && !state.sleepRequestInFlight && <p className="bn-control-reason">{state.helperReadiness === 'ready' && !state.sleepCapability ? app.sleep.requiresUpdate : reason}</p>}
  </div>
}

function UpdateCheck({ update = { status: 'idle' }, dispatch }) {
  const checking = update.status === 'checking'
  const available = update.status === 'available'
  const message = ['current', 'available'].includes(update.status)
    ? app.updates[update.status](update.version) : app.updates[update.status]
  if (update.status === 'idle') return null
  return <div className="bn-update-result" aria-live="polite" aria-atomic="true">
      <button className="bn-circle" aria-label="Dismiss update check" onClick={() => dispatch({ type: 'dismissUpdate' })}><AppSymbol name="x" size={15} /></button>
      {checking && <p>{app.updates.checking}</p>}
      {!checking && message && <>
        <p>{message}</p>
        {available && <><p>{app.updates.compatibility}</p><p>{app.updates.recovery}</p></>}
        <button onClick={() => dispatch({ type: 'viewRelease' })}>{available ? app.updates.release : app.updates.releases}</button>
      </>}
    </div>
}

function Options({ state, dispatch, buttonRef }) {
  const [open, setOpen] = useState(false)
  const id = useId()
  const close = () => {
    setOpen(false)
    buttonRef.current?.focus()
  }
  return <div className="bn-more" onKeyDown={e => {
    if (open && e.key === 'Escape') {
      e.stopPropagation()
      close()
    }
  }}>
    <button className="bn-circle" ref={buttonRef} aria-label={app.home.more} aria-expanded={open} aria-controls={id} onClick={() => open ? close() : setOpen(true)}>
      <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><circle cx="5" cy="12" r="2" /><circle cx="12" cy="12" r="2" /><circle cx="19" cy="12" r="2" /></svg>
    </button>
    {open && <div className="bn-options" id={id}>
      <button disabled={state.sleepRequestInFlight} onClick={() => dispatch({ type: 'setup' })}>{app.setup.entry}</button>
      <button role="switch" aria-checked={state.login} onClick={() => dispatch({ type: 'login' })}>
        {app.footer.login}<span className={`bn-toggle${state.login ? ' bn-on' : ''}`} aria-hidden="true"><span /></span>
      </button>
      <div className="bn-update-row">
        <span>Benzo {app.version}</span><button disabled={state.update?.status === 'checking'} onClick={() => { close(); dispatch({ type: 'checkUpdates' }) }}>
          {state.update?.status === 'checking' ? app.updates.checking : app.updates.check}
        </button>
      </div>
      <button onClick={() => dispatch({ type: 'quit' })}>{app.footer.quit}</button>
    </div>}
  </div>
}

function Recovery({ state, dispatch, helperReady }) {
  const { conflict, conflictDeferred, operation, originals } = state
  const [confirm, setConfirm] = useState(false)
  const restoreRef = useRef(null)
  const cancelRef = useRef(null)
  const labels = app.recovery.evidence
  const canResolve = conflict?.currentValue != null && operation !== 'uncertain'
  const original = conflict && originals[conflict.key]
  const setting = conflict && presentObservedSetting({ key: conflict.key })
  const observed = raw => recordedValue(conflict.key, raw)
  useEffect(() => { if (confirm) cancelRef.current?.focus() }, [confirm])
  if (confirm && conflict) {
    const cancel = () => {
      setConfirm(false)
      requestAnimationFrame(() => restoreRef.current?.focus())
    }
    return <div className="bn-recovery" role="alertdialog" aria-label="Restore original?" onKeyDown={e => {
      if (e.key === 'Escape') { e.stopPropagation(); cancel() }
    }}>
      <h3>Restore original?</h3>
      <p>Replace the current {setting.name} value on AC power with the recorded original ({observed(original)})?</p>
      <button className="bn-primary" disabled={!helperReady || !canResolve || original == null} onClick={() => dispatch({ type: 'restoreRecordedOriginal' })}>Restore original</button>
      <button ref={cancelRef} className="bn-secondary" onClick={cancel}>Cancel</button>
    </div>
  }
  return <div className="bn-recovery">
    {state.capturedAt && <p className="bn-control-reason">{labels.captured} {state.capturedAt}</p>}
    {conflict && (conflictDeferred ? <>
      <p>Decision deferred. Benzo keeps the recovery record.</p>
      <button className="bn-secondary" onClick={() => dispatch({ type: 'reviewConflict' })}>Review change</button>
    </> : <div role="group" aria-label="Recovery conflict details">
      <h3>{conflict.currentValue == null ? 'A value is unavailable' : 'A setting changed'}</h3>
      <p>{setting.name} · {labels.simulatedProfile}</p>
      <dl className="bn-evidence">
        <div><dt>Original</dt><dd>{observed(original)}</dd></div>
        <div><dt>Last verified by Benzo</dt><dd>{conflict.lastVerified == null ? labels.none : observed(conflict.lastVerified)}</dd></div>
        <div><dt>Now</dt><dd>{conflict.currentValue == null ? 'Unavailable' : observed(conflict.currentValue)}</dd></div>
      </dl>
      <p className="bn-control-reason">{labels.race}</p>
      <button className="bn-link" onClick={() => dispatch({ type: 'refreshRecovery' })}>Check again</button>
      <button className="bn-secondary" disabled={!canResolve} onClick={() => dispatch({ type: 'keepCurrent' })}>Keep current value</button>
      <button ref={restoreRef} className="bn-secondary" disabled={!helperReady || !canResolve || original == null} onClick={() => setConfirm(true)}>Restore original…</button>
      <button className="bn-link" onClick={() => dispatch({ type: 'deferConflict' })}>Decide later</button>
    </div>)}
    {(!conflict || conflictDeferred) && <button className="bn-link" onClick={() => dispatch({ type: 'refreshRecovery' })}>Check again</button>}
  </div>
}

function QuitPrompt({ state, dispatch, helperReady }) {
  const messageId = useId()
  return <div className="bn-recovery" role="alertdialog" aria-label="Quit Benzo?" aria-describedby={messageId}>
    <h3>Quit Benzo?</h3>
    <p id={messageId}>{state.error || app.recovery.quitPrompt}</p>
    {state.conflict && <p>Stay open to review the conflicting setting.</p>}
    <button className="bn-secondary" disabled={!helperReady} onClick={() => dispatch({ type: 'retry' })}>Retry</button>
    <button className="bn-primary" autoFocus onClick={() => dispatch({ type: 'stayOpen' })}>Stay Open</button>
    <button className="bn-link" onClick={() => dispatch({ type: 'quitAnyway' })}>Quit Anyway</button>
  </div>
}

function Settings({ state, dispatch }) {
  const descriptionId = useId()
  const { phase, settings } = state
  const locked = phase !== 'off' || state.legacyUnknown || state.sleepRequestInFlight
  if (phase === 'activeVerified') {
    const changes = Object.entries(state.ownedValues)
    return <div className="bn-changes">
      <h3>Changes on AC power</h3>
      {changes.map(([key, target]) => {
        const original = presentObservedSetting({ key, actualValue: state.originals[key] })
        return <div key={key}><span>{original.name}</span><strong>{original.value} → {presentObservedSetting({ key, actualValue: target }).value}</strong></div>
      })}
      {!changes.length && <p className="bn-control-reason">{app.diagnostics.lastChange.empty}</p>}
      {settingOptions.some(option => settings[option.key] && option.commands.some(([key]) => !Object.hasOwn(state.ownedValues, key))) &&
        <details><summary>Selected settings</summary>{settingOptions.filter(option => settings[option.key]).map(option => <p key={option.key}>{option.label}</p>)}</details>}
    </div>
  }
  return <div className="bn-settings">
    {locked && <p className="bn-control-reason" id={descriptionId}>{app.selectionBlocked}</p>}
    {settingOptions.map(option => {
      const { key, label, desc, unavailableReason } = option
      const available = isAvailable(option, state.currentValues)
      return <button className="bn-setting" role="checkbox" key={key} aria-label={label} aria-checked={settings[key]} disabled={locked || !available}
        aria-describedby={`${descriptionId}-${key}${locked ? ' ' + descriptionId : ''}`}
        onClick={() => dispatch({ type: 'setting', key })}>
        <span><strong>{label}</strong><small id={`${descriptionId}-${key}`}>{available ? desc : unavailableReason}</small></span>
        <span aria-hidden="true" className={`bn-checkbox${settings[key] ? ' bn-checked' : ''}`}>{settings[key] && <AppSymbol name="check" />}</span>
      </button>
    })}
  </div>
}

function Power({ state, dispatch, setupRef, helperReady, recovery, statusTitle, statusMessage }) {
  const { phase, settings, sleepRequestInFlight } = state
  const active = phase === 'activeVerified'
  const helper = app.setup.states[state.helperReadiness] ?? app.setup.states.connectionUnavailable
  const hasChoice = settingOptions.some(option => isAvailable(option, state.currentValues) && settings[option.key])
  const canToggle = helperReady && !state.legacyUnknown && (active || (phase === 'off' && hasChoice))
  const canRestore = helperReady && state.hasSession && (active || phase === 'recoveryRequired') && state.operation !== 'uncertain' && !state.conflict && !state.legacyUnknown
  return <div className="bn-power">
    {!recovery && <div className="bn-master">
      <div><strong>{statusTitle}</strong>
        <p>{active ? 'Verified on AC power' : phase === 'off' ? hasChoice ? 'Choose settings to apply' : 'Select a supported change below' : statusMessage}</p>
      </div>
      <button className={`bn-toggle${active ? ' bn-on' : ''}`} role="switch" aria-label={active ? app.master.restore : app.master.apply}
        aria-checked={active} disabled={!canToggle} onClick={() => dispatch({ type: 'active' })}><span /></button>
    </div>}
    {state.error && (!state.conflict || state.conflict.stale || state.quitPending || state.operation === 'uncertain') && <p className="bn-error" role="alert">{state.error}</p>}
    {state.legacyUnknown && state.error !== app.recovery.legacyHelp && <p className="bn-control-reason">{app.recovery.legacyHelp}</p>}
    {recovery && <Recovery state={state} dispatch={dispatch} helperReady={helperReady} />}
    {state.helperReadiness !== 'ready' && <div className="bn-helper-status">
      <p className="bn-control-reason">{state.hasSession ? app.setup.recoveryBlocked : helper.message}</p>
      <button ref={setupRef} className="bn-secondary" disabled={sleepRequestInFlight} onClick={() => dispatch({ type: 'setup' })}>{app.home.access}</button>
    </div>}
    {active && <div className="bn-power-controls">
      <Settings state={state} dispatch={dispatch} />
      <SleepControls state={state} dispatch={dispatch} />
    </div>}
    {phase === 'off' && <>
      <Settings state={state} dispatch={dispatch} />
      <p className="bn-control-reason">Benzo saves the originals before applying changes. Changes affect everyone on this Mac.</p>
      <button className="bn-primary" disabled={!canToggle} onClick={() => dispatch({ type: 'active' })}>{app.master.apply}</button>
    </>}
    {(canRestore || active) && <button className="bn-link" title={app.footer.restoreHelp} disabled={!canRestore} onClick={() => dispatch({ type: 'restore' })}>{app.footer.restore}</button>}
    {helperReady && !state.sleepCapability && phase === 'off' && <p className="bn-control-reason">{app.sleep.requiresUpdate}</p>}
    {helperReady && (!state.sleepCapability || recovery) && <button className="bn-link" ref={setupRef} onClick={() => dispatch({ type: 'setup' })}>{app.setup.entry}</button>}
    {!active && state.sleepMessage && <p className="bn-control-reason">{state.sleepMessage}</p>}
  </div>
}


function MenuBar({ state, dispatch, menuRef, statusTitle, statusMessage, returnFocus }) {
  return <div className="bn-menubar">
    <span><AppSymbol name="apple" size={16} />{app.menu.finder}</span>
    {state.running ? <button ref={menuRef} className="bn-menu-button" aria-label={app.menu.name} aria-expanded={state.open}
      aria-description={`Benzo: ${statusTitle}. ${statusMessage} ${app.menu.hint}`} title={`${statusTitle}. ${statusMessage} ${app.menu.hint}`}
      onClick={e => {
        if (!state.open && e.altKey) returnFocus.current = menuRef
        dispatch({ type: 'pill', alt: e.altKey })
      }}>
      <MenuPill active={state.phase === 'activeVerified'} status={state.phase} />
    </button> : <span />}
    <span className="bn-signals" aria-hidden="true">
      <svg width="22" height="16" viewBox="0 0 24 18" fill="none" stroke="currentColor" strokeWidth="1.5">
        <rect x="1" y="4" width="19" height="10" rx="2.5" /><path d="M22 7v4" /><rect x="3.75" y="6.5" width="12" height="5" rx=".5" fill="currentColor" stroke="none" />
      </svg>
      <svg width="16" height="16" viewBox="0 0 24 24" stroke="currentColor" fill="none" strokeWidth="2.5">
        <path d="M2 9Q12 1 22 9M5 13Q12 7 19 13M8 17Q12 13 16 17" /><circle cx="12" cy="20" r="1.5" fill="currentColor" stroke="none" />
      </svg>
      <svg width="16" height="16" viewBox="0 0 24 24" stroke="currentColor" fill="none" strokeWidth="1.5">
        <rect x="3" y="4" width="18" height="6" rx="3" /><rect x="3" y="14" width="18" height="6" rx="3" />
        <path d="M6 7h2m8 10h2" strokeWidth="3" strokeLinecap="round" />
      </svg>
      {app.menu.time}
    </span>
  </div>
}

export default function NativeAppDemo({ state, dispatch }) {
  const { running, open, phase } = state
  const view = needsQuitDecision(state) ? 'quit' : state.view
  const visible = running && open
  const recovery = phase === 'recoveryRequired'
  const statusTitle = app.recovery.titles[phase] ?? app.recovery.titles.recoveryRequired
  const statusMessage = recovery && state.error ? state.error : app.recovery.messages[phase] ?? app.recovery.messages.recoveryRequired
  const helperReady = state.helperReadiness === 'ready' && !state.isPerformingHelperSetup && !state.sleepRequestInFlight
  const canManage = phase === 'off' && !state.hasSession && state.operation !== 'uncertain' && !state.isPerformingHelperSetup && !state.sleepRequestInFlight
  const menuRef = useRef(null)
  const setupRef = useRef(null)
  const setupActionRef = useRef(null)
  const diagRef = useRef(null)
  const powerRef = useRef(null)
  const changeRef = useRef(null)
  const moreRef = useRef(null)
  const backRef = useRef(null)
  const returnFocus = useRef(null)
  const previous = useRef(view)
  const title = { setup: 'Power access', diagnostics: app.diagnostics.title, change: app.diagnostics.lastChange.title, main: recovery ? app.recovery.titles.recoveryRequired : app.home.settings }[view]
  const hasOptions = view === 'home' || view === 'main' || view === 'change'
  useEffect(() => {
    if (visible && view === 'setup' && !state.helperRemovalConfirmation) setupActionRef.current?.focus()
  }, [visible, view, state.helperReadiness])

  useEffect(() => {
    const from = previous.current
    previous.current = view
    if (!visible) { returnFocus.current = null; return }
    if (from === view) return
    if (view === 'home' || (hasOptions && from === 'setup')) {
      const target = returnFocus.current?.current ?? ({ diagnostics: diagRef, main: powerRef, setup: setupRef, change: changeRef }[from]?.current)
      returnFocus.current = null
      if (target) target.focus()
      else moreRef.current?.focus()
    } else if (view !== 'setup') backRef.current?.focus()
  }, [visible, view, hasOptions])

  return <div className="bz-native-demo" role="group" aria-label={copy.name}>
    <div className="bn-stage">
      <MenuBar {...{ state, dispatch, menuRef, statusTitle, statusMessage, returnFocus }} />
      {visible && <div className="bn-popover" role="group" aria-label={view === 'setup' ? app.setup.name : view === 'diagnostics' ? app.diagnostics.name : app.mainName}
        onKeyDown={event => {
          if (event.key !== 'Escape') return
          event.stopPropagation()
          if (view === 'quit') dispatch({ type: 'stayOpen' })
          else if (state.helperRemovalConfirmation) dispatch({ type: 'cancelRemoveHelper' })
          else { dispatch({ type: 'pill' }); menuRef.current?.focus() }
        }}>
        <div key={`${state.example ?? 0}-${view}`} className={view === 'diagnostics' ? 'bn-diagnostic-content' : 'bn-popover-scroll'} role={view === 'diagnostics' ? undefined : 'region'} aria-label={view === 'diagnostics' ? undefined : 'Benzo controls'} tabIndex={view === 'diagnostics' ? undefined : 0}>
          {view === 'quit' && <QuitPrompt {...{ state, dispatch, helperReady }} />}
          {view !== 'quit' && !state.helperRemovalConfirmation && <div className={`bn-title${title ? '' : ' bn-title-home'}`}>
            {title ? <>
              <button ref={backRef} className="bn-circle" onClick={() => dispatch({ type: 'back' })} aria-label={app.diagnostics.back}><AppSymbol name="back" size={17} /></button>
              <h3>{title}</h3>
            </> : <span className="bn-brand"><span aria-hidden="true" className="bn-pill" />benzo.</span>}
            {hasOptions ? <Options state={state} dispatch={dispatch} buttonRef={moreRef} /> : <span />}
          </div>}
          {hasOptions && <UpdateCheck update={state.update} dispatch={dispatch} />}
          {view === 'home' && <Home timer={<SleepControls state={state} dispatch={dispatch} homeFocus={powerRef} />} state={state} dispatch={dispatch} diagnosticsRef={diagRef} {...{ setupRef, powerRef, changeRef }} />}
          {view === 'change' && <div className="bn-detail">
            <LastChange recap={projectLastChange(state)} />
            <button className="bn-primary" onClick={() => dispatch({ type: 'back' })}>{app.setup.done}</button>
          </div>}
          {view === 'diagnostics' && <Diagnostics state={state} dispatch={dispatch} />}
          {view === 'setup' && <Setup readiness={state.helperReadiness} error={state.helperSetupError}
            recoveryMessage={state.hasSession ? (!helperReady ? app.setup.recoveryBlocked : recovery ? statusMessage : null) : null}
            needsSleepAccessUpdate={state.helperReadiness === 'ready' && state.sleepCapability === false}
            canReplaceHelper={canManage && ['ready', 'incompatible', 'connectionUnavailable'].includes(state.helperReadiness)}
            canRemoveHelper={canManage && ['ready', 'incompatible'].includes(state.helperReadiness)} removalConfirmation={state.helperRemovalConfirmation}
            setupBusy={state.isPerformingHelperSetup || state.sleepRequestInFlight} actionRef={setupActionRef} onBack={() => dispatch({ type: 'back' })} dispatch={dispatch} />}
          {view === 'main' && <Power {...{ state, dispatch, setupRef, helperReady, recovery, statusTitle, statusMessage }} />}
        </div>
      </div>}
      {!running && <div className="bn-closed">{copy.closed}<button onClick={() => dispatch({ type: 'restart' })}>{copy.restart} <span aria-hidden="true">↗</span></button></div>}
    </div>
    <div className="bn-demo-caption">
      <div className="bn-demo-toolbar" role="group" aria-label={copy.navigation}>
        <span>{copy.title}</span>
        <button onClick={() => dispatch({ type: 'reset' })}>{copy.reset}</button>
      </div>
      <details><summary>{copy.disclosure}</summary>{copy.disclosureBody}</details>
      <p className="bn-demo-notice" role="status" aria-live="polite">{state.notice}</p>
    </div>
  </div>
}
