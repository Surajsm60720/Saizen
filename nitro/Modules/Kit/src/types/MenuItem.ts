/** One row in a pull-down, pop-up, or context menu. */
export interface MenuItem {
  id: string
  title: string
  symbol?: string
  destructive?: boolean
  checked?: boolean
  disabled?: boolean
}
