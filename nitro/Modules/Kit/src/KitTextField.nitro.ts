import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/KitTextField'

/** A single-line `UITextField` for grouped form rows. */
@iOS({ language: 'swift', implementation: { className: 'HybridKitTextField' } })
export declare class KitTextField extends View {
  public constructor()
  text: string
  placeholder: string
  textAlign: string
  keyboard: string
  enabled: boolean
  onChange?: (text: string) => void
  onSubmit?: (text: string) => void
}
