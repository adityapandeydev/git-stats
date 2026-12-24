import { DEFAULT_CONFIG, cardById, cardSize, compileReadme, composeGroup, normalizeConfig, rowImages, usesCells } from './profileConfig.js'
import { cardRequest } from './cardRequest.js'
import { applyLook } from './layoutOps.js'
import { renderNative } from './engine.js'
import { DEMO_DATA } from './demo.js'

function placeholder(id, config, message) {
  const { width, height } = cardSize(id, config)
  const inset = usesCells(config) ? 8.5 : 0.5
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}"><rect x="${inset}" y="${inset}" width="${width - 2 * inset}" height="${height - 2 * inset}" rx="${config.radius}" fill="#1a1b27" stroke="#30363d"/><text x="50%" y="46%" text-anchor="middle" font-family="Arial,sans-serif" font-size="14" fill="#c0caf5">${cardById(id).name}</text><text x="50%" y="58%" text-anchor="middle" font-family="Arial,sans-serif" font-size="11" fill="#7982a9">${message}</text></svg>`
}

/**
 * Render a card to SVG. Cards without profile data use the sample developer and
 * are flagged with `sample`, so the interface can say so.
 */
export function renderCard(engine, id, config, userData) {
  const sample = !userData?.available.includes(id)
  try { return { svg: renderNative(engine, cardRequest(id, config, sample ? DEMO_DATA : userData)), sample, failed: false } }
  catch { return { svg: placeholder(id, config, 'Preview unavailable'), sample: false, failed: true } }
}

/** Streak, stats and languages as one picture, to compare looks. */
export function lookImage(engine, config, look, userData) {
  const styled = applyLook(normalizeConfig({ ...config, style: '3d', styles: {}, radius: DEFAULT_CONFIG.radius, layout: [{ type: 'stack', cards: ['streak', 'stats', 'languages'] }] }), look)
  const card = id => renderCard(engine, id, styled, userData).svg
  if (usesCells(styled)) return composeGroup(styled.layout[0], card)
  // Classic cards have their own sizes; centre them in a picture of the same shape.
  const at = (id, x, y) => card(id).replace('<svg ', `<svg x="${x}" y="${y}" `)
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="-16 -84 872 556" role="img">${at('streak', 0, 0)}${at('stats', 0, 208)}${at('languages', 440, 0)}</svg>`
}

// The exported markup decides order, floats and widths; only image sources
// change, from repository paths to local SVGs.
export function profilePreview({ engine, config, userData, light = false }) {
  const failures = [], samples = []
  const render = id => {
    const { svg, sample, failed } = renderCard(engine, id, config, userData)
    if (failed) failures.push(id)
    if (sample) samples.push(id)
    return svg
  }
  const groups = usesCells(config) ? rowImages(config).flat().filter(image => image.row) : []
  const markup = compileReadme(config, file => {
    const group = groups.find(image => image.file === file)
    return `data:image/svg+xml;charset=utf-8,${encodeURIComponent(group ? composeGroup(group.row, render) : render(file))}`
  })
  const document = `<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'"><style>
html{color-scheme:${light ? 'light' : 'dark'};background:${light ? '#ffffff' : '#0d1117'}}body{margin:0;padding:24px;font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;font-size:16px;line-height:1.5;color:${light ? '#1f2328' : '#e6edf3'}}.markdown-body{overflow-wrap:break-word;display:flow-root}.markdown-body p{margin:0 0 16px}.markdown-body img{max-width:100%;box-sizing:content-box}.markdown-body img[align=right]{padding-left:20px}.markdown-body img[align=left]{padding-right:20px}
</style></head><body><article class="markdown-body">${markup}</article></body></html>`
  return { document, failures, samples }
}
