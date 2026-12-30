import type { TextStyleName } from 'app-kit'
import type { ColorValue, SharedStyleProps, SharedViewProps } from 'nitro-ui-renderer'

type LayoutStyleProps = NonNullable<SharedViewProps['layout']>
import { NativeLabel } from './native'
import { useTheme } from './theme'

export type TextVariant = TextStyleName
export type TextWeight = 'regular' | 'medium' | 'semibold' | 'bold' | 'heavy'

export function Text({
  children,
  variant = 'body',
  color,
  align,
  numberOfLines,
  weight,
  size,
  layout,
  style,
}: {
  children: string | number
  variant?: TextVariant
  color?: ColorValue
  align?: 'start' | 'center' | 'end'
  numberOfLines?: number
  weight?: TextWeight
  size?: number
  layout?: LayoutStyleProps
  style?: SharedStyleProps
}) {
  const theme = useTheme()
  const display = variant === 'display'
  const fallback =
    variant === 'caption' || variant === 'subhead' || variant === 'footnote' ? theme.text2 : theme.text
  return (
    <NativeLabel
      text={String(children)}
      textStyle={variant}
      displayFont={display}
      color={color ?? fallback}
      textAlign={align}
      numberOfLines={numberOfLines}
      fontWeight={weight}
      fontSize={size}
      layout={layout}
      style={style}
    />
  )
}
