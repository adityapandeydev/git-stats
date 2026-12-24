import { test } from 'node:test'
import assert from 'node:assert/strict'
import { DEFAULT_CONFIG, MARKER_END, MARKER_START, cardArgs, cardSize, compileReadme, compileWorkflow, composeGroup, composeRows, rowImages, languagesMinHeight, normalizeConfig, placedCards, publishLinks, slotAccepts, updateReadmeSection, validUsername } from '../src/services/profileConfig.js'

const config = (layout, options = {}, rest = { style: 'classic', radius: 4.5 }) => normalizeConfig({ ...DEFAULT_CONFIG, ...rest, layout, options: { ...DEFAULT_CONFIG.options, ...options } })
const classicLayout = [{ type: 'stack', cards: ['streak', 'stats', 'languages'] }, { type: 'pair', cards: ['radar', 'rhythm'] }, { type: 'wide', cards: ['milestones'] }]
const solid = (layout, rest = {}) => config(layout, {}, { style: '3d', ...rest })

test('slot rules keep languages in the tall slot and wide rows for wide cards', () => {
  assert.equal(slotAccepts('stack', 2, 'languages'), true)
  assert.equal(slotAccepts('stack', 2, 'stats'), false)
  assert.equal(slotAccepts('pair', 0, 'languages'), false)
  assert.equal(slotAccepts('wide', 0, 'milestones'), true)
  assert.equal(slotAccepts('wide', 0, 'stats'), false)
  assert.equal(slotAccepts('pair', 1, 'nope'), false)
})

test('normalizing drops duplicates, unknown rows and misplaced cards', () => {
  const c = config([{ type: 'pair', cards: ['stats', 'stats'] }, { type: 'grid', cards: ['radar'] }, { type: 'wide', cards: ['velocity'] }, { type: 'stack', cards: ['radar', null, 'languages'] }])
  assert.deepEqual(c.layout, [{ type: 'pair', cards: ['stats', null] }, { type: 'wide', cards: [null] }, { type: 'stack', cards: ['radar', null, 'languages'] }])
  assert.deepEqual(placedCards(c), ['stats', 'radar', 'languages'])
  assert.equal(normalizeConfig({ theme: 'missing' }).theme, 'tokyonight')
  assert.equal(normalizeConfig({ options: { languagesCount: 99, timezone: 40 } }).options.languagesCount, 18)
  assert.equal(normalizeConfig({ options: { timezone: 40 } }).options.timezone, 14)
})

test('filters cannot inject workflow expressions or new lines', () => {
  assert.throws(() => normalizeConfig({ options: { hideLanguages: '${{ secrets.X }}' } }), /single comma-separated line/)
  assert.throws(() => normalizeConfig({ options: { excludeRepos: 'a\nb' } }), /single comma-separated line/)
})

