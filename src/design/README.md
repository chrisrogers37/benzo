# Benzo web design

The public route `/` renders `src/landing/BenzoLanding.jsx`. The Night Shift
design pairs a pink cover and sleeping Mac illustration with a cream guide
and a dark footer. The download links open GitHub Releases.

## Ownership

- `tokens.js` supplies scoped CSS variables for colors, type, motion and layout.
  The brand and cover stay pink. The masthead star follows the demo’s applied
  state. Keep the historical color exports used by `src/demo/fixtures.js`.
- `primitives.jsx` provides the capsule, wordmark, icons and download link.
  `site.css` styles the page. The simulated panel and live activity have their
  own styles in `app-demo.css` and `sleep-assertions.css`.
- `versions.js` separates the GitHub release from the development preview.
  Update the release number and availability text after the new installer goes live.
- `siteCopy.js` owns site copy, links, disclosures and FAQs. Vite calls
  `renderMetadata.js` at build time to populate the canonical URL, social cards,
  app and FAQ schema, and links for visitors with JavaScript disabled.
- `appPresentation.js` holds the panel wording, setting definitions and example
  readings. Match native changes in the active demo. Keep the unbundled
  `BenzoHybrid` and `BenzoMockup` sources and historical tests intact.

## Browser preview

`BenzoLanding` owns the only demo state. The examples and `NativeAppDemo`
dispatch to the same reducer. The active modules in `src/demo/` have distinct roles.

- `useBenzoDemo.js` connects React, the injected clock and scheduler, and browser
  visibility. `useSleepAssertions.js` starts and stops example readings with Diagnostics.
- `benzoDemoReducer.js` defines example states and transitions. It discards late
  responses from previous visits and keeps the countdown independent of panel visibility.
- `powerSettings.js` calculates supported selections, access to repair and removal,
  and the last change summary. Both the controls and actions consult the same rules.

Restart after Quit Anyway reopens unresolved recovery. Reset returns to a
fictional morning report with settings off. First launch shows Diagnostics
before power access. Unpaired wake separates events without inferring an
interval. Sleep timer starts a cancelable countdown with settings applied.
Recovery shows a conflict that requires a decision.

Setup, power changes, sleep requests and update checks are simulated in memory.
The page cannot read the visitor’s Mac or change its settings. The demo previews
0.5.0. The 0.4.0 download supports settings changes, restoration and Diagnostics,
keeps Sleep Now disabled and omits the timer, Awake now and the new recap.

## Assets and checks

`public/night-shift.webp` is the approved sleeping Mac illustration shared by
the poster and demo. The sharing image is a 1200 × 630 render of the poster.
`public/first-launch.png` is a 2× light appearance capture of the development
SwiftUI popover hosted in an isolated macOS window with injected fake data,
manual startup and power access absent. Refresh it with the same setup when
the welcome view changes. The website presents it at up to 350 CSS pixels wide.

Use the Node 24 version in `.nvmrc`. Run `npm ci`, `npm test`, `npm run build`
and `npm audit --audit-level=moderate`. Check the built metadata and inspect
the page at desktop, tablet and phone widths, including keyboard navigation,
the four examples and reduced motion. Browser tests and fixture captures
cannot verify macOS permissions, installed app behavior or physical sleep.
