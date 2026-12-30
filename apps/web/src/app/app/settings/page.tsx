'use client'

import { useEffect, useRef, useState } from 'react'
import Link from 'next/link'
import { toast } from 'sonner'
import { PageHeader, SettingsGroup, SettingsRow } from '@/components/saizen'
import { Badge } from '@/components/ui/badge'
import { Button } from '@/components/ui/button'
import { Switch } from '@/components/ui/switch'
import { Blocks, ChevronRight, Download, Palette, Shield, History, SlidersHorizontal, UserRound } from 'lucide-react'
import {
  getWatchSettings,
  setWatchSettings,
  type WatchSettings
} from '@/lib/watch/settings'
import { getDownloadSettings, setDownloadSettings } from '@/lib/downloads/settings'
import type { DownloadQuality } from '@saizen/shared'
import {
  connectAnilist,
  connectMal,
  disconnectAnilist,
  disconnectMal,
  getOAuthCredentials,
  clearOAuthCredentialOverrides,
  isAnilistConnected,
  isMalConnected
} from '@/lib/auth'
import {
  isIncognitoMode,
  setIncognitoMode,
  subscribeIncognitoMode
} from '@/lib/privacy/incognito'
import {
  isAdultModeOn,
  subscribeAdultMode
} from '@/lib/privacy/adult'
import { clearViewerListCache, fetchViewerAnimeList } from '@/lib/anilist'
import { chooseFolder, disconnectFolder, isFolderConnected, syncHistory } from '@/lib/watch/deviceSync'
import { flushPendingListSync } from '@/lib/watch/progress'
import getNative from '@/lib/native'
import { whenBridgeReady } from '@/lib/native/ready'
import { APP_VERSION_LABEL } from '@/lib/version'
import { rememberCurrentScroll } from '@/lib/nav/scrollMemory'
import { subscribeAuthChanged } from '@/lib/auth/tokens'

