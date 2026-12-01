import { useEffect, useId, useRef, useState } from 'react'
import { appPresentation as app, settingOptions, siteCopy, AppSymbol, MenuPill } from '../design'
import { canSleep, projectLastChange, sleepDisabledReason, sleepPresets } from '../demo/useBenzoDemo'
import { presentObservedSetting, usbPowerDetail } from '../design/appPresentation'

import SleepAssertionsPanel from './SleepAssertionsPanel'

const copy = siteCopy.demo

function ReadStatus({ result, failure }) {
  return <div className="bn-session bn-faint">{result.status === 'failure' ? failure : app.diagnostics.loading}</div>
}

function sleepFailureMessage(error) {
  return app.diagnostics.lastSleep.errors[error] ?? app.diagnostics.sleepFailure
}

function SleepLogEntry({ session }) {
  const labels = app.diagnostics.lastSleep
  return <div className="bn-session">
    <div>{labels.sleepReported}: {session.sleep}</div>
    <div>
      {session.wake ? <>
        <span>{labels.wakeReported}: {session.wake}</span>
        {session.dur && <span>{session.dur}</span>}
        <span>{session.wakeReason ? `${labels.reason}: ${session.wakeReason}` : labels.reasonMissing}</span>
      </> : <span>{labels.wakeUnpaired}</span>}
      {session.bat && <span className={`bn-mono${session.delta === '0%' ? ' bn-green' : ''}`}>{session.bat}{session.delta && ` (${session.delta})`}</span>}
    </div>
  </div>
}

function LastSleep({ sleepData, onRefresh }) {
  const labels = app.diagnostics.lastSleep
  const { status, value, error } = sleepData
  const session = status === 'success' ? value.sessions[0] : null
  const wake = status === 'success' ? value.lastWake : null
  return <div className="bn-panel">
    <div className="bn-recap-heading">
      <h3>{labels.title}</h3>
      <button aria-label={labels.refreshLabel} onClick={onRefresh} disabled={status === 'loading'}>{labels.refresh}</button>
    </div>
    {status === 'success' ? <>
      {session ? <SleepLogEntry session={session} /> : <p className="bn-diagnostic-note">{app.diagnostics.sleepEmpty}</p>}
      {!wake && <p className="bn-diagnostic-note">{labels.wakeMissing}</p>}
      {wake && (wake.pairedSessionId == null || wake.pairedSessionId !== session?.id) && <div className="bn-session">
        <div>{labels.lastWake}</div>
        <div>
          <span>{labels.wakeType[wake.type]} · {wake.time}</span>
          <span>{wake.reason ? `${labels.reason}: ${wake.reason}` : labels.reasonMissing}</span>
          <span>{wake.pairedSessionId == null ? labels.sleepUnpaired : labels.earlierPair}</span>
        </div>
      </div>}
    </> : <ReadStatus result={sleepData} failure={sleepFailureMessage(error)} />}
  </div>
}

function LastChange({ recap }) {
  const labels = app.diagnostics.lastChange
  return <div className="bn-panel">
    <h3>{labels.title}</h3>
    <div className="bn-session">
      {recap.closedAt && <div>{labels.closed}: {recap.closedAt}</div>}
      <div>{recap.status}{recap.verifiedAt && `: ${recap.verifiedAt}`}</div>
    </div>
    {recap.rows.map(({ key, original, recorded }) => <div className="bn-session" key={key}>
      <div>AC Power · {presentObservedSetting({ key }).name}</div>
      <div>{labels.original}: {original} · {labels.recorded}: {recorded}</div>
    </div>)}
    {recap.request && <p className="bn-diagnostic-note">{labels.request}: {labels.requestOutcome[recap.request]}</p>}
  </div>
}

