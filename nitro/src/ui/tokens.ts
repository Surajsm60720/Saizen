/** Default Saizen dark palette. Accent is overridden by {@linkcode ThemeProvider}. */
export const palette = {
  bg: '#0a0a0b',
  groupedBg: '#000000',
  cell: '#1c1c1e',
  cell2: '#2c2c2e',
  fill: '#7676803d',
  sep: '#5454588c',
  text: '#ffffff',
  text2: '#ebebf599',
  text3: '#ebebf54d',
  accent: '#e8c478',
  onAccent: '#141416',
  red: '#ff453a',
  glassFallback: '#26262ab3',
} as const

export const space = {
  xs: 4,
  sm: 8,
  md: 12,
  lg: 16,
  xl: 24,
  xxl: 28,
} as const

export const radius = {
  card: 12,
  group: 24,
  chip: 17,
  button: 25,
  tile: 8,
} as const

export const ACCENTS: ReadonlyArray<readonly [string, string]> = [
  ['Gold', '#e8c478'],
  ['Sky', '#7eb8ff'],
  ['Azure', '#3b82f6'],
  ['Indigo', '#818cf8'],
  ['Teal', '#2dd4bf'],
  ['Mint', '#4ade80'],
  ['Violet', '#c084fc'],
  ['Rose', '#fb7185'],
]