export default function SettingsPage() {
  const [settings, setSettings] = useState<WatchSettings>(() => getWatchSettings())
  const [anilistOn, setAnilistOn] = useState(false)
  const [malOn, setMalOn] = useState(false)
  const [busy, setBusy] = useState<'anilist' | 'mal' | 'refresh' | null>(null)
  const [isApp, setIsApp] = useState(false)
  const [creds, setCreds] = useState(() => getOAuthCredentials())
  const [quality, setQuality] = useState<DownloadQuality>('1080p')
  const [incognito, setIncognito] = useState(false)
  const [adultMode, setAdultModeState] = useState(false)
  const day0PressTimer = useRef<ReturnType<typeof setTimeout> | null>(null)
  const canAnilist = Boolean(creds.anilistClientId)
  const canMal = Boolean(creds.malClientId)

  useEffect(() => {
    clearOAuthCredentialOverrides()
    setCreds(getOAuthCredentials())
    setSettings(getWatchSettings())
    const d = getDownloadSettings()
    setQuality(d.preferredQuality)
    setIncognito(isIncognitoMode())
    setAdultModeState(isAdultModeOn())

    const refreshAuth = () => {
      void whenBridgeReady().then(async () => {
        setIsApp(getNative().isApp)
        const [a, m] = await Promise.all([isAnilistConnected(), isMalConnected()])
        setAnilistOn(a)
        setMalOn(m)
      })
    }
    refreshAuth()
    const unsubAuth = subscribeAuthChanged(refreshAuth)
    const unsubIncognito = subscribeIncognitoMode(setIncognito)
    const unsubAdult = subscribeAdultMode(setAdultModeState)
    return () => {
      unsubAuth()
      unsubIncognito()
      unsubAdult()
    }
  }, [])

  function patch(next: Partial<WatchSettings>) {
    setSettings(setWatchSettings(next))
  }

  async function onConnectAnilist() {
    setBusy('anilist')
    try {
      await connectAnilist()
      setAnilistOn(true)
      toast.success('Signed in with AniList — list synced')
    } catch (e) {
      toast.error(e instanceof Error ? e.message : String(e))
    } finally {
      setBusy(null)
    }
  }

  async function onDisconnectAnilist() {
    await disconnectAnilist()
    setAnilistOn(false)
    toast.message('AniList signed out')
  }

  async function onConnectMal() {
    setBusy('mal')
    try {
      await connectMal()
      setMalOn(true)
      toast.success('Signed in with MyAnimeList')
    } catch (e) {
      toast.error(e instanceof Error ? e.message : String(e))
    } finally {
      setBusy(null)
    }
  }

  async function onDisconnectMal() {
    await disconnectMal()
    setMalOn(false)
    toast.message('MyAnimeList signed out')
  }

  async function onRefreshListSync() {
    setBusy('refresh')
    try {
      if (!(await isAnilistConnected())) {
        throw new Error('Sign in with AniList first')
      }
      clearViewerListCache()
      await fetchViewerAnimeList(
        ['CURRENT', 'REPEATING', 'COMPLETED', 'PAUSED', 'PLANNING'],
        { force: true }
      )
      const { refreshHomePersonalization } = await import('@/lib/home/personalize')
      await refreshHomePersonalization({ force: false })
      await flushPendingListSync()
      toast.success('Pulled AniList progress into Saizen')
    } catch (e) {
      toast.error(e instanceof Error ? e.message : String(e))
    } finally {
      setBusy(null)
    }
  }

  function clearDay0Press() {
    if (day0PressTimer.current) {
      clearTimeout(day0PressTimer.current)
      day0PressTimer.current = null
    }
  }

  function startDay0Press() {
    clearDay0Press()
    day0PressTimer.current = setTimeout(() => {
      day0PressTimer.current = null
      void runDay0Spike()
    }, 900)
  }

  async function runDay0Spike() {
    try {
      const native = getNative()
      if (!native.runModuleDay0Spike) {
        throw new Error('Day 0 spike is only available in a DEBUG iOS build')
      }
      const result = await native.runModuleDay0Spike()
      toast.success(`Day 0 spike started: ${result.moduleId}`)
    } catch (e) {
      toast.error(e instanceof Error ? e.message : String(e))
    }
  }

  return (
    <>
      <PageHeader title="Settings" dense />
      <div className="space-y-6">
        <SettingsGroup>
          <SettingsRow
            label="Incognito"
            hint={incognito ? 'History and list sync paused' : 'Pause history and list sync'}
          >
            <Switch
              checked={incognito}
              onCheckedChange={(v) => {
                if (!v && incognito) {
                  const ok = window.confirm(
                    'Leave Incognito Mode? Session resume will be cleared. Downloads stay in your folder.'
                  )
                  if (!ok) return
                }
                setIncognito(setIncognitoMode(v))
              }}
              aria-label="Incognito Mode"
            />
          </SettingsRow>
          <details className="group border-t border-border/60">
            <summary className="flex min-h-12 cursor-pointer list-none items-center gap-3 text-[15px] [&::-webkit-details-marker]:hidden">
              <UserRound className="size-4 text-muted-foreground" />
              Accounts &amp; sync
              <span className="ml-auto text-meta">
                {[anilistOn && 'AniList', malOn && 'MAL'].filter(Boolean).join(' · ') || 'Signed out'}
              </span>
              <ChevronRight className="size-4 text-muted-foreground group-open:rotate-90" />
            </summary>
            <SettingsGroup description={!isApp ? 'Sign in from the iOS app.' : undefined}>
              <SettingsRow
                label="AniList"
                hint={anilistOn ? 'Signed in' : !canAnilist ? 'Sign-in unavailable' : undefined}
              >
                {anilistOn ? (
                  <Button size="sm" variant="outline" onClick={() => void onDisconnectAnilist()}>
                    Sign out
                  </Button>
                ) : (
                  <Button
                    size="sm"
                    disabled={busy === 'anilist' || !canAnilist || !isApp}
                    onClick={() => void onConnectAnilist()}
                  >
                    {busy === 'anilist' ? '…' : 'Sign in'}
                  </Button>
                )}
              </SettingsRow>
              <SettingsRow
                label="MyAnimeList"
                hint={malOn ? 'Signed in' : !canMal ? 'Sign-in unavailable' : undefined}
                showSeparator
              >
                {malOn ? (
                  <Button size="sm" variant="outline" onClick={() => void onDisconnectMal()}>
                    Sign out
                  </Button>
                ) : (
                  <Button
                    size="sm"
                    disabled={busy === 'mal' || !canMal || !isApp}
                    onClick={() => void onConnectMal()}
                  >
                    {busy === 'mal' ? '…' : 'Sign in'}
                  </Button>
                )}
              </SettingsRow>
              <SettingsRow
                label="Refresh list sync"
                hint="Update episodes and Home from AniList"
                showSeparator
              >
                <Button
                  size="sm"
                  variant="secondary"
                  disabled={busy === 'refresh' || !anilistOn}
                  onClick={() => void onRefreshListSync()}
                >
                  {busy === 'refresh' ? '…' : 'Refresh'}
                </Button>
              </SettingsRow>
            </SettingsGroup>
          </details>
        </SettingsGroup>

        {isApp && <DeviceSync paused={incognito || adultMode} />}
        <SettingsGroup title="Library">
          <SettingsLink href="/app/downloads/" icon={Download} label="Downloads" hint="Queue and saved episodes" />
          <SettingsLink href="/app/modules/" icon={Blocks} label="Modules" hint="Streaming sources" />
        </SettingsGroup>

        <SettingsGroup title="Preferences">
          <SettingsLink href="/app/appearance/" icon={Palette} label="Appearance" hint="Accent and navigation glass">
            <span className="size-4 rounded-full bg-primary ring-1 ring-border" aria-hidden />
          </SettingsLink>
          <details className="group border-t border-border/60">
            <summary className="flex min-h-12 cursor-pointer list-none items-center gap-3 text-[15px] [&::-webkit-details-marker]:hidden">
              <SlidersHorizontal className="size-4 text-muted-foreground" />
              Playback &amp; progress
              <ChevronRight className="ml-auto size-4 text-muted-foreground group-open:rotate-90" />
            </summary>
            <SettingsGroup>
              <SettingsRow
                label="Auto-skip openings & endings"
                hint="Uses AniSkip timestamps when available"
              >
                <Switch
                  checked={settings.autoSkipOpEd}
                  onCheckedChange={(v) => patch({ autoSkipOpEd: v })}
                  aria-label="Auto-skip openings and endings"
                />
              </SettingsRow>
              <SettingsRow
                label="Gesture seek"
                hint="Double or triple tap either side of the video"
                showSeparator
              >
                <Switch
                  checked={settings.gestureSeekEnabled}
                  onCheckedChange={(v) => patch({ gestureSeekEnabled: v })}
                  aria-label="Gesture seek"
                />
              </SettingsRow>
              <SettingsRow
                label="Double-tap seek"
                hint={`${settings.doubleTapSeekSec}s`}
                showSeparator
              >
                <input
                  type="range"
                  min={5}
                  max={30}
                  step={1}
                  value={settings.doubleTapSeekSec}
                  onChange={(e) => patch({ doubleTapSeekSec: Number(e.target.value) })}
                  disabled={!settings.gestureSeekEnabled}
                  className="w-28 accent-[var(--primary)] disabled:opacity-40"
                  aria-label="Double-tap seek seconds"
                />
              </SettingsRow>
              <SettingsRow
                label="Triple-tap seek"
                hint={settings.tripleTapSeekSec === 0 ? 'Off' : `${settings.tripleTapSeekSec}s`}
                showSeparator
              >
                <input
                  type="range"
                  min={0}
                  max={90}
                  step={10}
                  value={settings.tripleTapSeekSec}
                  onChange={(e) => patch({ tripleTapSeekSec: Number(e.target.value) })}
                  disabled={!settings.gestureSeekEnabled}
                  className="w-28 accent-[var(--primary)] disabled:opacity-40"
                  aria-label="Triple-tap seek seconds"
                />
              </SettingsRow>
              <SettingsRow
                label="Autoplay next"
                hint="Play the next episode after 5 seconds"
                showSeparator
              >
                <Switch
                  checked={settings.autoplayNext}
                  onCheckedChange={(v) => patch({ autoplayNext: v })}
                  aria-label="Autoplay next episode"
                />
              </SettingsRow>
              <SettingsRow label="Low data" hint="Prefer smaller streams on slow connections" showSeparator>
                <Switch checked={settings.lowData} onCheckedChange={lowData => patch({ lowData })} aria-label="Low data" />
              </SettingsRow>
              <SettingsRow label="Buffer ahead" hint="Load more video for gaps in coverage" showSeparator>
                <Switch checked={settings.bufferAhead} onCheckedChange={bufferAhead => patch({ bufferAhead })} aria-label="Buffer ahead" />
              </SettingsRow>
              <SettingsRow label="Default quality" hint="For streaming and downloads" showSeparator>
                <select
                  value={quality}
                  onChange={(e) => {
                    const q = e.target.value as DownloadQuality
                    setQuality(q)
                    setDownloadSettings({ preferredQuality: q })
                  }}
                  className="h-11 rounded-lg border border-border/60 bg-background px-2.5 py-1 text-base"
                  aria-label="Default quality"
                >
                  {(['2160p', '1080p', '720p', '480p'] as const).map((q) => (
                    <option key={q} value={q}>
                      {q}
                    </option>
                  ))}
                </select>
              </SettingsRow>

              <SettingsRow label="Continue watching" showSeparator hint="Show on Home">
                <Switch
                  checked={settings.continueWatchingEnabled}
                  onCheckedChange={(v) => patch({ continueWatchingEnabled: v })}
                  aria-label="Continue watching"
                />
              </SettingsRow>
              <SettingsRow
                label="Mark watched at"
                hint="Update connected lists at this point"
                showSeparator
              >
                <div className="flex items-center gap-2">
                  <input
                    type="range"
                    min={70}
                    max={100}
                    step={5}
                    value={settings.markWatchedAtPercent}
                    onChange={(e) =>
                      patch({ markWatchedAtPercent: Number(e.target.value) })
                    }
                    className="w-28 accent-[var(--primary)]"
                    aria-label="Mark watched percentage"
                  />
                  <span className="w-10 text-right text-sm tabular-nums text-muted-foreground">
                    {settings.markWatchedAtPercent}%
                  </span>
                </div>
              </SettingsRow>
            </SettingsGroup>
          </details>
          <SettingsLink href="/app/adult/settings/" icon={Shield} label="Adult content">
            <span className="text-meta">{adultMode ? 'On' : 'Off'}</span>
          </SettingsLink>
        </SettingsGroup>

        <SettingsGroup title="About">
          <div className="flex items-center justify-between gap-3">
            <SettingsLink href="/app/changelog/" icon={History} label="Changelog" />
            <Badge
              variant="secondary"
              onPointerDown={startDay0Press}
              onPointerUp={clearDay0Press}
              onPointerCancel={clearDay0Press}
              onPointerLeave={clearDay0Press}
              title="Long-press in DEBUG builds to run the Day 0 module spike"
            >
              {APP_VERSION_LABEL}
            </Badge>
          </div>
        </SettingsGroup>
      </div>
    </>
  )
}

