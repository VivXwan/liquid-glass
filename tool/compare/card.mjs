import { chromium } from 'playwright'
// card.mjs OUTDIR [DARK=1] [NOGL=1]: the Card demo under reduced motion (its rows of colour
// stand still), both cards and the rows behind them; prints the layout the example's
// SCENE=card rebuilds (the crop's origin is the stage's top-left).
const out = process.argv[2]
const args = ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist']
if (process.env.NOGL) args.push('--disable-webgl', '--disable-webgl2')
const browser = await chromium.launch({ args })
const page = await browser.newPage({
  viewport: { width: 1100, height: 900 },
  deviceScaleFactor: 2,
  reducedMotion: 'reduce',
  colorScheme: process.env.DARK ? 'dark' : 'light',
})
if (process.env.DARK) await page.addInitScript(() => { try { localStorage.setItem('theme', 'dark') } catch {} })
await page.goto('https://liquidglass.onemorethink.dev/docs/card', { waitUntil: 'networkidle' })
const info = await page.evaluate(() => {
  const rows = document.querySelector('[data-glass-marquee]').parentElement
  const stage = rows.parentElement
  stage.scrollIntoView({ block: 'center' })
  const s = stage.getBoundingClientRect()
  const rel = (r) => [r.x - s.x, r.y - s.y, r.width, r.height].map((v) => Math.round(v * 100) / 100)
  const cards = [...stage.querySelectorAll(':scope > [data-glass-host]')]
  const marquees = [...rows.querySelectorAll('[data-glass-marquee]')]
  return {
    stage: [s.x, s.y, s.width, s.height],
    bg: getComputedStyle(stage.closest('[class*="bg-"]') ?? document.body).backgroundColor,
    body: getComputedStyle(document.body).backgroundColor,
    rows: rel(rows.getBoundingClientRect()),
    pills: marquees.map((m) => [...m.querySelectorAll('span')].slice(0, 14).map((p) => [...rel(p.getBoundingClientRect()), getComputedStyle(p).backgroundColor])),
    transform: marquees.map((m) => getComputedStyle(m).transform),
    cards: cards.map((c) => rel(c.getBoundingClientRect())),
  }
})
console.log(JSON.stringify(info))
await page.waitForTimeout(2500)
const [x, y, w, h] = info.stage
const pre = (process.env.DARK ? 'dark-' : '') + (process.env.NOGL ? 'nogl-' : '')
await page.screenshot({ path: `${out}/${pre}web.png`, clip: { x, y, width: w, height: h } })
await browser.close()
