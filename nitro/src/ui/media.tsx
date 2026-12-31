import { ImageLoader } from 'nitro-ui-renderer/hybrids'
import { Children, useEffect, useState, type ComponentProps, type ReactNode } from 'react'
import {
  Image,
  View,
  useViewSize,
  type LayoutLength,
} from 'nitro-ui-renderer'
import { NativePager } from './native'
import { Icon } from './Icon'
import { Pressable } from './Pressable'
import { ProgressBar } from './controls'
import { Text } from './Text'
import { useTheme } from './theme'

const loaders = new Map<string, ImageLoader>()

function loaderFor(uri: string): ImageLoader {
  const cached = loaders.get(uri)
  if (cached !== undefined) {
    loaders.delete(uri)
    loaders.set(uri, cached)
    return cached
  }
  if (loaders.size >= 160) loaders.delete(loaders.keys().next().value!)
  const loader = new ImageLoader(async () => {
    const response = await fetch(uri)
    if (response.ok === false) {
      throw new Error(`Could not load image (${response.status})`)
    }
    return response.arrayBuffer()
  }, { allowCaching: true, decodeOnLoad: true })
  loaders.set(uri, loader)
  return loader
}

export function RemoteImage({
  uri,
  recyclingKey,
  layout,
  radius = 12,
}: {
  uri?: string | null
  recyclingKey?: string
  layout?: { width?: LayoutLength; height?: LayoutLength; aspectRatio?: number; flex?: number }
  radius?: number
}) {
  const theme = useTheme()
  const image = uri ? loaderFor(uri) : undefined
  return (
    <View
      layout={{ ...layout, overflow: 'hidden' }}
      style={{ background: theme.cell, cornerRadius: radius, cornerCurve: 'continuous' }}
    >
      {image !== undefined && (
        <Image
          image={image}
          resizeMode="cover"
          recyclingKey={recyclingKey ?? uri ?? undefined}
          layout={{ width: '100%', height: '100%' }}
        />
      )}
    </View>
  )
}

/** A soft wash of an image's colors. The renderer has no blur, so this scales a tiny copy back up. */
export function BlurredImage({ uri, layout }: {
  uri: string
  layout?: ComponentProps<typeof RemoteImage>['layout']
}) {
  const [soft, setSoft] = useState<{ uri: string; image: ComponentProps<typeof Image>['image'] } | null>(null)
  useEffect(() => {
    let cancelled = false
    void loaderFor(uri).loadImage()
      .then((image) => image.resizeAsync(6, 9))
      .then((image) => image.resizeAsync(24, 36))
      .then((image) => image.resizeAsync(192, 288))
      .then((image) => { if (!cancelled) setSoft({ uri, image }) })
      .catch(() => {})
    return () => { cancelled = true }
  }, [uri])
  return (
    <View layout={{ ...layout, overflow: 'hidden' }}>
      {soft?.uri === uri && <Image image={soft.image} resizeMode="cover" layout={{ width: '100%', height: '100%' }} />}
    </View>
  )
}

