import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/KitPicker'

/** A pop-up `UIButton` menu that picks one option. */
@iOS({ language: 'swift', implementation: { className: 'HybridKitPicker' } })
export declare class KitPicker extends View {
  public constructor()
  options: string[]
  selectedIndex: number
  enabled: boolean
  tintColor: number
  onChange?: (index: number) => void
}
