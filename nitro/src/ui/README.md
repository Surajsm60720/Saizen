# Saizen UI

Shared design system for every NitroUI screen. Import from `src/ui`. Do not import `src/lib` from this package.

Wrap the app once:

```tsx
import { ThemeProvider } from './ui'

export function App() {
  return (
    <ThemeProvider>
      <NavigationContainer>{/* stacks */}</NavigationContainer>
    </ThemeProvider>
  )
}
```

The default accent is `#e8c478`. `ThemeProvider` follows later `accent` prop changes. `onAccent` is computed from the accent luminance. Change it at runtime with `useTheme().setAccent('#7eb8ff')`. The window tint follows the accent.

## Theme tokens

Dark background `#0a0a0b`, grouped cells `#1c1c1e`, elevated sheet cells `#2c2c2e`, secondary text `#ebebf599`. UI text uses SF Pro through Dynamic Type. Display titles use Quando, registered from the Kit package.

## Text

```tsx
<Text variant="largeTitle">Home</Text>
<Text variant="title2">Continue</Text>
<Text variant="display">Frieren</Text>
<Text variant="body">Synopsis</Text>
<Text variant="footnote">Updated today</Text>
<Text variant="caption">TV · 2023</Text>
<Text weight="medium" size={14}>Card title</Text>
```

Variants: `largeTitle`, `title`, `title2`, `headline`, `body`, `subhead`, `footnote`, `caption`, `display`. `Text` accepts `string | number`, optional `weight` and `size`, and the renderer's layout and style props.

`Icon` draws an SF Symbol. `View` is re-exported from the renderer.

## Pressable

```tsx
<Pressable
  onPress={open}
  onLongPress={preview}
  disabled={busy}
  accessibilityLabel="Open Frieren"
  contextMenu={[{ id: 'share', title: 'Share' }]}
  menu={[{ id: 'copy', title: 'Copy' }]}
  onMenuSelect={(id) => share(id)}
>
  <PosterCard title="Frieren" />
</Pressable>
```

`Pressable` is a `UIView` with a tap recognizer, so a parent scroll view can still drag. Long press and context menus install only when those handlers or items exist. `menu` opens a tap-triggered pull-down on any custom content. If `accessibilityLabel` is omitted, the label is derived from child text.

## Buttons, chips, glass

```tsx
<Button title="Continue" variant="primary" onPress={play} />
<Button title="Trailer" variant="secondary" />
<Button title="Filter" variant="tinted" />
<Button title="More" variant="glass" />
<Button title="Skip" variant="plain" fill={false} />
<Button title="Delete" variant="destructive" />
<Button title="Edit" variant="secondary" size="small" />
<Button title="Saving" variant="primary" loading />
<IconButton symbol="ellipsis" variant="soft" accessibilityLabel="More" onPress={openMenu} />
<ActionButton symbol="play.fill" title="Continue" onPress={play} />
<Chip title="Action" selected onPress={toggle} />
<ChipRow>
  <Chip title="Action" />
  <Chip title="Drama" />
</ChipRow>
```

`Button` separates `variant` (`primary`, `secondary`, `tinted`, `glass`, `plain`, `destructive`) from `size` (`large`, `small`), plus `fill` and `loading`. `IconButton` variants are `filled`, `soft`, `glass`, and `plain`.

Use `Glass` only on chrome and floating controls. Content cards stay opaque. In-content `Menu` buttons use `plain` or `filled`, not blue text on glass.

## Grouped lists

```tsx
<Section header="Playback" footer="Applies to the next episode.">
  <ToggleRow title="Auto skip" symbol="forward.end.fill" value={skip} onValueChange={setSkip} />
  <PickerRow title="Quality" options={[{ value: '1080p', label: '1080p' }]} value={quality} onChange={setQuality} />
  <SliderRow title="Skip intro" value={seconds} min={0} max={90} step={5} format={(n) => `${n}s`} onValueChange={setSeconds} />
  <StepperRow title="Downloads" value={count} min={1} max={4} onValueChange={setCount} />
  <FieldRow title="Name" value={name} placeholder="Display name" onChange={setName} onSubmit={save} />
  <Row title="Account" symbol="person.fill" tone="accent" checked chevron onPress={openAccount} />
  <Row title="Delete" tone="destructive" onPress={remove} />
</Section>
<PlainRow title="Episode 1" subtitle="12 min left" onPress={play} />
```

`SectionHeader` is 22pt bold white with 28pt top and 12pt bottom spacing. Grouped headers and footers inset 16. The first row in a `Section` has no separator above it. `FieldRow` is controlled, right-aligns the value by default, and supports `onSubmit` plus `keyboard` (`default`, `url`, `email`, `number`).

## Controls

```tsx
<Switch value={on} onValueChange={setOn} accessibilityLabel="Incognito" />
<SegmentedControl options={['Season', 'Week']} value={source} onChange={setSource} />
<Stepper value={n} min={0} max={12} onValueChange={setN} />
<Slider value={p} min={0} max={90} step={5} onValueChange={setP} />
<Picker options={['Watching', 'Completed']} value={status} onChange={setStatus} />
<Menu title="Sort" variant="filled" items={[{ id: 'score', title: 'Score' }]} onSelect={sort} />
<SearchField value={query} placeholder="Find a list" onChange={setQuery} />
<Spinner />
<ProgressBar progress={0.62} />
```

