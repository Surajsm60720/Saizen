import { iOS, type HybridObject } from 'nitro-core'
import type { ViewController } from 'nitro-ui-renderer/hybrids'
import type { AlertButton } from './types/AlertButton'
import type { BarButton } from './types/BarButton'
import type { HapticKind } from './types/HapticKind'
import type { InterfaceStyle } from './types/InterfaceStyle'
import type { ListenerSubscription } from './types/ListenerSubscription'
import type { MenuItem } from './types/MenuItem'
import type { TextStyleName } from './types/TextStyleName'

export * from '#nitro/Kit'

/**
 * App-wide UIKit services: haptics, clipboard, alerts, toast, share, color picker,
 * window tint, navigation chrome, and Dynamic Type metrics.
 */
@iOS({ language: 'swift', implementation: { className: 'HybridKit' } })
export declare class Kit extends HybridObject {
  public constructor()

  /** Plays a UIKit haptic. */
  static haptic(kind: HapticKind): void
  /** Writes plain text to the pasteboard. */
  static clipboardSet(text: string): void
  /** Reads plain text from the pasteboard. Empty when none is present. */
  static clipboardGet(): string
  /**
   * Presents a `UIAlertController`. Resolves with the chosen button {@linkcode AlertButton.id},
   * or `'cancel'` when the alert is dismissed without a choice.
   */
  static alert(title: string, message: string, buttons: AlertButton[]): Promise<string>
  /**
   * Presents a confirm alert. Resolves `true` when the confirm action is chosen.
   */
  static confirm(
    title: string,
    message: string,
    confirmTitle: string,
    cancelTitle: string,
    destructive: boolean,
  ): Promise<boolean>
  /**
   * Presents an action sheet. Resolves with the chosen {@linkcode MenuItem.id},
   * or `'cancel'` when dismissed.
   */
  static menu(title: string, message: string, items: MenuItem[]): Promise<string>
  /** Shows a glass toast near the top of the key window. */
  static toast(message: string, durationMs: number): void
  /** Presents the system share sheet. */
  static share(text: string, url?: string): Promise<void>
  /**
   * Presents `UIColorPickerViewController`. Resolves a packed `0xRRGGBBAA` color,
   * or `undefined` when the picker is dismissed without a change.
   */
  static pickColor(initial: number): Promise<number | undefined>
  /** Tints the key window, which colors system controls that inherit tint. */
  static setWindowTint(color: number): void
  /** Forces a dark or light interface, or follows the system setting. */
  static setInterfaceStyle(style: InterfaceStyle): void
  /**
   * Applies native navigation chrome to {@linkcode controller}'s stack screen:
   * large titles, bar buttons, search, and a transparent bar over artwork.
   */
  static applyNavigationChrome(
    controller: ViewController,
    title: string,
    largeTitle: boolean,
    transparent: boolean,
    titleVisible: boolean,
    tintColor: number,
    backgroundColor: number,
    searchEnabled: boolean,
    searchPlaceholder: string,
    leftButtons: BarButton[],
    rightButtons: BarButton[],
    onButtonPress: (id: string) => void,
    onMenuSelect: (buttonId: string, itemId: string) => void,
    onSearchChange: (query: string) => void,
    onSearchSubmit: (query: string) => void,
    onSearchCancel: () => void,
  ): void
  /** Shows or hides the inline title on a transparent bar after scroll. */
  static setNavigationTitleVisible(controller: ViewController, visible: boolean): void
  /** Sets the search field text on {@linkcode controller}'s screen. */
  static setSearchText(controller: ViewController, text: string): void
  /** Focuses the search field on {@linkcode controller}'s screen. */
  static focusSearch(controller: ViewController): void
  /** Scrolls the screen's first scroll view to the top. */
  static scrollToTop(controller: ViewController, animated: boolean): void
  /** Returns a Dynamic Type scaled size for {@linkcode style} using {@linkcode baseSize} at the default content size. */
  static scaledSize(style: TextStyleName, baseSize: number): number
  /** Current `UIContentSizeCategory` raw value. */
  static contentSizeCategory(): string
  /** Observes Dynamic Type changes. */
  static addOnContentSizeCategoryChangedListener(listener: () => void): ListenerSubscription
  /**
   * Attaches pull-to-refresh to the first scroll view on {@linkcode controller}'s screen.
   * Pass `undefined` for {@linkcode onRefresh} to remove it.
   */
  static setRefreshControl(
    controller: ViewController,
    refreshing: boolean,
    tintColor: number,
    onRefresh: (() => void) | undefined,
  ): void
  /** Whether a UIFont with {@linkcode name} is registered. */
  static hasFont(name: string): boolean
}
