// Combine 2D and 3D cards into a single image.
// node action/compose.mjs <output> <row> [<row> ...]
// A row is a comma-separated list of files: one wide card, two normal cards, or
// two normal cards and a tall one. Start a row with "left:" to put the tall card
// on the left.
import { readFileSync, writeFileSync } from 'node:fs'
import { composeRows } from '../frontend/src/services/profileConfig.js'

const [output, ...args] = process.argv.slice(2)
const rows = args.map(arg => {
  const left = arg.startsWith('left:')
  const cards = (left ? arg.slice(5) : arg).split(',').map(file => file.trim()).filter(Boolean)
  return { type: ['wide', 'pair', 'stack'][cards.length - 1], cards, side: left ? 'left' : 'right' }
})
if (!rows.length || rows.some(row => !row.type)) {
  console.error('Usage: node action/compose.mjs <output> <row> [<row> ...], where a row is 1 to 3 comma-separated files')
  process.exit(1)
}
writeFileSync(output, composeRows(rows, path => readFileSync(path, 'utf8')))
