import { View, type SharedStyleProps, type SharedViewProps } from 'nitro-ui-renderer'

type LayoutStyleProps = NonNullable<SharedViewProps['layout']>
import { Glass } from './Glass'
import { Icon } from './Icon'
import { Pressable } from './Pressable'
import { Spinner } from './controls'
import { Text } from './Text'
import { useTheme } from './theme'

export type ButtonVariant = 'primary' | 'secondary' | 'tinted' | 'glass' | 'plain' | 'destructive'
export type ButtonSize = 'large' | 'small'
export type IconButtonVariant = 'filled' | 'soft' | 'glass' | 'plain'

export function Button({
  title,
  symbol,
  variant = 'secondary',
  size = 'large',
  fill = size === 'large',
  loading = false,
  onPress,
  disabled,
  accessibilityLabel,
  layout,
  style,
}: {
  title?: string
  symbol?: string
  variant?: ButtonVariant
  size?: ButtonSize
  fill?: boolean
  loading?: boolean
  onPress?: () => void
  disabled?: boolean
  accessibilityLabel?: string
  layout?: LayoutStyleProps
  style?: SharedStyleProps
}) {
  const theme = useTheme()
  const small = size === 'small'
  const height = small ? 34 : 50
  const width = fill && small === false ? '100%' : undefined
  const alignSelf = fill ? undefined : 'flex-start'
  const radius = small ? 17 : 25
  const inactive = disabled === true || loading
  const labelColor =
    variant === 'primary' ? theme.onAccent :
    variant === 'destructive' ? '#ffffff' :
    variant === 'tinted' || variant === 'plain' ? theme.accent :
    theme.text

  const content = (
    <View
      layout={{
        flexDirection: 'row',
        alignItems: 'center',
        justifyContent: 'center',
        gap: 8,
        height,
        paddingHorizontal: small ? 15 : 22,
        width,
      }}
    >
      {loading ? <Spinner color={labelColor} /> : symbol !== undefined && (
        <Icon symbol={symbol} size={small ? 16 : 18} color={labelColor} weight="semibold" />
      )}
      {title !== undefined && (
        <Text variant={small ? 'subhead' : 'headline'} color={labelColor} numberOfLines={1}>
          {title}
        </Text>
      )}
    </View>
  )

  if (variant === 'glass') {
    return (
      <Pressable
        onPress={onPress}
        disabled={inactive}
        accessibilityLabel={accessibilityLabel ?? title ?? symbol}
        layout={{ alignSelf, ...layout }}
        style={style}
      >
        <Glass interactive style={{ cornerRadius: radius, cornerCurve: 'continuous' }}>
          {content}
        </Glass>
      </Pressable>
    )
  }

  const background =
    variant === 'primary' ? theme.accent :
    variant === 'destructive' ? theme.red :
    variant === 'plain' ? 0x00000000 :
    theme.fill

  return (
    <Pressable
      onPress={onPress}
      disabled={inactive}
      accessibilityLabel={accessibilityLabel ?? title ?? symbol}
      layout={{ alignSelf, ...layout }}
      style={style}
    >
      <View
        layout={{ height, width }}
        style={{
          background,
          cornerRadius: radius,
          cornerCurve: 'continuous',
        }}
      >
        {content}
      </View>
    </Pressable>
  )
}

export function IconButton({
  symbol,
  onPress,
  variant = 'soft',
  size = 44,
  color,
  disabled,
  accessibilityLabel,
  layout,
  style,
}: {
  symbol: string
  onPress?: () => void
  variant?: IconButtonVariant
  size?: number
  color?: string
  disabled?: boolean
  accessibilityLabel: string
  layout?: LayoutStyleProps
  style?: SharedStyleProps
}) {
  const theme = useTheme()
  const tint = color ?? (variant === 'filled' ? theme.onAccent : theme.text)
  const background =
    variant === 'filled' ? (color ?? theme.accent) :
    variant === 'soft' ? theme.fill :
    0x00000000
  const icon = <Icon symbol={symbol} size={Math.round(size * 0.45)} color={tint} weight="semibold" />
  const body = variant === 'glass' ? (
    <Glass interactive style={{ cornerRadius: size / 2, cornerCurve: 'continuous' }} layout={{ width: size, height: size, alignItems: 'center', justifyContent: 'center' }}>
      {icon}
    </Glass>
  ) : (
    <View
      layout={{ width: size, height: size, alignItems: 'center', justifyContent: 'center' }}
      style={{
        background,
        cornerRadius: size / 2,
        cornerCurve: 'continuous',
      }}
    >
      {icon}
    </View>
  )
  return (
    <Pressable onPress={onPress} disabled={disabled} accessibilityLabel={accessibilityLabel} layout={{ width: size, height: size, ...layout }} style={style}>
      {body}
    </Pressable>
  )
}

export function ActionButton({
  symbol,
  title,
  onPress,
  disabled,
}: {
  symbol: string
  title: string
  onPress?: () => void
  disabled?: boolean
}) {
  const theme = useTheme()
  return (
    <Pressable onPress={onPress} disabled={disabled} accessibilityLabel={title} layout={{ width: 104, alignItems: 'center', paddingVertical: 6, gap: 5 }}>
      <Icon symbol={symbol} size={22} color={theme.text} />
      <Text variant="caption" color="#ffffffd9" align="center" numberOfLines={1}>{title}</Text>
    </Pressable>
  )
}
