import { brandColors } from './tokens'
import { siteCopy } from './siteCopy'

const paths = {
  apple: <path fill="currentColor" stroke="none" d="M17 1c.2 2.2-1.8 5-4.7 5 .1-2.4 2.1-4.8 4.7-5ZM20.8 8.1c-3.7 2.3-3.4 7 .6 8.6-.7 2.1-2.8 6.3-5.2 6.3-1.5 0-2.4-1-4.2-1s-2.8 1-4.1 1C5.2 23 2 17.1 2 12.9 2 9 4.5 6 8.1 6c1.5 0 3.3 1.2 4.2 1.2 1.1 0 2.9-1.3 4.6-1.3 1.3 0 2.9.5 3.9 2.2Z" />,
  arrow: <path d="M3 12h18m-7-7 7 7-7 7" />,
  down: <path d="M12 3v18m-7-7 7 7 7-7" />,
  out: <path d="M5 19 19 5M6 5h13v13" />,
  plus: <path d="M3 12h18M12 3v18" />,
  download: <path d="M12 3v12m-5-5 5 5 5-5M5 16v4h14v-4" />,
  display: <><rect x="3" y="4" width="18" height="13" rx="2" /><path d="M8 21h8m-4-4v4" /></>,
  audio: <path d="M4 10v4m4-8v12m4-15v18m4-15v12m4-8v4" />,
  plug: <path d="M8 3v5m8-5v5M6 8h12v3a6 6 0 0 1-12 0V8Zm6 9v4" />,
  external: <path d="M14 3h7v7m0-7L10 14M10 3H4a1 1 0 0 0-1 1v16a1 1 0 0 0 1 1h16a1 1 0 0 0 1-1v-6" />,
  moon: <path d="M20 15A8.5 8.5 0 0 1 9 4a8.5 8.5 0 1 0 11 11Z" fill="currentColor" stroke="none" />,
  sleepingMoon: <><path d="M16 15A7 7 0 0 1 7 6a7 7 0 1 0 9 9Z" fill="currentColor" stroke="none" /><path d="M13 6h3l-3 4h3m2-8h4l-4 5h4" strokeWidth="1.2" /></>,
  clock: <><circle cx="12" cy="12" r="9" /><path d="M12 6v6l4 2" /></>,
  x: <path d="m6 6 12 12M18 6 6 18" />,
  check: <path d="m5 12 4 4L19 6" />,
  chevron: <path d="m9 5 7 7-7 7" />,
  back: <path d="m15 5-7 7 7 7" />,
  warning: <><path d="m12 3 10 18H2Z" /><path d="M12 9v5m0 3v.2" /></>,
  laptop: <><rect x="4" y="4" width="16" height="12" rx="1" /><path d="M2 20h20l-2-4H4Z" /></>,
  question: <><circle cx="12" cy="12" r="9" /><path d="M9 9a3 3 0 0 1 6 0c0 2-3 2-3 4m0 3v.2" /></>,
}

export function Icon({ name, size = 20, ...props }) {
  return <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" {...props}>{paths[name]}</svg>
}

export function AppSymbol({ size = 12, ...props }) {
  return <Icon size={size} strokeWidth="1.8" {...props} />
}

export function Pill() {
  return <span className="bz-pill" aria-hidden="true" />
}

export function MenuPill({ active, status }) {
  const visualStatus = status ?? (active ? 'activeVerified' : 'off')
  if (['checking', 'applying', 'restoring'].includes(visualStatus)) {
    return <svg className="bn-menu-status" data-status="busy" width="28" height="22" viewBox="0 0 28 22" aria-hidden="true"><path d="M9 4h10M9 18h10M10 5c0 3 4 4 4 6s-4 3-4 6m8-12c0 3-4 4-4 6s4 3 4 6" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" /></svg>
  }
  if (visualStatus === 'recoveryRequired') {
    return <svg className="bn-menu-status" data-status="recovery" width="28" height="22" viewBox="0 0 28 22" aria-hidden="true"><path d="m14 2 12 18H2L14 2Z" fill="currentColor" /><path d="M14 8v5m0 3v.2" stroke="white" strokeWidth="1.5" strokeLinecap="round" /></svg>
  }
  return <svg width="28" height="22" viewBox="0 0 28 22" aria-hidden="true"><rect x="4" y="5" width="20" height="12" rx="6" fill={active ? brandColors.pink : 'none'} stroke={active ? 'none' : 'currentColor'} strokeWidth="1.3" /><path d="M7 11h14" stroke={active ? '#ffffff99' : 'currentColor'} strokeWidth=".8" /></svg>
}

export function DownloadLink() {
  return <a className="bz-button" href={siteCopy.links.releases} target="_blank" rel="noreferrer"><Icon name="apple" size={21} />{siteCopy.download.primary}</a>
}

export function Brand({ homeLabel }) {
  return <a className="bz-brand" href="#main" aria-label={homeLabel}><Pill /><span>{siteCopy.brand}.</span></a>
}
