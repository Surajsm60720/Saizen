import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'
import type { TextStyleName } from './types/TextStyleName'

export * from '#nitro/KitLabel'

/** A `UILabel` that honors Dynamic Type and optional Quando display type. */
@iOS({ language: 'swift', implementation: { className: 'HybridKitLabel' } })
export declare class KitLabel extends View {
  public constructor()
  text: string
  textStyle: TextStyleName
  color: number
  textAlign: string
  numberOfLines: number
  displayFont: boolean
  /** Empty uses the style default. */
  fontWeight: string
  /** Zero uses the style default size. */
  fontSize: number
}
