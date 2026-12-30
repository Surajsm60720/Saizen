import { beforeEach, describe, expect, test } from 'bun:test'
import {
  createMemoryBindings,
  installHost,
  resetHostForTests
} from '../../src/host/install'

describe('host storage', () => {
  beforeEach(() => {
    resetHostForTests()
    installHost(createMemoryBindings())
  })

  test('localStorage persists values through the injected store', () => {
    localStorage.setItem('saizen:watch-settings', '{"autoplayNext":true}')
    expect(localStorage.getItem('saizen:watch-settings')).toBe('{"autoplayNext":true}')
    expect(localStorage.length).toBe(1)
    expect(localStorage.key(0)).toBe('saizen:watch-settings')
    localStorage.removeItem('saizen:watch-settings')
    expect(localStorage.getItem('saizen:watch-settings')).toBeNull()
  })

  test('sessionStorage stays in memory and is independent of localStorage', () => {
    localStorage.setItem('disk', '1')
    sessionStorage.setItem('session', '2')
    expect(localStorage.getItem('session')).toBeNull()
    expect(sessionStorage.getItem('disk')).toBeNull()
    expect(sessionStorage.getItem('session')).toBe('2')
    sessionStorage.clear()
    expect(sessionStorage.getItem('session')).toBeNull()
    expect(localStorage.getItem('disk')).toBe('1')
  })

  test('reinstalling the host with the same store keeps localStorage values', () => {
    const bindings = createMemoryBindings()
    resetHostForTests()
    installHost(bindings)
    localStorage.setItem('saizen:appearance', '{"hue":41}')
    resetHostForTests()
    installHost(bindings)
    expect(localStorage.getItem('saizen:appearance')).toBe('{"hue":41}')
    expect(sessionStorage.getItem('saizen:appearance')).toBeNull()
  })
})
