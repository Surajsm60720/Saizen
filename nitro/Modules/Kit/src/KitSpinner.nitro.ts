import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/KitSpinner'

/** A native `UIActivityIndicatorView`. */
@iOS({ language: 'swift', implementation: { className: 'HybridKitSpinner' } })
export declare class KitSpinner extends View {
  public constructor()
  animating: boolean
  color: number
}
