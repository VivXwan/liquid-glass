import { chromium } from 'playwright'
// slide.mjs OUT.png [DARK=1] [NOGL=1] [LABEL=Send]: the Slide to Confirm demo named LABEL (the
// compact one, by default), cropped with 48 px around it (the example's SCENE=slide), after an
// ACTION on its thumb:
//   drag:dx      press the thumb, glide dx px over 200 ms, hold HOLD ms (default 600)
//   release:dx   the same, then let go and capture AT ms later (default 120)
//   confirm      drag it to the end, let go, capture AT ms later (800: pending; 2400: success)
const out = process.argv[2]
const args = ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist']
if (process.env.NOGL) args.push('--disable-webgl', '--disable-webgl2')
const browser = await chromium.launch({ args })
const page = await browser.newPage({ viewport: { width: 1100, height: 900 }, deviceScaleFactor: 2, colorScheme: process.env.DARK ? 'dark' : 'light' })
if (process.env.DARK) await page.addInitScript(() => { try { localStorage.setItem('theme', 'dark') } catch {} })
await page.goto('https://liquidglass.onemorethink.dev/docs/slide-to-confirm', { waitUntil: 'networkidle' })
const label = process.env.LABEL ?? 'Send'
await page.evaluate((label) => document.querySelector(`[role="slider"][aria-label="${label}"]`).scrollIntoView({ block: 'center' }), label)
await page.waitForTimeout(1500)
const box = await page.evaluate((label) => { const r = document.querySelector(`[role="slider"][aria-label="${label}"]`).getBoundingClientRect(); return [r.x, r.y, r.width, r.height] }, label)
console.log(JSON.stringify(box))
const [x, y, w, h] = box
const clip = { x: x - 48, y: y - 48, width: w + 96, height: h + 96 }
const action = process.env.ACTION ?? ''
if (action) {
  const [kind, arg] = action.split(':')
  const from = [x + h / 2, y + h / 2]
  const dx = kind === 'confirm' ? w : +arg
  await page.mouse.move(from[0], from[1])
  await page.waitForTimeout(200)
  await page.mouse.down()
  for (let i = 1; i <= 12; i++) {
    await page.mouse.move(from[0] + (dx * i) / 12, from[1])
    await page.waitForTimeout(16)
  }
  if (kind === 'drag') await page.waitForTimeout(+(process.env.HOLD ?? 600))
  else {
    await page.waitForTimeout(100)
    await page.mouse.up()
    await page.waitForTimeout(+(process.env.AT ?? 120))
  }
}
await page.screenshot({ path: out, clip })
await browser.close()
