import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/KitStepper'

/** A native `UIStepper`. */
@iOS({ language: 'swift', implementation: { className: 'HybridKitStepper' } })
export declare class KitStepper extends View {
  public constructor()
  value: number
  minimumValue: number
  maximumValue: number
  stepValue: number
  enabled: boolean
  tintColor: number
  onValueChange?: (value: number) => void
}
