// Offline documentation samples. Never writes live generated/ cards or bento artifacts.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { DEMO_DATA } from '../src/services/demo.js'
import { DEFAULT_CONFIG, PRESETS, composeGroup, composeRows, normalizeConfig, placedCards } from '../src/services/profileConfig.js'
import { applyLook } from '../src/services/layoutOps.js'
import { cardRequest } from '../src/services/cardRequest.js'
import { renderNative } from '../src/services/engine.js'
const { instance } = await WebAssembly.instantiate(readFileSync(new URL('../public/engine.wasm', import.meta.url)), {})
const configFor = (id, options = {}) => normalizeConfig({ ...DEFAULT_CONFIG, style: 'classic', radius: 4.5, layout: [{ type: 'pair', cards: [id, null] }], options: { ...DEFAULT_CONFIG.options, timezone: 5.5, ...options } })
for (const id of ['streak', 'stats', 'rhythm', 'radar', 'velocity', 'milestones']) {
  writeFileSync(new URL(`../../preview/${id}/standard.svg`, import.meta.url), renderNative(instance.exports, cardRequest(id, configFor(id), DEMO_DATA)))
  if (id === 'streak') writeFileSync(new URL('../../preview/streak/minimal.svg', import.meta.url), renderNative(instance.exports, cardRequest(id, configFor(id, { sparkline: false }), DEMO_DATA)))
}
for (const style of ['3d', '2d']) {
  const config = normalizeConfig({ ...DEFAULT_CONFIG, style, options: { ...DEFAULT_CONFIG.options, timezone: 5.5 } })
  const folder = new URL(`../../preview/${style}/`, import.meta.url)
  const card = id => renderNative(instance.exports, cardRequest(id, config, DEMO_DATA))
  mkdirSync(folder, { recursive: true })
  for (const id of placedCards(config)) writeFileSync(new URL(`${id}.svg`, folder), card(id))
  writeFileSync(new URL('group.svg', folder), composeGroup(config.layout[0], card))
}
const five = normalizeConfig({ ...DEFAULT_CONFIG, layout: PRESETS.find(p => p.id === 'five').layout, options: { ...DEFAULT_CONFIG.options, timezone: 5.5 } })
const mixed = applyLook(five, 'mixed')
mkdirSync(new URL('../../preview/mixed/', import.meta.url), { recursive: true })
writeFileSync(new URL('../../preview/mixed/profile.svg', import.meta.url), composeRows(mixed.layout, id => renderNative(instance.exports, cardRequest(id, mixed, DEMO_DATA))))
console.log('Updated the documentation previews using labelled sample data.')
