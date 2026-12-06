import { chromium } from 'playwright'
// crop.mjs URL OUT x y w h [press-index]
const [url, out, x, y, w, h, press] = process.argv.slice(2)
// NOGL=1: no WebGL, so the site shows its plain CSS look (the example's PLAIN=true).
const browser = await chromium.launch({ args: ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist', ...(process.env.NOGL ? ['--disable-webgl', '--disable-webgl2'] : [])] })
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
// press-index: the glass host to hold a press on, by its index or by its text. DRAG='dx,dy' then
// glides the pointer that far over 200 ms and holds it there DRAG_HOLD ms (default 450);
// LET_GO=ms then lets go and waits that long. (The same as the example's PRESS, DRAG, DRAG_HOLD, LET_GO.)
if (press !== undefined) {
  const r = await page.evaluate((p) => {
    const hosts = [...document.querySelectorAll('[data-glass-host]')]
    const host = /^\d+$/.test(p) ? hosts[+p] : hosts.filter((h) => h.textContent.trim() === p).sort((a, b) => Math.abs(a.getBoundingClientRect().top) - Math.abs(b.getBoundingClientRect().top))[0]
    const b = host.getBoundingClientRect()
    return [b.x + b.width / 2, b.y + b.height / 2]
  }, press)
  await page.mouse.move(r[0], r[1])
  await page.waitForTimeout(300)
  await page.mouse.down()
  let now = r
  if (process.env.DRAG) {
    const [dx, dy] = process.env.DRAG.split(',').map(Number)
    await page.waitForTimeout(100)
    for (let i = 1; i <= 12; i++) {
      now = [r[0] + (dx * i) / 12, r[1] + (dy * i) / 12]
      await page.mouse.move(now[0], now[1])
      await page.waitForTimeout(16)
    }
    await page.waitForTimeout(+(process.env.DRAG_HOLD ?? 450))
  } else {
    await page.waitForTimeout(450)
  }
  if (process.env.LET_GO !== undefined) {
    await page.mouse.up()
    await page.waitForTimeout(+process.env.LET_GO)
  }
}
const sy = await page.evaluate(() => scrollY)
console.log('ready', await page.evaluate(() => document.querySelectorAll('[data-glass-ready]').length))
await page.screenshot({ path: out, clip: { x: +x, y: +y - sy, width: +w, height: +h } })
await browser.close()
