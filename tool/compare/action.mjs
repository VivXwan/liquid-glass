import { chromium } from 'playwright'
// action.mjs OUT.png [DARK=1] [NOGL=1]: the Action Button demo (480 × 200 about it), the one the
// example's SCENE=action rebuilds, after an ACTION:
//   click      press Deploy and capture AT ms later (default 700: pending)
//   hold       press Deploy and hold it HOLD ms (default 450)
//   reset      press Deploy, wait 3 s (success), press Start over, capture AT ms later
// The demo's sweep is turned off (no view transitions), as the port has none yet (step 28).
const out = process.argv[2]
const args = ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist']
if (process.env.NOGL) args.push('--disable-webgl', '--disable-webgl2')
const browser = await chromium.launch({ args })
const page = await browser.newPage({ viewport: { width: 1100, height: 900 }, deviceScaleFactor: 2, colorScheme: process.env.DARK ? 'dark' : 'light' })
if (process.env.DARK) await page.addInitScript(() => { try { localStorage.setItem('theme', 'dark') } catch {} })
await page.addInitScript(() => { delete Document.prototype.startViewTransition })
await page.goto('https://liquidglass.onemorethink.dev/docs/action-button', { waitUntil: 'networkidle' })
const info = await page.evaluate(() => {
  const b = document.querySelector('button[data-glass-host]')
  const stage = b.closest('[class*="rounded"][class*="overflow"]')
  const q = stage.getBoundingClientRect(), r = b.getBoundingClientRect()
  const over = [...document.querySelectorAll('button')].find((x) => x.textContent.trim() === 'Start over')
  const o = over.getBoundingClientRect()
  return { stage: [q.x, q.y, q.width, q.height], button: [r.x - q.x, r.y - q.y, r.width, r.height], over: [o.x - q.x, o.y - q.y, o.width, o.height], overFont: getComputedStyle(over).font }
})
console.log(JSON.stringify(info))
await page.waitForTimeout(1500)
const [sx, sy, sw, sh] = info.stage
// 480 × 200 about the demo: centred, from 50 px above the button.
const clip = { x: sx + sw / 2 - 240, y: sy + info.button[1] - 50, width: 480, height: 200 }
const [bx, by, bw, bh] = info.button
const deploy = [sx + bx + bw / 2 - 30, sy + by + bh / 2]
const action = process.env.ACTION ?? ''
if (action) {
  await page.mouse.move(deploy[0], deploy[1])
  await page.waitForTimeout(300)
  if (action === 'hold') {
    await page.mouse.down()
    await page.waitForTimeout(+(process.env.HOLD ?? 450))
  } else {
    await page.mouse.down()
    await page.mouse.up()
    if (action === 'reset') {
      await page.waitForTimeout(3000)
      const [ox, oy, ow, oh] = info.over
      await page.mouse.move(sx + ox + ow / 2, sy + oy + oh / 2)
      await page.mouse.down()
      await page.mouse.up()
    }
    await page.waitForTimeout(+(process.env.AT ?? 700))
  }
}
await page.screenshot({ path: out, clip })
await browser.close()
