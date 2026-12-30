import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/KitSlider'

/** A native `UISlider`. */
@iOS({ language: 'swift', implementation: { className: 'HybridKitSlider' } })
export declare class KitSlider extends View {
  public constructor()
  value: number
  minimumValue: number
  maximumValue: number
  /** Zero leaves the slider continuous. */
  stepValue: number
  enabled: boolean
  minimumTrackTintColor: number
  onValueChange?: (value: number) => void
  onSlidingComplete?: (value: number) => void
}