test('README rows use percentage widths so they never wrap', () => {
  const html = compileReadme(config(classicLayout))
  assert.match(html, /<img src="gitstats\/languages.svg" width="43%" alt="Top languages" align="right" \/>/)
  assert.match(html, /<img src="gitstats\/streak.svg" width="50%"[^>]*\/>\n  <br\/>\n  <img src="gitstats\/stats.svg" width="50%"/)
  assert.match(html, /radar.svg" width="49%"[\s\S]*rhythm.svg" width="49%"/)
  assert.match(html, /milestones.svg" width="100%"/)
  assert.doesNotMatch(html, /width="\d+"/)
  assert.equal(compileReadme(config([{ type: 'pair', cards: [null, null] }])), '')
})

test('languages card in a stack is as tall as the two stacked cards', () => {
  const stacked = cardSize('languages', config(classicLayout, { languagesCount: 8 }))
  // 43% × height / 400 ≈ 2 × 50% × 180 / 424
  assert.ok(Math.abs(0.43 * stacked.height / 400 - 180 / 424) < 0.01)
  assert.equal(cardSize('languages', config([{ type: 'stack', cards: [null, null, 'languages'] }], { languagesCount: 18 })).height, 396)
  assert.ok(languagesMinHeight(18) <= 396)
  // GitHub pads the aligned image by 20px; both columns must still fit a phone.
  for (const width of [320, 375, 830]) assert.ok(width * 0.43 + 20 + width * 0.5 <= width)
  assert.equal(cardSize('milestones', config(classicLayout)).width, 840)
  assert.equal(cardSize('radar', config(classicLayout)).width, 424)
})

test('README section is replaced in place or appended once', () => {
  const first = updateReadmeSection('# Hello\n\nIntro\n', 'A')
  assert.equal(first, `# Hello\n\nIntro\n\n${MARKER_START}\nA\n${MARKER_END}\n`)
  const second = updateReadmeSection(`${first}\nFooter\n`, 'B')
  assert.equal(second, `# Hello\n\nIntro\n\n${MARKER_START}\nB\n${MARKER_END}\n\nFooter\n`)
  assert.equal(updateReadmeSection('', 'C'), `${MARKER_START}\nC\n${MARKER_END}\n`)
})

test('CLI arguments carry every option to the right card', () => {
  const c = config(classicLayout, { hideLanguages: 'HTML, CSS', excludeRepos: 'dotfiles', timezone: -3.5, sparkline: false, timeframe: 'this-year', languagesCount: 8 })
  const args = id => cardArgs(id, c, { username: 'octocat', output: `gitstats/${id}.svg` })
  assert.deepEqual(args('languages').slice(0, 2), ['--generate', '--username=octocat'])
  assert.ok(args('languages').includes('--hide=HTML, CSS') && args('languages').includes('--langs-count=8'))
  assert.ok(args('radar').includes('--hide=HTML, CSS') && args('radar').includes('--exclude-repo=dotfiles'))
  assert.ok(!args('stats').some(a => a.startsWith('--hide')))
  assert.ok(args('rhythm').includes('--tz=-3.5'))
  assert.ok(args('streak').includes('--show-sparkline=false'))
  assert.ok(args('stats').includes('--timeframe=this-year'))
  assert.ok(args('milestones').includes('--card-width=840'))
  assert.equal(args('stats').at(-1), '--output=gitstats/stats.svg')
})

test('workflow embeds the config and only references the GH_TOKEN secret', () => {
  const c = config(classicLayout)
  const yaml = compileWorkflow(c)
  assert.match(yaml, /uses: adityapandeydev\/git-stats@/)
  assert.match(yaml, /permissions:\n {2}contents: write/)
  assert.match(yaml, /token: \$\{\{ secrets.GH_TOKEN \}\}/)
  assert.equal((yaml.match(/\$\{\{/g) || []).length, 1)
  const json = yaml.slice(yaml.indexOf('config: |') + 'config: |'.length)
  assert.deepEqual(JSON.parse(json), c)
})

test('usernames are validated and publish links are pre-filled', () => {
  assert.ok(validUsername('octo-cat'))
  assert.ok(!validUsername('-bad') && !validUsername('a'.repeat(40)) && !validUsername('a/b'))
  const links = publishLinks('octocat', 'name: x')
  assert.equal(links.repo, 'https://github.com/octocat/octocat')
  assert.match(links.newWorkflow, /\/octocat\/octocat\/new\/HEAD\?filename=\.github%2Fworkflows%2Fgitstats\.yml&value=name%3A%20x$/)
  assert.equal(links.rawCard('stats'), 'https://raw.githubusercontent.com/octocat/octocat/HEAD/gitstats/stats.svg')
})

test('configs from before styles existed stay classic', () => {
  const old = normalizeConfig({ version: 1, theme: 'nord', layout: classicLayout })
  assert.equal(old.style, 'classic')
  assert.equal(old.radius, 4.5)
  assert.ok(!cardArgs('stats', old, { username: 'a', output: 'x' }).some(a => a.startsWith('--style')))
  assert.equal(normalizeConfig(DEFAULT_CONFIG).style, '3d')
  assert.equal(placedCards(normalizeConfig(DEFAULT_CONFIG)).length, 7)
})

test('2D and 3D cards can sit in any normal slot, languages included', () => {
  for (const style of ['2d', '3d']) {
    assert.ok(slotAccepts('pair', 0, 'languages', style) && slotAccepts('stack', 1, 'languages', style))
    assert.ok(slotAccepts('wide', 0, 'radar', style) && !slotAccepts('wide', 0, 'stats', style))
    assert.ok(!slotAccepts('stack', 2, 'stats', style))
  }
})

test('every 2D and 3D row fills the same width without gaps', () => {
  const c = solid([{ type: 'stack', side: 'left', cards: ['streak', 'stats', 'languages'] }, { type: 'pair', cards: ['radar', 'rhythm'] }, { type: 'wide', cards: ['milestones'] }])
  const html = compileReadme(c)
  assert.match(html, /<img src="gitstats\/group-1.svg" width="100%" align="top" alt="Top languages, Contribution streak, Developer stats" \/><br\/>/)
  assert.match(html, /radar.svg" width="50%"[^>]*\/><img src="gitstats\/rhythm.svg" width="50%"/)
  assert.doesNotMatch(html, /align="(left|right)"/)
  // Heights at full width: two cells, then one, then one.
  const heights = rowImages(c).map(images => images.map(i => i.row ? 632 / 992 : cardSize(i.cards[0], c).height / cardSize(i.cards[0], c).width * parseFloat(i.width) / 100))
  for (const row of heights) assert.ok(row.every(h => h === row[0]))
  assert.deepEqual(heights.map(row => Math.round(row[0] * 992)), [632, 316, 316])
  assert.ok(cardArgs('languages', c, { username: 'a', output: 'x' }).includes('--size=tall'))
  assert.ok(cardArgs('milestones', c, { username: 'a', output: 'x' }).includes('--size=wide'))
})

test('an unfinished three-card row becomes a pair instead of leaving a hole', () => {
  const c = solid([{ type: 'stack', cards: ['streak', null, 'languages'] }])
  assert.deepEqual(rowImages(c)[0].map(i => [i.file, i.width]), [['streak', '50%'], ['languages', '50%']])
  assert.deepEqual(cardSize('languages', c), { width: 496, height: 316 })
})

test('a combined image puts languages on the chosen side', () => {
  const svg = id => `<svg xmlns="x" data-id="${id}"></svg>`
  const cards = ['streak', 'stats', 'languages']
  assert.match(composeGroup({ cards }, svg), /<svg x="0" y="0" [^>]*streak.*<svg x="0" y="316" [^>]*stats.*<svg x="496" y="0" [^>]*languages/)
  const profile = composeRows([{ type: 'stack', cards }, { type: 'pair', cards: ['rhythm', 'velocity'] }, { type: 'wide', cards: ['radar'] }], id => `<svg id="${id}"></svg>`)
  assert.match(profile, /viewBox="0 0 992 1264"/)
  assert.match(profile, /x="0" y="632" id="rhythm".*x="496" y="632" id="velocity".*x="0" y="948" id="radar"/)
  assert.match(composeGroup({ cards, side: 'left' }, svg), /<svg x="496" y="0" [^>]*streak.*<svg x="496" y="316" [^>]*stats.*<svg x="0" y="0" [^>]*languages/)
})

test('single cards can use the other style', () => {
  const c = solid(classicLayout, { styles: { stats: '2d', streak: '3d', radar: 'classic' } })
  assert.deepEqual(c.styles, { stats: '2d' })
  assert.ok(cardArgs('stats', c, { username: 'a', output: 'x' }).includes('--style=2d'))
  assert.ok(cardArgs('streak', c, { username: 'a', output: 'x' }).includes('--style=3d'))
})
