import { Children, createContext, useContext, type ReactNode } from 'react'

const FirstRow = createContext(false)
import { View } from 'nitro-ui-renderer'
import type { MenuItem } from 'app-kit'
import { Icon } from './Icon'
import { NativeTextField } from './native'
import { Pressable } from './Pressable'
import { Text } from './Text'
import { Picker, Slider, Stepper, Switch, type PickerOption } from './controls'
import { useTheme } from './theme'

export function SectionHeader({
  title,
  accessory,
  onPress,
}: {
  title: string
  accessory?: string
  onPress?: () => void
}) {
  const theme = useTheme()
  const body = (
    <View layout={{ flexDirection: 'row', alignItems: 'center', paddingHorizontal: 16, marginTop: 28, marginBottom: 12, gap: 4 }}>
      <Text variant="title2" color={theme.text} numberOfLines={1} layout={{ flexShrink: 1 }}>{title}</Text>
      {onPress !== undefined && (
        <Icon symbol="chevron.right" size={14} color={theme.text2} weight="semibold" />
      )}
      {accessory !== undefined && (
        <View layout={{ flex: 1, alignItems: 'flex-end' }}>
          <Text variant="subhead" color={theme.text2} numberOfLines={1}>{accessory}</Text>
        </View>
      )}
    </View>
  )
  if (onPress === undefined) return body
  return <Pressable onPress={onPress} accessibilityLabel={title}>{body}</Pressable>
}

export function Section({
  header,
  footer,
  elevated,
  children,
}: {
  header?: string
  footer?: string
  elevated?: boolean
  children: ReactNode
}) {
  const theme = useTheme()
  const rows = Children.toArray(children)
  return (
    <View layout={{ marginHorizontal: 16, marginBottom: 26 }}>
      {header !== undefined && (
        <View layout={{ marginBottom: 8, marginHorizontal: 16 }}>
          <Text variant="subhead" color={theme.text2} numberOfLines={1}>{header}</Text>
        </View>
      )}
      <View style={{ background: elevated ? theme.cell2 : theme.cell, cornerRadius: 24, cornerCurve: 'continuous' }} layout={{ overflow: 'hidden' }}>
        {rows.map((child, index) => (
          <FirstRow.Provider key={(child as { key?: string }).key ?? index} value={index === 0}>{child}</FirstRow.Provider>
        ))}
      </View>
      {footer !== undefined && (
        <View layout={{ marginTop: 8, marginHorizontal: 16 }}>
          <Text variant="caption" color={theme.text2}>{footer}</Text>
        </View>
      )}
    </View>
  )
}

export function Row({
  title,
  subtitle,
  subtitleLines = 2,
  value,
  symbol,
  symbolBackground,
  chevron,
  destructive,
  tone,
  checked,
  disabled,
  onPress,
  trailing,
  leading,
  separatorInset,
  first: firstProp,
  menu,
  onMenuSelect,
  accessibilityLabel,
}: {
  title: string
  subtitle?: string
  subtitleLines?: number
  value?: string
  symbol?: string
  symbolBackground?: string
  chevron?: boolean
  destructive?: boolean
  tone?: 'accent' | 'destructive'
  checked?: boolean
  disabled?: boolean
  onPress?: () => void
  trailing?: ReactNode
  leading?: ReactNode
  separatorInset?: number
  first?: boolean
  menu?: MenuItem[]
  onMenuSelect?: (id: string) => void
  /** Replaces the spoken title, subtitle and value. */
  accessibilityLabel?: string
}) {
  const isFirst = useContext(FirstRow)
  const first = firstProp ?? isFirst
  const theme = useTheme()
  const inset = separatorInset ?? (symbol !== undefined || leading !== undefined ? 58 : 16)
  const titleColor =
    tone === 'destructive' || destructive ? theme.red :
    tone === 'accent' ? theme.accent :
    theme.text
  const content = (
    <View
      layout={{
        flexDirection: 'row',
        alignItems: 'center',
        gap: 12,
        minHeight: 52,
        paddingHorizontal: 16,
        paddingVertical: 10,
      }}
    >
      {leading}
      {symbol !== undefined && leading === undefined && (
        <View
          layout={{ width: 30, height: 30, alignItems: 'center', justifyContent: 'center' }}
          style={{ background: symbolBackground ?? '#3a3a3c', cornerRadius: 8, cornerCurve: 'continuous' }}
        >
          <Icon symbol={symbol} size={18} color="#ffffff" />
        </View>
      )}
      <View layout={{ flex: 1, minWidth: 0 }}>
        <Text variant="body" color={titleColor} numberOfLines={2}>{title}</Text>
        {!!subtitle && (
          <Text variant="caption" color={theme.text2} numberOfLines={subtitleLines}>{subtitle}</Text>
        )}
      </View>
      {value !== undefined && (
        <Text variant="body" color={theme.text2} numberOfLines={1} layout={{ flexShrink: 1, maxWidth: '55%' }}>{value}</Text>
      )}
      {checked && <Icon symbol="checkmark" size={16} color={theme.accent} weight="semibold" />}
      {trailing}
      {chevron && (
        <Icon symbol="chevron.right" size={13} color={theme.text3} weight="semibold" />
      )}
      {first !== true && (
        <View
          layout={{ position: 'absolute', left: inset, right: 16, top: 0, height: 0.5 }}
          style={{ background: theme.sep }}
        />
      )}
    </View>
  )
  if (onPress === undefined && menu === undefined) {
    return <View style={{ opacity: disabled ? 0.4 : 1 }}>{content}</View>
  }
  return (
    <Pressable onPress={onPress} disabled={disabled} accessibilityLabel={accessibilityLabel ?? [title, subtitle, value, checked ? 'selected' : null].filter(Boolean).join(', ')} menu={menu} onMenuSelect={onMenuSelect}>
      {content}
    </Pressable>
  )
}

