import { chromium } from 'playwright'
// choice.mjs OUTDIR [DARK=1]: the Card demo with its moving rows hidden and the second card's first
// link marked a choice (data-glass-item); a press held on it, captured at rest, 60 and 450 ms in,
// and 300 ms after letting go (the example's SCENE=choice, PRESS_AT=91,137.875).
const out = process.argv[2]
const browser = await chromium.launch({ args: ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist'] })
const page = await browser.newPage({ viewport: { width: 1100, height: 900 }, deviceScaleFactor: 2, colorScheme: process.env.DARK ? 'dark' : 'light' })
if (process.env.DARK) await page.addInitScript(() => { try { localStorage.setItem('theme', 'dark') } catch {} })
await page.goto('https://liquidglass.onemorethink.dev/docs/card', { waitUntil: 'networkidle' })
const info = await page.evaluate(() => {
  const rows = document.querySelector('[data-glass-marquee]').parentElement
  rows.style.visibility = 'hidden'
  const cards = [...document.querySelectorAll('[data-glass-host]')].filter((h) => h.querySelector('a[href*="github.com/bilalgursen"]'))
  const card = cards[0]
  card.scrollIntoView({ block: 'center' })
  const a = card.querySelector('a')
  a.setAttribute('data-glass-item', '')
  a.addEventListener('click', (e) => e.preventDefault())
  const r = card.getBoundingClientRect(), l = a.getBoundingClientRect()
  return { card: [r.x, r.y, r.width, r.height], link: [l.x, l.y, l.width, l.height], bg: getComputedStyle(card.parentElement.parentElement).backgroundColor, cls: card.className, linkcls: a.className }
})
console.log(JSON.stringify(info))
await page.waitForTimeout(2500)
const [x, y, w, h] = info.card
const clip0 = { x: x - 40, y: y - 40, width: w + 80, height: h + 90 }
const clip = clip0
const pre = process.env.DARK ? "dark-" : ""
await page.screenshot({ path: `${out}/${pre}web-rest.png`, clip })
const at = [info.link[0] + 30, info.link[1] + info.link[3] / 2]
await page.mouse.move(at[0], at[1])
await page.waitForTimeout(300)
await page.mouse.down()
await page.waitForTimeout(60)
await page.screenshot({ path: `${out}/${pre}web-60.png`, clip })
await page.waitForTimeout(390)
await page.screenshot({ path: `${out}/${pre}web-450.png`, clip })
await page.mouse.up()
await page.waitForTimeout(300)
await page.screenshot({ path: `${out}/${pre}web-up300.png`, clip })
await browser.close()
