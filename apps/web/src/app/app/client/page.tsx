import Link from 'next/link'
import { Activity, ChevronLeft, HardDrive } from 'lucide-react'
import { PageHeader } from '@/components/saizen'
import { Button } from '@/components/ui/button'

export default function ClientPage() {
  return (
    <>
      <Link href="/app/settings/" className="inline-flex min-h-11 items-center gap-1 text-sm text-muted-foreground">
        <ChevronLeft className="size-4" /> Settings
      </Link>
      <PageHeader title="Torrent client" dense />
      <section className="mx-auto flex max-w-sm flex-col items-center gap-3 py-16 text-center">
        <Activity className="size-7 text-muted-foreground" />
        <h2 className="text-section">Transfer details unavailable</h2>
        <p className="text-sm leading-relaxed text-muted-foreground">
          This page can’t show live torrent activity yet. You can still check download progress and play saved episodes.
        </p>
        <Button asChild className="mt-2 min-h-11">
          <Link href="/app/downloads/">
            <HardDrive /> Open downloads
          </Link>
        </Button>
      </section>
    </>
  )
}
