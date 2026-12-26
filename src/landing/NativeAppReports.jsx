import { appPresentation as app, siteCopy, AppSymbol } from '../design'
import { projectLastChange } from '../demo/powerSettings'
import { presentObservedSetting, recordedValue, usbPowerDetail } from '../design/appPresentation'
import NativeRefreshButton from './NativeRefreshButton'
import SleepAssertionsPanel from './SleepAssertionsPanel'

const copy = siteCopy.demo
const wakeDescription = reason => reason === 'EC.LidOpen' ? app.home.lid : reason || app.diagnostics.missing

function ReadStatus({ result, failure }) {
  return <div className="bn-session bn-faint">{result.status === 'failure' ? failure : app.diagnostics.loading}</div>
}

function sleepFailureMessage(error) {
  return app.diagnostics.lastSleep.errors[error] ?? app.diagnostics.sleepFailure
}

function WakeReason({ reason }) {
  const display = wakeDescription(reason)
  return <>
    <div><span>{app.home.reason}</span><strong>{display}</strong></div>
    {reason && reason !== display && <code>{reason}</code>}
  </>
}

function SleepLogEntry({ session }) {
  return <div className="bn-sleep-report">
    <div><span>Sleep</span><strong>{session.sleep}</strong></div>
    {session.wake ? <>
      <div><span>Wake</span><strong>{session.wake}</strong></div>
      <WakeReason reason={session.wakeReason} />
      {session.dur && <div><span>Reported interval</span><strong>{session.dur}</strong></div>}
      {session.bat && <div><span>Battery</span><strong>{session.bat}{session.delta && ` (${session.delta})`}</strong></div>}
    </> : <p>No matching wake reported.</p>}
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
      <span>From macOS</span>
      <NativeRefreshButton label={labels.refreshLabel} loading={status === 'loading'} onClick={onRefresh} />
    </div>
    {status === 'success' ? <>
      {session ? <SleepLogEntry session={session} /> : <p className="bn-diagnostic-note">{app.diagnostics.sleepEmpty}</p>}
      {!wake && <p className="bn-diagnostic-note">{labels.wakeMissing}</p>}
      {wake && (wake.pairedSessionId == null || wake.pairedSessionId !== session?.id) && <div className="bn-sleep-report">
        <h4>{labels.lastWake}</h4>
        <div><span>{labels.wakeType[wake.type]}</span><strong>{wake.time}</strong></div>
        <WakeReason reason={wake.reason} />
        <p>{wake.pairedSessionId == null ? labels.sleepUnpaired : labels.earlierPair}</p>
      </div>}
    </> : <ReadStatus result={sleepData} failure={sleepFailureMessage(error)} />}
  </div>
}

function changeDescription(recap) {
  if (recap.status === app.diagnostics.lastChange.match) return app.home.matches(recap.rows.length)
  return recap.status === app.diagnostics.lastChange.active ? 'Settings applied' : recap.status
}

export function LastChange({ recap }) {
  const labels = app.diagnostics.lastChange
  return <div className="bn-change">
    <strong>{changeDescription(recap)}</strong>
    {recap.closedAt && <p>{labels.closed}: {recap.closedAt}</p>}
    {recap.verifiedAt && <p>{labels.active}: {recap.verifiedAt}</p>}
    {recap.rows.map(({ key, original, recorded }) => <div className="bn-sleep-report" key={key}>
      <strong>{presentObservedSetting({ key }).name} · AC power</strong>
      <div><span>{labels.original}</span><span>{recordedValue(key, original)}</span></div>
      <div><span>{labels.recorded}</span><span>{recordedValue(key, recorded)}</span></div>
    </div>)}
    {recap.request && <p className="bn-diagnostic-note">{labels.request}: {labels.requestOutcome[recap.request]}</p>}
  </div>
}

function Disclosure({ label, icon, children }) {
  return <details className="bn-panel bn-disclosure">
    <summary><AppSymbol name={icon} size={16} /><h3>{label}</h3><AppSymbol name="chevron" size={14} /></summary>
    {children}
  </details>
}

