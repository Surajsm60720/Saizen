import {
  KitLabel,
  KitMenuButton,
  KitPager,
  KitPicker,
  KitPressable,
  KitProgress,
  KitSearchField,
  KitSegmentedControl,
  KitSlider,
  KitSpinner,
  KitStepper,
  KitSwitch,
  KitTextField,
} from 'app-kit'
import { processColor, registerView, viewPropsSetters, type ColorValue, type SharedViewProps } from 'nitro-ui-renderer'
import type { MenuItem, PressableTrait, TextStyleName } from 'app-kit'

export interface NativeLabelProps extends SharedViewProps {
  text?: string
  textStyle?: TextStyleName
  color?: ColorValue
  textAlign?: 'start' | 'center' | 'end'
  numberOfLines?: number
  displayFont?: boolean
  fontWeight?: string
  fontSize?: number
}

export interface NativePressableProps extends SharedViewProps {
  disabled?: boolean
  accessibilityLabelText?: string
  accessibilityTraitsList?: PressableTrait[]
  contextMenu?: MenuItem[]
  tapMenu?: MenuItem[]
  onPress?: () => void
  onLongPress?: () => void
  onMenuSelect?: (id: string) => void
}

export interface NativeSwitchProps extends SharedViewProps {
  value?: boolean
  enabled?: boolean
  tintColor?: ColorValue
  accessibilityLabelText?: string
  onValueChange?: (value: boolean) => void
}

export interface NativeSegmentedProps extends SharedViewProps {
  segments?: string[]
  selectedIndex?: number
  enabled?: boolean
  tintColor?: ColorValue
  onChange?: (index: number) => void
}

export interface NativeStepperProps extends SharedViewProps {
  value?: number
  minimumValue?: number
  maximumValue?: number
  stepValue?: number
  enabled?: boolean
  tintColor?: ColorValue
  onValueChange?: (value: number) => void
}

export interface NativeSliderProps extends SharedViewProps {
  value?: number
  minimumValue?: number
  maximumValue?: number
  stepValue?: number
  enabled?: boolean
  minimumTrackTintColor?: ColorValue
  onValueChange?: (value: number) => void
  onSlidingComplete?: (value: number) => void
}

export interface NativePickerProps extends SharedViewProps {
  options?: string[]
  selectedIndex?: number
  enabled?: boolean
  tintColor?: ColorValue
  onChange?: (index: number) => void
}

export interface NativeMenuButtonProps extends SharedViewProps {
  title?: string
  symbol?: string
  items?: MenuItem[]
  enabled?: boolean
  tintColor?: ColorValue
  variant?: string
  onSelect?: (id: string) => void
}

export interface NativeSpinnerProps extends SharedViewProps {
  animating?: boolean
  color?: ColorValue
}

export interface NativeProgressProps extends SharedViewProps {
  progress?: number
  tintColor?: ColorValue
  trackColor?: ColorValue
}

export interface NativePagerProps extends SharedViewProps {
  onPageChange?: (page: number) => void
}

export interface NativeSearchFieldProps extends SharedViewProps {
  text?: string
  placeholder?: string
  onChange?: (text: string) => void
  onSubmit?: (text: string) => void
  onCancel?: () => void
}

export interface NativeTextFieldProps extends SharedViewProps {
  text?: string
  placeholder?: string
  textAlign?: string
  keyboard?: string
  enabled?: boolean
  onChange?: (text: string) => void
  onSubmit?: (text: string) => void
}

declare module 'nitro-ui-renderer' {
  interface ViewDefinitionMap {
    KitLabel: { view: KitLabel; props: NativeLabelProps }
    KitPressable: { view: KitPressable; props: NativePressableProps }
    KitSwitch: { view: KitSwitch; props: NativeSwitchProps }
    KitSegmentedControl: { view: KitSegmentedControl; props: NativeSegmentedProps }
    KitStepper: { view: KitStepper; props: NativeStepperProps }
    KitSlider: { view: KitSlider; props: NativeSliderProps }
    KitPicker: { view: KitPicker; props: NativePickerProps }
    KitMenuButton: { view: KitMenuButton; props: NativeMenuButtonProps }
    KitSpinner: { view: KitSpinner; props: NativeSpinnerProps }
    KitProgress: { view: KitProgress; props: NativeProgressProps }
    KitPager: { view: KitPager; props: NativePagerProps }
    KitSearchField: { view: KitSearchField; props: NativeSearchFieldProps }
    KitTextField: { view: KitTextField; props: NativeTextFieldProps }
  }
}

export const NativeLabel = registerView('KitLabel', () => new KitLabel(), {
  ...viewPropsSetters,
  text: (view, value) => { view.text = value ?? '' },
  textStyle: (view, value) => { view.textStyle = value ?? 'body' },
  color: (view, value) => { view.color = value === undefined ? 0xffffffff : processColor(value) },
  textAlign: (view, value) => { view.textAlign = value ?? 'start' },
  numberOfLines: (view, value) => { view.numberOfLines = value ?? 0 },
  displayFont: (view, value) => { view.displayFont = value ?? false },
  fontWeight: (view, value) => { view.fontWeight = value ?? '' },
  fontSize: (view, value) => { view.fontSize = value ?? 0 },
})

export const NativePressable = registerView('KitPressable', () => new KitPressable(), {
  ...viewPropsSetters,
  disabled: (view, value) => { view.disabled = value ?? false },
  accessibilityLabelText: (view, value) => { view.accessibilityLabelText = value ?? '' },
  accessibilityTraitsList: (view, value) => { view.accessibilityTraitsList = value ?? ['button'] },
  contextMenu: (view, value) => { view.contextMenu = value ?? [] },
  tapMenu: (view, value) => { view.tapMenu = value ?? [] },
  onPress: (view, value) => { view.onPress = value },
  onLongPress: (view, value) => { view.onLongPress = value },
  onMenuSelect: (view, value) => { view.onMenuSelect = value },
})

