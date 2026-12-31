import type { ReactNode } from 'react'
import type { MenuItem } from '@/ui'
import { Icon, Pressable, Text, View, useTheme } from '@/ui'

/**
 * A list row whose main area and trailing button are separate controls.
 * `Row` with `onPress` merges its children into one accessibility element,
 * which hides a trailing button from VoiceOver.
 */
export function SplitRow({ title, subtitle, symbol, first, disabled, onPress, menu, onMenuSelect, accessory, accessibilityLabel }: {
  title: string
  subtitle?: string
  symbol?: string
  first: boolean
  disabled?: boolean
  onPress?: () => void
  menu?: MenuItem[]
  onMenuSelect?: (id: string) => void
  accessory?: ReactNode
  accessibilityLabel?: string
}) {
  const theme = useTheme()
  return (
    <View layout={{ flexDirection: 'row', alignItems: 'center', paddingRight: 8 }} style={{ opacity: disabled ? 0.4 : 1 }}>
      <Pressable onPress={onPress} menu={menu} onMenuSelect={onMenuSelect} disabled={disabled} accessibilityLabel={accessibilityLabel ?? [title, subtitle].filter(Boolean).join(', ')}
        layout={{ flex: 1 }}>
        <View layout={{ flexDirection: 'row', alignItems: 'center', gap: 12, minHeight: 52, paddingLeft: 16, paddingRight: 8, paddingVertical: 10 }}>
          {symbol !== undefined && (
            <View layout={{ width: 30, height: 30, alignItems: 'center', justifyContent: 'center' }}
              style={{ background: theme.fill, cornerRadius: 8, cornerCurve: 'continuous' }}>
              <Icon symbol={symbol} size={16} color={theme.text} />
            </View>
          )}
          <View layout={{ flex: 1, minWidth: 0 }}>
            <Text variant="body" color={theme.text} numberOfLines={2}>{title}</Text>
            {Boolean(subtitle) && <Text variant="caption" color={theme.text2} numberOfLines={2}>{subtitle ?? ''}</Text>}
          </View>
        </View>
      </Pressable>
      {accessory}
      {!first && (
        <View layout={{ position: 'absolute', left: symbol !== undefined ? 58 : 16, right: 16, top: 0, height: 0.5 }} style={{ background: theme.sep }} />
      )}
    </View>
  )
}
