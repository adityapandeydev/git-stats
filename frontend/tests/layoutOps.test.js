import { test } from 'node:test'
import assert from 'node:assert/strict'
import { isListed, toggleName } from '../src/services/cardRequest.js'
import { addRow, autoPlace, canPlace, deleteRow, findCard, moveRow, LOOKS, applyLook, applyPreset, lookOf, upgradeSaved, placeCard, removeCard, swapSides, switchStyle } from '../src/services/layoutOps.js'
import { DEFAULT_CONFIG, PRESETS, cardStyle, normalizeConfig, placedCards, rowImages } from '../src/services/profileConfig.js'

const base = () => [{ type: 'stack', cards: ['streak', 'stats', 'languages'] }, { type: 'pair', cards: ['radar', null] }, { type: 'wide', cards: ['milestones'] }]

test('placing from the palette fills a slot and returns the occupant to the palette', () => {
  const next = placeCard(base(), 'velocity', 1, 0)
  assert.deepEqual(next[1].cards, ['velocity', null])
  assert.equal(findCard(next, 'radar'), null)
})

test('dragging between slots swaps cards when both moves are valid', () => {
  const next = placeCard(base(), 'stats', 1, 0)
  assert.deepEqual(next[0].cards, ['streak', 'radar', 'languages'])
  assert.deepEqual(next[1].cards, ['stats', null])
  // radar cannot go into a wide row, so streak (wide-capable) <-> milestones works but stats does not.
  assert.equal(canPlace(base(), 'stats', 2, 0), false)
  assert.equal(canPlace(base(), 'streak', 2, 0), true)
  assert.deepEqual(placeCard(base(), 'streak', 2, 0)[0].cards, ['milestones', 'stats', 'languages'])
})

test('invalid drops leave the layout unchanged', () => {
  const layout = base()
  assert.equal(placeCard(layout, 'languages', 1, 1), layout)
  assert.equal(placeCard(layout, 'stats', 0, 2), layout)
  // Swapping languages into a pair row would put it in a slot that rejects it.
  assert.equal(canPlace(layout, 'radar', 0, 2), false)
})

test('rows can be added, moved and removed without mutating the input', () => {
  const layout = base()
  const added = addRow(layout, 'pair')
  assert.equal(added.length, 4)
  assert.equal(layout.length, 3)
  assert.deepEqual(moveRow(layout, 0, 1).map(r => r.type), ['pair', 'stack', 'wide'])
  assert.equal(moveRow(layout, 0, -1), layout)
  assert.deepEqual(deleteRow(layout, 1).map(r => r.type), ['stack', 'wide'])
  assert.deepEqual(removeCard(layout, 'stats')[0].cards, ['streak', null, 'languages'])
})

test('auto-place uses the first free slot or adds a fitting row', () => {
  assert.deepEqual(autoPlace(base(), 'rhythm')[1].cards, ['radar', 'rhythm'])
  const full = autoPlace(autoPlace(base(), 'rhythm'), 'velocity')
  assert.deepEqual(full.at(-1), { type: 'pair', cards: ['velocity', null] })
  const withoutLanguages = removeCard(base(), 'languages')
  assert.deepEqual(autoPlace(withoutLanguages, 'languages')[0].cards, ['streak', 'stats', 'languages'])
  assert.deepEqual(autoPlace([], 'languages'), [{ type: 'stack', cards: [null, null, 'languages'] }])
})

test('languages can be swapped with any normal card in the new styles', () => {
  const layout = [{ type: 'pair', cards: ['languages', 'stats'] }, { type: 'pair', cards: ['radar', null] }]
  assert.deepEqual(placeCard(layout, 'languages', 1, 0, '3d').map(r => r.cards), [['radar', 'stats'], ['languages', null]])
  assert.deepEqual(autoPlace([], 'languages', '2d'), [{ type: 'pair', cards: ['languages', null] }])
})

test('swapping sides only touches the chosen three-card row', () => {
  const left = swapSides(base(), 0)
  assert.equal(left[0].side, 'left')
  assert.equal(swapSides(left, 0)[0].side, 'right')
  assert.equal(swapSides(base(), 1)[1].side, undefined)
})

test('ready-made layouts keep settings, fill every slot and work in every style', () => {
  for (const preset of PRESETS) for (const style of ['3d', '2d', 'classic']) {
    const start = switchStyle(normalizeConfig({ ...DEFAULT_CONFIG, theme: 'nord' }), style)
    const next = applyPreset(start, preset)
    assert.equal(next.theme, 'nord')
    assert.equal(next.style, style)
    assert.deepEqual(placedCards(next).sort(), preset.layout.flatMap(r => r.cards).sort())
    if (style !== 'classic') assert.ok(next.layout.every(r => r.cards.every(Boolean)) && rowImages(next).length === preset.layout.length)
  }
})

test('language chips add and remove names from the filter', () => {
  assert.equal(toggleName('', 'HTML'), 'HTML')
  assert.equal(toggleName('html, CSS', 'HTML'), 'CSS')
  assert.equal(toggleName('CSS', 'Jupyter Notebook'), 'CSS, Jupyter Notebook')
  assert.ok(isListed(' css ,qml', 'CSS') && !isListed('css', 'C'))
})

test('mixed look spreads 3D cards, survives layouts and keeps the grid', () => {
  const five = applyPreset(normalizeConfig(DEFAULT_CONFIG), PRESETS.find(p => p.id === 'five'))
  const mixed = applyLook(five, 'mixed')
  assert.equal(lookOf(mixed), 'mixed')
  assert.deepEqual(['streak', 'stats', 'languages', 'rhythm', 'velocity'].map(id => cardStyle(id, mixed)), ['3d', '2d', '2d', '2d', '3d'])
  for (const preset of PRESETS) {
    const next = applyPreset(mixed, preset)
    assert.equal(lookOf(next), 'mixed', preset.id)
    assert.ok(next.layout.every(r => r.cards.every(Boolean)))
  }
  for (const { id } of LOOKS) for (const from of LOOKS) assert.equal(lookOf(applyLook(applyLook(five, from.id), id)), id)
})

test('designs saved before styles existed open in the new default', () => {
  const old = { version: 1, theme: 'nord', radius: 4.5, layout: DEFAULT_CONFIG.layout }
  for (const saved of [old, { ...old, style: 'classic' }]) {
    const config = upgradeSaved(saved)
    assert.equal(config.style, '3d')
    assert.equal(config.theme, 'nord')
    assert.equal(config.radius, 14)
    assert.deepEqual(placedCards(config).sort(), placedCards(DEFAULT_CONFIG).sort())
  }
  assert.equal(upgradeSaved({ ...old, style: '2d' }).style, '2d')
})

test('switching style never loses a card', () => {
  const c = normalizeConfig({ ...DEFAULT_CONFIG, layout: [{ type: 'pair', cards: ['languages', 'stats'] }, { type: 'wide', cards: ['radar'] }, { type: 'pair', cards: ['streak', 'rhythm'] }] })
  const classic = switchStyle(c, 'classic')
  assert.deepEqual(placedCards(classic).sort(), placedCards(c).sort())
  assert.equal(classic.radius, 4.5)
  assert.deepEqual(normalizeConfig(classic), classic)
  assert.equal(switchStyle({ ...c, radius: 20 }, '2d').radius, 20)
})
