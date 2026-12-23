// @vitest-environment jsdom
import { afterEach, describe, expect, it } from 'vitest'
import { cleanup, fireEvent, render, screen, within } from '@testing-library/react'
import App from '../App'
import { siteCopy } from '../design/siteCopy'

afterEach(cleanup)
const demo = () => within(screen.getByRole('group', { name: siteCopy.demo.name }))
const click = name => fireEvent.click(demo().getByRole('button', { name }))
const switchMaster = () => fireEvent.click(demo().getByRole('switch', { name: /^(Apply selected settings|Restore captured settings)$/ }))
function showExample(name) {
  const examples = within(screen.getByRole('group', { name: siteCopy.examples.title }))
  fireEvent.click(examples.getByRole('button', { name }))
}

function expectPageState(active) {
  const root = document.querySelector('.benzo-site')
  expect(root.dataset.benzoActive).toBe(String(active))
  expect(root.style.getPropertyValue('--band-accent')).toBe(root.style.getPropertyValue(active ? '--rose' : '--ink'))
  expect(root.style.getPropertyValue('--cover')).toBe('#f3acc5')
}

describe('shared page and app state', () => {
  it('opens the report without applying settings and preserves choices through apply and restore', () => {
    render(<App />)
    expectPageState(false)
    expect(demo().getByText('Lid opened')).toBeTruthy()
    click('Power settings')
    expect(demo().getByRole('switch', { name: 'Apply selected settings' }).getAttribute('aria-checked')).toBe('false')
    expect(demo().getByRole('checkbox', { name: 'Hibernate Mode' }).disabled).toBe(true)
    const keepAlive = () => demo().getByRole('checkbox', { name: 'Disable TCP Keep-Alive' })
    expect(keepAlive().disabled).toBe(false)
    fireEvent.click(keepAlive())
    click('Apply selected settings')
    expectPageState(true)
    expect(demo().getByText('Changes on AC power')).toBeTruthy()
    expect(demo().queryByRole('checkbox')).toBeNull()
    switchMaster()
    expectPageState(false)
    expect(keepAlive().getAttribute('aria-checked')).toBe('true')
  })

  it('keeps setup, restore, sleep, quit, and restart synchronized with the page', () => {
    render(<App />)
    showExample('First launch')
    expectPageState(false)
    expect(demo().getByRole('button', { name: 'View diagnostics' })).toBeTruthy()
    click('Power settings')
    expect(demo().getByRole('switch', { name: 'Apply selected settings' }).disabled).toBe(true)
    click('Back')
    click('Review power access')
    click('Set up power access')
    click('Done')
    click('Power settings')
    expectPageState(false)
    switchMaster()
    expectPageState(true)
    click('Restore settings')
    expectPageState(false)
    expect(demo().queryByRole('button', { name: 'Sleep now' })).toBeNull()
    switchMaster()
    click('More options')
    click('Quit Benzo')
    expectPageState(false)
    fireEvent.click(demo().getAllByRole('button', { name: /Restart demo/ })[0])
    expectPageState(false)
    expect(demo().getByRole('button', { name: 'Open diagnostics' })).toBeTruthy()
  })

  it('switches the same preview between examples and resets it to the original report', async () => {
    render(<App />)
    showExample('Sleep timer')
    expectPageState(true)
    expect(demo().getByRole('button', { name: 'Cancel timer' })).toBeTruthy()
    showExample('Recovery')
    expectPageState(false)
    expect(demo().getByRole('button', { name: 'Keep current value' })).toBeTruthy()
    showExample('Unpaired wake')
    expect(demo().getByText('No matching wake reported.')).toBeTruthy()
    expect(demo().getByText('No paired wake')).toBeTruthy()
    click('Open diagnostics')
    expect(await demo().findByText('Sleep not paired in this report')).toBeTruthy()
    click('Reset demo')
    expect(demo().getByText('Lid opened')).toBeTruthy()
    expect(demo().queryByText('Sleep not paired in this report')).toBeNull()
  })

  it('uses public release, contact and privacy destinations and valid page targets', () => {
    render(<App />)
    expect(screen.getByRole('heading', { level: 1, name: 'Let your Mac sleep.' })).toBeTruthy()
    expect(screen.getByText('Sleep controls for Mac')).toBeTruthy()
    expect(screen.getByText(/Turn off Power Nap or network wake from your menu bar/)).toBeTruthy()
    expect(screen.getByRole('region', { name: 'Explore the app' }).id).toBe('preview')
    const downloads = screen.getAllByRole('link', { name: 'Get Benzo for Mac' })
    expect(downloads).toHaveLength(2)
    for (const link of downloads) expect(link.getAttribute('href')).toBe(siteCopy.links.releases)
    for (const link of screen.getAllByRole('link', { name: 'Privacy' })) {
      expect(link.getAttribute('href')).toBe(siteCopy.links.privacy)
    }
    for (const anchor of document.querySelectorAll('a[href^="#"]')) {
      expect(document.getElementById(anchor.hash.slice(1))).toBeTruthy()
    }
    expect(screen.getByText('Built because I wanted my Mac to sleep when I do.')).toBeTruthy()
    expect(screen.getByRole('link', { name: 'Contact' }).getAttribute('href')).toBe('mailto:contact@benzo.work')
    expect(screen.queryByText('Draft 02 · Design preview')).toBeNull()
    expect(screen.queryByRole('link', { name: /Compare original/ })).toBeNull()
    expect(document.querySelector('meta[name="robots"]')).toBeNull()
  })

  it('routes installation and recovery to the relevant sections of the guide', () => {
    render(<App />)
    const guide = 'https://github.com/chrisrogers37/benzo/blob/main/README.md'
    const destination = name => screen.getByRole('link', { name }).getAttribute('href')
    expect(destination('Read the installation guide')).toBe(`${guide}#install`)
    fireEvent.click(screen.getByText('Why does Benzo need administrator access?'))
    expect(destination('Read the setup documentation')).toBe(`${guide}#install`)
    fireEvent.click(screen.getByText('Does quitting restore my settings?'))
    expect(destination('Read the recovery and removal guide')).toBe(`${guide}#recovery-and-removal`)
    expect(destination('Help & feedback')).toBe('https://github.com/chrisrogers37/benzo/issues')
  })

  it('distinguishes simulated controls from native setup and unavailable sleep features', () => {
    render(<App />)
    expect(screen.getByText(/v0.4.0 on GitHub/)).toBeTruthy()
    expect(screen.getByText(/Setup asks for administrator approval once for the account/)).toBeTruthy()
    expect(screen.getByText(/Apple hasn’t notarized this build/)).toBeTruthy()
    const install = within(screen.getByRole('region', { name: 'Install Benzo' }))
    expect(install.getByRole('heading', { name: 'Get v0.4.0 from GitHub.' })).toBeTruthy()
    expect(install.getByText(/Open Benzo Development.*Diagnostics/)).toBeTruthy()
    expect(install.getByText(/Manage Power Access.*Expand Options/)).toBeTruthy()
    expect(install.getByText('v0.5.0 preview · Sample data')).toBeTruthy()
    expect(screen.getByText(/The demo previews v0\.5\.0.*v0\.4\.0 download has Sleep Now disabled.*timer.*sleep recap.*Awake now/)).toBeTruthy()
    fireEvent.click(demo().getByText('About this demo'))
    expect(demo().getByText(/controls demonstrate Benzo’s apply-and-restore workflow/)).toBeTruthy()
    expect(demo().getByText(siteCopy.demo.title)).toBeTruthy()
    expect(screen.queryByText('Check sleep blockers')).toBeNull()
  })
})
