import Link from 'next/link'
import { Compass } from 'lucide-react'

export default function NotFound() {
  return (
    <section className="mx-auto flex min-h-[65dvh] max-w-sm flex-col items-center justify-center gap-4 text-center">
      <Compass className="size-7 text-muted-foreground" aria-hidden />
      <h1 className="text-page-title">Page not found</h1>
      <p className="text-sm text-muted-foreground">This link may be out of date.</p>
      <Link href="/app/search/" className="flex min-h-11 w-full items-center justify-center rounded-xl bg-primary font-semibold text-primary-foreground">
        Search anime
      </Link>
      <Link href="/" className="py-3 text-sm">Return home</Link>
    </section>
  )
}
