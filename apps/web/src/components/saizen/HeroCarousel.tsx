'use client'

import { useEffect, useState } from 'react'
import Link from 'next/link'
import { usePathname } from 'next/navigation'
import { ChevronRight, Pause, Play } from 'lucide-react'
import { displayTitle, type AnimeMedia } from '@/lib/anilist'
import { cn } from '@/lib/utils'
import { hapticPress } from '@/lib/haptics'
import { rememberCurrentScroll } from '@/lib/nav/scrollMemory'

function shortTitle(title: string, max = 34) {
  const t = title.trim()
  if (t.length <= max) return t
  return `${t.slice(0, Math.max(1, max - 1)).trimEnd()}…`
}

/** Prefer portrait covers — they fill the tall hero with far less crop than banners. */
function heroPosterSrc(media: AnimeMedia): string {
  return (
    media.coverImage?.extraLarge ||
    media.coverImage?.large ||
    media.coverImage?.medium ||
    media.bannerImage ||
    ''
  )
}

export function HeroCarousel({
  items,
  intervalMs = 6500
}: {
  items: AnimeMedia[]
  intervalMs?: number
}) {
  const [paused, setPaused] = useState(false)
  const visible = usePathname() === '/'
  const slides = items.slice(0, 8)
  const [index, setIndex] = useState(0)

  useEffect(() => {
    if (slides.length === 0) {
      setIndex(0)
      return
    }
    setIndex((i) => Math.min(i, slides.length - 1))
  }, [slides.length])

  useEffect(() => {
    if (!visible || slides.length <= 1 || paused || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return
    const id = window.setInterval(() => {
      if (document.hidden) return
      setIndex((i) => (i + 1) % slides.length)
    }, intervalMs)
    return () => window.clearInterval(id)
  }, [slides.length, intervalMs, paused, visible])

  const featured = slides[index] ?? slides[0]
  if (!featured) return null

  const name = shortTitle(displayTitle(featured))

  return (
    <section className="relative overflow-hidden">
      {/* Full-bleed under the fixed header — no letterbox bars */}
      <div className="relative h-[clamp(19rem,43svh,29rem)] w-full sm:h-[clamp(16rem,48svh,26rem)]">
        {slides.map((media, i) => {
          const src = heroPosterSrc(media)
          return (
            <div
              key={media.id}
              className={cn(
                'absolute inset-0 transition-opacity duration-300 ease-[cubic-bezier(0.16,1,0.3,1)] motion-reduce:transition-none',
                i === index ? 'opacity-100' : 'opacity-0'
              )}
              aria-hidden={i !== index}
            >
              {src ? (
                <picture>
                  {media.bannerImage && <source media="(min-width: 640px)" srcSet={media.bannerImage} />}
                  <img
                    src={src}
                    alt=""
                    draggable={false}
                    fetchPriority={i === 0 ? 'high' : 'auto'}
                    className="size-full object-cover object-[center_32%] sm:object-center"
                  />
                </picture>
              ) : (
                <div className="size-full bg-background" />
              )}
            </div>
          )
        })}

        <div className="absolute inset-0 bg-gradient-to-t from-background via-black/10 to-black/50" />
        <Link
          href={`/app/anime/?id=${featured.id}`}
          scroll={false}
          onClick={() => rememberCurrentScroll()}
          onFocus={() => setPaused(true)}
          className="absolute inset-0 flex flex-col justify-end bg-gradient-to-t from-background via-transparent to-transparent px-4 pb-12 sm:px-5"
        >
          <h1 className="text-hero-title max-w-[24ch] line-clamp-2 text-balance text-white" title={displayTitle(featured)}>{name}</h1>
          <div className="mt-1.5 flex items-center gap-2 truncate text-sm text-white/85">
            {[featured.seasonYear, featured.genres?.[0], featured.episodes ? `${featured.episodes} episodes` : featured.format, featured.averageScore ? `${featured.averageScore}%` : null].filter(Boolean).join(' · ')}
            <ChevronRight className="size-4" />
          </div>
        </Link>
        {slides.length > 1 && (
          <div className="absolute inset-x-3 bottom-0 flex items-center">
            {slides.map((media, i) => (
              <button
                key={media.id}
                type="button"
                aria-label={`Show ${displayTitle(media)}`}
                aria-pressed={i === index}
                onClick={() => {
                  hapticPress('selection')
                  setPaused(true)
                  setIndex(i)
                }}
                className="flex h-11 w-8 items-center justify-center"
              >
                <span className={cn('h-1 w-6 rounded-full', i === index ? 'bg-primary' : 'bg-white/30')} />
              </button>
            ))}
            <button type="button" className="ml-auto grid size-11 place-items-center motion-reduce:hidden" onClick={() => setPaused(!paused)} aria-label={paused ? 'Start slideshow' : 'Pause slideshow'}>
              {paused ? <Play className="size-4" /> : <Pause className="size-4" />}
            </button>
          </div>
        )}
      </div>
    </section>
  )
}
