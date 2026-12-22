import { useRef } from 'react'
import NativeAppDemo from './NativeAppDemo'
import { useBenzoDemo } from '../demo/useBenzoDemo'
import { siteCopy as copy, designVariables, Icon, Pill, DownloadLink, Brand } from '../design'

function ContentLink({ destination, children, ...props }) {
  const href = copy.links[destination] ?? destination
  const external = href.startsWith('https://')
  return <a href={href} {...(external ? { target: '_blank', rel: 'noreferrer' } : {})} {...props}>{children}</a>
}

function Masthead() {
  return <header className="bz-width">
    <div className="bz-header">
      <Brand homeLabel={copy.navigation.home} />
      <nav aria-label="Main navigation">
        <a href="#preview">{copy.navigation.explore}</a>
        <ContentLink destination="privacy">{copy.navigation.privacy}</ContentLink>
        <ContentLink className="bz-github" destination="repository">
          {copy.navigation.github}<Icon name="out" size={14} />
        </ContentLink>
      </nav>
    </div>
    <div className="bz-band">
      <span><Pill />{copy.hero.context}</span>
      <span>{copy.hero.openSource}<span aria-hidden="true">✳</span>{copy.hero.platform}</span>
    </div>
  </header>
}

function Install() {
  const install = copy.gettingStarted
  return <section className="bz-install bz-width" id="getting-started" aria-labelledby="start-title">
    <div>
      <h2 id="start-title">{install.title}</h2>
      <ol className="bz-steps">
        {install.steps.map(step => <li key={step.title}>
          <h3>{step.title}</h3>
          <p>{step.body}</p>
        </li>)}
      </ol>
      <ContentLink className="bz-link" destination="setup">{install.guide}<Icon name="out" size={16} /></ContentLink>
    </div>
    <figure>
      <img src="/first-launch.png" alt={install.imageAlt} width="700" height="956" loading="lazy" />
      <figcaption>{install.caption}</figcaption>
    </figure>
  </section>
}

function BeforeInstall() {
  const trust = copy.trust
  return <section id="before-install" className="bz-trust bz-width" aria-labelledby="trust-title">
    <div>
      <h2 id="trust-title">{trust.title}</h2>
      <p>{trust.introduction}</p>
      <ContentLink className="bz-link" destination="repository">{trust.source}<Icon name="out" size={16} /></ContentLink>
    </div>
    <div>
      {trust.questions.map(item => <details key={item.question}>
        <summary>{item.question}<Icon name="plus" size={18} /></summary>
        <p>{item.answer}</p>
        {item.link && <ContentLink className="bz-link" destination={item.destination}>
          {item.link}<Icon name="out" size={15} />
        </ContentLink>}
      </details>)}
    </div>
  </section>
}

function Footer() {
  return <footer className="bz-footer">
    <div className="bz-width">
      <div className="bz-final">
        <p>{copy.footer.tagline}</p>
        <div>
          <DownloadLink />
          <p className="bz-hint">{copy.download.shortNote}</p>
        </div>
      </div>
      <div className="bz-colophon">
        <Brand homeLabel={copy.navigation.home} />
        <nav aria-label="Footer">
          <a href="#getting-started">{copy.gettingStarted.title}</a>
          <a href="#before-install">{copy.footer.faq}</a>
          <ContentLink destination="repository">{copy.footer.source}</ContentLink>
          <ContentLink destination="help">{copy.footer.help}</ContentLink>
          <ContentLink destination="contact">{copy.footer.contact}</ContentLink>
          <ContentLink destination="privacy">{copy.navigation.privacy}</ContentLink>
        </nav>
      </div>
    </div>
  </footer>
}

export default function BenzoLanding() {
  const [demo, dispatch] = useBenzoDemo()
  const active = demo.phase === 'activeVerified' && demo.running
  const preview = useRef(null)

  function showExample(type) {
    dispatch({ type })
    preview.current.focus({ preventScroll: true })
    preview.current.scrollIntoView?.({ block: 'start' })
  }

  return <div className="benzo-site" style={designVariables(active)} data-benzo-active={active}>
    <a className="bz-skip" href="#main">{copy.navigation.skip}</a>
    <Masthead />
    <main id="main">
      <section className="bz-hero bz-width" aria-labelledby="hero-title">
        <div className="bz-poster">
          <h1 id="hero-title">{copy.hero.headline[0]} <br />{copy.hero.headline[1]}</h1>
          <img src="/night-shift.webp" alt={copy.hero.imageAlt} width="1448" height="1086" fetchPriority="high" />
        </div>
        <div className="bz-intro">
          <div className="bz-copy">
            <p className="bz-lead">{copy.hero.lead}</p>
            <div className="bz-actions">
              <DownloadLink />
              <a href="#preview">{copy.hero.secondary}<Icon name="down" size={16} /></a>
            </div>
            <p className="bz-hint">{copy.download.details}</p>
          </div>
          <div id="preview" ref={preview} tabIndex={-1} role="region" aria-labelledby="demo-title">
            <h2 className="bz-screen-reader" id="demo-title">{copy.navigation.explore}</h2>
            <NativeAppDemo state={demo} dispatch={dispatch} />
          </div>
        </div>
      </section>
      <section className="bz-examples bz-width" id="why-benzo" aria-labelledby="example-title">
        <div>
          <h2 id="example-title">{copy.examples.title}</h2>
          <p>{copy.examples.introduction}</p>
          <p>{copy.examples.availability}</p>
        </div>
        <div className="bz-moments" id="states" role="group" aria-labelledby="example-title">
          {copy.examples.moments.map(({ label, type }) =>
            <button key={type} aria-controls="preview" onClick={() => showExample(type)}>
              {label}<Icon name="arrow" size={18} />
            </button>)}
        </div>
      </section>
      <div className="bz-guide">
        <Install />
        <BeforeInstall />
      </div>
    </main>
    <Footer />
  </div>
}
