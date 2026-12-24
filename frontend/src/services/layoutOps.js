// Pure layout edits for the Studio canvas. Every function returns a new layout.
import { ROW_TYPES, STYLES, cardStyle, normalizeConfig, placedCards, slotAccepts, styleRadius } from './profileConfig.js'

const clone = layout => layout.map(row => ({ ...row, cards: [...row.cards] }))

/** Where a card currently is, or null. */
export function findCard(layout, id) {
  for (let r = 0; r < layout.length; r++) {
    const s = layout[r].cards.indexOf(id)
    if (s >= 0) return { r, s }
  }
  return null
}

/** Can `id` be dropped into row r, slot s (swapping with any occupant)? */
export function canPlace(layout, id, r, s, style) {
  const row = layout[r]
  if (!row || !slotAccepts(row.type, s, id, style)) return false
  const from = findCard(layout, id)
  const occupant = row.cards[s]
  // A swap must also be valid for the card being displaced.
  if (from && occupant && occupant !== id) return slotAccepts(layout[from.r].type, from.s, occupant, style)
  return true
}

/**
 * Drop a card into a slot. A card dragged from another slot swaps with the
 * occupant; a card dragged from the palette sends the occupant back to it.
 */
export function placeCard(layout, id, r, s, style) {
  if (!canPlace(layout, id, r, s, style)) return layout
  const next = clone(layout)
  const from = findCard(next, id)
  const occupant = next[r].cards[s]
  if (from) next[from.r].cards[from.s] = occupant && occupant !== id ? occupant : null
  next[r].cards[s] = id
  return next
}

export const removeCard = (layout, id) => layout.map(row => ({ ...row, cards: row.cards.map(c => (c === id ? null : c)) }))

export const addRow = (layout, type) => (ROW_TYPES[type] ? [...clone(layout), { type, cards: Array(ROW_TYPES[type].slots).fill(null) }] : layout)

export const deleteRow = (layout, r) => layout.filter((_, i) => i !== r)

export function moveRow(layout, r, delta) {
  const to = r + delta
  if (to < 0 || to >= layout.length) return layout
  const next = clone(layout)
  ;[next[r], next[to]] = [next[to], next[r]]
  return next
}

/** First empty slot that accepts the card, adding a suitable row if none exists. */
export function autoPlace(layout, id, style) {
  if (findCard(layout, id)) return layout
  for (let r = 0; r < layout.length; r++) {
    for (let s = 0; s < layout[r].cards.length; s++) if (!layout[r].cards[s] && slotAccepts(layout[r].type, s, id, style)) return placeCard(layout, id, r, s, style)
  }
  const pair = slotAccepts('pair', 0, id, style)
  const grown = addRow(layout, pair ? 'pair' : 'stack')
  return placeCard(grown, id, grown.length - 1, pair ? 0 : 2, style)
}

/** Move the tall languages card to the other side of a stack row. */
export const swapSides = (layout, r) => layout.map((row, i) => (i === r && row.type === 'stack' ? { ...row, side: row.side === 'left' ? 'right' : 'left' } : row))

// Normalize a config; cards that the style can't show in their slot move to a new one.
function settle(config) {
  const next = normalizeConfig(config)
  const kept = next.layout.filter((row, r) => row.cards.some(Boolean) || !config.layout[r].cards.some(Boolean))
  const placed = placedCards(next)
  return { ...next, layout: placedCards(config).filter(id => !placed.includes(id)).reduce((layout, id) => autoPlace(layout, id, next.style), kept) }
}

/** Change the style of all cards. */
export function switchStyle(config, style) {
  const radius = config.radius === styleRadius(config.style) ? styleRadius(style) : config.radius
  return settle({ ...config, style, styles: {}, radius })
}

/** What people choose between: one style for every card, or 3D and 2D mixed. */
export const LOOKS = [...STYLES.filter(s => s.id !== 'classic'), { id: 'mixed', name: 'Mixed' }, ...STYLES.filter(s => s.id === 'classic')]

/** The look a config has now. */
export function lookOf(config) {
  const used = new Set(placedCards(config).map(id => cardStyle(id, config)))
  return used.size > 1 ? 'mixed' : [...used][0] || config.style
}

// 3D cards alternate from row to row, so they spread over the profile. The tall card stays 2D.
function mix(config) {
  const base = switchStyle(config, '2d')
  const styles = {}
  base.layout.forEach((row, r) => row.cards.forEach((id, s) => { if (id && s < 2 && (r + s) % 2 === 0) styles[id] = '3d' }))
  return normalizeConfig({ ...base, styles })
}

/** Give every card a look from `LOOKS`. */
export const applyLook = (config, look) => (look === 'mixed' ? mix(config) : switchStyle(config, look))

/** Replace the layout with a ready-made one and keep every other setting. */
export function applyPreset(config, preset) {
  const next = settle({ ...config, layout: clone(preset.layout) })
  return lookOf(config) === 'mixed' && lookOf(next) !== 'mixed' ? mix(next) : next
}

/**
 * Designs that Studio saved before it offered styles were stored as classic
 * without anyone choosing that, so they open in the current default.
 */
export function upgradeSaved(input) {
  const config = normalizeConfig(input)
  return config.style === 'classic' ? switchStyle(config, '3d') : config
}