function Diagnostics({ onBack, backRef, state, dispatch }) {
  const { sleepData, usbDevices, observedSettings, sleepAssertions } = state
  return <>
    <div className="bn-diagnostic-header"><button ref={backRef} onClick={onBack}><AppSymbol name="back" size={10} />{app.diagnostics.back}</button><h3>{app.diagnostics.title}</h3><span aria-hidden="true" /></div>
    <div className="bn-diagnostic-scroll" role="region" aria-label={copy.resultsLabel} tabIndex={0}>
      <SleepAssertionsPanel observation={sleepAssertions} />
      <LastSleep sleepData={sleepData} onRefresh={() => dispatch({ type: 'refreshSleepHistory' })} />
      <LastChange recap={projectLastChange(state)} />
      <div className="bn-panel"><h3>{app.diagnostics.sessions}</h3>
        {sleepData.status !== 'success'
          ? <ReadStatus result={sleepData} failure={sleepFailureMessage(sleepData.error)} />
          : sleepData.value.sessions.length === 0 ? <div className="bn-session bn-faint">{app.diagnostics.sleepEmpty}</div>
            : sleepData.value.sessions.map(session => <SleepLogEntry key={session.id} session={session} />)}
      </div>
      <div className="bn-panel"><h3>{app.diagnostics.usb}</h3>
        {usbDevices.status !== 'success' ? <ReadStatus result={usbDevices} failure={app.diagnostics.usbErrors[usbDevices.error] ?? app.diagnostics.usbFailure} /> : usbDevices.value.length === 0 ? <div className="bn-session bn-faint">{app.diagnostics.usbEmpty}</div> : <>
          {usbDevices.value.map((d, index) => <div className="bn-usb" key={`${index}-${d.name}`}><span>{d.name}</span>{usbPowerDetail(d.power) && <span className="bn-usb-power">{usbPowerDetail(d.power)}</span>}</div>)}
          {usbDevices.value.some(d => usbPowerDetail(d.power)) && <div className="bn-diagnostic-note">{app.diagnostics.usbPowerNote}</div>}
        </>}
      </div>
      <div className="bn-panel"><h3>{app.diagnostics.settings}</h3>
        {observedSettings.status !== 'success' ? <ReadStatus result={observedSettings} failure={app.diagnostics.settingsFailure} /> : <>{observedSettings.value.map(s => {
          const setting = presentObservedSetting(s)
          return <div className="bn-observed-setting" key={s.key}><div><span>{setting.name}</span><span className="bn-value">{setting.value}</span></div><div className="bn-mono bn-setting-detail">{setting.rawDetail}</div></div>
        })}<div className="bn-diagnostic-note">{app.diagnostics.summary}</div></>}
      </div>
    </div>
  </>
}

function Setup({ readiness, error, recoveryMessage, needsSleepAccessUpdate, canReplaceHelper, canRemoveHelper, removalConfirmation, setupBusy, actionRef, onBack, dispatch }) {
  const status = app.setup.states[readiness] ?? app.setup.states.connectionUnavailable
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
    <span className="bn-setup-pill" aria-hidden="true">💊</span><h3>{status.title}</h3><p>{status.message}</p>
    {recoveryMessage && <p>{recoveryMessage}</p>}
    {needsSleepAccessUpdate && <p>{app.sleep.requiresUpdate}</p>}
    {error && <p className="bn-error" role="alert">{error}</p>}
    {readiness === 'ready' && <button className="bn-management-toggle" aria-expanded={managementOpen} aria-controls={managementId} onClick={() => setManagementOpen(open => !open)}>{app.setup.manage}</button>}
    <div className="bn-setup-actions" id={managementId} hidden={readiness === 'ready' && !managementOpen}>
    {status.event === 'replaceHelper' && !canReplaceHelper && !setupBusy && <p>{app.setup.replacementBlocked}</p>}
    {status.action && <button ref={!primaryDisabled && readiness !== 'ready' ? actionRef : undefined} disabled={primaryDisabled} onClick={() => dispatch({ type: status.event })}>{status.action}</button>}
    {['ready', 'incompatible'].includes(readiness) && <>
      {!canRemoveHelper && !setupBusy && <p>{app.setup.removalBlocked}</p>}
      <button ref={removeRef} disabled={!canRemoveHelper} onClick={() => dispatch({ type: 'requestRemoveHelper' })}>{app.setup.remove}</button>
    </>}
    </div>
    <button ref={(!status.action || primaryDisabled) && readiness !== 'ready' && !setupBusy ? actionRef : undefined} disabled={setupBusy} onClick={() => dispatch({ type: 'refreshHelper' })}>{app.setup.refresh}</button>
    <button ref={readiness === 'ready' || setupBusy ? actionRef : undefined} onClick={onBack}>{readiness === 'ready' ? app.setup.done : app.setup.back}</button>
  </div>
}

