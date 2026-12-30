'use client'

import Link from 'next/link'
import { usePathname, useRouter } from 'next/navigation'
import { useEffect, useRef, useState } from 'react'
import { Download, Search } from 'lucide-react'
import { installSaizenBridge } from '@/lib/native/bridge'
import { refreshNative } from '@/lib/native'
import { syncHistory } from '@/lib/watch/deviceSync'
import { flushPendingListSync } from '@/lib/watch/progress'
import { markBridgeReady } from '@/lib/native/ready'
import { hydrateTokenMirrors, scrubLegacyCredentialSecrets, clearOAuthCredentialOverrides } from '@/lib/auth'
import { GlassTabBar, getGlassTabItems } from '@/components/saizen/GlassTabBar'
import { CatalogFallbackBanner } from '@/components/saizen/CatalogFallbackBanner'
import { PaneErrorBoundary } from '@/components/saizen/PaneErrorBoundary'
import { Toaster } from '@/components/ui/sonner'
import { cn } from '@/lib/utils'
import { applyAppearance } from '@/lib/theme/appearance'
import { initDownloadStore } from '@/lib/downloads/store'
import { setDownloadSettings } from '@/lib/downloads/settings'
import {
  noteScrollY,
  rememberCurrentScroll,
  restoreScroll,
  scrollKey,
  setScroll,
  takeLastKnownScroll
} from '@/lib/nav/scrollMemory'
import {
  isIncognitoMode,
  subscribeIncognitoMode
} from '@/lib/privacy/incognito'
import { isAdultModeOn, subscribeAdultMode } from '@/lib/privacy/adult'
import HomePage from './page'
import SearchPage from './app/search/page'
import SchedulePage from './app/schedule/page'
import SettingsPage from './app/settings/page'

