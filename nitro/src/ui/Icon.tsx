import { Image, type ColorValue, type SharedViewProps } from 'nitro-ui-renderer'

type LayoutStyleProps = NonNullable<SharedViewProps['layout']>
import { sfSymbol } from './symbol'
import { useTheme } from './theme'

export function Icon({
  symbol,
  size = 20,
  color,
  weight = 'regular',
  layout,
}: {
  symbol: string
  size?: number
  color?: ColorValue
  weight?: 'regular' | 'medium' | 'semibold' | 'bold'
  layout?: LayoutStyleProps
}) {
  const theme = useTheme()
  return (
    <Image
      image={sfSymbol(symbol, weight)}
      resizeMode="contain"
      layout={{ width: size, height: size, ...layout }}
      style={{ tintColor: color ?? theme.text }}
    />
  )
}
