// Combine two stacked cards and one tall card into a single image.
// node action/compose.mjs <output> <top> <bottom> <tall> [left|right]
// The last argument says where the tall card goes (default: right).
import { readFileSync, writeFileSync } from 'node:fs'
import { composeGroup } from '../frontend/src/services/profileConfig.js'

const [output, top, bottom, tall, side = 'right'] = process.argv.slice(2)
if (!tall || !['left', 'right'].includes(side)) {
  console.error('Usage: node action/compose.mjs <output> <top> <bottom> <tall> [left|right]')
  process.exit(1)
}
writeFileSync(output, composeGroup({ cards: [top, bottom, tall], side }, path => readFileSync(path, 'utf8')))
