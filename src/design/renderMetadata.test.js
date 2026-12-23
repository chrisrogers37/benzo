import { readFileSync } from 'node:fs'
import { JSDOM } from 'jsdom'
import { describe, expect, it } from 'vitest'
import { renderMetadata } from './renderMetadata.js'
import { siteCopy } from './siteCopy.js'
import { previewVersion, releaseVersion } from './versions.js'

const template = readFileSync(new URL('../../index.html', import.meta.url), 'utf8')

function renderHead(copy = siteCopy) {
  const html = renderMetadata(template, copy)
  const { document } = new JSDOM(html).window
  const json = document.querySelector('script[type="application/ld+json"]').textContent
  const [app, faq] = JSON.parse(json)['@graph']
  return { document, app, faq }
}

describe('Static landing page', () => {
  it('describes the download separately from the demo and keeps FAQ answers in sync', () => {
    const { app, faq, document } = renderHead()
    expect(app.softwareVersion).toBe(releaseVersion)
    expect(siteCopy.download.details).toContain(`v${releaseVersion}`)
    expect(siteCopy.demo.title).toContain(`v${previewVersion}`)
    expect(app.downloadUrl).toBe(siteCopy.links.releases)
    expect(faq.mainEntity.map(({ name, acceptedAnswer }) => [name, acceptedAnswer.text]))
      .toEqual(siteCopy.trust.questions.map(({ question, answer }) => [question, answer]))
    expect(app.image).toBe(new URL(siteCopy.metadata.socialImage, siteCopy.metadata.canonical).href)
    expect(document.querySelector('meta[property="og:image"]').content).toBe(app.image)
    expect(document.querySelector('meta[name="twitter:image"]').content).toBe(app.image)
    expect(document.querySelector('link[rel="canonical"]').href).toBe(app.url)
    expect([...document.querySelectorAll('noscript a')].map(link => link.href))
      .toEqual([siteCopy.links.releases, siteCopy.links.setup, siteCopy.links.privacy])
    expect(document.documentElement.outerHTML).not.toMatch(/%BENZO_/)
  })

  it('uses the current headline and sleep controls in sharing previews', () => {
    const { document } = renderHead()
    const headline = siteCopy.hero.headline.join(' ')
    expect(document.title).toContain(siteCopy.hero.context)
    expect(document.querySelector('meta[property="og:image:alt"]').content).toContain(headline)
    expect(document.querySelector('meta[name="twitter:image:alt"]').content).toContain(headline)
  })

  it('preserves literal text in HTML attributes and inline JSON', () => {
    const description = 'Read "$&" <now> & %BENZO_GUIDE% </script><b>test</b>'
    const { document, app } = renderHead({ ...siteCopy, metadata: { ...siteCopy.metadata, description } })
    expect(document.querySelector('meta[name="description"]').content).toBe(description)
    expect(app.description).toBe(description)
    expect(document.querySelector('b')).toBeNull()
    expect(() => renderMetadata('%BENZO_MISSING%')).toThrow(/BENZO_MISSING/)
  })
})
