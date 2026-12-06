import { chromium } from 'playwright'
// crop.mjs URL OUT x y w h [press-index]
const [url, out, x, y, w, h, press] = process.argv.slice(2)
const browser = await chromium.launch({ args: ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist'] })
const page = await browser.newPage({ viewport: { width: 1100, height: 900 }, deviceScaleFactor: 2 })
await page.goto(url, { waitUntil: 'networkidle' })
await page.evaluate((top) => window.scrollTo(0, top - 200), +y)
await page.waitForTimeout(2000)
// EVAL='js': run it on the page first (to change the demo, say), then wait for the glass to follow.
if (process.env.EVAL) {
  await page.evaluate(process.env.EVAL)
  await page.waitForTimeout(+(process.env.EVAL_WAIT ?? 1000))
}
// HOVER='text': rest the pointer on the glass whose text contains it, for HOVER_WAIT ms (default 2500).
if (process.env.HOVER !== undefined) {
  const r = await page.evaluate((t) => { const b = [...document.querySelectorAll('[data-glass-host]')].find((b) => b.textContent.includes(t)).getBoundingClientRect(); return [b.x + b.width / 2, b.y + b.height / 2] }, process.env.HOVER)
  await page.mouse.move(r[0], r[1])
  await page.waitForTimeout(+(process.env.HOVER_WAIT ?? 2500))
}
// SETTLE=1: resize the viewport by a pixel and back, then wait, so every glass re-reads its
// surroundings once all of it has drawn (the original retakes the rim's picture only then).
if (process.env.SETTLE) {
  await page.setViewportSize({ width: 1101, height: 900 })
  await page.waitForTimeout(300)
  await page.setViewportSize({ width: 1100, height: 900 })
  await page.waitForTimeout(3000)
}
if (press !== undefined) {
  const r = await page.evaluate((i) => { const b = document.querySelectorAll('[data-glass-host]')[i].getBoundingClientRect(); return [b.x + b.width / 2, b.y + b.height / 2] }, +press)
  await page.mouse.move(r[0], r[1])
  await page.mouse.down()
  await page.waitForTimeout(450)
}
const sy = await page.evaluate(() => scrollY)
console.log('ready', await page.evaluate(() => document.querySelectorAll('[data-glass-ready]').length))
await page.screenshot({ path: out, clip: { x: +x, y: +y - sy, width: +w, height: +h } })
await browser.close()