export function Diagnostics({ state, dispatch }) {
  const { sleepData, usbDevices, observedSettings, sleepAssertions } = state
  return <div className="bn-diagnostic-scroll" role="region" aria-label={copy.resultsLabel} tabIndex={0}>
      <LastSleep sleepData={sleepData} onRefresh={() => dispatch({ type: 'refreshSleepHistory' })} />
      <SleepAssertionsPanel observation={sleepAssertions} />
      <Disclosure label={app.diagnostics.lastChange.title} icon="clock"><LastChange recap={projectLastChange(state)} /></Disclosure>
      {sleepData.status === 'success' && <Disclosure label={app.diagnostics.sessions} icon="moon">
        {sleepData.value.sessions.length <= 1 ? <p className="bn-diagnostic-note">No earlier sleep sessions reported.</p>
          : sleepData.value.sessions.slice(1).map(session => <SleepLogEntry key={session.id} session={session} />)}
      </Disclosure>}
      <Disclosure label={app.diagnostics.usb} icon="plug">
        {usbDevices.status !== 'success' ? <ReadStatus result={usbDevices} failure={app.diagnostics.usbErrors[usbDevices.error] ?? app.diagnostics.usbFailure} /> : usbDevices.value.length === 0 ? <div className="bn-session bn-faint">{app.diagnostics.usbEmpty}</div> : <>
          {usbDevices.value.map((d, index) => <div className="bn-usb" key={`${index}-${d.name}`}><span>{d.name}</span>{usbPowerDetail(d.power) && <span className="bn-usb-power">{usbPowerDetail(d.power)}</span>}</div>)}
          {usbDevices.value.some(d => usbPowerDetail(d.power)) && <div className="bn-diagnostic-note">{app.diagnostics.usbPowerNote}</div>}
        </>}
      </Disclosure>
      <Disclosure label={app.diagnostics.settings} icon="display">
        {observedSettings.status === 'failure' && <NativeRefreshButton label={app.diagnostics.refreshSettings} onClick={() => dispatch({ type: 'refreshSettings' })} />}
        {observedSettings.status !== 'success' ? <ReadStatus result={observedSettings} failure={app.diagnostics.settingsFailure} /> : <>{observedSettings.value.map(s => {
          const setting = presentObservedSetting(s)
          return <div className="bn-observed-setting" key={s.key}><div><span>{setting.name}</span><span className="bn-value">{setting.value}</span></div><div className="bn-mono bn-setting-detail">{setting.rawDetail}</div></div>
        })}<div className="bn-diagnostic-note">{app.diagnostics.summary}</div></>}
      </Disclosure>
    </div>
}


function Record({ session }) {
  return <div className="bn-record">
    <div className="bn-stamp"><h3>{app.diagnostics.lastSleep.title}</h3><span><AppSymbol name="moon" /> {session.dateRange ?? ''}</span></div>
    <div className="bn-print">
      <div>
        {session.wake ? <>
        {session.dur && <div className="bn-duration">{session.dur.split(' ').map(part =>
          <span key={part}>{part.slice(0, -1)}<small>{part.slice(-1)}</small>{' '}</span>
        )}</div>}
        <div className="bn-times">{session.sleepTime ?? session.sleep} → {session.wakeTime ?? session.wake}</div>
        </> : <>
          <strong className="bn-unpaired-time">{session.sleepTime ?? session.sleep}</strong>
          <p className="bn-control-reason">No matching wake reported.</p>
        </>}
      </div>
      <img className="bn-mascot" alt="" src="/night-shift.webp" width="96" />
    </div>
    <div className="bn-wake"><AppSymbol name="laptop" size={17} />{app.home.reason}<strong>{session.wake ? wakeDescription(session.wakeReason) : 'No paired wake'}</strong></div>
  </div>
}

export function Home({ state, dispatch, timer, setupRef, diagnosticsRef, powerRef, changeRef }) {
  const session = state.sleepData.status === 'success' ? state.sleepData.value.sessions[0] : null
  const showReport = Boolean(session)
  const recap = projectLastChange(state)
  const recovery = state.phase === 'recoveryRequired'
  const changes = changeDescription(recap)
  const accessNote = ['notInstalled', 'requiresApproval', 'needsOwnerAuthorization'].includes(state.helperReadiness)
    ? app.home.accessNote : app.setup.states[state.helperReadiness]?.message
  return <div className="bn-home">
    {showReport ? <Record session={session} /> : <div className="bn-welcome">
      <img className="bn-mascot" alt="" src="/night-shift.webp" width="96" />
      <h3>{app.home.welcome}</h3>
      <p>{app.home.introduction}</p>
    </div>}
    {(showReport || state.settingsEvidence || recovery) && <button className="bn-last-change" ref={changeRef} onClick={() => dispatch({ type: 'change' })}>
      {app.diagnostics.lastChange.title}<strong>{changes}</strong><AppSymbol name="chevron" />
    </button>}
    {timer}
    <button className="bn-primary" ref={diagnosticsRef} onClick={() => dispatch({ type: 'diagnostics' })}>
      {showReport ? app.home.diagnostics : app.home.firstDiagnostics}<AppSymbol name="arrow" size={18} />
    </button>
    {state.helperReadiness !== 'ready' && !recovery && <div className="bn-access">
      <h3>{app.home.changing}</h3>
      <p>{accessNote}</p>
      <button className="bn-link" ref={setupRef} onClick={() => dispatch({ type: 'setup' })}>{app.home.access}<AppSymbol name="chevron" /></button>
    </div>}
    <button className="bn-power-link bn-link" ref={powerRef} onClick={() => dispatch({ type: 'power' })}>
      <svg aria-hidden="true" width="15" height="15" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth="1.75">
        <path d="M2 6h4m5 0h11M2 12h11m5 0h4M2 18h4m5 0h11" /><circle cx="8.5" cy="6" r="2.5" /><circle cx="15.5" cy="12" r="2.5" /><circle cx="8.5" cy="18" r="2.5" />
      </svg>
      {recovery ? 'Review recovery' : app.home.settings}
    </button>
  </div>
}
