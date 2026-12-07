import { chromium } from 'playwright'
// popup.mjs DOC OUT_PREFIX [TRIGGER_INDEX]: the first demo of a docs page. Captures the demo at rest,
// then clicks the trigger (index among [data-glass-host] with aria-haspopup / aria-expanded) and
// captures at each AT (ms, comma list). Prints the trigger's and the content's boxes and styles.
const [doc, out, idx = '0'] = process.argv.slice(2)
const browser = await chromium.launch({ args: ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist'] })
const page = await browser.newPage({ viewport: { width: 1100, height: 900 }, deviceScaleFactor: 2, colorScheme: process.env.DARK ? 'dark' : 'light' })
if (process.env.DARK) await page.addInitScript(() => { try { localStorage.setItem('theme', 'dark') } catch {} })
await page.goto(`https://liquidglass.onemorethink.dev/docs/${doc}`, { waitUntil: 'networkidle' })
await page.waitForTimeout(1500)
const sel = process.env.SEL ?? '[data-glass-host], [data-glass-anchor]'
const info = await page.evaluate(([sel, idx]) => {
  const t = [...document.querySelectorAll(sel)][+idx]
  t.scrollIntoView({ block: 'center' })
  const r = t.getBoundingClientRect()
  const cs = getComputedStyle(t)
  return { r: [r.x, r.y, r.width, r.height], text: t.textContent, font: cs.font, pad: cs.padding, bg: cs.backgroundColor, border: cs.border }
}, [sel, idx])
await page.waitForTimeout(800)
const t = await page.evaluate(([sel, idx]) => { const r = [...document.querySelectorAll(sel)][+idx].getBoundingClientRect(); return [r.x, r.y, r.width, r.height] }, [sel, idx])
console.log(JSON.stringify(info), JSON.stringify(t))
const W = +(process.env.W ?? 420), H = +(process.env.H ?? 420)
const clip = { x: t[0] + t[2] / 2 - W / 2 + +(process.env.DX ?? 0), y: t[1] - +(process.env.ABOVE ?? 60), width: W, height: H }
console.log('clip', JSON.stringify(clip))
await page.screenshot({ path: `${out}-rest.png`, clip })
await page.mouse.move(t[0] + t[2] / 2, t[1] + t[3] / 2)
await page.waitForTimeout(300)
const t0 = Date.now()
await page.mouse.down(); await page.waitForTimeout(+(process.env.HOLD ?? 60)); await page.mouse.up()
await page.mouse.move(t[0] + t[2] / 2, t[1] - 200)
let last = 0
for (const at of (process.env.AT ?? '1500').split(',').map(Number)) {
  const wait = at - (Date.now() - t0); if (wait > 0) await page.waitForTimeout(wait)
  await page.screenshot({ path: `${out}-${at}.png`, clip })
  last = at
}
if (process.env.PICK) {
  const r = await page.evaluate((text) => { const e = [...document.querySelectorAll('[role=option],[role=menuitem],[data-glass-item],button')].find((x) => x.textContent.trim() === text); const b = e.getBoundingClientRect(); return [b.x, b.y, b.width, b.height] }, process.env.PICK)
  await page.mouse.move(r[0] + r[2] / 2, r[1] + r[3] / 2); await page.waitForTimeout(250)
  const p0 = Date.now(); await page.mouse.down(); await page.waitForTimeout(60); await page.mouse.up()
  for (const at of (process.env.PICK_AT ?? '1000').split(',').map(Number)) {
    const wait = at - (Date.now() - p0); if (wait > 0) await page.waitForTimeout(wait)
    await page.screenshot({ path: `${out}-pick${at}.png`, clip })
  }
}
const content = await page.evaluate(() => {
  const c = document.querySelector('[data-glass-popup][data-open], [data-glass-popup]')
  if (!c) return null
  const r = c.getBoundingClientRect(); const cs = getComputedStyle(c)
  const items = [...c.querySelectorAll('[role=option],[role=menuitem],[role=menuitemcheckbox],[role=menuitemradio],[data-glass-item]')].map((i) => { const b = i.getBoundingClientRect(); const s = getComputedStyle(i); return [i.textContent, b.x, b.y, b.width, b.height, s.font, s.color, s.padding] })
  return { r: [r.x, r.y, r.width, r.height], pad: cs.padding, radius: cs.borderTopLeftRadius, items }
})
console.log(JSON.stringify(content, null, 0))
await browser.close()
