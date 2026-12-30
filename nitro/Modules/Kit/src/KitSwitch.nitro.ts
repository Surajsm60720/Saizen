import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/KitSwitch'

/** A native `UISwitch`. */
@iOS({ language: 'swift', implementation: { className: 'HybridKitSwitch' } })
export declare class KitSwitch extends View {
  public constructor()
  value: boolean
  enabled: boolean
  tintColor: number
  accessibilityLabelText: string
  onValueChange?: (value: boolean) => void
}
