import { isLiquidGlassSupported, LiquidGlassView, type LiquidGlassViewProps } from 'nitro-ui-glass'
import { useTheme } from './theme'

/** Liquid Glass chrome. Falls back to a translucent fill before iOS 26. Do not use on content cards. */
export function Glass({
  children,
  interactive,
  tintColor,
  layout,
  style,
  ...rest
}: LiquidGlassViewProps) {
  const theme = useTheme()
  return (
    <LiquidGlassView
      interactive={interactive}
      tintColor={tintColor}
      colorScheme="dark"
      layout={layout}
      style={{
        background: isLiquidGlassSupported ? undefined : theme.glassFallback,
        ...style,
      }}
      {...rest}
    >
      {children}
    </LiquidGlassView>
  )
}

export { isLiquidGlassSupported }
