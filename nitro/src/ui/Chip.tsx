import { Image, View } from 'nitro-ui-renderer'
import { sfSymbol } from './symbol'
import { Pressable } from './Pressable'
import { Text } from './Text'
import { useTheme } from './theme'

export function Chip({
  title,
  selected,
  clear,
  onPress,
}: {
  title: string
  selected?: boolean
  clear?: boolean
  onPress?: () => void
}) {
  const theme = useTheme()
  if (clear) {
    return (
      <Pressable onPress={onPress} accessibilityLabel="Clear filters" layout={{ height: 34, justifyContent: 'center', paddingHorizontal: 6 }}>
        <Text variant="subhead" color={theme.accent} numberOfLines={1}>{title}</Text>
      </Pressable>
    )
  }
  return (
    <Pressable onPress={onPress} accessibilityLabel={title} layout={{ flexShrink: 0 }}>
      <View
        layout={{
          height: 34,
          paddingHorizontal: 14,
          flexDirection: 'row',
          alignItems: 'center',
          gap: 5,
        }}
        style={{
          background: selected ? theme.accent : theme.fill,
          cornerRadius: 17,
          cornerCurve: 'continuous',
        }}
      >
        <Text variant="subhead" color={selected ? theme.onAccent : theme.text} numberOfLines={1}>{title}</Text>
        {selected && (
          <Image
            image={sfSymbol('xmark', 'semibold')}
            resizeMode="contain"
            layout={{ width: 11, height: 11 }}
            style={{ tintColor: theme.onAccent }}
          />
        )}
      </View>
    </Pressable>
  )
}