function SettingsLink({
  href,
  label,
  icon: Icon,
  hint,
  children
}: {
  href: string
  label: string
  icon: typeof ChevronRight
  hint?: string
  children?: React.ReactNode
}) {
  return (
    <Link
      href={href}
      scroll={false}
      onClick={() => rememberCurrentScroll()}
      className="flex min-h-12 flex-1 items-center gap-3 border-t border-border/60 py-2.5 text-[15px] first:border-t-0 hover:bg-muted/40"
    >
      <Icon className="size-4 shrink-0 text-muted-foreground" />
      <span className="min-w-0 flex-1">
        {label}
        {hint ? <span className="text-meta mt-0.5 block">{hint}</span> : null}
      </span>
      {children}
      <ChevronRight className="size-4 text-muted-foreground" />
    </Link>
  )
}

function DeviceSync({ paused }: { paused: boolean }) {
  const [connected, setConnected] = useState(isFolderConnected)
  const [working, setWorking] = useState(false)

  async function run(action: () => Promise<void>) {
    setWorking(true)
    try {
      await action()
      if (action === syncHistory && isFolderConnected()) toast.success('History synced')
    } catch {
      toast.error('Couldn’t sync. Check the shared folder.')
    } finally {
      setConnected(isFolderConnected())
      setWorking(false)
    }
  }

  return (
    <SettingsGroup title="Device sync">
      <SettingsRow label="Watch history" hint={paused ? 'Paused in Incognito and Adult Mode' :
        connected ? 'Synced when you open Saizen' : 'Choose the same folder on your Mac and iPhone'}>
        <Button disabled={paused || working} onClick={() => void run(connected ? syncHistory : chooseFolder)}>
          {working ? 'Syncing…' : connected ? 'Sync now' : 'Choose folder'}
        </Button>
      </SettingsRow>
      {connected && <Button variant="ghost" disabled={working} onClick={() => void run(disconnectFolder)}>
        Disconnect folder
      </Button>}
    </SettingsGroup>
  )
}