The segmented control uses the system neutral selection. Slider and Stepper keep the requested value when bounds arrive later, then clamp. Slider snaps to `step` when one is set.

## Screen chrome and navigation options

Declare the native stack options, then render `Screen` with the same title and chrome. `Screen` scopes navigation chrome and pull-to-refresh to its own view controller.

```tsx
<Stack.Screen
  name="Home"
  component={Home}
  options={screenOptions({ title: 'Home', largeTitle: true })}
/>

function Home() {
  return (
    <Screen
      title="Home"
      largeTitle
      search
      searchPlaceholder="Anime"
      searchText={query}
      onSearchChange={setQuery}
      onSearchCancel={() => setQuery('')}
      rightButtons={[{ id: 'filter', symbol: 'line.3.horizontal.decrease', accessibilityLabel: 'Filter' }]}
      onButtonPress={(id) => { if (id === 'filter') openFilter() }}
      overlay={<Button title="Shuffle" variant="glass" size="small" fill={false} />}
    >
      <Hero slides={slides} />
      <SectionHeader title="Continue" onPress={openContinue} />
      <Rail>
        <PosterCard title="Frieren" subtitle="TV · 2023" uri={poster} onPress={open} />
      </Rail>
    </Screen>
  )
}
```

The large title is drawn in the content and moves into the navigation bar on scroll.

`Screen` can turn scrolling off (`scroll={false}`) so a nitro `List` can own the gesture. Pass a `scrollRef` to call `scrollToTop()`. `brand` floats at the top left over artwork on `bleed` screens. `overlay` floats above the tab bar.

Transparent bars over artwork:

```tsx
<Stack.Screen name="Title" options={screenOptions({ title: 'Frieren' })} />

<Screen title="Frieren" largeTitle={false} transparent bleed>
  <DetailHeader
    title="Frieren"
    subtitle="TV · 28 episodes"
    uri={banner}
    actions={<ActionButton symbol="play.fill" title="Continue" onPress={play} />}
  />
</Screen>
```

The bar starts transparent. After the user scrolls, the inline title appears.

`Rail`, `ChipRow` and `Hero` scroll sideways through `NativePager`. Don't use the renderer's horizontal `ScrollView`: its content is capped at the screen width, so it can't scroll.

## Sheets

Present a modal route, then use the sheet helpers. `SheetScreen` uses the native bar with SF Symbol close and a confirm item, scrolls its content, and paints grouped cells with the elevated color.

```tsx
<Stack.Screen
  name="EditList"
  component={EditList}
  options={sheetOptions({ title: 'Edit', detents: [0.55, 1], grabber: true })}
/>

function EditList({ navigation }) {
  return (
    <SheetScreen
      title="Edit"
      onClose={() => navigation.goBack()}
      onConfirm={save}
      confirmDisabled={dirty === false}
      footer={<SheetAction title="Save" onPress={save} />}
    >
      <SearchField placeholder="Find a list" onChange={setQuery} />
      <Section elevated>
        <PickerRow title="Status" options={['Watching']} value="Watching" />
      </Section>
    </SheetScreen>
  )
}
```

## Media and empty states

```tsx
<RemoteImage uri={url} recyclingKey={id} layout={{ width: 124, aspectRatio: 2 / 3 }} />
<Hero slides={[{ title: 'Frieren', subtitle: 'TV', uri, actionTitle: 'Watch', onAction: play }]} />
<WideCard title="Frieren" subtitle="Episode 6" uri={wide} progress={0.4} />
<Thumbnail uri={poster} progress={0.4} />
<PosterGrid>
  <PosterCard title="Frieren" uri={url} width="100%" />
</PosterGrid>
<PersonCard name="Atsumi" subtitle="Voice" uri={face} />
<BlurredImage uri={face} layout={{ width: '100%', height: 330 }} />
<NoteCard title="New season" message="Winter titles are landing this week." />
<EmptyState symbol="magnifyingglass" title="No results" message="Try another title." />
<Skeleton height={180} />
<Prose text={synopsis} expanded={open} onToggle={() => setOpen(!open)} />
<Facts items={[{ label: 'Studio', value: 'Madhouse' }]} />
```

`Hero` uses a native paging scroll view. `PosterGrid` measures its width and sizes columns. `DetailHeader` uses taller art, a smoother gradient, and an action row slot.

## Overlays and services

```tsx
await alert('Removed', 'The download was deleted.')
const ok = await confirm('Delete?', 'This cannot be undone.', { destructive: true })
const choice = await menu('Download', [{ id: 'wifi', title: 'Wi-Fi only' }])
toast('Saved')
haptic('success')
clipboardSet(title)
await share(title, url)
const color = await pickColor('#e8c478')
```

## Performance

Rows stay light: native UIKit controls, cached `ImageLoader`s, and no per-render gesture recognizers. Keep list rows to text, one image, and at most one control. Keep Screen chrome callbacks in refs; chrome reapplies only when the serialized config changes.
