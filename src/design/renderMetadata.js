import { siteCopy } from './siteCopy.js'
import { releaseVersion } from './versions.js'

const entities = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }
const escapeHtml = text => text.replace(/[&<>"']/g, character => entities[character])

// The page and crawlers see the same release, FAQ and destinations.
export function renderMetadata(html, { metadata, links, trust } = siteCopy) {
  const image = new URL(metadata.socialImage, metadata.canonical).href
  const application = {
    '@type': 'SoftwareApplication',
    name: 'Benzo',
    applicationCategory: 'UtilitiesApplication',
    operatingSystem: 'macOS 13 or later',
    softwareVersion: releaseVersion,
    url: metadata.canonical,
    description: metadata.description,
    image,
    downloadUrl: links.releases,
    license: `${links.repository}/blob/main/LICENSE`,
    isAccessibleForFree: true,
    offers: { '@type': 'Offer', price: '0', priceCurrency: 'USD' },
  }
  const faq = {
    '@type': 'FAQPage',
    url: `${metadata.canonical}#before-install`,
    mainEntity: trust.questions.map(({ question, answer }) => ({
      '@type': 'Question',
      name: question,
      acceptedAnswer: { '@type': 'Answer', text: answer },
    })),
  }
  const schema = { '@context': 'https://schema.org', '@graph': [application, faq] }
  const fields = {
    TITLE: metadata.title,
    DESCRIPTION: metadata.description,
    CANONICAL: metadata.canonical,
    IMAGE: image,
    ALT: metadata.socialImageAlt,
    RELEASES: links.releases,
    GUIDE: links.setup,
    PRIVACY: links.privacy,
  }

  // Substitute once so copy containing dollar signs or another token stays literal.
  return html.replace(/%BENZO_(\w+)%/g, (token, key) => {
    if (key === 'SCHEMA') return JSON.stringify(schema).replaceAll('<', '\\u003c')
    if (!Object.hasOwn(fields, key)) throw new Error(`Unknown Benzo metadata field ${token}`)
    return escapeHtml(fields[key])
  })
}
