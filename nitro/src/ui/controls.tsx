import {
  NativeMenuButton,
  NativePicker,
  NativeProgress,
  NativeSearchField,
  NativeSegmentedControl,
  NativeSlider,
  NativeSpinner,
  NativeStepper,
  NativeSwitch,
} from './native'
import { useTheme } from './theme'
import type { MenuItem } from 'app-kit'

export type PickerOption = string | { value: string; label: string }

function optionValue(option: PickerOption): string {
  return typeof option === 'string' ? option : option.value
}

function optionLabel(option: PickerOption): string {
  return typeof option === 'string' ? option : option.label
}

export function Switch({
  value,
  onValueChange,
  disabled,
  accessibilityLabel,
}: {
  value: boolean
  onValueChange?: (value: boolean) => void
  disabled?: boolean
  accessibilityLabel?: string
}) {
  const theme = useTheme()
  return (
    <NativeSwitch
      value={value}
      enabled={disabled !== true}
      tintColor={theme.accent}
      accessibilityLabelText={accessibilityLabel}
      onValueChange={onValueChange}
    />
  )
}

export function SegmentedControl({
  options,
  value,
  onChange,
  disabled,
}: {
  options: string[]
  value: string
  onChange?: (value: string) => void
  disabled?: boolean
}) {
  const selectedIndex = Math.max(0, options.indexOf(value))
  return (
    <NativeSegmentedControl
      segments={options}
      selectedIndex={selectedIndex}
      enabled={disabled !== true}
      onChange={(index) => {
        const next = options[index]
        if (next !== undefined) onChange?.(next)
      }}
      layout={{ height: 36, marginHorizontal: 16, marginBottom: 18 }}
    />
  )
}

export function Stepper({
  value,
  min = 0,
  max = 100,
  step = 1,
  onValueChange,
  disabled,
}: {
  value: number
  min?: number
  max?: number
  step?: number
  onValueChange?: (value: number) => void
  disabled?: boolean
}) {
  const theme = useTheme()
  return (
    <NativeStepper
      value={value}
      minimumValue={min}
      maximumValue={max}
      stepValue={step}
      enabled={disabled !== true}
      tintColor={theme.accent}
      onValueChange={onValueChange}
    />
  )
}

export function Slider({
  value,
  min = 0,
  max = 1,
  step,
  onValueChange,
  onSlidingComplete,
  disabled,
}: {
  value: number
  min?: number
  max?: number
  step?: number
  onValueChange?: (value: number) => void
  onSlidingComplete?: (value: number) => void
  disabled?: boolean
}) {
  const theme = useTheme()
  return (
    <NativeSlider
      value={value}
      minimumValue={min}
      maximumValue={max}
      stepValue={step ?? 0}
      enabled={disabled !== true}
      minimumTrackTintColor={theme.accent}
      onValueChange={onValueChange}
      onSlidingComplete={onSlidingComplete}
      layout={{ height: 28, width: '100%' }}
    />
  )
}

export function Picker({
  options,
  value,
  onChange,
  disabled,
}: {
  options: PickerOption[]
  value: string
  onChange?: (value: string) => void
  disabled?: boolean
}) {
  const theme = useTheme()
  const labels = options.map(optionLabel)
  const values = options.map(optionValue)
  const selectedIndex = Math.max(0, values.indexOf(value))
  return (
    <NativePicker
      options={labels}
      selectedIndex={selectedIndex}
      enabled={disabled !== true}
      tintColor={theme.text2}
      onChange={(index) => {
        const next = values[index]
        if (next !== undefined) onChange?.(next)
      }}
    />
  )
}

export function Menu({
  title,
  symbol,
  items,
  onSelect,
  disabled,
  variant = 'plain',
}: {
  title?: string
  symbol?: string
  items: MenuItem[]
  onSelect?: (id: string) => void
  disabled?: boolean
  variant?: 'plain' | 'filled'
}) {
  const theme = useTheme()
  return (
    <NativeMenuButton
      title={title}
      symbol={symbol}
      items={items}
      enabled={disabled !== true}
      tintColor={theme.text}
      variant={variant}
      onSelect={onSelect}
    />
  )
}

export function Spinner({ color }: { color?: string }) {
  const theme = useTheme()
  return <NativeSpinner animating color={color ?? theme.text} layout={{ width: 22, height: 22 }} />
}

export function ProgressBar({ progress }: { progress: number }) {
  const theme = useTheme()
  return (
    <NativeProgress
      progress={Math.max(0, Math.min(1, progress))}
      tintColor={theme.accent}
      trackColor="#ffffff2e"
      layout={{ height: 4, width: '100%' }}
    />
  )
}

export function SearchField({
  value,
  placeholder = 'Search',
  onChange,
  onSubmit,
  onCancel,
}: {
  value?: string
  placeholder?: string
  onChange?: (text: string) => void
  onSubmit?: (text: string) => void
  onCancel?: () => void
}) {
  return (
    <NativeSearchField
      text={value}
      placeholder={placeholder}
      onChange={onChange}
      onSubmit={onSubmit}
      onCancel={onCancel}
      layout={{ height: 44, marginHorizontal: 16, marginBottom: 14 }}
    />
  )
}