export const NativeSwitch = registerView('KitSwitch', () => new KitSwitch(), {
  ...viewPropsSetters,
  value: (view, value) => { view.value = value ?? false },
  enabled: (view, value) => { view.enabled = value ?? true },
  tintColor: (view, value) => { view.tintColor = value === undefined ? 0xe8c478ff : processColor(value) },
  accessibilityLabelText: (view, value) => { view.accessibilityLabelText = value ?? '' },
  onValueChange: (view, value) => { view.onValueChange = value },
})

export const NativeSegmentedControl = registerView('KitSegmentedControl', () => new KitSegmentedControl(), {
  ...viewPropsSetters,
  segments: (view, value) => { view.segments = value ?? [] },
  selectedIndex: (view, value) => { view.selectedIndex = value ?? 0 },
  enabled: (view, value) => { view.enabled = value ?? true },
  tintColor: (view, value) => { view.tintColor = value === undefined ? 0xe8c478ff : processColor(value) },
  onChange: (view, value) => { view.onChange = value },
})

export const NativeStepper = registerView('KitStepper', () => new KitStepper(), {
  ...viewPropsSetters,
  value: (view, value) => { view.value = value ?? 0 },
  minimumValue: (view, value) => { view.minimumValue = value ?? 0 },
  maximumValue: (view, value) => { view.maximumValue = value ?? 100 },
  stepValue: (view, value) => { view.stepValue = value ?? 1 },
  enabled: (view, value) => { view.enabled = value ?? true },
  tintColor: (view, value) => { view.tintColor = value === undefined ? 0xe8c478ff : processColor(value) },
  onValueChange: (view, value) => { view.onValueChange = value },
})

export const NativeSlider = registerView('KitSlider', () => new KitSlider(), {
  ...viewPropsSetters,
  value: (view, value) => { view.value = value ?? 0 },
  minimumValue: (view, value) => { view.minimumValue = value ?? 0 },
  maximumValue: (view, value) => { view.maximumValue = value ?? 1 },
  stepValue: (view, value) => { view.stepValue = value ?? 0 },
  enabled: (view, value) => { view.enabled = value ?? true },
  minimumTrackTintColor: (view, value) => { view.minimumTrackTintColor = value === undefined ? 0xe8c478ff : processColor(value) },
  onValueChange: (view, value) => { view.onValueChange = value },
  onSlidingComplete: (view, value) => { view.onSlidingComplete = value },
})

export const NativePicker = registerView('KitPicker', () => new KitPicker(), {
  ...viewPropsSetters,
  options: (view, value) => { view.options = value ?? [] },
  selectedIndex: (view, value) => { view.selectedIndex = value ?? 0 },
  enabled: (view, value) => { view.enabled = value ?? true },
  tintColor: (view, value) => { view.tintColor = value === undefined ? 0xebebf599 : processColor(value) },
  onChange: (view, value) => { view.onChange = value },
})

export const NativeMenuButton = registerView('KitMenuButton', () => new KitMenuButton(), {
  ...viewPropsSetters,
  title: (view, value) => { view.title = value ?? '' },
  symbol: (view, value) => { view.symbol = value ?? '' },
  items: (view, value) => { view.items = value ?? [] },
  enabled: (view, value) => { view.enabled = value ?? true },
  tintColor: (view, value) => { view.tintColor = value === undefined ? 0xffffffff : processColor(value) },
  variant: (view, value) => { view.variant = value ?? 'plain' },
  onSelect: (view, value) => { view.onSelect = value },
})

export const NativeSpinner = registerView('KitSpinner', () => new KitSpinner(), {
  ...viewPropsSetters,
  animating: (view, value) => { view.animating = value ?? true },
  color: (view, value) => { view.color = value === undefined ? 0xffffffff : processColor(value) },
})

export const NativeProgress = registerView('KitProgress', () => new KitProgress(), {
  ...viewPropsSetters,
  progress: (view, value) => { view.progress = value ?? 0 },
  tintColor: (view, value) => { view.tintColor = value === undefined ? 0xe8c478ff : processColor(value) },
  trackColor: (view, value) => { view.trackColor = value === undefined ? 0xffffff2e : processColor(value) },
})

export const NativePager = registerView('KitPager', () => new KitPager(), {
  ...viewPropsSetters,
  onPageChange: (view, value) => { view.onPageChange = value },
})

export const NativeSearchField = registerView('KitSearchField', () => new KitSearchField(), {
  ...viewPropsSetters,
  text: (view, value) => { view.text = value ?? '' },
  placeholder: (view, value) => { view.placeholder = value ?? '' },
  onChange: (view, value) => { view.onChange = value },
  onSubmit: (view, value) => { view.onSubmit = value },
  onCancel: (view, value) => { view.onCancel = value },
})

export const NativeTextField = registerView('KitTextField', () => new KitTextField(), {
  ...viewPropsSetters,
  text: (view, value) => { view.text = value ?? '' },
  placeholder: (view, value) => { view.placeholder = value ?? '' },
  textAlign: (view, value) => { view.textAlign = value ?? 'end' },
  keyboard: (view, value) => { view.keyboard = value ?? 'default' },
  enabled: (view, value) => { view.enabled = value ?? true },
  onChange: (view, value) => { view.onChange = value },
  onSubmit: (view, value) => { view.onSubmit = value },
})
