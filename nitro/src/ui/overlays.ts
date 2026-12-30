import { Kit, type AlertButton, type HapticKind, type MenuItem } from 'app-kit'
import { processColor } from 'nitro-ui-renderer'

export function haptic(kind: HapticKind = 'light'): void {
  Kit.haptic(kind)
}

export function clipboardSet(text: string): void {
  Kit.clipboardSet(text)
}

export function clipboardGet(): string {
  return Kit.clipboardGet()
}

export function alert(title: string, message: string, buttons?: AlertButton[]): Promise<string> {
  return Kit.alert(title, message, buttons ?? [{ id: 'ok', title: 'OK', style: 'default' }])
}

export function confirm(
  title: string,
  message: string,
  options?: { confirmTitle?: string; cancelTitle?: string; destructive?: boolean },
): Promise<boolean> {
  return Kit.confirm(
    title,
    message,
    options?.confirmTitle ?? 'OK',
    options?.cancelTitle ?? 'Cancel',
    options?.destructive ?? false,
  )
}

export function menu(title: string, items: MenuItem[], message = ''): Promise<string> {
  return Kit.menu(title, message, items)
}

export function toast(message: string, durationMs = 2200): void {
  Kit.toast(message, durationMs)
}

export function share(text: string, url?: string): Promise<void> {
  return Kit.share(text, url)
}

export async function pickColor(initial: string): Promise<string | undefined> {
  const packed = await Kit.pickColor(processColor(initial))
  if (packed === undefined) return undefined
  const hex = packed.toString(16).padStart(8, '0')
  return `#${hex.slice(0, 6)}`
}
