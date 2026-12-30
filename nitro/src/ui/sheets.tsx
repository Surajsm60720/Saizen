import { Kit } from 'app-kit'
import { useLayoutEffect, useRef, type ReactNode } from 'react'
import { processColor, ScrollView, ScrollViewContent, View, useRootContext, useSafeAreaInsets } from 'nitro-ui-renderer'
import { Button } from './Button'
import { palette } from './tokens'
import { ElevatedTheme, useTheme } from './theme'

export function SheetFooter({ children }: { children: ReactNode }) {
  const insets = useSafeAreaInsets()
  return (
    <View layout={{ flexDirection: 'row', gap: 10, paddingHorizontal: 16, paddingTop: 12, paddingBottom: insets.bottom + 10 }}>
      {children}
    </View>
  )
}

export function SheetScreen({
  title,
  onClose,
  onConfirm,
  confirmTitle = 'Done',
  confirmDisabled = false,
  footer,
  children,
}: {
  title: string
  onClose: () => void
  onConfirm?: () => void
  confirmTitle?: string
  confirmDisabled?: boolean
  footer?: ReactNode
  children: ReactNode
}) {
  const theme = useTheme()
  const controller = useRootContext()

  const handlers = useRef({ onClose, onConfirm })
  handlers.current = { onClose, onConfirm }
  const canConfirm = onConfirm !== undefined
  useLayoutEffect(() => {
    Kit.applyNavigationChrome(
      controller,
      title,
      false,
      false,
      true,
      processColor(theme.accent),
      processColor(palette.cell),
      false,
      '',
      [{ id: 'close', symbol: 'xmark', accessibilityLabel: 'Close' }],
      !canConfirm ? [] : [{
        id: 'confirm',
        title: confirmTitle,
        prominent: true,
        disabled: confirmDisabled,
        accessibilityLabel: confirmTitle,
      }],
      (id) => {
        if (id === 'close') handlers.current.onClose()
        if (id === 'confirm') handlers.current.onConfirm?.()
      },
      () => {},
      () => {},
      () => {},
      () => {},
    )
  }, [controller, title, theme.accent, canConfirm, confirmTitle, confirmDisabled])

  return (
    <View layout={{ flex: 1 }} style={{ background: palette.cell }}>
      <ScrollView layout={{ flex: 1 }} showsVerticalScrollIndicator={false} contentInsetAdjustmentBehavior="automatic">
        <ScrollViewContent layout={{ paddingTop: 8, paddingBottom: 24 }}>
          <ElevatedTheme>{children}</ElevatedTheme>
        </ScrollViewContent>
      </ScrollView>
      {footer !== undefined && <SheetFooter>{footer}</SheetFooter>}
    </View>
  )
}

export function SheetAction({ title, onPress, disabled }: { title: string; onPress: () => void; disabled?: boolean }) {
  return <Button title={title} variant="primary" onPress={onPress} disabled={disabled} />
}