export function AppShell({ children }: { children: React.ReactNode }) {
  const pathname = usePathname()
  const router = useRouter()
  const [visited, setVisited] = useState(() => new Set([pathname]))
  useEffect(() => {
    setVisited(current => current.has(pathname) ? current : new Set([...current, pathname]))
  }, [pathname])
  const [adultMode, setAdultMode] = useState(false)
  const desktopNav = getGlassTabItems(adultMode).map((item) => ({
    href: item.href,
    label: item.label === 'More' ? 'Settings' : item.label,
    match: item.match
  }))
  const isPlayer = pathname.startsWith('/app/player')
  const isHome = pathname === '/'
  const isSearch = pathname.startsWith('/app/search')
  const isSchedule = pathname.startsWith('/app/schedule')
  const isSettings = pathname.startsWith('/app/settings')
  const isAnime = pathname.startsWith('/app/anime')
  const isAdultHome = pathname === '/app/adult' || pathname === '/app/adult/'
  const isAdultTitle = pathname.startsWith('/app/adult/title')
  const keepAliveRoute = isHome || isSearch || isSchedule || isSettings
  const hideBottomNav = isPlayer || isAnime || isAdultTitle
  /** Brand/chrome header only on Home + anime — elsewhere it fights page titles / back links. */
  const immersiveHeader = isHome || isAnime || isAdultHome
  /** Wide / landscape: text tab links without the Saizen wordmark chrome. */
  const showLandscapeNav = !isPlayer && !immersiveHeader
  const [headerFaded, setHeaderFaded] = useState(false)
  const [keyboardOpen, setKeyboardOpen] = useState(false)
  const [incognito, setIncognito] = useState(false)
  const routeKeyRef = useRef(
    typeof window !== 'undefined'
      ? scrollKey(pathname, window.location.search)
      : scrollKey(pathname)
  )

  useEffect(() => {
    const reconnect = () => {
      void flushPendingListSync()
      void syncHistory().catch(() => {})
    }
    const foreground = () => {
      if (document.visibilityState === 'visible') void syncHistory().catch(() => {})
    }
    document.addEventListener('visibilitychange', foreground)
    window.addEventListener('online', reconnect)
    return () => {
      document.removeEventListener('visibilitychange', foreground)
      window.removeEventListener('online', reconnect)
    }
  }, [])

  useEffect(() => {
    applyAppearance()
    void (async () => {
      await installSaizenBridge()
      refreshNative()
      scrubLegacyCredentialSecrets()
      clearOAuthCredentialOverrides()
      await hydrateTokenMirrors()
      markBridgeReady()
      void syncHistory().catch(() => {})
      setDownloadSettings({})
      initDownloadStore()
      if (navigator.onLine) void flushPendingListSync()
    })()
  }, [])

  useEffect(() => {
    setIncognito(isIncognitoMode())
    return subscribeIncognitoMode(setIncognito)
  }, [])

  useEffect(() => {
    setAdultMode(isAdultModeOn())
    return subscribeAdultMode((on) => {
      setAdultMode(on)
      if (!on && pathname.startsWith('/app/adult')) {
        router.replace('/', { scroll: false })
      }
    })
  }, [pathname, router])

  // Hide bottom nav while the soft keyboard is open (iOS visualViewport shrinks).
  useEffect(() => {
    const vv = window.visualViewport
    if (!vv) return
    const update = () => {
      const overlap = Math.max(0, window.innerHeight - vv.height - vv.offsetTop)
      setKeyboardOpen(overlap > 100)
    }
    update()
    vv.addEventListener('resize', update)
    vv.addEventListener('scroll', update)
    return () => {
      vv.removeEventListener('resize', update)
      vv.removeEventListener('scroll', update)
    }
  }, [])

  // Track scroll for the active route; on leave, persist last known Y (not a
  // post-navigation window.scrollY, which Next often resets to 0 first).
  useEffect(() => {
    const key = scrollKey(pathname, window.location.search)
    routeKeyRef.current = key
    noteScrollY(window.scrollY)

    const onScroll = () => {
      const y = window.scrollY
      noteScrollY(y)
      setScroll(key, y)
    }
    window.addEventListener('scroll', onScroll, { passive: true })
    return () => {
      setScroll(key, takeLastKnownScroll())
      window.removeEventListener('scroll', onScroll)
    }
  }, [pathname])

  useEffect(() => {
    const key = scrollKey(pathname, window.location.search)
    routeKeyRef.current = key
    restoreScroll(key)
  }, [pathname])

  useEffect(() => {
    if (!immersiveHeader) {
      setHeaderFaded(false)
      return
    }
    let ticking = false
    const onScroll = () => {
      if (ticking) return
      ticking = true
      window.requestAnimationFrame(() => {
        setHeaderFaded(window.scrollY > (isAnime ? 90 : 56))
        ticking = false
      })
    }
    onScroll()
    window.addEventListener('scroll', onScroll, { passive: true })
    return () => window.removeEventListener('scroll', onScroll)
  }, [pathname, immersiveHeader, isAnime])

  return (
    <div className="flex min-h-dvh flex-col bg-background text-foreground select-none">
      {immersiveHeader ? (
        <header
          className={cn(
            'fixed inset-x-0 top-0 z-40 pt-[var(--safe-top)] transition-opacity duration-300 bg-transparent',
            headerFaded && 'pointer-events-none'
          )}
        >
          <div
            aria-hidden
            className={cn(
              'pointer-events-none absolute inset-x-0 top-0 h-[calc(2.75rem+var(--safe-top))] bg-gradient-to-b from-black/70 via-black/35 to-transparent transition-opacity duration-300',
              headerFaded ? 'opacity-0' : 'opacity-100'
            )}
          />
          <div
            className={cn(
              'relative mx-auto flex h-11 w-full max-w-5xl items-center justify-between px-3.5 transition-all duration-300 sm:h-12 sm:px-5',
              'pl-[max(0.875rem,var(--safe-left))] pr-[max(0.875rem,var(--safe-right))] sm:pl-[max(1.25rem,var(--safe-left))] sm:pr-[max(1.25rem,var(--safe-right))]',
              headerFaded && 'opacity-0 -translate-y-1'
            )}
          >
            <div className="flex min-w-0 items-center gap-2">
              <Link
                href={isAdultHome ? '/app/adult/' : '/'}
                replace
                scroll={false}
                draggable={false}
                onClick={() => rememberCurrentScroll()}
                className="text-brand text-white transition-opacity hover:opacity-95 [text-shadow:0_1px_2px_rgba(0,0,0,0.85),0_0_18px_rgba(0,0,0,0.55)]"
                tabIndex={headerFaded ? -1 : undefined}
              >
                {isAdultHome ? 'Adult' : isAnime ? '‹ Home' : 'Saizen'}
              </Link>
              {incognito ? (
                <span className="rounded-md bg-white/15 px-2 py-0.5 text-[0.65rem] font-semibold uppercase tracking-wide text-white/95 [text-shadow:0_1px_2px_rgba(0,0,0,0.75)]">
                  Incognito
                </span>
              ) : null}
            </div>
            {isHome && (
              <Link href="/app/downloads/" aria-label="Downloads" tabIndex={headerFaded ? -1 : undefined}
                onClick={() => rememberCurrentScroll()}
                className="ml-auto grid size-11 place-items-center rounded-full bg-black/45 text-white backdrop-blur-md">
                <Download className="size-[1.125rem]" />
              </Link>
            )}
            {isAdultHome ? (
              <div className="flex items-center gap-1.5">
                <nav className="hidden items-center gap-1 md:flex" aria-label="Primary">
                  {desktopNav.map((item) => {
                    const active = item.match(pathname)
                    return (
                      <Link
                        key={item.href}
                        href={item.href}
                        replace
                        scroll={false}
                        draggable={false}
                        onClick={() => rememberCurrentScroll()}
                        className={cn(
                          'rounded-lg px-3 py-1.5 text-[0.8125rem] font-medium transition-[color,background-color,transform] duration-200',
                          'active:scale-[0.97]',
                          '[text-shadow:0_1px_2px_rgba(0,0,0,0.75)]',
                          active
                            ? 'bg-white/18 font-bold text-white'
                            : 'text-white/90 hover:bg-white/12 hover:text-white'
                        )}
                      >
                        {item.label}
                      </Link>
                    )
                  })}
                </nav>
                <Link
                  href="/app/adult/search/"
                  replace
                  scroll={false}
                  draggable={false}
                  onClick={() => rememberCurrentScroll()}
                  aria-label="Adult search"
                  tabIndex={headerFaded ? -1 : undefined}
                  className={cn(
                    'flex size-9 items-center justify-center rounded-full text-white transition-[background-color,transform] duration-200',
                    'bg-white/12 hover:bg-white/18 active:scale-[0.96]',
                    '[text-shadow:0_1px_2px_rgba(0,0,0,0.75)]'
                  )}
                >
                  <Search className="size-4" strokeWidth={2.25} />
                </Link>
              </div>
            ) : (
              <nav className="hidden items-center gap-1 md:flex" aria-label="Primary">
                {desktopNav.map((item) => {
                  const active = item.match(pathname)
                  return (
                    <Link
                      key={item.href}
                      href={item.href}
                      replace
                      scroll={false}
                      draggable={false}
                      onClick={() => rememberCurrentScroll()}
                      className={cn(
                        'rounded-lg px-3 py-1.5 text-[0.8125rem] font-medium transition-[color,background-color,transform] duration-200',
                        'active:scale-[0.97]',
                        '[text-shadow:0_1px_2px_rgba(0,0,0,0.75)]',
                        active
                          ? 'bg-white/18 font-bold text-white'
                          : 'text-white/90 hover:bg-white/12 hover:text-white'
                      )}
                    >
                      {item.label}
                    </Link>
                  )
                })}
              </nav>
            )}
          </div>
        </header>
      ) : null}

      {incognito && !immersiveHeader && !isPlayer ? (
        <div
          className="pointer-events-none fixed inset-x-0 top-0 z-40 flex justify-center pt-[max(0.35rem,var(--safe-top))]"
          aria-hidden
        >
          <span className="rounded-full bg-background/80 px-3 py-1 text-[0.65rem] font-semibold uppercase tracking-wide text-foreground/90 ring-1 ring-white/10 backdrop-blur-md">
            Incognito
          </span>
        </div>
      ) : null}

      {showLandscapeNav ? (
        <header className="pointer-events-none fixed inset-x-0 top-0 z-40 hidden pt-[var(--safe-top)] md:block">
          <div className="pointer-events-auto mx-auto flex h-10 w-full max-w-5xl items-center justify-end px-3.5 pl-[max(0.875rem,var(--safe-left))] pr-[max(0.875rem,var(--safe-right))] sm:px-5">
            <nav className="flex items-center gap-1" aria-label="Primary">
              {desktopNav.map((item) => {
                const active = item.match(pathname)
                return (
                  <Link
                    key={item.href}
                    href={item.href}
                    replace
                    scroll={false}
                    draggable={false}
                    onClick={() => rememberCurrentScroll()}
                    className={cn(
                      'rounded-lg px-3 py-1.5 text-[0.8125rem] font-semibold transition-[color,background-color,transform] duration-200',
                      'active:scale-[0.97]',
                      active
                        ? 'bg-white/12 text-foreground'
                        : 'text-foreground/80 hover:bg-white/8 hover:text-foreground'
                    )}
                  >
                    {item.label}
                  </Link>
                )
              })}
            </nav>
          </div>
        </header>
      ) : null}

      <main
        className={cn(
          'mx-auto w-full max-w-5xl flex-1',
          isPlayer
            ? 'max-w-none px-0 py-0'
            : isHome || isAdultHome
              ? 'px-0 pb-[calc(4.5rem+var(--safe-bottom))] md:pb-8'
              : isAnime || isAdultTitle
                ? 'px-3.5 pt-0 pb-[calc(1rem+var(--safe-bottom))] sm:px-5'
                : 'px-3.5 pt-[calc(0.65rem+var(--safe-top))] pb-[calc(4.5rem+var(--safe-bottom))] sm:px-5 md:pt-[calc(2.5rem+var(--safe-top))] md:pb-8'
        )}
      >
        {!isPlayer ? (
          <CatalogFallbackBanner
            className={cn(
              isHome || isAdultHome
                ? 'relative z-50 mb-2 mt-[calc(2.75rem+var(--safe-top))] px-3.5 sm:px-5'
                : isAnime
                  ? 'mb-2 mt-[calc(2.75rem+var(--safe-top))]'
                  : isAdultTitle
                    ? 'mb-2 mt-2'
                    : 'mb-3'
            )}
          />
        ) : null}
        {/* Keep primary tabs mounted so tab switches don't remount / lose scroll */}
        <div
          className={cn(!isHome && 'hidden')}
          aria-hidden={!isHome}
          {...(!isHome ? { inert: true } : {})}
        >
          <PaneErrorBoundary name="Home">
            {isHome || visited.has('/') ? <HomePage /> : null}
          </PaneErrorBoundary>
        </div>
        <div
          className={cn(!isSearch && 'hidden')}
          aria-hidden={!isSearch}
          {...(!isSearch ? { inert: true } : {})}
        >
          <PaneErrorBoundary name="Search">
            {isSearch || [...visited].some(path => path.startsWith('/app/search')) ? <SearchPage /> : null}
          </PaneErrorBoundary>
        </div>
        <div
          className={cn(!isSchedule && 'hidden')}
          aria-hidden={!isSchedule}
          {...(!isSchedule ? { inert: true } : {})}
        >
          <PaneErrorBoundary name="Schedule">
            {isSchedule || [...visited].some(path => path.startsWith('/app/schedule')) ? <SchedulePage /> : null}
          </PaneErrorBoundary>
        </div>
        <div
          className={cn(!isSettings && 'hidden')}
          aria-hidden={!isSettings}
          {...(!isSettings ? { inert: true } : {})}
        >
          <PaneErrorBoundary name="Settings">
            {isSettings || [...visited].some(path => path.startsWith('/app/settings')) ? <SettingsPage /> : null}
          </PaneErrorBoundary>
        </div>
        {!keepAliveRoute ? (
          <PaneErrorBoundary key={pathname} name="Page">
            {children}
          </PaneErrorBoundary>
        ) : null}
      </main>

      <div
        className={cn(
          'pointer-events-none fixed inset-x-0 bottom-0 z-40 flex justify-center bg-gradient-to-t from-background via-background/90 to-transparent px-3 pt-5 md:hidden',
          'pl-[max(0.75rem,var(--safe-left))] pr-[max(0.75rem,var(--safe-right))]',
          'pb-[max(8px,calc(var(--safe-bottom)+4px))]',
          'transition-[transform,opacity] duration-300 ease-out',
          (hideBottomNav || keyboardOpen) && 'translate-y-[120%] opacity-0'
        )}
        aria-hidden={hideBottomNav || keyboardOpen}
      >
        <GlassTabBar
          pathname={pathname}
          hidden={hideBottomNav || keyboardOpen}
        />
      </div>

      <Toaster position="top-center" theme="dark" richColors closeButton />
    </div>
  )
}
