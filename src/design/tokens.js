// Shared web design primitives. Native reproduction values stay separate so a
// marketing typography change cannot silently alter the app's source-based UI.
export const brandColors = Object.freeze({
  pink: '#d4749c',
  pinkSoft: 'rgba(212,116,156,0.08)',
  pinkGlow: '0 0 20px rgba(212,116,156,0.2)',
  pinkBorder: 'rgba(212,116,156,0.15)',
})

export const designTokens = Object.freeze({
  color: {
    cover: '#f3acc5', ink: '#211921', paper: '#fffaf0', muted: '#51464a', line: '#21192138',
    rose: '#86254c', capsule: '#e5709a', white: '#fff',
  },
  type: {
    sans: "-apple-system, BlinkMacSystemFont, system-ui, sans-serif",
    mono: "'SFMono-Regular', Menlo, Consolas, monospace",
    round: "ui-rounded, 'SF Pro Rounded', system-ui, sans-serif",
    display: "'Helvetica Neue', system-ui, sans-serif",
    body: '16px',
    hero: 'clamp(88px, 10.2vw, 154px)', heroMobile: 'clamp(52px, 17.2vw, 100px)',
  },
  radius: { pill: '100px' },
  motion: { short: '150ms', normal: '200ms' },
  layout: { page: '1216px', demo: '350px', control: '44px', cta: '56px' },
  native: { toggleOff: '#767676', controlAccent: '#a54370', green: '#23752f', red: '#b42318' },
})

const commonVariables = Object.fromEntries(
  Object.entries(designTokens).flatMap(([group, tokens]) =>
    Object.entries(tokens).map(([name, value]) => {
      const key = name.replace(/[A-Z]/g, letter => `-${letter.toLowerCase()}`)
      const prefix = group === 'color' ? '' : `${group}-`
      return [`--${prefix}${key}`, value]
    })
  )
)

// Keep the cover and logo constant. The masthead star reflects applied settings.
export function designVariables(active = false) {
  const c = designTokens.color
  return {
    ...commonVariables,
    '--band-accent': active ? c.rose : c.ink,
  }
}