function SleepControls({ state, dispatch }) {
  const eligible = canSleep(state)
  const reason = sleepDisabledReason(state)
  const remaining = state.sleepTimer?.remainingSeconds
  const scheduled = remaining != null
  const countdown = scheduled ? `${Math.floor(remaining / 60)}:${String(remaining % 60).padStart(2, '0')}` : ''
  const [pickerOpen, setPickerOpen] = useState(false)
  const pickerId = useId()
  const sleepRef = useRef(null)
  const timerRef = useRef(null)
  const cancelRef = useRef(null)
  const presetRef = useRef(null)
  const wasScheduled = useRef(scheduled)
  useEffect(() => {
    if (!eligible || scheduled) setPickerOpen(false)
    if (scheduled && !wasScheduled.current) cancelRef.current?.focus()
    if (!scheduled && wasScheduled.current && eligible) sleepRef.current?.focus()
    wasScheduled.current = scheduled
  }, [eligible, scheduled])
  useEffect(() => { if (pickerOpen) presetRef.current?.focus() }, [pickerOpen])
  return <div className="bn-sleep-wrap" onKeyDown={event => {
    if (event.key === 'Escape' && pickerOpen) {
      event.stopPropagation()
      setPickerOpen(false)
      timerRef.current?.focus()
    }
  }}>
    <div className={`bn-sleep-capsule${eligible || scheduled ? ' bn-sleep-enabled' : ''}`}>
      {scheduled ? <button ref={cancelRef} className="bn-sleep-now" aria-label={app.sleep.cancel} aria-description={`${countdown} remaining`} title="Cancel the countdown" onClick={() => dispatch({ type: 'cancelScheduledSleep' })}>
        <AppSymbol name="clock" size={12} /><span>Sleep in <span className="bn-countdown">{countdown}</span></span><span aria-hidden="true">×</span>
      </button> : <>
        <button ref={sleepRef} className="bn-sleep-now" disabled={!eligible} title={reason ?? app.sleep.help} onClick={() => dispatch({ type: 'sleep' })}><AppSymbol name="moon" size={11} />{state.sleepRequestInFlight ? app.sleep.requesting : app.sleep.action}</button>
        <span className="bn-sleep-divider" aria-hidden="true" />
        <button ref={timerRef} className="bn-sleep-timer" disabled={!eligible} aria-label={app.sleep.timer} aria-expanded={pickerOpen} aria-controls={pickerId} title={reason ?? app.sleep.timerHelp} onClick={() => setPickerOpen(open => !open)}><AppSymbol name="clock" size={13} /></button>
      </>}
    </div>
    {pickerOpen && eligible && !scheduled && <div id={pickerId} className="bn-sleep-presets" role="group" aria-label="Sleep timer duration">
      {sleepPresets.map((minutes, index) => <button key={minutes} ref={index === 0 ? presetRef : undefined} aria-label={`Sleep in ${minutes} minutes`} onClick={() => { setPickerOpen(false); dispatch({ type: 'scheduleSleep', minutes }) }}>{minutes}m</button>)}
    </div>}
    <div className="bn-control-reason" aria-live="polite" aria-atomic="true">{state.sleepMessage}</div>
    {state.helperReadiness === 'ready' && state.sleepCapability === false && <p className="bn-control-reason">{app.sleep.requiresUpdate}</p>}
  </div>
}

function UpdateCheck({ update = { status: 'idle' }, dispatch }) {
  const checking = update.status === 'checking'
  const available = update.status === 'available'
  const message = ['current', 'available'].includes(update.status)
    ? app.updates[update.status](update.version) : app.updates[update.status]
  return <>
    <div className="bn-update-row"><span>{app.version}</span><button disabled={checking} onClick={() => dispatch({ type: 'checkUpdates' })}>{checking ? app.updates.checking : app.updates.check}</button></div>
    <div className="bn-update-result" aria-live="polite" aria-atomic="true">
      {checking && <p>{app.updates.checking}</p>}
      {!checking && message && <>
        <p>{message}</p>
        {available && <><p>{app.updates.compatibility}</p><p>{app.updates.recovery}</p></>}
        <button onClick={() => dispatch({ type: 'viewRelease' })}>{available ? app.updates.release : app.updates.releases}</button>
      </>}
    </div>
  </>
}

