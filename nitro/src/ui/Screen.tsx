import { Kit, type BarButton } from 'app-kit'
import { useLayoutEffect, useRef, useState, type ReactNode, type Ref } from 'react'
import {
  processColor,
  ScrollView,
  ScrollViewContent,
  View,
  useRootContext,
  useSafeAreaInsets,
} from 'nitro-ui-renderer'
import { useTheme } from './theme'
import { Text } from './Text'

export interface ScreenHandle {
  scrollToTop: (animated?: boolean) => void
}

export function Screen({
  title,
  largeTitle = true,
  transparent = false,
  search = false,
  searchPlaceholder = 'Search',
  searchText,
  searchFocused,
  leftButtons,
  rightButtons,
  onButtonPress,
  onMenuSelect,
  onSearchChange,
  onSearchSubmit,
  onSearchCancel,
  onRefresh,
  refreshing = false,
  grouped = false,
  bleed = false,
  scroll = true,
  brand,
  overlay,
  scrollRef,
  children,
}: {
  title: string
  largeTitle?: boolean
  transparent?: boolean
  search?: boolean
  searchPlaceholder?: string
  searchText?: string
  searchFocused?: boolean
  leftButtons?: BarButton[]
  rightButtons?: BarButton[]
  onButtonPress?: (id: string) => void
  onMenuSelect?: (buttonId: string, itemId: string) => void
  onSearchChange?: (query: string) => void
  onSearchSubmit?: (query: string) => void
  onSearchCancel?: () => void
  onRefresh?: () => void
  refreshing?: boolean
  grouped?: boolean
  bleed?: boolean
  scroll?: boolean
  brand?: ReactNode
  overlay?: ReactNode
  scrollRef?: Ref<ScreenHandle>
  children: ReactNode
}) {
  const theme = useTheme()
  const insets = useSafeAreaInsets()
  const controller = useRootContext()
  const collapsible = transparent || (largeTitle && scroll)
  const [scrolled, setScrolled] = useState(false)
  const titleVisible = collapsible ? scrolled : true
  const threshold = transparent ? 280 : 36
  const callbacks = useRef({
    onButtonPress,
    onMenuSelect,
    onSearchChange,
    onSearchSubmit,
    onSearchCancel,
    onRefresh,
  })
  callbacks.current = {
    onButtonPress,
    onMenuSelect,
    onSearchChange,
    onSearchSubmit,
    onSearchCancel,
    onRefresh,
  }

  const chromeKey = JSON.stringify({
    title,
    largeTitle,
    transparent,
    titleVisible,
    text: theme.accent,
    bg: grouped ? theme.groupedBg : theme.bg,
    search,
    searchPlaceholder,
    leftButtons: leftButtons ?? [],
    rightButtons: rightButtons ?? [],
  })

  useLayoutEffect(() => {
    Kit.applyNavigationChrome(
      controller,
      title,
      largeTitle,
      transparent,
      titleVisible,
      processColor(theme.accent),
      processColor(grouped ? theme.groupedBg : theme.bg),
      search,
      searchPlaceholder,
      leftButtons ?? [],
      rightButtons ?? [],
      (id) => callbacks.current.onButtonPress?.(id),
      (buttonId, itemId) => callbacks.current.onMenuSelect?.(buttonId, itemId),
      (query) => callbacks.current.onSearchChange?.(query),
      (query) => callbacks.current.onSearchSubmit?.(query),
      () => callbacks.current.onSearchCancel?.(),
    )
  }, [controller, chromeKey])

  useLayoutEffect(() => {
    if (searchText === undefined) return
    Kit.setSearchText(controller, searchText)
  }, [controller, searchText])

  useLayoutEffect(() => {
    if (searchFocused === true) {
      Kit.focusSearch(controller)
    }
  }, [controller, searchFocused])

  const hasRefresh = onRefresh !== undefined
  useLayoutEffect(() => {
    if (callbacks.current.onRefresh === undefined && onRefresh === undefined) {
      Kit.setRefreshControl(controller, false, processColor(theme.accent), undefined)
      return
    }
    if (onRefresh === undefined) {
      Kit.setRefreshControl(controller, false, processColor(theme.accent), undefined)
      return
    }
    Kit.setRefreshControl(controller, refreshing, processColor(theme.accent), () => {
      callbacks.current.onRefresh?.()
    })
    return () => {
      Kit.setRefreshControl(controller, false, processColor(theme.accent), undefined)
    }
  }, [controller, hasRefresh, refreshing, theme.accent])

  useLayoutEffect(() => {
    if (scrollRef === undefined || scrollRef === null) return
    const handle: ScreenHandle = {
      scrollToTop: (animated = true) => {
        Kit.scrollToTop(controller, animated)
      },
    }
    if (typeof scrollRef === 'function') {
      scrollRef(handle)
      return () => {
        scrollRef(null)
      }
    }
    scrollRef.current = handle
    return () => {
      scrollRef.current = null
    }
  }, [controller, scrollRef])

  const body = (
    <>
      {largeTitle && !transparent && scroll && title !== '' && (
        <Text variant="largeTitle" layout={{ marginHorizontal: 16, marginBottom: 12 }}>{title}</Text>
      )}
      {brand !== undefined && !bleed && (
        <View layout={{ paddingHorizontal: 16, paddingTop: 4, paddingBottom: 8, alignItems: 'flex-start' }}>
          {brand}
        </View>
      )}
      {children}
    </>
  )

  return (
    <View layout={{ flex: 1 }} style={{ background: grouped ? theme.groupedBg : theme.bg }}>
      {scroll ? (
        <ScrollView
          layout={{ flex: 1 }}
          showsVerticalScrollIndicator={false}
          contentInsetAdjustmentBehavior={bleed ? 'never' : 'automatic'}
          onScroll={(event) => {
            if (!collapsible) return
            const offset = event.contentOffset.y + (bleed ? 0 : insets.top)
            const next = offset > threshold
            if (next !== scrolled) setScrolled(next)
          }}
        >
          <ScrollViewContent
            layout={{
              paddingBottom: (bleed ? insets.bottom : 0) + 32,
              paddingTop: bleed ? 0 : 8,
            }}
          >
            {body}
          </ScrollViewContent>
        </ScrollView>
      ) : (
        <View layout={{ flex: 1 }}>{body}</View>
      )}
      {brand !== undefined && bleed && !scrolled && (
        <View layout={{ position: 'absolute', left: 16, top: Math.max(0, insets.top - 54), height: 44, justifyContent: 'center' }} isUserInteractionEnabled={false}>
          {brand}
        </View>
      )}
      {overlay !== undefined && (
        <View layout={{ position: 'absolute', left: 0, right: 0, bottom: insets.bottom + 12, alignItems: 'center' }}>
          {overlay}
        </View>
      )}
    </View>
  )
}
