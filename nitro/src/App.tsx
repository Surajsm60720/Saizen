import { Component, useEffect, useRef, useState, type ComponentType, type ReactNode } from 'react'
import { createBottomTabNavigator, createStackNavigator, NavigationContainer, type TabBarSymbol } from 'nitro-ui-navigation'
import { bootstrapApp } from '@/lib/app/bootstrap'
import { useAdultMode, useAppearance } from '@/lib/app/hooks'
import { getPlaybackController } from '@/lib/app/playbackController'
import { appearanceTokens } from '@/lib/theme/appearance'
import { setHapticHandler } from '@/host/install'
import type { RouteDef, RouteName, Routes } from '@/nav/routes'
import { routes as browse } from '@/screens/browse'
import { routes as title } from '@/screens/title'
import { routes as more } from '@/screens/more'
import { routes as adult } from '@/screens/adult'
import { Button, EmptyState, haptic, palette, Screen, ThemeProvider, useTheme, View } from '@/ui'

const Stack = createStackNavigator<Routes>()
const Tab = createBottomTabNavigator<Routes>()

class Boundary extends Component<{ children: ReactNode }, { failed: boolean }> {
  state = { failed: false }
  static getDerivedStateFromError() {
    return { failed: true }
  }
  componentDidCatch(error: unknown) {
    console.error(error)
  }
  render() {
    if (!this.state.failed) return this.props.children
    return (
      <Screen title="" largeTitle={false}>
        <EmptyState
          symbol="exclamationmark.triangle"
          title="Something went wrong"
          message="This screen hit an unexpected error."
          action={<Button title="Try again" variant="primary" fill={false} onPress={() => this.setState({ failed: false })} />}
        />
      </Screen>
    )
  }
}

const all: RouteDef[] = [...browse, ...title, ...more, ...adult].map((r) => {
  const Inner = r.component
  const Guarded = (props: object) => (
    <Boundary>
      <Inner {...props} />
    </Boundary>
  )
  return { ...r, component: Guarded }
})
const roots: RouteName[] = ['Home', 'Search', 'Schedule', 'AdultHome', 'Settings']
const pushed = all.filter((r) => !roots.includes(r.name))

const render = (r: RouteDef) => <Stack.Screen key={r.name} name={r.name} component={r.component} options={r.options} />

function makeStack(root: RouteName): ComponentType {
  const first = all.find((r) => r.name === root)!
  return function TabStack() {
    return (
      <Stack.Navigator initialRouteName={root}>
        {render(first)}
        {pushed.map(render)}
      </Stack.Navigator>
    )
  }
}

const tabs: [RouteName, string, TabBarSymbol['sfSymbol'], ComponentType][] = [
  ['HomeTab', 'Home', 'house.fill', makeStack('Home')],
  ['SearchTab', 'Search', 'magnifyingglass', makeStack('Search')],
  ['ScheduleTab', 'Schedule', 'calendar', makeStack('Schedule')],
  ['AdultTab', 'Adult', 'flame.fill', makeStack('AdultHome')],
  ['MoreTab', 'More', 'ellipsis', makeStack('Settings')],
]

function Tabs() {
  const adultOn = useAdultMode()
  const { accent } = useTheme()
  return (
    <Tab.Navigator screenOptions={{ tabBarActiveTintColor: accent }}>
      {tabs
        .filter(([name]) => adultOn || name !== 'AdultTab')
        .map(([name, label, sfSymbol, component]) => (
          <Tab.Screen key={name} name={name} component={component} options={{ title: label, tabBarIcon: { sfSymbol } }} />
        ))}
    </Tab.Navigator>
  )
}

function Shell() {
  const ref = useRef<any>(null)
  useEffect(() => {
    const controller = getPlaybackController()
    let open = false
    return controller.subscribe(() => {
      const next = controller.getSnapshot().sheetOpen
      if (next === open || !ref.current) return
      open = next
      const current = ref.current.getCurrentRoute()?.name
      if (next && current !== 'Sources') ref.current.navigate('Sources')
      if (!next && current === 'Sources') ref.current.goBack()
    })
  }, [])
  return (
    <NavigationContainer ref={ref}>
      <Tabs />
    </NavigationContainer>
  )
}

setHapticHandler((kind) => haptic(kind))

export function App() {
  const [ready, setReady] = useState(false)
  const appearance = useAppearance()
  useEffect(() => {
    bootstrapApp()
      .catch((e) => console.error(e))
      .finally(() => setReady(true))
  }, [])
  if (!ready) return <View layout={{ flex: 1 }} style={{ background: palette.bg }} />
  return (
    <ThemeProvider accent={appearanceTokens(appearance).accentHex}>
      <Shell />
    </ThemeProvider>
  )
}
