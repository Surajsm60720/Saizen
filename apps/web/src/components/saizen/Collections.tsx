'use client'

import { useEffect, useState } from 'react'
import { Bookmark, Check, Plus } from 'lucide-react'
import { Button } from '@/components/ui/button'
import { Sheet, SheetContent, SheetTitle, SheetTrigger } from '@/components/ui/sheet'
import { PosterCard, PosterRail } from '@/components/saizen'
import { isIncognitoMode } from '@/lib/privacy/incognito'
import {
  createCollection, readCollections, saveCollections, toggleTitle,
  type Collection, type CollectionItem
} from '@/lib/watch/collections'

export function CollectionPicker({ item }: { item: CollectionItem }) {
  const [lists, setLists] = useState<Collection[]>([])
  const [name, setName] = useState('')
  const [error, setError] = useState('')

  function save(next: Collection[]) {
    if (isIncognitoMode()) return
    try {
      saveCollections(next)
      setLists(next)
      setError('')
    } catch {
      setError('Could not save on this device.')
    }
  }

  return (
    <Sheet onOpenChange={open => {
      if (open) setLists(readCollections())
      setName('')
      setError('')
    }}>
      <SheetTrigger asChild>
        <Button variant="outline" className="min-h-11 gap-1.5">
          <Bookmark className="size-4" />Collections
        </Button>
      </SheetTrigger>
      <SheetContent side="bottom" className="max-h-[80svh] overflow-y-auto p-5 pb-[calc(1.25rem+var(--safe-bottom))]">
        <SheetTitle>Save to a collection</SheetTitle>
        <p className="text-meta">Only on this device</p>
        <form className="flex gap-2" onSubmit={event => {
          event.preventDefault()
          const next = createCollection(lists, name)
          if (next === lists) {
            setError('Choose a different name.')
            return
          }
          save(toggleTitle(next, name.trim(), item))
          setName('')
        }}>
          <input value={name} onChange={event => setName(event.target.value)} maxLength={40}
            placeholder="Collection name" aria-label="Collection name"
            className="min-w-0 flex-1 rounded-xl bg-muted px-3 text-base" />
          <Button type="submit" disabled={!name.trim()} className="min-h-11 gap-1">
            <Plus className="size-4" />Create
          </Button>
        </form>
        {error && <p role="alert" className="text-sm text-destructive">{error}</p>}
        {lists.map(list => {
          const saved = list.items.some(entry => entry.id === item.id)
          return (
            <button key={list.name} type="button" aria-pressed={saved}
              className="flex min-h-11 items-center justify-between gap-3 border-t border-border/60 text-left"
              onClick={() => save(toggleTitle(lists, list.name, item))}>
              <span className="break-all">{list.name}</span>
              {saved && <Check className="size-4 shrink-0 text-primary" />}
            </button>
          )
        })}
      </SheetContent>
    </Sheet>
  )
}

export function CollectionRails() {
  const [lists, setLists] = useState<Collection[]>([])
  useEffect(() => {
    const refresh = () => setLists(readCollections())
    refresh()
    window.addEventListener('pageshow', refresh)
    return () => window.removeEventListener('pageshow', refresh)
  }, [])
  return lists.filter(list => list.items.length).map(list => (
    <PosterRail key={list.name} title={list.name}>
      {list.items.map(item => (
        <PosterCard key={item.id} title={item.title} image={item.cover}
          href={`/app/anime/?id=${item.id}`} size="lg" />
      ))}
    </PosterRail>
  ))
}
