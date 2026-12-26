'use client'

import { useEffect, useState } from 'react'
import Link from 'next/link'
import { ChevronRight, Pause, Play } from 'lucide-react'
import { cn } from '@/lib/utils'
import { hapticPress } from '@/lib/haptics'
import { rememberCurrentScroll } from '@/lib/nav/scrollMemory'

function shortTitle(title: string, max = 34) {
  const t = title.trim()
  if (t.length <= max) return t
  return `${t.slice(0, Math.max(1, max - 1)).trimEnd()}…`
}

export type AdultHeroSlide = {
  title: string
  href: string
  image?: string
  subtitle?: string
}

/** Only feature titles that have artwork. */
export function AdultHeroCarousel({
  items,
  intervalMs = 6500
}: {
  items: AdultHeroSlide[]
  intervalMs?: number
}) {
  const [paused, setPaused] = useState(false)
  const slides = items.filter((item) => item.image).slice(0, 8)
  const [index, setIndex] = useState(0)

  useEffect(() => {
    if (slides.length === 0) {
      setIndex(0)
      return
    }
    setIndex((i) => Math.min(i, slides.length - 1))
  }, [slides.length])

  useEffect(() => {
    if (slides.length <= 1 || paused || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return
    const id = window.setInterval(() => {
      setIndex((i) => (i + 1) % slides.length)
    }, intervalMs)
    return () => window.clearInterval(id)
  }, [slides.length, intervalMs, paused])

  const featured = slides[index] ?? slides[0]
  if (!featured) return null

  const name = shortTitle(featured.title)

  return (
    <section className="relative overflow-hidden">
      <div className="relative h-[clamp(19rem,43svh,29rem)] w-full sm:h-[min(55svh,30rem)]">
        {slides.map((slide, i) => (
          <div
            key={`${slide.href}-${i}`}
            className={cn(
              'absolute inset-0 transition-opacity duration-300 ease-[cubic-bezier(0.16,1,0.3,1)] motion-reduce:transition-none',
              i === index ? 'opacity-100' : 'opacity-0'
            )}
            aria-hidden={i !== index}
          >
            {slide.image ? (
              // eslint-disable-next-line @next/next/no-img-element
              <img
                src={slide.image}
                alt=""
                draggable={false}
                className="size-full object-cover object-[center_18%]"
              />
            ) : (
              <div className="size-full bg-background" />
            )}
          </div>
        ))}

        <div className="absolute inset-0 bg-gradient-to-t from-background via-black/10 to-black/50" />
        <Link
          href={featured.href}
          scroll={false}
          onClick={() => rememberCurrentScroll()}
          onFocus={() => setPaused(true)}
          className="absolute inset-0 flex flex-col justify-end bg-gradient-to-t from-background via-background/25 to-transparent px-4 pb-12 sm:px-5"
        >
          <h1 className="text-hero-title max-w-[24ch] text-balance text-white" title={featured.title}>{name}</h1>
          <div className="mt-1.5 flex items-center gap-2 text-sm text-white/85">
            View episodes
            <ChevronRight className="size-4" />
          </div>
        </Link>
        {slides.length > 1 && (
          <div className="absolute inset-x-3 bottom-0 flex items-center">
            {slides.map((media, i) => (
              <button
                key={`${media.href}-${i}`}
                type="button"
                aria-label={`Show ${media.title}`}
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
