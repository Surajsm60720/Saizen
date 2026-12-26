import Link from 'next/link'
import { PosterRail } from '@/components/saizen/PosterRail'
import { Button } from '@/components/ui/button'

export function HomePlaceholderRail({
  title,
  description,
  ctaHref = '/app/settings/',
  ctaLabel = 'Connect AniList',
  className
}: {
  title: string
  description: string
  ctaHref?: string
  ctaLabel?: string
  className?: string
}) {
  return (
    <PosterRail title={title} className={className}>
      <div className="flex w-full max-w-xl items-center justify-between gap-3 border-b border-border/50 pb-3">
        <p className="text-sm leading-relaxed text-muted-foreground">{description}</p>
        <Button asChild variant="outline" size="sm" className="min-h-11 shrink-0">
          <Link href={ctaHref}>{ctaLabel}</Link>
        </Button>
      </div>
    </PosterRail>
  )
}
