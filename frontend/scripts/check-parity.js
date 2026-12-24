import { spawnSync } from 'node:child_process'
import { mkdtempSync, readFileSync, writeFileSync, unlinkSync, rmdirSync, readdirSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import assert from 'node:assert/strict'
import { DEMO_DATA } from '../src/services/demo.js'
import { THEMES } from '../src/constants/themes.js'

const root = fileURLToPath(new URL('../../', import.meta.url))
const directory = mkdtempSync(join(tmpdir(), 'gitstats-parity-'))
const executable = join(directory, process.platform === 'win32' ? 'fixture.exe' : 'fixture')
const input = join(directory, 'input.json'), output = join(directory, 'output.svg')
try {
  const build = spawnSync('zig', ['build-exe', 'src/studio_fixture.zig', '-O', 'ReleaseSafe', `-femit-bin=${executable}`], { cwd: root, stdio: 'inherit' })
  assert.equal(build.status, 0, 'Native fixture runner must compile')
  const { instance: { exports: engine } } = await WebAssembly.instantiate(readFileSync(new URL('../public/engine.wasm', import.meta.url)), {})
  const encoder = new TextEncoder(), decoder = new TextDecoder()
  let cases = 0
  const cards = ['languages', 'streak', 'stats', 'rhythm', 'radar', 'velocity', 'milestones']
  const sizes = { languages: ['standard', 'tall'], streak: ['standard', 'wide'], rhythm: ['standard', 'wide'], radar: ['standard', 'wide'], milestones: ['standard', 'wide'] }
  const variants = [['classic', 'standard'], ['2d'], ['3d']].flatMap(([style, only]) => cards.flatMap(card => (only ? [only] : sizes[card] || ['standard']).map(size => ({ card, style, size }))))
  for (const theme of THEMES) for (const { card, style, size } of variants) {
    const json = JSON.stringify({ card, style, size, theme: theme.id, username: 'demo', width: card === 'languages' ? 400 : 424, height: card === 'languages' ? 294 : 180, languages: DEMO_DATA.languages, metrics: DEMO_DATA.metrics, streak: DEMO_DATA.streak, rhythm: DEMO_DATA.rhythm, velocity: DEMO_DATA.velocity })
    writeFileSync(input, json)
    const native = spawnSync(executable, [input, output], { cwd: root, encoding: 'utf8' })
    assert.equal(native.status, 0, native.stderr)
    const bytes = encoder.encode(json), pointer = engine.studio_alloc(bytes.length)
    new Uint8Array(engine.memory.buffer, pointer, bytes.length).set(bytes)
    try {
      const result = engine.studio_render(pointer, bytes.length)
      assert.ok(result)
      const svg = decoder.decode(new Uint8Array(engine.memory.buffer, result, engine.studio_output_len()))
      assert.equal(svg, readFileSync(output, 'utf8'), `${theme.id}/${card}/${style}/${size}: browser and native SVG differ`)
      cases++
    } finally { engine.studio_free(pointer, bytes.length) }
  }
  console.log(`${cases} native/browser comparisons passed (${variants.length} card versions × ${THEMES.length} themes).`)
} finally {
  // Only direct files in our freshly created temporary directory; never recurse.
  for (const name of readdirSync(directory)) unlinkSync(join(directory, name))
  rmdirSync(directory)
}
