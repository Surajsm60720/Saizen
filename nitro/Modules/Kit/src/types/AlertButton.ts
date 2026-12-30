import type { AlertButtonStyle } from './AlertButtonStyle'

/** One action on a native alert. {@linkcode id} is returned when the button is chosen. */
export interface AlertButton {
  id: string
  title: string
  style: AlertButtonStyle
}
