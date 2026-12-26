import { useState } from 'react'
import { stripHtml } from '@/lib/anilist'

export function ProfileSummary({ description, heading = 'About' }: {
  description?: string | null
  heading?: string
}) {
  const [expanded, setExpanded] = useState(false)
  const body = stripHtml(description)
    .replace(/\[([^\]]+)\]\(https?:\/\/[^)]+\)/g, '$1')
    .replace(/(__|\*\*)(.+?)\1/g, '$2')
  if (!body) return null
  const long = body.length > 360
  const content = long && !expanded ? body.slice(0, 360) : body
  return (
    <section className="max-w-prose space-y-2">
      <h2 className="text-section">{heading}</h2>
      <div className="text-[0.9375rem] leading-relaxed text-foreground/85 [overflow-wrap:anywhere]">
        {content.split(/~!(.*?)(?:!~|$)/g).map((part, i) => i % 2 === 0 ? part : (
          <details key={i}>
            <summary className="cursor-pointer py-3 text-sm text-muted-foreground">Story spoilers</summary>
            {part}
          </details>
        ))}
        {long && !expanded ? '…' : null}
      </div>
      {long ? (
        <button type="button" aria-expanded={expanded} className="min-h-11 text-sm text-primary"
          onClick={() => setExpanded((value) => !value)}>
          {expanded ? 'Show less' : 'Read more'}
        </button>
      ) : null}
    </section>
  )
}
