'use client'

import Link from 'next/link'
import { cn } from '@/lib/utils'
import { hapticPress } from '@/lib/haptics'
import { rememberCurrentScroll } from '@/lib/nav/scrollMemory'

function shortTitle(title: string, max = 28) {
  const t = title.trim()
  if (t.length <= max) return t
  return `${t.slice(0, Math.max(1, max - 1)).trimEnd()}…`
}

export function PosterCard({
  href,
  image,
  title,
  subtitle,
  score,
  format,
  year,
  className,
  size = 'md',
  onNavigate
}: {
  href: string
  image?: string | null
  title: string
  /** Fallback meta line when score/format/year not passed */
  subtitle?: string
  score?: number | null
  format?: string | null
  year?: number | null
  className?: string
  size?: 'sm' | 'md' | 'lg'
  /** Fired on click before navigation (e.g. blur search keyboard). */
  onNavigate?: () => void
}) {
  const label = shortTitle(title, size === 'sm' ? 22 : 30)
  const meta =
    [format, year].filter(Boolean).join(' · ') || subtitle || undefined

  return (
    <Link
      href={href}
      scroll={false}
      title={title}
      onClick={() => {
        rememberCurrentScroll()
        hapticPress('light')
        onNavigate?.()
      }}
      className={cn(
        'group relative block min-w-0 shrink-0 snap-start rounded-lg',
        'saizen-press',
        'focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary',
        size === 'lg' && 'w-[7rem] sm:w-[10.25rem]',
        size === 'md' && 'w-[6.5rem] sm:w-[8.75rem]',
        size === 'sm' && 'w-[6.5rem]',
        className
      )}
    >
      <div className="relative aspect-[5/7] w-full overflow-hidden rounded-[10px] bg-zinc-900">
        {image ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img
            src={image}
            alt=""
            loading="lazy"
            className="size-full object-cover"
          />
        ) : (
          <div className="flex size-full items-center justify-center text-xs text-muted-foreground">
            No art
          </div>
        )}

      </div>
      <strong className="mt-1.5 block truncate text-sm leading-tight text-foreground">{label}</strong>
      {(meta || score != null) && (
        <span className="mt-0.5 block truncate text-xs text-muted-foreground">
          {[meta, score != null ? `${score}%` : null].filter(Boolean).join(' · ')}
        </span>
      )}
    </Link>
  )
}
