import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/KitProgress'

/** A native `UIProgressView`. */
@iOS({ language: 'swift', implementation: { className: 'HybridKitProgress' } })
export declare class KitProgress extends View {
  public constructor()
  progress: number
  tintColor: number
  trackColor: number
}
