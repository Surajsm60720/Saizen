import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'
import type { MenuItem } from './types/MenuItem'

export * from '#nitro/KitMenuButton'

/** A pull-down `UIButton` with a `UIMenu`. */
@iOS({ language: 'swift', implementation: { className: 'HybridKitMenuButton' } })
export declare class KitMenuButton extends View {
  public constructor()
  title: string
  symbol: string
  items: MenuItem[]
  enabled: boolean
  tintColor: number
  /** `plain` or `filled`. */
  variant: string
  onSelect?: (id: string) => void
}