export default function NativeAppDemo({ state, dispatch }) {
  const { running, open, view, options, settings, login, phase } = state
  const statusTitle = app.recovery.titles[phase] ?? app.recovery.titles.recoveryRequired
  const statusMessage = phase === 'recoveryRequired' && state.error
    ? state.error
    : app.recovery.messages[phase] ?? app.recovery.messages.recoveryRequired
  const active = phase === 'activeVerified'
  const busy = ['checking', 'applying', 'restoring'].includes(phase) || state.sleepRequestInFlight
  const helperReady = state.helperReadiness === 'ready' && !state.isPerformingHelperSetup && !state.sleepRequestInFlight
  const helperStatus = app.setup.states[state.helperReadiness] ?? app.setup.states.connectionUnavailable
  const canToggleMaster = helperReady && (active || (phase === 'off' && settingOptions.some(option => option.available && settings[option.key])))
  const canRestore = helperReady && Boolean(state.hasSession) && !busy && state.operation !== 'uncertain' && !state.conflict
  const canReplaceHelper = ['ready', 'incompatible', 'connectionUnavailable'].includes(state.helperReadiness) && phase === 'off' && !state.hasSession && state.operation !== 'uncertain' && !state.isPerformingHelperSetup && !state.sleepRequestInFlight
  const canRemoveHelper = ['ready', 'incompatible'].includes(state.helperReadiness) && phase === 'off' && !state.hasSession && state.operation !== 'uncertain' && !state.isPerformingHelperSetup && !state.sleepRequestInFlight
  const conflictSetting = state.conflict && settingOptions.find(option => option.commands.some(([key]) => key === state.conflict.key))
  const [aboutOpen, setAboutOpen] = useState(false)
  const aboutId = useId()

  const selectionBlockedId = useId()
  const descriptionId = useId()
  const selectionBlocked = phase !== 'off' || state.legacyUnknown || state.sleepRequestInFlight
  const menuRef = useRef(null)
  const diagnosticsRef = useRef(null)
  const externalDiagnosticsRef = useRef(null)
  const diagnosticBackRef = useRef(null)
  const setupRef = useRef(null)
  const setupActionRef = useRef(null)
  const diagnosticOrigin = useRef('menu')
  const returningFromDiagnostics = useRef(false)
  const returningFromSetup = useRef(false)

  useEffect(() => {
    if (!running || !open) return
    if (view === 'diagnostics') diagnosticBackRef.current?.focus()
    else if (view === 'setup' && !state.helperRemovalConfirmation) setupActionRef.current?.focus()
    else if (view === 'main' && returningFromDiagnostics.current) {
      returningFromDiagnostics.current = false
      const origin = { menu: menuRef, internal: diagnosticsRef, external: externalDiagnosticsRef }
      origin[diagnosticOrigin.current].current?.focus()
    } else if (view === 'main' && returningFromSetup.current) {
      returningFromSetup.current = false
      setupRef.current?.focus()
    }
  }, [running, open, view])
  useEffect(() => {
    if (running && open && view === 'setup' && !state.helperRemovalConfirmation) setupActionRef.current?.focus()
  }, [state.helperReadiness])

  const openDiagnostics = origin => {
    diagnosticOrigin.current = origin
    dispatch({ type: 'diagnostics' })
    diagnosticBackRef.current?.focus()
  }
  const backFromDiagnostics = () => {
    returningFromDiagnostics.current = true
    dispatch({ type: 'back' })
  }
  const backFromSetup = () => {
    returningFromSetup.current = true
    dispatch({ type: 'back' })
  }

  return <div className="bz-native-demo" aria-label={copy.name}>
    <div className="bn-demo-toolbar" aria-label={copy.navigation}><span>{copy.title}</span><div><button onClick={() => dispatch({ type: 'firstLaunch' })}>{copy.firstLaunch}</button><button onClick={() => dispatch({ type: 'reset' })}>{running ? copy.reset : copy.restart}</button></div></div>
    <div className="bn-stage">
      <div className="bn-menubar"><span>{app.menu.finder}</span><div>{running && <button ref={menuRef} className="bn-menu-button" aria-label={app.menu.name} aria-description={`Benzo: ${statusTitle}. ${statusMessage}`} aria-expanded={open} title={`${statusTitle}. ${statusMessage}`} onClick={e => { if (!open && e.altKey) diagnosticOrigin.current = 'menu'; dispatch({ type: 'pill', alt: e.altKey }) }}><MenuPill active={active} status={phase} /></button>}<span>{app.menu.wifi}</span><span>{app.menu.time}</span></div></div>
      {running && open && <div className="bn-popover" aria-label={view === 'setup' ? app.setup.name : view === 'diagnostics' ? app.diagnostics.name : app.mainName} onKeyDown={event => {
        if (event.key === 'Escape') {
          event.stopPropagation()
          if (state.helperRemovalConfirmation) dispatch({ type: 'cancelRemoveHelper' })
          else { dispatch({ type: 'pill' }); menuRef.current?.focus() }
        }
      }}>
        <div className={view === 'diagnostics' ? 'bn-diagnostic-content' : 'bn-popover-scroll'} role={view === 'diagnostics' ? undefined : 'region'} aria-label={view === 'diagnostics' ? undefined : 'Benzo controls'} tabIndex={view === 'diagnostics' ? undefined : 0}>
        {view === 'setup' ? <Setup readiness={state.helperReadiness} error={state.helperSetupError} recoveryMessage={state.hasSession ? (!helperReady ? app.setup.recoveryBlocked : phase === 'recoveryRequired' ? statusMessage : null) : null} needsSleepAccessUpdate={state.helperReadiness === 'ready' && state.sleepCapability === false} canReplaceHelper={canReplaceHelper} canRemoveHelper={canRemoveHelper} removalConfirmation={state.helperRemovalConfirmation} setupBusy={state.isPerformingHelperSetup || state.sleepRequestInFlight} actionRef={setupActionRef} onBack={backFromSetup} dispatch={dispatch} /> : view === 'diagnostics' ? <Diagnostics backRef={diagnosticBackRef} state={state} dispatch={dispatch} onBack={backFromDiagnostics} /> : <>
          <div className="bn-master"><div><strong>{statusTitle}</strong>{!['off', 'activeVerified'].includes(phase) && <p>{statusMessage}</p>}</div><button className={`bn-toggle${active ? ' bn-on' : ''}`} role="switch" aria-label={active ? app.master.restore : app.master.apply} aria-checked={active} disabled={!canToggleMaster} onClick={() => dispatch({ type: 'active' })}><span /></button></div>
          {state.helperReadiness !== 'ready' && <div className="bn-helper-status"><strong>{helperStatus.title}</strong><p className="bn-control-reason">{state.hasSession ? app.setup.recoveryBlocked : helperStatus.message}</p></div>}
          <SleepControls state={state} dispatch={dispatch} />
          <div className="bn-helper-entry"><button ref={setupRef} disabled={state.sleepRequestInFlight} onClick={() => dispatch({ type: 'setup' })}>{app.setup.entry}</button></div>
          <div className="bn-options"><button aria-expanded={options} onClick={() => dispatch({ type: 'options' })}><span>{app.options}</span><span className={options ? 'bn-expanded' : ''}><AppSymbol name="chevron" size={9} /></span></button></div>
          {options && <div className="bn-settings">{selectionBlocked && <p className="bn-control-reason" id={selectionBlockedId}>{app.selectionBlocked}</p>}{settingOptions.map(({ key, label, desc, available, unavailableReason }) => <button className="bn-setting" role="checkbox" aria-checked={settings[key]} aria-label={label} disabled={selectionBlocked || !available} aria-describedby={`${descriptionId}-${key}${!available ? ` ${descriptionId}-${key}-unavailable` : ''}${selectionBlocked ? ` ${selectionBlockedId}` : ''}`} key={key} onClick={() => dispatch({ type: 'setting', key })}><span><strong>{label}</strong><small id={`${descriptionId}-${key}`}>{desc}</small>{!available && <small id={`${descriptionId}-${key}-unavailable`} className="bn-control-reason">{unavailableReason}</small>}</span><span aria-hidden="true" className={`bn-checkbox${settings[key] ? ' bn-checked' : ''}`}>{settings[key] && <AppSymbol name="check" size={8} />}</span></button>)}</div>}
          <div className="bn-diagnostics-entry"><button ref={diagnosticsRef} onClick={() => openDiagnostics('internal')}>{app.diagnostics.title}</button></div>
          {state.error && <p className="bn-error" role="alert">{state.error}</p>}
          {(phase === 'recoveryRequired' || (state.quitPending && !busy)) && <>
            {state.capturedAt && <p className="bn-control-reason">{app.recovery.evidence.captured} {state.capturedAt}</p>}
            {state.conflict && (state.conflictDeferred
              ? <div className="bn-recovery-conflict"><span>Conflict deferred; recovery evidence is retained.</span><button onClick={() => dispatch({ type: 'reviewConflict' })}>Review</button></div>
              : <div className="bn-recovery-conflict" role="group" aria-label="Recovery conflict details">
                <strong>{conflictSetting?.label ?? state.conflict.key} · {app.recovery.evidence.simulatedProfile}</strong>
                <p>{app.recovery.evidence.original} {state.originals[state.conflict.key] ?? app.diagnostics.missing}. {app.recovery.evidence.current} {state.conflict.currentValue ?? app.diagnostics.missing}.</p>
                <p>{app.recovery.evidence.lastVerified} {state.conflict.lastVerified ?? app.recovery.evidence.none}. {app.recovery.evidence.race}</p>
                <div className="bn-recovery-actions"><button disabled={state.conflict.currentValue === null || state.operation === 'uncertain'} onClick={() => dispatch({ type: 'keepCurrent' })}>Keep Current</button><button disabled={!helperReady || state.conflict.currentValue === null || state.operation === 'uncertain'} onClick={() => dispatch({ type: 'restoreRecordedOriginal' })}>Restore Recorded Original Anyway</button><button onClick={() => dispatch({ type: 'deferConflict' })}>Defer</button></div>
              </div>)}
            <div className="bn-recovery-actions">{state.quitPending && <button disabled={!helperReady} onClick={() => dispatch({ type: 'retry' })}>Retry</button>}{!state.quitPending && <button onClick={() => dispatch({ type: 'refreshRecovery' })}>Refresh Recovery Status</button>}{state.quitPending && <><button onClick={() => dispatch({ type: 'stayOpen' })}>Stay Open</button><button onClick={() => dispatch({ type: 'quitAnyway' })}>Quit Anyway</button></>}</div>
          </>}
          {state.legacyUnknown && <p className="bn-control-reason">{app.recovery.legacyHelp}</p>}
          <div className="bn-footer"><div className="bn-login"><span>{app.footer.login}</span><button className={`bn-login-toggle${login ? ' bn-on' : ''}`} role="switch" aria-label={app.footer.login} aria-checked={login} onClick={() => dispatch({ type: 'login' })}><span /></button></div><UpdateCheck update={state.update} dispatch={dispatch} /><div className="bn-footer-actions"><button title={app.footer.restoreHelp} disabled={!canRestore} onClick={() => dispatch({ type: 'restore' })}>{app.footer.restore}</button><button onClick={() => dispatch({ type: 'quit' })}>{app.footer.quit}</button></div></div>
        </>}
        </div>
      </div>}
      {!running && <div className="bn-closed">{copy.closed}<button onClick={() => dispatch({ type: 'reset' })}>{copy.restart} <span aria-hidden="true">↗</span></button></div>}
    </div>
    <div className="bn-demo-caption">
      <p>{copy.hint}</p>
      <div className="bn-demo-actions">
        <button ref={externalDiagnosticsRef} onClick={() => openDiagnostics('external')}>{copy.diagnostics}<AppSymbol name="chevron" size={10} /></button>
        <button aria-expanded={aboutOpen} aria-controls={aboutId} onClick={() => setAboutOpen(open => !open)}>{copy.disclosure}<span className={aboutOpen ? 'bn-expanded' : ''}><AppSymbol name="chevron" size={10} /></span></button>
      </div>
      <p id={aboutId} className="bn-demo-about" hidden={!aboutOpen}>{copy.disclosureBody}</p>
      <p className="bn-demo-notice" role="status" aria-live="polite">{state.notice}</p>
    </div>
  </div>
}
