import { displayTitle } from '@/lib/anilist'
import { useSchedule, type ScheduleRow } from '@/lib/app/useSchedule'
import { openMedia, useNav } from '@/nav/routes'
import { Button, Chip, ChipRow, EmptyState, Row, Screen, SectionHeader, SegmentedControl, Spinner, Text, Thumbnail, View } from '@/ui'

export function Schedule() {
  const nav = useNav()
  const schedule = useSchedule()
  const rows = (items: ScheduleRow[], upcoming: boolean) => items.map((item, index) => (
    <Row key={item.id} title={displayTitle(item.media)} chevron
      leading={<Thumbnail uri={item.media.coverImage?.large} />}
      subtitle={[item.local.labelTime, 'Episode ' + item.episode, item.media.format,
        upcoming && schedule.today && index === 0 ? 'Up next' : null].filter(Boolean).join(' · ')}
      onPress={() => openMedia(nav, item.media.id)} />
  ))
  return (
    <Screen title="Schedule" largeTitle={false} onRefresh={schedule.reload} refreshing={schedule.loading}>
      {schedule.listOn && <SegmentedControl options={['Season', 'My list']} value={schedule.isMyList ? 'My list' : 'Season'}
        onChange={value => schedule.setMode(value === 'Season' ? 'season' : 'watching')} />}
      <View layout={{ flexDirection: 'row', alignItems: 'center', paddingHorizontal: 16, marginTop: 20, marginBottom: 12 }}>
        <Text variant="title2" layout={{ flex: 1 }}>{schedule.weekLabel}</Text>
        <Button title="Today" variant="tinted" size="small" onPress={schedule.goToday} />
      </View>
      <ChipRow wrap>
        {schedule.weekDays.map((day, index) => (
          <Chip key={day.dateKey} title={day.labelDay + ' ' + day.dateNum + ' · ' + schedule.counts[index]}
            selected={schedule.selectedDay === index} onPress={() => schedule.setSelectedDay(index)} />
        ))}
      </ChipRow>
      {schedule.loading ? <Spinner /> : schedule.error ? (
        <EmptyState symbol="wifi.exclamationmark" title="Schedule unavailable" message="Check your connection and try again."
          action={<Button title="Retry" onPress={schedule.reload} />} />
      ) : schedule.dayRows.length === 0 ? (
        <EmptyState symbol="calendar" title="Nothing scheduled" message="Choose another day to see upcoming episodes." />
      ) : (
        <>
          {schedule.upcoming.length > 0 && <SectionHeader title={schedule.today ? 'Coming up' : schedule.selectedMeta.labelDay} />}
          {rows(schedule.upcoming, true)}
          {schedule.earlier.length > 0 && <SectionHeader title="Earlier today" />}
          {rows(schedule.earlier, false)}
        </>
      )}
    </Screen>
  )
}
