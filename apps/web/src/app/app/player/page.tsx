'use client'

import { useEffect, useState } from 'react'
import { useRouter } from 'next/navigation'
import type { SkipTimes } from '@saizen/shared'
import { CirclePlay } from 'lucide-react'
import { Button } from '@/components/ui/button'
import { VideoPlayer } from './VideoPlayer'
import { getWatchSettings } from '@/lib/watch/settings'
import { dispatchPlayerAction } from '@/lib/watch/playerActions'

type LastStream = {
  url: string
  title: string
  episode: number
  anilistId?: number
  idMal?: number | null
  totalEpisodes?: number | null
  resolution?: string
  sourceLabel?: string
  skipTimes?: SkipTimes | null
  autoSkipOpEd?: boolean
  gestureSeekEnabled?: boolean
  doubleTapSeekSec?: number
  tripleTapSeekSec?: number
  autoplayNext?: boolean
  hasNextEpisode?: boolean
}

export default function PlayerPage() {
  const router = useRouter()
  const [stream, setStream] = useState<LastStream | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    try {
      const raw = sessionStorage.getItem('saizen:lastStream')
      if (!raw) {
        setError('Choose an episode to see available sources.')
        return
      }
      const data = JSON.parse(raw) as LastStream
      if (!data?.url) {
        setError('Choose an episode to see available sources.')
        return
      }
      const settings = getWatchSettings()
      setStream({
        ...data,
        autoSkipOpEd: data.autoSkipOpEd ?? settings.autoSkipOpEd,
        gestureSeekEnabled: data.gestureSeekEnabled ?? settings.gestureSeekEnabled,
        doubleTapSeekSec: data.doubleTapSeekSec ?? settings.doubleTapSeekSec,
        tripleTapSeekSec: data.tripleTapSeekSec ?? settings.tripleTapSeekSec,
        autoplayNext: data.autoplayNext ?? settings.autoplayNext
      })
    } catch {
      setError('This stream is no longer available. Choose an episode to try again.')
    }
  }, [])

  function goAnime(action: 'nextEpisode' | 'changeSource') {
    if (!stream?.anilistId) {
      router.replace('/')
      return
    }
    dispatchPlayerAction({
      action,
      anilistId: stream.anilistId,
      episode: stream.episode
    })
    router.replace(`/app/anime/?id=${stream.anilistId}`, { scroll: false })
  }

  return (
    <div className="min-h-dvh bg-background">
      {error ? (
        <div className="mx-auto flex min-h-[85dvh] max-w-sm flex-col items-center justify-center gap-3 px-6 text-center">
          <CirclePlay aria-hidden className="size-9 text-primary" />
          <h1 className="text-page-title">Nothing queued</h1>
          <p className="text-sm text-muted-foreground" role="status">{error}</p>
          <Button className="mt-2 min-h-11 w-full" onClick={() => router.replace('/app/search/')}>
            Find anime
          </Button>
          <Button variant="ghost" className="min-h-11" onClick={() => router.replace('/')}>
            Return home
          </Button>
        </div>
      ) : stream?.url ? (
        <VideoPlayer
          src={stream.url}
          title={stream.title}
          anilistId={stream.anilistId || undefined}
          episode={stream.episode || undefined}
          idMal={stream.idMal}
          totalEpisodes={stream.totalEpisodes}
          resolution={stream.resolution}
          sourceLabel={stream.sourceLabel}
          skipTimes={stream.skipTimes}
          autoSkipOpEd={stream.autoSkipOpEd}
          gestureSeekEnabled={stream.gestureSeekEnabled}
          doubleTapSeekSec={stream.doubleTapSeekSec}
          tripleTapSeekSec={stream.tripleTapSeekSec}
          autoplayNext={stream.autoplayNext}
          hasNextEpisode={stream.hasNextEpisode}
          onBack={() => {
            if (stream.anilistId) {
              router.replace(`/app/anime/?id=${stream.anilistId}`, { scroll: false })
            } else {
              router.replace('/')
            }
          }}
          onChangeSource={stream.anilistId ? () => goAnime('changeSource') : undefined}
          onNextEpisode={() => goAnime('nextEpisode')}
        />
      ) : null}
    </div>
  )
}
