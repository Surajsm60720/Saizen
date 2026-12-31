import { useCallback, useEffect, useRef, useState } from 'react'
import {
  PROVIDER_NAMES, canSignIn, readAccounts, refreshLists, signIn, signInError, signOut, type AccountState, type Provider,
} from '@/lib/app/accounts'
import { useAdultMode, useIncognitoMode } from '@/lib/app/hooks'
import { subscribeAuthChanged } from '@/lib/auth'
import { chooseFolder, disconnectFolder, isFolderConnected, syncHistory } from '@/lib/watch/deviceSync'
import { Row, Screen, Section, Spinner, View, alert, confirm, toast } from '@/ui'

type Task = Provider | 'refresh' | 'sync'
const PROVIDERS: Provider[] = ['anilist', 'mal']
const STATE_LABELS: Record<AccountState, string> = { signedOut: 'Signed out', signedIn: 'Signed in', expired: 'Session expired' }

export function Accounts() {
  const [accounts, setAccounts] = useState<Record<Provider, AccountState> | null>(null)
  const [folder, setFolder] = useState(isFolderConnected)
  const [task, setTask] = useState<Task | null>(null)
  const running = useRef(false)
  const incognito = useIncognitoMode()
  const adult = useAdultMode()
  const paused = incognito || adult

  const reload = useCallback(() => { void readAccounts().then(setAccounts) }, [])
  useEffect(() => {
    reload()
    return subscribeAuthChanged(reload)
  }, [reload])

  const run = async (name: Task, work: () => Promise<void>) => {
    if (running.current) return
    running.current = true
    setTask(name)
    try {
      await work()
    } finally {
      running.current = false
      setTask(null)
      setFolder(isFolderConnected())
      reload()
    }
  }

  const connect = (provider: Provider) => run(provider, async () => {
    try {
      await signIn(provider)
      toast('Signed in with ' + PROVIDER_NAMES[provider])
    } catch (error) {
      const message = signInError(provider, error)
      if (message) await alert('Couldn’t sign in', message)
    }
  })

  const disconnect = async (provider: Provider) => {
    const name = PROVIDER_NAMES[provider]
    if (!await confirm(`Sign out of ${name}?`, 'Watch history on this iPhone stays. New episodes won’t update your list.',
      { confirmTitle: 'Sign out', destructive: true })) return
    await run(provider, async () => {
      await signOut(provider)
      toast('Signed out of ' + name)
    })
  }

  const refresh = () => run('refresh', async () => {
    const failed = await refreshLists()
    if (failed.length === 0) toast('Lists updated')
    else await alert('Couldn’t update every list', failed.map(({ provider, signedOut }) => signedOut ?
      `Your ${PROVIDER_NAMES[provider]} session expired. Sign in again.` :
      `${PROVIDER_NAMES[provider]} didn’t respond. Try again later.`).join('\n'))
  })

  const sync = (choose: boolean) => run('sync', async () => {
    try {
      const before = isFolderConnected()
      if (choose && !await chooseFolder()) return
      if (!choose) await syncHistory()
      if (isFolderConnected()) toast('Watch history synced')
      else if (before) await alert('Folder not found', 'Choose the shared folder again to keep syncing.')
    } catch {
      await alert('Couldn’t sync', 'Check that the folder is available in Files and try again.')
    }
  })

  const forget = async () => {
    if (!await confirm('Disconnect this folder?', 'This iPhone stops syncing. The history file stays in the folder.',
      { confirmTitle: 'Disconnect', destructive: true })) return
    await run('sync', async () => {
      await disconnectFolder()
      toast('Folder disconnected')
    })
  }

  const busy = task !== null
  const connected = accounts !== null && PROVIDERS.some(provider => accounts[provider] !== 'signedOut')
  return (
    <Screen title="Accounts & sync" largeTitle={false}>
      <View layout={{ height: 12 }} />
      {PROVIDERS.map(provider => {
        const state = accounts?.[provider]
        const name = PROVIDER_NAMES[provider]
        return (
          <Section key={provider} footer={state === 'expired' ? 'Sign in again to keep your list up to date.' :
            state === 'signedOut' && !canSignIn(provider) ? 'Sign-in isn’t available in this version.' : undefined}>
            <Row title={name} value={state ? STATE_LABELS[state] : undefined}
              trailing={state === undefined || task === provider ? <Spinner /> : undefined} />
            {(state === 'signedOut' || state === 'expired') && (
              <Row title={state === 'expired' ? `Sign in to ${name} again` : `Sign in to ${name}`} tone="accent"
                disabled={busy || !canSignIn(provider)} onPress={() => void connect(provider)} />
            )}
            {(state === 'signedIn' || state === 'expired') && (
              <Row title={`Sign out of ${name}`} tone="destructive" disabled={busy} onPress={() => void disconnect(provider)} />
            )}
          </Section>
        )
      })}
      <Section footer={incognito ? 'Lists don’t update in Incognito.' : connected ? 'Gets your latest progress and sends episodes that are waiting.' :
        'Sign in to see your list in Continue Watching.'}>
        <Row title="Refresh lists" tone="accent" disabled={busy || !connected || incognito} onPress={() => void refresh()}
          trailing={task === 'refresh' ? <Spinner /> : undefined} />
      </Section>
      <Section header="Device sync" footer={paused ? 'Sync is paused in Incognito and Adult Mode.' : folder ?
        'Watch history syncs when you open Saizen and while you watch.' :
        'Choose the same iCloud Drive folder here and on your Mac to share watch history.'}>
        {folder ? <Row title="Sync now" tone="accent" disabled={busy || paused} onPress={() => void sync(false)}
          trailing={task === 'sync' ? <Spinner /> : undefined} /> :
          <Row title="Choose folder" symbol="folder" disabled={busy || paused} onPress={() => void sync(true)}
            trailing={task === 'sync' ? <Spinner /> : undefined} />}
        {folder && <Row title="Change folder" disabled={busy || paused} onPress={() => void sync(true)} />}
        {folder && <Row title="Disconnect folder" tone="destructive" disabled={busy} onPress={() => void forget()} />}
      </Section>
    </Screen>
  )
}
