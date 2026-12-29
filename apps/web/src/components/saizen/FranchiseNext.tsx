import Link from 'next/link'
import { ChevronRight, Film } from 'lucide-react'
import type { sequelChoices } from '@/lib/watch/upNext'

export function FranchiseNext({ title, choices }: {
  title: string
  choices: ReturnType<typeof sequelChoices>
}) {
  if (!choices.length) return null
  return (
    <section className="mt-5 space-y-2">
      <h2 className="text-section">Continue this franchise</h2>
      <p className="text-meta">After {title}</p>
      {choices.map(choice => (
        <Link key={choice.id} href={`/app/anime/?id=${choice.id}`}
          className="flex min-h-14 items-center gap-3 rounded-xl bg-muted/40 p-2">
          <span className="relative grid h-14 w-10 shrink-0 place-items-center overflow-hidden rounded-md bg-muted">
            <Film className="size-4 text-muted-foreground" aria-hidden />
            {choice.cover && (
              <img src={choice.cover} alt="" className="absolute inset-0 size-full object-cover"
                onError={event => { event.currentTarget.hidden = true }} />
            )}
          </span>
          <span className="min-w-0 flex-1 text-sm font-medium">{choice.title}</span>
          <ChevronRight className="size-4 shrink-0 text-muted-foreground" />
        </Link>
      ))}
    </section>
  )
}
