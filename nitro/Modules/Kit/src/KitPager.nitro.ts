import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/KitPager'

/** A horizontal paging `UIScrollView`. */
@iOS({ language: 'swift', implementation: { className: 'HybridKitPager' } })
export declare class KitPager extends View {
  public constructor()
  onPageChange?: (page: number) => void
}