export function ToggleRow({
  title,
  subtitle,
  symbol,
  symbolBackground,
  value,
  onValueChange,
  disabled,
  first: firstProp,
}: {
  title: string
  subtitle?: string
  symbol?: string
  symbolBackground?: string
  value: boolean
  onValueChange?: (value: boolean) => void
  disabled?: boolean
  first?: boolean
}) {
  const isFirst = useContext(FirstRow)
  const first = firstProp ?? isFirst
  return (
    <Row
      title={title}
      subtitle={subtitle}
      symbol={symbol}
      symbolBackground={symbolBackground}
      disabled={disabled}
      first={first}
      trailing={<Switch value={value} onValueChange={onValueChange} disabled={disabled} accessibilityLabel={title} />}
    />
  )
}

export function PickerRow({
  title,
  subtitle,
  options,
  value,
  onChange,
  first: firstProp,
}: {
  title: string
  subtitle?: string
  options: PickerOption[]
  value: string
  onChange?: (value: string) => void
  first?: boolean
}) {
  const isFirst = useContext(FirstRow)
  const first = firstProp ?? isFirst
  return (
    <Row
      title={title}
      subtitle={subtitle}
      first={first}
      trailing={<Picker options={options} value={value} onChange={onChange} />}
    />
  )
}

export function SliderRow({
  title,
  subtitle,
  value,
  min,
  max,
  step,
  format,
  onValueChange,
  disabled,
  first: firstProp,
}: {
  disabled?: boolean
  title: string
  subtitle?: string
  value: number
  min?: number
  max?: number
  step?: number
  format?: (value: number) => string
  onValueChange?: (value: number) => void
  first?: boolean
}) {
  const isFirst = useContext(FirstRow)
  const first = firstProp ?? isFirst
  const theme = useTheme()
  return (
    <View layout={{ paddingHorizontal: 16, paddingVertical: 10, gap: 8 }} style={{ opacity: disabled ? 0.4 : 1 }}>
      {first !== true && (
        <View layout={{ position: 'absolute', left: 16, right: 16, top: 0, height: 0.5 }} style={{ background: theme.sep }} />
      )}
      <View layout={{ flexDirection: 'row', alignItems: 'center' }}>
        <View layout={{ flex: 1 }}>
          <Text variant="body">{title}</Text>
          {subtitle !== undefined && <Text variant="caption" color={theme.text2}>{subtitle}</Text>}
        </View>
        <Text variant="body" color={theme.text2} numberOfLines={1}>
          {format === undefined ? String(value) : format(value)}
        </Text>
      </View>
      <Slider disabled={disabled} value={value} min={min} max={max} step={step} onValueChange={onValueChange} />
    </View>
  )
}

export function StepperRow({
  title,
  subtitle,
  value,
  min,
  max,
  format,
  onValueChange,
  first: firstProp,
}: {
  format?: (value: number) => string
  title: string
  subtitle?: string
  value: number
  min?: number
  max?: number
  onValueChange?: (value: number) => void
  first?: boolean
}) {
  const isFirst = useContext(FirstRow)
  const first = firstProp ?? isFirst
  return (
    <Row
      title={title}
      subtitle={subtitle}
      value={format ? format(value) : String(value)}
      first={first}
      trailing={<Stepper value={value} min={min} max={max} onValueChange={onValueChange} />}
    />
  )
}

export function FieldRow({
  title,
  value,
  placeholder,
  onChange,
  onSubmit,
  keyboard,
  align,
  disabled,
  first: firstProp,
}: {
  title?: string
  value?: string
  placeholder?: string
  onChange?: (value: string) => void
  onSubmit?: (value: string) => void
  keyboard?: 'default' | 'url' | 'email' | 'number'
  align?: 'left' | 'right'
  disabled?: boolean
  first?: boolean
}) {
  const isFirst = useContext(FirstRow)
  const first = firstProp ?? isFirst
  const theme = useTheme()
  return (
    <View layout={{ flexDirection: 'row', alignItems: 'center', minHeight: 52, paddingHorizontal: 16, gap: 12 }}>
      {title !== undefined && <Text variant="body">{title}</Text>}
      <NativeTextField
        text={value}
        placeholder={placeholder}
        textAlign={(align ?? (title === undefined ? 'left' : 'right')) === 'left' ? 'start' : 'end'}
        keyboard={keyboard ?? 'default'}
        enabled={disabled !== true}
        onChange={onChange}
        onSubmit={onSubmit}
        layout={{ flex: 1, height: 36 }}
      />
      {first !== true && (
        <View layout={{ position: 'absolute', left: 16, right: 16, top: 0, height: 0.5 }} style={{ background: theme.sep }} />
      )}
    </View>
  )
}

export function PlainRow(props: Parameters<typeof Row>[0]) {
  return <Row chevron={props.onPress !== undefined && props.trailing === undefined} {...props} />
}
