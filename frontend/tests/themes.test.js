import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { THEMES } from '../src/constants/themes.js'

// Themes are written twice: for the engine and for Studio's swatches.
test('every Studio theme matches the engine theme of the same name', () => {
  const zig = readFileSync(new URL('../../src/renderer/themes.zig', import.meta.url), 'utf8')
  for (const theme of THEMES) {
    const block = zig.match(new RegExp(`\\.name = "${theme.id}"[\\s\\S]*?\\};`))?.[0]
    assert.ok(block, `${theme.id} is missing from src/renderer/themes.zig`)
    for (const [key, field] of [['bg', 'bg_color'], ['title', 'title_color'], ['text', 'text_color'], ['muted', 'muted_color'], ['border', 'border_color']]) {
      assert.equal(theme[key].toLowerCase(), block.match(new RegExp(`${field} = "([^"]+)"`))[1].toLowerCase(), `${theme.id} ${key}`)
    }
  }
})
