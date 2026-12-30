import type { MenuItem, PressableTrait } from 'app-kit'
import type { ReactNode } from 'react'
import type { SharedStyleProps, SharedViewProps } from 'nitro-ui-renderer'

type LayoutStyleProps = NonNullable<SharedViewProps['layout']>
import { NativePressable } from './native'

export function Pressable({
  children,
  onPress,
  onLongPress,
  disabled,
  accessibilityLabel,
  accessibilityTraits,
  contextMenu,
  menu,
  onMenuSelect,
  layout,
  style,
}: {
  children?: ReactNode
  onPress?: () => void
  onLongPress?: () => void
  disabled?: boolean
  accessibilityLabel?: string
  accessibilityTraits?: PressableTrait[]
  contextMenu?: MenuItem[]
  menu?: MenuItem[]
  onMenuSelect?: (id: string) => void
  layout?: LayoutStyleProps
  style?: SharedStyleProps
}) {
  return (
    <NativePressable
      disabled={disabled}
      accessibilityLabelText={accessibilityLabel}
      accessibilityTraitsList={accessibilityTraits ?? ['button']}
      contextMenu={contextMenu}
      tapMenu={menu}
      onPress={onPress}
      onLongPress={onLongPress}
      onMenuSelect={onMenuSelect}
      layout={layout}
      style={style}
    >
      {children}
    </NativePressable>
  )
}
