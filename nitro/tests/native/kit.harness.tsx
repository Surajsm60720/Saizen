import { Kit } from 'app-kit'
import { describe, expect, it, render, waitFor } from 'nitro-ui-harness'
import { Text } from '../../src/ui/Text'
import { ThemeProvider } from '../../src/ui/theme'
import { Pressable } from '../../src/ui/Pressable'
import { Slider } from '../../src/ui/controls'

describe('Kit', () => {
  it('registers Quando for display titles', () => {
    expect(Kit.hasFont('Quando')).toBe(true)
  })

  it('renders text, pressable, and slider', async () => {
    await render(
      <ThemeProvider>
        <Text variant="display">Saizen</Text>
        <Pressable accessibilityLabel="Open">
          <Text>Open</Text>
        </Pressable>
        <Slider value={40} min={0} max={90} step={5} />
      </ThemeProvider>,
    )
    await waitFor(() => {
      expect(Kit.hasFont('Quando-Regular') || Kit.hasFont('Quando')).toBe(true)
    })
  })
})
