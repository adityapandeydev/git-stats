import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { lookImage, profilePreview, renderCard } from '../src/services/profilePreview.js'
import { DEFAULT_CONFIG, compileReadme, normalizeConfig } from '../src/services/profileConfig.js'
import { DEMO_DATA } from '../src/services/demo.js'
const { instance } = await WebAssembly.instantiate(readFileSync(new URL('../public/engine.wasm', import.meta.url)), {})
const engine = instance.exports
const config = normalizeConfig(DEFAULT_CONFIG)

test('preview renders exactly the exported README markup with local images', () => {
  const { document, failures } = profilePreview({ engine, config, userData: DEMO_DATA })
  assert.deepEqual(failures, [])
  const markup = document.match(/<article class="markdown-body">([\s\S]*)<\/article>/)[1]
  const strip = html => html.replace(/src="[^"]*"/g, 'src="LOCAL"')
  assert.equal(strip(markup), strip(compileReadme(config)))
  assert.doesNotMatch(document, /raw\.githubusercontent\.com|<script|Authorization/)
  assert.match(document, /default-src 'none'/)
})

test('cards without profile data show the sample developer and say so', () => {
  const data = { ...DEMO_DATA, source: 'public', available: ['languages', 'radar'] }
  const { failures, samples } = profilePreview({ engine, config, userData: data })
  assert.deepEqual(failures, [])
  assert.deepEqual(samples.sort(), ['milestones', 'rhythm', 'stats', 'streak', 'velocity'])
  assert.deepEqual(profilePreview({ engine, config, userData: DEMO_DATA }).samples, [])
  assert.equal(profilePreview({ engine, config, userData: null }).samples.length, 7)
  const own = { ...data, languages: [{ name: 'Fortran', size: 10, percentage: 100, color: '#4d41b1' }], repositories: undefined }
  assert.match(renderCard(engine, 'languages', config, own).svg, /Fortran/)
})

test('look pictures follow the requested style whatever the layout is', () => {
  for (const look of ['3d', '2d', 'mixed']) assert.match(lookImage(engine, { ...config, layout: [] }, look, DEMO_DATA), /viewBox="0 0 992 632"/)
  assert.match(lookImage(engine, config, 'classic', DEMO_DATA), /Most Used Languages/)
})

test('light mode and empty layouts stay usable', () => {
  const empty = normalizeConfig({ ...DEFAULT_CONFIG, layout: [] })
  const { document } = profilePreview({ engine, config: empty, userData: DEMO_DATA, light: true })
  assert.match(document, /color-scheme:light/)
  assert.match(document, /<article class="markdown-body"><\/article>/)
})

test('three-card rows are one image with no clashing ids', () => {
  for (const style of ['2d', '3d']) {
    const { document, failures } = profilePreview({ engine, config: normalizeConfig({ ...DEFAULT_CONFIG, style }), userData: DEMO_DATA })
    assert.deepEqual(failures, [])
    const images = [...document.matchAll(/src="data:image\/svg\+xml;charset=utf-8,([^"]*)"/g)].map(m => decodeURIComponent(m[1]))
    assert.equal(images.length, 5)
    assert.match(images[0], /^<svg [^>]*viewBox="0 0 992 632"/)
    assert.equal(images[0].match(/<svg /g).length, 4)
    const ids = [...images[0].matchAll(/ id="([^"]+)"/g)].map(m => m[1])
    assert.equal(new Set(ids).size, ids.length)
  }
})
