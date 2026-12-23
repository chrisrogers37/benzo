import { describe, expect, it } from 'vitest'
import { benzoDemoReducer as reduce, initialDemoState } from './benzoDemoReducer'
import { canRemoveHelper, canReplaceHelper, hasSupportedSelection, missingKeys } from './powerSettings'
import { settingOptions } from '../design/appPresentation'

describe('Demo power controls', () => {
  it('identifies just the missing keys before allowing a multi-key change', () => {
    const hibernate = settingOptions.find(option => option.key === 'hibernateMode')
    const currentValues = { hibernatemode: '3', autopoweroff: '0' }
    const state = { ...initialDemoState(false), settings: { hibernateMode: true }, currentValues }
    expect(missingKeys(hibernate, currentValues)).toEqual(['standby'])
    expect(hasSupportedSelection(state)).toBe(false)
    expect(reduce(state, { type: 'active' })).toMatchObject({ phase: 'off', hasSession: false })
    const available = { ...state, currentValues: { ...currentValues, standby: '0' } }
    expect(hasSupportedSelection(available)).toBe(true)
    expect(reduce(available, { type: 'active' }).phase).toBe('applying')
  })

  it.each([{ quitPending: true }, { operation: 'apply' }, { hasSession: true }])(
    'keeps both helper controls and actions locked during %j',
    pending => {
      const state = { ...initialDemoState(false), ...pending, helperRemovalConfirmation: true }
      expect(canRemoveHelper(state)).toBe(false)
      expect(canReplaceHelper(state)).toBe(false)
      expect(reduce(state, { type: 'removeHelper' })).toBe(state)
      expect(reduce(state, { type: 'replaceHelper' })).toBe(state)
    },
  )
})
