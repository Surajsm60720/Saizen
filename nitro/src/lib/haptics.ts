import { triggerHaptic, type HapticKind } from '@/host/install'

export type { HapticKind }

/** Native haptics through the injectable host hook. */
export async function haptic(kind: HapticKind = 'light'): Promise<void> {
  triggerHaptic(kind)
}

export function hapticPress(kind: HapticKind = 'light'): void {
  void haptic(kind)
}

export { setHapticHandler } from '@/host/install'
