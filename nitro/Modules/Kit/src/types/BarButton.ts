import type { MenuItem } from './MenuItem'

/** A navigation bar button. Provide {@linkcode symbol} or {@linkcode title}. */
export interface BarButton {
  id: string
  title?: string
  symbol?: string
  prominent?: boolean
  disabled?: boolean
  badge?: string
  accessibilityLabel?: string
  menu?: MenuItem[]
}
