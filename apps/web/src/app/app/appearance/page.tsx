'use client'

import { useEffect, useState } from 'react'
import Link from 'next/link'
import { peekHomeRails, displayTitle, type AnimeMedia } from '@/lib/anilist'
import { ChevronLeft, Play } from 'lucide-react'
import { AccentPicker, PageHeader, SettingsGroup, SettingsRow } from '@/components/saizen'
import { Button } from '@/components/ui/button'
import { Slider } from '@/components/ui/slider'
import { Switch } from '@/components/ui/switch'
import {
  DEFAULT_APPEARANCE,
  getAppearance,
  resetAppearance,
  setAppearance,
  type AppearanceState
} from '@/lib/theme/appearance'

export default function AppearancePage() {
  const [appearance, setAppearanceState] = useState<AppearanceState>(DEFAULT_APPEARANCE)
  useEffect(() => setAppearanceState(getAppearance()), [])

  return (
    <>
      <div className="mb-1">
        <Link
          href="/app/settings/"
          className="inline-flex min-h-11 items-center gap-1 text-sm text-muted-foreground transition-colors hover:text-foreground"
        >
          <ChevronLeft className="size-4" />
          Settings
        </Link>
      </div>
      <PageHeader title="Appearance" dense />
      <div className="space-y-5">
        <AppearancePreview />
        <SettingsGroup title="Accent">
          <AccentPicker
            value={appearance}
            onChange={(patch) => setAppearanceState(setAppearance(patch))}
          />
        </SettingsGroup>

        <SettingsGroup title="Navigation bar">
          <div className="space-y-2 py-1">
            <div className="flex items-baseline justify-between gap-3">
              <span className="text-sm font-medium">Transparency</span>
              <span className="tabular-nums text-xs text-muted-foreground">
                {appearance.glass}%
              </span>
            </div>
            <Slider
              min={0}
              max={100}
              step={1}
              value={[appearance.glass]}
              onValueChange={(v) => {
                const next = Array.isArray(v) ? v[0] : v
                if (typeof next !== 'number') return
                setAppearanceState(setAppearance({ glass: next }))
              }}
              aria-label="Chrome transparency"
              className="h-11 w-full"
            />
            <div className="flex justify-between text-xs text-muted-foreground">
              <span>Solid</span>
              <span>Clear</span>
            </div>
          </div>
          <SettingsRow
            label="Frosted"
            hint="Blur artwork behind the controls"
            showSeparator
          >
            <Switch
              checked={appearance.frosted}
              onCheckedChange={(v) => setAppearanceState(setAppearance({ frosted: v }))}
              aria-label="Frosted glass"
            />
          </SettingsRow>
        </SettingsGroup>

        <Button
          variant="ghost"
          className="min-h-11 w-full text-muted-foreground"
          onClick={() => setAppearanceState(resetAppearance())}
        >
          Reset appearance
        </Button>
      </div>
    </>
  )
}

function AppearancePreview() {
  const [sample, setSample] = useState<AnimeMedia | null>(null)
  useEffect(() => {
    const rails = peekHomeRails()
    setSample(rails?.trending[0] ?? rails?.seasonal[0] ?? null)
  }, [])
  const image = sample?.bannerImage || sample?.coverImage?.large
  return (
    <div className="relative flex h-40 items-end overflow-hidden rounded-xl bg-muted" aria-hidden>
      {image ? (
        <img src={image} alt="" className="absolute inset-0 size-full object-cover" />
      ) : null}
      <div className="saizen-top-glass relative flex w-full items-center gap-3 px-4 py-3">
        <div className="min-w-0 flex-1 text-white [text-shadow:0_1px_4px_#000]">
          <p className="truncate text-[15px] font-semibold">{sample ? displayTitle(sample) : 'Saizen'}</p>
          <p className="text-[13px]">Episode 1</p>
        </div>
        <span className="grid size-10 place-items-center rounded-full bg-primary text-primary-foreground">
          <Play className="size-4 fill-current" />
        </span>
      </div>
    </div>
  )
}
