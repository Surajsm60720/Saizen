import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'
import type { MenuItem } from './types/MenuItem'
import type { PressableTrait } from './types/PressableTrait'

export * from '#nitro/KitPressable'

/** A tappable view with optional long press, pull-down menu, and context menu. */
@iOS({ language: 'swift', implementation: { className: 'HybridKitPressable' } })
export declare class KitPressable extends View {
  public constructor()
  disabled: boolean
  accessibilityLabelText: string
  accessibilityTraitsList: PressableTrait[]
  contextMenu: MenuItem[]
  tapMenu: MenuItem[]
  onPress?: () => void
  onLongPress?: () => void
  onMenuSelect?: (id: string) => void
}
