import { chromium } from 'playwright'
// slider.mjs OUT.png [DARK=1]: the Slider demo (Brightness), cropped with 48 px around it (the
// example's SCENE=slider), after an ACTION:
//   hold         press the thumb and hold it HOLD ms (default 600): the lens opens
//   drag:dx      press the thumb, glide dx px over 200 ms, hold HOLD ms
//   release:dx   the same, then let go and capture AT ms later (default 120)
const out = process.argv[2]
const browser = await chromium.launch({ args: ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist'] })
const page = await browser.newPage({ viewport: { width: 1100, height: 900 }, deviceScaleFactor: 2, colorScheme: process.env.DARK ? 'dark' : 'light' })
if (process.env.DARK) await page.addInitScript(() => { try { localStorage.setItem('theme', 'dark') } catch {} })
await page.goto('https://liquidglass.onemorethink.dev/docs/slider', { waitUntil: 'networkidle' })
await page.waitForTimeout(1500)
const f = await page.evaluate(() => { const r = document.querySelector('canvas[aria-hidden="true"]').closest('.max-w-md').getBoundingClientRect(); return [r.x, r.y, r.width, r.height] })
console.log(JSON.stringify(f))
const [x, y, w, h] = f
const clip = { x: x - 48, y: y - 48, width: w + 96, height: h + 96 }
const action = process.env.ACTION ?? ''
if (action) {
  const [kind, arg] = action.split(':')
  // The thumb: 40 % along the track (32 px in, 320 wide), the track's middle.
  const from = [x + 32 + 0.4 * 320, y + 27.5 + 33.5 / 2]
  await page.mouse.move(from[0], from[1])
  await page.waitForTimeout(200)
  await page.mouse.down()
  if (kind !== 'hold') {
    for (let i = 1; i <= 12; i++) {
      await page.mouse.move(from[0] + (+arg * i) / 12, from[1])
      await page.waitForTimeout(16)
    }
  }
  if (kind === 'release') {
    await page.waitForTimeout(100)
    await page.mouse.up()
    await page.waitForTimeout(+(process.env.AT ?? 120))
  } else await page.waitForTimeout(+(process.env.HOLD ?? 600))
}
await page.screenshot({ path: out, clip })
await browser.close()
