import { chromium } from 'playwright'
// badge.mjs OUTDIR: the Badge page under reduced motion (MOVE=1: running), every demo mounted;
// crops each badge's positioned parent with 30 px around (PICK=text,text: which), and prints
// where each badge lies and its colours. The example's SCENE=badge STILL=true lines up.
const out = process.argv[2]
const browser = await chromium.launch({ args: ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist'] })
const page = await browser.newPage({ viewport: { width: 1100, height: 900 }, deviceScaleFactor: 2, reducedMotion: process.env.MOVE ? 'no-preference' : 'reduce' })
await page.goto('https://liquidglass.onemorethink.dev/docs/badge', { waitUntil: 'networkidle' })
for (let y = 0; y < 9000; y += 500) { await page.evaluate((t) => window.scrollTo(0, t), y); await page.waitForTimeout(250) }
await page.evaluate(() => window.scrollTo(0, 0)); await page.waitForTimeout(500)
const hosts = await page.evaluate(() => [...document.querySelectorAll('[data-glass-host]')].map((h, i) => {
  const p = h.offsetParent, r = p.getBoundingClientRect(), b = h.getBoundingClientRect(), had = 'glassReady' in h.dataset, _ = had && delete h.dataset.glassReady, st = getComputedStyle(h), bg = st.backgroundColor, __ = had && (h.dataset.glassReady = '')
  return { i, text: h.textContent.slice(0, 20), top: r.top + scrollY, parent: [r.x, r.y + scrollY, r.width, r.height], badge: [b.x - r.x, b.y - r.y, b.width, b.height], bg, color: st.color, font: st.fontFamily.slice(0, 40), pbg: getComputedStyle(p).backgroundColor, prad: getComputedStyle(p).borderRadius, pborder: getComputedStyle(p).borderColor }
}))
console.log(JSON.stringify(hosts, null, 0))
const want = (process.env.PICK ?? 'New,Sold out').split(',')
for (const w of want) {
  const h = hosts.find((x) => x.text.startsWith(w))
  await page.evaluate((t) => window.scrollTo(0, t - 300), h.top)
  await page.waitForTimeout(2500)
  const sy = await page.evaluate(() => scrollY)
  const [x, y, ww, hh] = h.parent
  await page.screenshot({ path: `${out}/web-${w.replace(' ', '_')}.png`, clip: { x: x - 30, y: y - sy - 30, width: ww + 60, height: hh + 60 } })
}
await browser.close()
