import { Kit } from 'app-kit'
import { createContext, useContext, useEffect, useMemo, useState, type ReactNode } from 'react'
import { processColor } from 'nitro-ui-renderer'
import { palette } from './tokens'

export interface Theme {
  accent: string
  onAccent: string
  bg: string
  groupedBg: string
  cell: string
  cell2: string
  fill: string
  sep: string
  text: string
  text2: string
  text3: string
  red: string
  glassFallback: string
  setAccent: (color: string) => void
}

const ThemeContext = createContext<Theme | undefined>(undefined)

export function onAccentFor(accent: string): string {
  const hex = accent.replace('#', '')
  const value = hex.length === 3
    ? hex.split('').map((part) => part + part).join('')
    : hex.slice(0, 6)
  const r = Number.parseInt(value.slice(0, 2), 16) / 255
  const g = Number.parseInt(value.slice(2, 4), 16) / 255
  const b = Number.parseInt(value.slice(4, 6), 16) / 255
  const luminance = 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
  return luminance > 0.3 ? '#141416' : '#ffffff'
}

function channel(value: number): number {
  return value <= 0.03928 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4
}

export function ThemeProvider({
  accent: accentProp = palette.accent,
  children,
}: {
  accent?: string
  children: ReactNode
}) {
  const [accent, setAccent] = useState(accentProp)

  useEffect(() => {
    setAccent(accentProp)
  }, [accentProp])

  useEffect(() => {
    Kit.setInterfaceStyle('dark')
    Kit.setWindowTint(processColor(accent))
  }, [accent])

  const theme = useMemo<Theme>(() => ({
    accent,
    onAccent: onAccentFor(accent),
    bg: palette.bg,
    groupedBg: palette.groupedBg,
    cell: palette.cell,
    cell2: palette.cell2,
    fill: palette.fill,
    sep: palette.sep,
    text: palette.text,
    text2: palette.text2,
    text3: palette.text3,
    red: palette.red,
    glassFallback: palette.glassFallback,
    setAccent,
  }), [accent])

  return <ThemeContext.Provider value={theme}>{children}</ThemeContext.Provider>
}

export function ElevatedTheme({ children }: { children: ReactNode }) {
  const theme = useTheme()
  const value = useMemo(() => ({ ...theme, cell: theme.cell2 }), [theme])
  return <ThemeContext.Provider value={value}>{children}</ThemeContext.Provider>
}

export function useTheme(): Theme {
  const theme = useContext(ThemeContext)
  if (theme === undefined) {
    throw new Error('useTheme must be used inside ThemeProvider.')
  }
  return theme
}
