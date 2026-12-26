import Link from 'next/link'
import { ChevronDown, ChevronLeft } from 'lucide-react'
import { PageHeader } from '@/components/saizen'
import { CHANGELOG, type ChangelogEntry } from '@/lib/version'

function Highlights({ entry }: { entry: ChangelogEntry }) {
  return (
    <ul className="list-disc space-y-2 pb-4 pl-4 text-sm leading-relaxed text-foreground/85 marker:text-muted-foreground">
      {entry.highlights.map((highlight) => (
        <li key={highlight}>{highlight}</li>
      ))}
    </ul>
  )
}

export default function ChangelogPage() {
  const [latest, ...earlier] = CHANGELOG
  return (
    <>
      <Link href="/app/settings/" className="inline-flex min-h-11 items-center gap-1 text-sm text-muted-foreground">
        <ChevronLeft className="size-4" /> Settings
      </Link>
      <PageHeader title="Changelog" dense />
      {latest ? (
        <article className="max-w-2xl pt-2">
          <div className="text-meta flex items-center justify-between">
            <span>Saizen {latest.version}</span>
            <time dateTime={latest.date}>{latest.date}</time>
          </div>
          <h2 className="text-section mt-2 mb-3">{latest.title}</h2>
          <Highlights entry={latest} />
        </article>
      ) : null}
      <h2 className="text-section mt-4 mb-2">Earlier versions</h2>
      {earlier.map((entry) => (
        <details key={entry.version} className="group max-w-2xl border-b border-border/60">
          <summary className="flex min-h-14 cursor-pointer list-none items-center gap-3 py-3 [&::-webkit-details-marker]:hidden">
            <span className="min-w-0 flex-1">
              <span className="text-[15px]">{entry.version} · {entry.title}</span>
              <time dateTime={entry.date} className="text-meta mt-0.5 block">{entry.date}</time>
            </span>
            <ChevronDown className="size-4 text-muted-foreground group-open:rotate-180" />
          </summary>
          <Highlights entry={entry} />
        </details>
      ))}
    </>
  )
}
