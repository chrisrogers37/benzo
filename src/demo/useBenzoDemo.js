import { useCallback, useEffect, useReducer } from 'react'
import { benzoDemoReducer, reportDemoState } from './benzoDemoReducer'
import { useSleepAssertions } from './useSleepAssertions'

const browserClock = { now: () => Date.now() }
const browserScheduler = { setTimeout: (callback, delay) => setTimeout(callback, delay), clearTimeout: timer => clearTimeout(timer) }

export function useBenzoDemo({ initial = reportDemoState, clock = browserClock, scheduler = browserScheduler, assertionRead, assertionNow, simulatedSleepOutcome = 'sent' } = {}) {
  const [state, reduce] = useReducer(benzoDemoReducer, undefined, initial)
  const dispatch = useCallback(action => reduce(['scheduleSleep', 'sleepTimer'].includes(action.type) ? { ...action, now: clock.now() } : action), [clock])
  useEffect(() => {
    if (state.phase === 'checking') reduce({ type: 'checkingSucceeded' })
    if (state.phase === 'applying') reduce({ type: 'applySucceeded' })
    if (state.phase === 'restoring' && ['restore', 'restoreRemaining'].includes(state.operation)) reduce({ type: 'restoreSucceeded' })
  }, [state.phase, state.operation])
  useEffect(() => {
    if (state.update.status !== 'checking') return
    // Deterministic presentation only: no GitHub request, download, or installer.
    const timer = scheduler.setTimeout(() => reduce({ type: 'updatesChecked' }), 400)
    return () => scheduler.clearTimeout(timer)
  }, [state.update, scheduler])
  useEffect(() => {
    if (!state.sleepTimer) return
    const generation = state.sleepTimer.generation
    const timer = scheduler.setTimeout(() => reduce({ type: 'sleepTimerTick', generation, now: clock.now() }), 1000)
    return () => scheduler.clearTimeout(timer)
  }, [state.sleepTimer, clock, scheduler])
  useEffect(() => {
    if (state.sleepData.status !== 'loading') return
    const generation = state.sleepHistoryGeneration
    // Keep the preview read in memory. A later visit has its own generation.
    const timer = scheduler.setTimeout(() => reduce({ type: 'sleepHistoryLoaded', generation }), 150)
    return () => scheduler.clearTimeout(timer)
  }, [state.sleepData.status, state.sleepHistoryGeneration, scheduler])
  useEffect(() => {
    if (!state.sleepRequestInFlight) return
    const generation = state.sleepRequestGeneration
    // Simulation only. The browser never requests system sleep or changes power settings.
    const timer = scheduler.setTimeout(() => reduce({ type: 'sleepRequestSettled', generation, outcome: simulatedSleepOutcome }), 400)
    return () => scheduler.clearTimeout(timer)
  }, [state.sleepRequestInFlight, state.sleepRequestGeneration, scheduler, simulatedSleepOutcome])
  useEffect(() => {
    const suspend = () => reduce({ type: 'systemSleep' })
    const resume = () => reduce({ type: 'systemWake' })
    const visibility = () => { if (document.visibilityState === 'hidden') suspend() }
    window.addEventListener('pagehide', suspend)
    window.addEventListener('pageshow', resume)
    document.addEventListener('visibilitychange', visibility)
    return () => {
      window.removeEventListener('pagehide', suspend)
      window.removeEventListener('pageshow', resume)
      document.removeEventListener('visibilitychange', visibility)
    }
  }, [])
  const sleepAssertions = useSleepAssertions({
    enabled: state.running && state.open && state.view === 'diagnostics' && !state.quitPending,
    read: assertionRead, now: assertionNow,
  })
  return [{ ...state, sleepAssertions }, dispatch]
}