export function Rail({
  children,
  height = 230,
  pageSize = 24,
}: {
  children: ReactNode
  height?: number
  pageSize?: number
}) {
  const theme = useTheme()
  const items = Children.toArray(children)
  const [limit, setLimit] = useState(pageSize)
  const visible = items.length > limit ? items.slice(0, limit) : items
  const remaining = items.length - visible.length
  return (
    <NativePager layout={{ flexDirection: 'row', gap: 12, paddingHorizontal: 16, height, alignItems: 'flex-start', overflow: 'hidden' }}>
      {visible}
      {remaining > 0 && (
        <Pressable
          onPress={() => setLimit((n) => n + pageSize)}
          accessibilityLabel={`Show ${Math.min(remaining, pageSize)} more items`}
          layout={{ width: 96, height: Math.max(96, height - 48), alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}
          style={{ background: theme.cell, cornerRadius: 12, cornerCurve: 'continuous' }}
        >
          <Icon symbol="plus.circle" size={24} color={theme.accent} />
          <Text variant="caption" color={theme.accent} layout={{ marginTop: 6 }}>
            {`+${remaining} more`}
          </Text>
        </Pressable>
      )}
    </NativePager>
  )
}

export function ChipRow({ children, wrap = false }: { children: ReactNode; wrap?: boolean }) {
  if (wrap) {
    return (
      <View layout={{ flexDirection: 'row', flexWrap: 'wrap', gap: 8, paddingHorizontal: 16, marginBottom: 16 }}>
        {children}
      </View>
    )
  }
  return (
    <NativePager layout={{ flexDirection: 'row', gap: 8, paddingHorizontal: 16, height: 50, alignItems: 'flex-start', overflow: 'hidden' }}>
      {children}
    </NativePager>
  )
}

export function PosterCard({
  title,
  subtitle,
  uri,
  progress,
  onPress,
  width = 124,
}: {
  title?: string
  subtitle?: string
  uri?: string | null
  progress?: number
  onPress?: () => void
  width?: number | `${number}%`
}) {
  return (
    <Pressable onPress={onPress} accessibilityLabel={[title, subtitle].filter(Boolean).join(', ')} layout={{ width, flexShrink: 0 }}>
      <View>
        <View>
          <RemoteImage uri={uri} recyclingKey={uri ?? undefined} layout={{ width: '100%', aspectRatio: 2 / 3 }} radius={12} />
          {progress !== undefined && (
            <View layout={{ position: 'absolute', left: 6, right: 6, bottom: 6 }}>
              <ProgressBar progress={progress} />
            </View>
          )}
        </View>
        {title !== undefined && (
          <View layout={{ marginTop: 7 }}>
            <Text variant="subhead" weight="medium" size={14} color="#ffffff" numberOfLines={1}>{title}</Text>
            {subtitle !== undefined && <Text variant="caption" numberOfLines={1}>{subtitle}</Text>}
          </View>
        )}
      </View>
    </Pressable>
  )
}

export function PersonCard({
  name,
  subtitle,
  uri,
  onPress,
}: {
  name: string
  subtitle?: string
  uri?: string | null
  onPress?: () => void
}) {
  return (
    <Pressable onPress={onPress} accessibilityLabel={[name, subtitle].filter(Boolean).join(', ')} layout={{ width: 104, flexShrink: 0 }}>
      <View layout={{ alignItems: 'center' }}>
        <RemoteImage uri={uri} recyclingKey={uri ?? undefined} layout={{ width: 92, height: 92 }} radius={46} />
        <View layout={{ marginTop: 7, width: '100%' }}>
          <Text variant="subhead" weight="medium" size={14} color="#ffffff" align="center" numberOfLines={2}>{name}</Text>
          {subtitle !== undefined && <Text variant="caption" align="center" numberOfLines={2}>{subtitle}</Text>}
        </View>
      </View>
    </Pressable>
  )
}

export function WideCard({
  title,
  subtitle,
  uri,
  progress,
  onPress,
  width = 300,
}: {
  title?: string
  subtitle?: string
  uri?: string | null
  progress?: number
  onPress?: () => void
  width?: number | `${number}%`
}) {
  return (
    <Pressable onPress={onPress} accessibilityLabel={[title, subtitle].filter(Boolean).join(', ')} layout={{ width, flexShrink: 0 }}>
      <View>
        <View>
          <RemoteImage uri={uri} recyclingKey={uri ?? undefined} layout={{ width: '100%', height: 150 }} radius={16} />
          {progress !== undefined && (
            <View layout={{ position: 'absolute', left: 12, right: 12, bottom: 12 }}>
              <ProgressBar progress={progress} />
            </View>
          )}
        </View>
        {title !== undefined && (
          <View layout={{ marginTop: 8 }}>
            <Text variant="subhead" weight="semibold" color="#ffffff" numberOfLines={1}>{title}</Text>
            {subtitle !== undefined && <Text variant="caption" numberOfLines={1}>{subtitle}</Text>}
          </View>
        )}
      </View>
    </Pressable>
  )
}

export function Thumbnail({
  uri,
  wide,
  progress,
}: {
  uri?: string | null
  wide?: boolean
  progress?: number
}) {
  return (
    <View layout={{ width: wide ? 112 : 48, height: wide ? 63 : 70 }}>
      <RemoteImage uri={uri} layout={{ width: '100%', height: '100%' }} radius={wide ? 9 : 7} />
      {progress !== undefined && (
        <View layout={{ position: 'absolute', left: 6, right: 6, bottom: 5 }}>
          <ProgressBar progress={progress} />
        </View>
      )}
    </View>
  )
}

export function PosterGrid({
  children,
  columns = 3,
}: {
  children: ReactNode
  columns?: number
}) {
  const { ref, size } = useViewSize()
  const gap = 10
  const pad = 16
  const width = size === undefined ? undefined : (size.width - pad * 2 - gap * (columns - 1)) / columns
  return (
    <View ref={ref} layout={{ flexDirection: 'row', flexWrap: 'wrap', gap, paddingHorizontal: pad, rowGap: 18 }}>
      {Children.map(children, (child) => (
        <View layout={{ width: width ?? 110 }}>{child}</View>
      ))}
    </View>
  )
}

export function Hero({
  slides,
}: {
  slides: Array<{
    title: string
    subtitle?: string
    uri?: string
    actionTitle?: string
    onAction?: () => void
  }>
}) {
  const { ref, size } = useViewSize()
  const [page, setPage] = useState(0)
  const width = size?.width ?? 0
  return (
    <View ref={ref} layout={{ height: 480 }}>
      <NativePager
        layout={{ flex: 1, flexDirection: 'row' }}
        onPageChange={(next) => {
          if (next >= 0 && next < slides.length) setPage(next)
        }}
      >
        {slides.map((slide) => (
          <View key={slide.title} layout={{ width: width > 0 ? width : '100%', height: 480 }}>
            <RemoteImage uri={slide.uri} layout={{ width: '100%', height: '100%' }} radius={0} />
            <View
              layout={{ position: 'absolute', left: 0, right: 0, top: 0, bottom: 0 }}
              style={{
                background: {
                  type: 'linear-gradient',
                  colors: ['#00000099', '#00000000', '#00000000', '#0a0a0bd9', '#0a0a0b'],
                  locations: [0, 0.22, 0.42, 0.76, 0.97],
                  start: { x: 0.5, y: 0 },
                  end: { x: 0.5, y: 1 },
                },
              }}
            />
            <View layout={{ position: 'absolute', left: 24, right: 24, bottom: 46, alignItems: 'center' }}>
              <Text variant="display" align="center">{slide.title}</Text>
              {slide.subtitle !== undefined && (
                <View layout={{ marginTop: 8, marginBottom: 16 }}>
                  <Text variant="subhead" color="#ffffffc7" align="center">{slide.subtitle}</Text>
                </View>
              )}
              {slide.actionTitle !== undefined && (
                <Pressable onPress={slide.onAction} accessibilityLabel={slide.actionTitle}>
                  <View
                    layout={{ height: 46, paddingHorizontal: 26, alignItems: 'center', justifyContent: 'center' }}
                    style={{ background: '#7676803d', cornerRadius: 23, cornerCurve: 'continuous' }}
                  >
                    <Text variant="headline">{slide.actionTitle}</Text>
                  </View>
                </Pressable>
              )}
            </View>
          </View>
        ))}
      </NativePager>
      <View layout={{ position: 'absolute', left: 0, right: 0, bottom: 12, flexDirection: 'row', justifyContent: 'center', gap: 8 }}>
        {slides.map((slide, index) => (
          <View
            key={slide.title}
            layout={{ width: index === page ? 20 : 7, height: 7 }}
            style={{ background: index === page ? '#ffffff' : '#ffffff59', cornerRadius: 4 }}
          />
        ))}
      </View>
    </View>
  )
}

export function DetailHeader({
  title,
  subtitle,
  uri,
  actions,
  children,
}: {
  title: string
  subtitle?: string
  uri?: string | null
  actions?: ReactNode
  children?: ReactNode
}) {
  return (
    <View layout={{ paddingTop: 280, paddingHorizontal: 20, paddingBottom: 22, alignItems: 'center' }}>
      <View layout={{ position: 'absolute', left: 0, right: 0, top: 0, height: 480 }}>
        <RemoteImage uri={uri} layout={{ width: '100%', height: '100%' }} radius={0} />
        <View
          layout={{ position: 'absolute', left: 0, right: 0, top: 0, bottom: 0 }}
          style={{
            background: {
              type: 'linear-gradient',
              colors: ['#00000088', '#00000000', '#0a0a0bcc', '#0a0a0b'],
              locations: [0, 0.22, 0.62, 0.92],
              start: { x: 0.5, y: 0 },
              end: { x: 0.5, y: 1 },
            },
          }}
        />
      </View>
      <Text variant="display" align="center">{title}</Text>
      {subtitle !== undefined && (
        <View layout={{ marginTop: 6 }}>
          <Text variant="subhead" color="#ffffffb8" align="center">{subtitle}</Text>
        </View>
      )}
      {actions !== undefined && (
        <View layout={{ flexDirection: 'row', justifyContent: 'center', gap: 8, marginTop: 16, width: '100%' }}>
          {actions}
        </View>
      )}
      {children}
    </View>
  )
}

export function NoteCard({
  title,
  message,
  symbol = 'info.circle',
  onPress,
}: {
  title: string
  message?: string
  symbol?: string
  onPress?: () => void
}) {
  const theme = useTheme()
  const body = (
    <View
      layout={{ marginHorizontal: 16, padding: 16, flexDirection: 'row', alignItems: 'center', gap: 12 }}
      style={{ background: theme.cell, cornerRadius: 20, cornerCurve: 'continuous' }}
    >
      <Icon symbol={symbol} size={22} color={theme.accent} />
      <View layout={{ flex: 1 }}>
        <Text variant="headline">{title}</Text>
        {message !== undefined && <Text variant="subhead" color={theme.text2}>{message}</Text>}
      </View>
    </View>
  )
  if (onPress === undefined) return body
  return <Pressable onPress={onPress} accessibilityLabel={title}>{body}</Pressable>
}

export function EmptyState({
  symbol,
  title,
  message,
  action,
}: {
  symbol: string
  title: string
  message: string
  action?: ReactNode
}) {
  const theme = useTheme()
  return (
    <View layout={{ alignItems: 'center', paddingHorizontal: 40, paddingVertical: 70, gap: 8 }}>
      <Icon symbol={symbol} size={56} color={theme.text2} layout={{ marginBottom: 8 }} />
      <Text variant="title2" align="center">{title}</Text>
      <Text variant="subhead" color={theme.text2} align="center">{message}</Text>
      {action}
    </View>
  )
}

export function Skeleton({
  width,
  height,
  radius = 12,
}: {
  width?: LayoutLength
  height: number
  radius?: number
}) {
  return (
    <View
      layout={{ width: width ?? '100%', height }}
      style={{ background: '#1f1f22', cornerRadius: radius, opacity: 0.85 }}
    />
  )
}

export function Prose({
  text,
  expanded,
  onToggle,
}: {
  text: string
  expanded: boolean
  onToggle: () => void
}) {
  const theme = useTheme()
  const cut = text.length > 220 && expanded === false
  return (
    <View layout={{ marginHorizontal: 16 }}>
      <Text variant="body" color="#ffffffd6" numberOfLines={cut ? 5 : 0}>{text}</Text>
      {text.length > 220 && (
        <Pressable onPress={onToggle} accessibilityLabel={expanded ? 'Show less' : 'Read more'} layout={{ marginTop: 6 }}>
          <Text variant="body" color={theme.accent}>{expanded ? 'Show less' : 'Read more'}</Text>
        </Pressable>
      )}
    </View>
  )
}

export function Facts({ items }: { items: Array<{ label: string; value: string }> }) {
  const theme = useTheme()
  return (
    <View layout={{ marginHorizontal: 16, gap: 10 }}>
      {items.map((item) => (
        <View key={item.label} layout={{ flexDirection: 'row', gap: 20 }}>
          <View layout={{ width: 92 }}>
            <Text variant="subhead" color={theme.text2}>{item.label}</Text>
          </View>
          <View layout={{ flex: 1 }}>
            <Text variant="subhead" color={theme.text}>{item.value}</Text>
          </View>
        </View>
      ))}
    </View>
  )
}
