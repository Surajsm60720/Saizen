import type { SFSymbolSource, SymbolWeight } from 'nitro-ui-renderer'

/** Builds an SF Symbol source from a runtime name. */
export function sfSymbol(name: string, weight: SymbolWeight = 'regular'): SFSymbolSource {
  return { sfSymbol: name as SFSymbolSource['sfSymbol'], weight }
}
