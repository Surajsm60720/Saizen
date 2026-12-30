import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/KitSearchField'

/** An inline `UISearchBar` for sheets and non-navigation search. */
@iOS({ language: 'swift', implementation: { className: 'HybridKitSearchField' } })
export declare class KitSearchField extends View {
  public constructor()
  text: string
  placeholder: string
  onChange?: (text: string) => void
  onSubmit?: (text: string) => void
  onCancel?: () => void
  focus(): void
}
