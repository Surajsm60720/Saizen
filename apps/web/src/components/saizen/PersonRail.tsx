import Link from 'next/link'
import { cn } from '@/lib/utils'

export type PersonRailItem = {
  id: number
  name: string
  role?: string | null
  /** Secondary line — e.g. voice actor name */
  detail?: string | null
  image?: string | null
  /** Small avatar overlay (VA face on character card) */
  overlayImage?: string | null
  /** In-app detail link */
  href?: string | null
}

export function PersonRail({
  title,
  subtitle,
  people,
  className
}: {
  title: string
  subtitle?: string
  people: PersonRailItem[]
  className?: string
}) {
  if (!people.length) return null

  return (
    <section className={cn('space-y-3', className)}>
      <div>
        <h2 className="text-section">{title}</h2>
        {subtitle ? (
          <p className="text-meta mt-1">{subtitle}</p>
        ) : null}
      </div>
      <div className="scrollbar-hide -mx-4 overflow-x-auto px-4 pb-1.5 sm:-mx-5 sm:px-5">
        <ul className="flex gap-3">
          {people.map((p) => {
            const card = (
              <div
                className={cn(
                  'overflow-hidden',
                  p.href && 'transition-opacity active:opacity-80'
                )}
              >
                <div className="relative aspect-[3/4] overflow-hidden rounded-xl bg-zinc-900">
                  {p.image ? (
                    // eslint-disable-next-line @next/next/no-img-element
                    <img
                      src={p.image}
                      alt=""
                      loading="lazy"
                      className="size-full object-cover"
                    />
                  ) : (
                    <div className="flex size-full items-center justify-center text-xs text-muted-foreground">
                      —
                    </div>
                  )}
                  {p.overlayImage ? (
                    // eslint-disable-next-line @next/next/no-img-element
                    <img
                      src={p.overlayImage}
                      alt=""
                      className="absolute right-1 bottom-1 size-8 rounded-full object-cover ring-2 ring-background"
                    />
                  ) : null}
                </div>
                <div className="space-y-0.5 pt-2">
                  <p className="line-clamp-2 text-sm font-semibold leading-tight">{p.name}</p>
                  {p.detail ? (
                    <p className="truncate text-xs text-muted-foreground">{p.detail}</p>
                  ) : null}
                  {p.role ? (
                    <p className="truncate text-xs text-muted-foreground capitalize">
                      {p.role.replaceAll('_', ' ').toLowerCase()}
                    </p>
                  ) : null}
                </div>
              </div>
            )

            return (
              <li key={`${p.id}-${p.role ?? ''}-${p.detail ?? ''}`} className="w-[6.25rem] shrink-0">
                {p.href ? (
                  <Link href={p.href} className="block outline-none focus-visible:ring-2 focus-visible:ring-ring">
                    {card}
                  </Link>
                ) : (
                  card
                )}
              </li>
            )
          })}
        </ul>
      </div>
    </section>
  )
}
