import type { StackNavigationOptions } from 'nitro-ui-navigation'
import type { BarButton } from 'app-kit'

export interface ScreenChrome {
  title: string
  largeTitle?: boolean
  transparent?: boolean
  search?: boolean
  searchPlaceholder?: string
  leftButtons?: BarButton[]
  rightButtons?: BarButton[]
  headerShown?: boolean
}

/** Stack options every screen should spread. Pair with {@linkcode Screen} chrome props. */
export function screenOptions(chrome: ScreenChrome): StackNavigationOptions {
  return {
    title: chrome.title,
    headerShown: chrome.headerShown ?? true,
  }
}

/** Modal sheet presentation for navigation screens. */
export function sheetOptions(
  chrome: ScreenChrome & {
    detents?: number[]
    grabber?: boolean
  },
): StackNavigationOptions {
  return {
    ...screenOptions(chrome),
    headerShown: true,
    presentation: 'modal',
    sheetAllowedDetents: chrome.detents ?? [1],
    sheetGrabberVisible: chrome.grabber ?? true,
  }
}
