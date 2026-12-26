'use client'

import { useEffect, useState } from 'react'
import { useRouter } from 'next/navigation'
import { isAdultModeOn, subscribeAdultMode } from '@/lib/privacy/adult'

/**
 * Redirects to Home when Adult Mode is off.
 * Use on Adult browse/search/title — not on Adult settings (reachable to explain/toggle).
 */
export function AdultModeGate({ children }: { children: React.ReactNode }) {
  const router = useRouter()

  const [enabled, setEnabled] = useState<boolean | null>(null)

  useEffect(() => {
    const enforce = (on: boolean) => {
      setEnabled(on)
      if (!on) router.replace('/', { scroll: false })
    }
    enforce(isAdultModeOn())
    return subscribeAdultMode(enforce)
  }, [router])

  if (enabled === null) return null
  if (!enabled) {
    return (
      <div className="px-4 py-10 text-center text-sm text-muted-foreground">
        Adult Mode is off…
      </div>
    )
  }

  return <>{children}</>
}
