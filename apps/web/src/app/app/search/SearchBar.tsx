import type { Ref } from 'react'
import { CircleX, LoaderCircle, Search, SlidersHorizontal } from 'lucide-react'

export function SearchBar({
  inputRef, term, loading, count, onChange, onClear, onSubmit, onFilters
}: {
  inputRef: Ref<HTMLInputElement>
  term: string
  loading: boolean
  count: number
  onChange: (term: string) => void
  onClear: () => void
  onSubmit: () => void
  onFilters: () => void
}) {
  return (
    <form
      role="search"
      onSubmit={(e) => {
        e.preventDefault()
        if (!loading) onSubmit()
      }}
      className="flex items-center rounded-xl bg-muted/70 ring-1 ring-white/10 focus-within:ring-primary"
    >
      <button type="submit" aria-label="Search" disabled={loading} className="grid size-11 shrink-0 place-items-center">
        {loading ? <LoaderCircle className="size-4 motion-safe:animate-spin" /> : <Search className="size-4" />}
      </button>
      <input
        ref={inputRef}
        aria-label="Title or keyword"
        className="h-11 min-w-0 flex-1 bg-transparent text-base outline-none placeholder:text-muted-foreground"
        placeholder="Title or keyword"
        value={term}
        enterKeyHint="search"
        onChange={(e) => onChange(e.target.value)}
      />
      {term ? (
        <button className="grid size-11 place-items-center text-muted-foreground" type="button" aria-label="Clear search" onClick={onClear}>
          <CircleX className="size-4" />
        </button>
      ) : null}
      <button type="button" className="flex min-h-11 min-w-11 items-center justify-center gap-1 px-2" aria-label="Open filters" onClick={onFilters}>
        <SlidersHorizontal className="size-4" />
        {count > 0 ? <span className="text-sm font-bold text-primary">{count}</span> : null}
      </button>
    </form>
  )
}
