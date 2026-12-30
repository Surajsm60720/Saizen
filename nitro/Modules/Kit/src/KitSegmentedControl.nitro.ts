import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/KitSegmentedControl'

/** A native `UISegmentedControl`. */
@iOS({ language: 'swift', implementation: { className: 'HybridKitSegmentedControl' } })
export declare class KitSegmentedControl extends View {
  public constructor()
  segments: string[]
  selectedIndex: number
  enabled: boolean
  tintColor: number
  onChange?: (index: number) => void
}
