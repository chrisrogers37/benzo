import { previewVersion, releaseVersion } from './versions.js'

// Marketing copy and public destinations. Native UI strings live in appPresentation.
const repository = 'https://github.com/chrisrogers37/benzo'

const headline = ['Let your', 'Mac sleep.']
const context = 'Sleep controls for Mac'

export const siteCopy = {
  brand: 'benzo',
  links: {
    repository,
    releases: `${repository}/releases`,
    help: `${repository}/issues`,
    contact: 'mailto:contact@benzo.work',
    setup: `${repository}/blob/main/README.md#install`,
    recovery: `${repository}/blob/main/README.md#recovery-and-removal`,
    appleSleep: 'https://support.apple.com/guide/mac-help/if-your-mac-sleeps-or-wakes-unexpectedly-mchlp2995/mac',
    privacy: `${repository}/blob/main/PRIVACY.md`,
  },
  metadata: {
    canonical: 'https://benzo.work/',
    title: `Benzo — ${context}`,
    description: 'Benzo is a free, open-source menu bar app for Mac. Turn off Power Nap or network wake, restore your original settings, and review sleep and wake activity.',
    socialImage: 'night-shift-social.png?v=sleep',
    socialImageAlt: `${headline.join(' ')} A sleepy Mac tucked under a checked quilt, beside the Benzo wordmark.`,
  },
  navigation: { explore: 'Explore the app', privacy: 'Privacy', github: 'GitHub', home: 'Benzo home', skip: 'Skip to content' },
  download: {
    primary: 'Get Benzo for Mac',
    details: `Free · macOS 13+ · v${releaseVersion} on GitHub`,
    shortNote: 'Free for Mac · Opens GitHub Releases',
  },
  hero: {
    context,
    openSource: 'Open source',
    platform: 'Made for macOS 13+',
    headline,
    lead: 'Turn off Power Nap or network wake from your menu\u00a0bar. Restore your usual settings anytime.',
    imageAlt: 'A sleeping Mac curled up under a checked quilt',
    secondary: 'Try the demo',
  },
  examples: {
    title: 'Try a different moment.',
    introduction: 'These examples use fictional Mac data. Nothing on your computer changes.',
    availability: `The demo previews v${previewVersion}. The v${releaseVersion} download has Sleep Now disabled and doesn’t include the timer, sleep recap or Awake now.`,
    moments: [
      { label: 'First launch', type: 'firstLaunch' },
      { label: 'Unpaired wake', type: 'unpairedWake' },
      { label: 'Sleep timer', type: 'sleepTimer' },
      { label: 'Recovery', type: 'recovery' },
    ],
  },
  gettingStarted: {
    title: 'Install Benzo',
    steps: [
      { title: `Get v${releaseVersion} from GitHub.`, body: 'Review the release notes, open the DMG and drag Benzo Development into Applications. Apple hasn’t notarized this build.' },
      { title: 'Find the pill in your menu bar.', body: 'Open Benzo Development, click the pill and choose Diagnostics. You can review sleep and wake events without administrator approval.' },
      { title: 'Choose what to change.', body: 'Choose Manage Power Access and complete setup. Expand Options, select your settings and turn Benzo on. Benzo saves the original values first.' },
    ],
    guide: 'Read the installation guide',
    imageAlt: 'On first launch, Benzo offers diagnostics before power access setup.',
    caption: `v${previewVersion} preview · Sample data`,
  },
  trust: {
    title: 'Before you install',
    introduction: 'Benzo changes selected power settings for the whole Mac. Setup asks for administrator approval once for the account using Benzo.',
    source: 'View source on GitHub',
    questions: [
      { question: 'Can Benzo tell me what woke my Mac?', answer: 'When macOS records a wake reason, Diagnostics shows it alongside the sleep log. Some events have no recorded reason. An app keeping your Mac awake now may have had nothing to do with an earlier wake.', link: 'Apple’s guide to unexpected wake-ups', destination: 'appleSleep' },
      { question: 'Will it work with my Mac and dock?', answer: 'The app requires macOS Ventura 13 or later. Sleep behavior depends on your Mac, macOS version, dock, and other equipment. Benzo can’t promise zero battery drain, USB ports with no power, or compatibility with every studio setup.' },
      { question: 'Why does Benzo need administrator access?', answer: 'Setup installs a limited power command and permission rule for the Mac account completing setup. Programs in that account can use the same limited commands. Applying, restoring and quitting then use that access without repeated approval. You can remove it from Manage Power Access after restoring settings.', link: 'Read the setup documentation', destination: 'setup' },
      { question: 'Will macOS let me open it?', answer: 'Apple hasn’t notarized Benzo Development. If you trust the download, use System Settings → Privacy & Security → Open Anyway to approve that copy. You don’t need an Apple Developer account.', link: 'View release instructions', destination: 'releases' },
      { question: 'Does quitting restore my settings?', answer: 'Benzo tries to restore your saved settings when you quit, but this can fail. Deleting the app doesn’t undo changes either. Read the recovery and removal guidance before uninstalling, and keep the settings backup if something goes wrong.', link: 'Read the recovery and removal guide', destination: 'recovery' },
      { question: 'Can I leave my audio interface connected?', answer: 'Check the instructions for your interface and driver. Some manufacturers recommend disconnecting before sleep or shutting down after a session. Finish recordings and exports first. Benzo can’t guarantee that your devices will reconnect correctly.' },
      { question: 'What data does Benzo collect?', answer: 'This demo uses made-up readings and cannot read your Mac. Benzo keeps preferences and saved settings locally, with no analytics or diagnostics uploads. Check for Updates contacts GitHub only when you request it. Vercel receives website requests, and external links use other services.', link: 'Read the privacy notes', destination: 'privacy' },
    ],
  },
  footer: { tagline: 'Built because I wanted my Mac to sleep when I do.', source: 'Source', help: 'Help & feedback', contact: 'Contact', faq: 'FAQ' },
  demo: {
    name: 'Interactive Benzo app demonstration', navigation: 'Demo navigation', title: `v${previewVersion} preview demo`,
    reset: 'Reset demo', restart: 'Restart demo', closed: 'Demo closed.',
    disclosure: 'About this demo',
    disclosureBody: `The controls demonstrate Benzo’s apply-and-restore workflow with fictional readings. The current v${releaseVersion} download keeps Sleep Now disabled. The demo previews Sleep Now and its timer for v${previewVersion}. Choose Cancel timer to stop a countdown. Closing the panel keeps the timer running. Restoring settings or quitting stops it. Setup, updates and sleep requests are simulated. The demo can’t read your Mac, change settings, install software or put your Mac to sleep.`,
    resultsLabel: 'Example diagnostic results',
    notices: {
      sleep: 'Demo only — the sleep request is simulated. Your Mac will not sleep and its settings have not changed.',
      applied: 'Selected settings were simulated and verified. Your Mac’s settings haven’t changed.', noChanges: 'No selected settings needed a change. Settings remain Off.', login: 'Login preference changed only in this demo.',
      restored: 'Captured pre-Benzo settings restored in the demo. Settings are editable again; your Mac’s settings haven’t changed.',
      quit: 'Demo closed. Use Restart demo to explore again.', quitAnyway: 'Demo closed with recovery evidence preserved. Use Restart demo to explore again.',
    },
  },
}
