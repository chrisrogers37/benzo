import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import { siteCopy } from './src/design/siteCopy.js'

const escapeAttribute = value => value.replace(/[&<>"']/g, character => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[character])
const { metadata, links, trust } = siteCopy
const image = new URL(metadata.socialImage, metadata.canonical).href
const structuredData = {
  '@context': 'https://schema.org',
  '@graph': [
    {
      '@type': 'SoftwareApplication',
      name: 'Benzo',
      applicationCategory: 'UtilitiesApplication',
      operatingSystem: 'macOS 13 or later',
      url: metadata.canonical,
      description: metadata.description,
      image,
      downloadUrl: links.releases,
      license: `${links.repository}/blob/main/LICENSE`,
      isAccessibleForFree: true,
      offers: { '@type': 'Offer', price: '0', priceCurrency: 'USD' },
    },
    {
      '@type': 'FAQPage',
      url: `${metadata.canonical}#before-install`,
      mainEntity: trust.questions.map(({ question, answer }) => ({
        '@type': 'Question', name: question,
        acceptedAnswer: { '@type': 'Answer', text: answer },
      })),
    },
  ],
}

export default defineConfig({
  plugins: [react(), {
    name: 'benzo-design-metadata',
    transformIndexHtml(html) {
      return html.replaceAll('%BENZO_TITLE%', escapeAttribute(metadata.title))
        .replaceAll('%BENZO_DESCRIPTION%', escapeAttribute(metadata.description))
        .replaceAll('%BENZO_CANONICAL%', escapeAttribute(metadata.canonical))
        .replaceAll('%BENZO_IMAGE%', escapeAttribute(image))
        .replaceAll('%BENZO_ALT%', escapeAttribute(metadata.socialImageAlt))
        .replaceAll('%BENZO_RELEASES%', escapeAttribute(links.releases))
        .replaceAll('%BENZO_GUIDE%', escapeAttribute(links.setup))
        .replaceAll('%BENZO_PRIVACY%', escapeAttribute(links.privacy))
        .replaceAll('%BENZO_SCHEMA%', JSON.stringify(structuredData).replaceAll('<', '\\u003c'))
    },
  }],
  base: '/',
})
