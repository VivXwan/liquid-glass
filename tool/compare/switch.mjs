import { chromium } from 'playwright'
// switch.mjs OUT.png [DARK=1]: the Switch demo (Notifications, on), cropped with 48 px around it
// (the example's SCENE=switch), after an ACTION on the knob:
//   hold         press it and hold HOLD ms (default 600): the knob swells into the lens
//   click        click it and capture AT ms later (default 120: crossing; 1500: off)
const out = process.argv[2]
const browser = await chromium.launch({ args: ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist'] })
const page = await browser.newPage({ viewport: { width: 1100, height: 900 }, deviceScaleFactor: 2, colorScheme: process.env.DARK ? 'dark' : 'light' })
if (process.env.DARK) await page.addInitScript(() => { try { localStorage.setItem('theme', 'dark') } catch {} })
await page.goto('https://liquidglass.onemorethink.dev/docs/switch', { waitUntil: 'networkidle' })
await page.waitForTimeout(1500)
const f = await page.evaluate(() => { const r = document.querySelector('button[role="switch"]').closest('.inline-flex').getBoundingClientRect(); return [r.x, r.y, r.width, r.height] })
console.log(JSON.stringify(f))
const [x, y, w, h] = f
const clip = { x: x - 48, y: y - 48, width: w + 96, height: h + 96 }
const action = process.env.ACTION ?? ''
if (action) {
  // The knob, on: 42.9 px in, the track's middle.
  await page.mouse.move(x + 42.9, y + 18.8)
  await page.waitForTimeout(200)
  await page.mouse.down()
  if (action === 'hold') await page.waitForTimeout(+(process.env.HOLD ?? 600))
  else {
    await page.mouse.up()
    await page.waitForTimeout(+(process.env.AT ?? 120))
  }
}
await page.screenshot({ path: out, clip })
await browser.close()
