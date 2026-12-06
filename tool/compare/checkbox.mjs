import { chromium } from 'playwright'
// checkbox.mjs OUT.png [DARK=1]: the Checkbox demo (Remember this device, checked; Circle), cropped
// with 48 px around it (the example's SCENE=checkbox), after an ACTION on the first box:
//   hold         press it and hold HOLD ms (default 600): the cap swells
//   click        click it and capture AT ms later (default 1500: unchecked)
//   circle       click the circle and capture AT ms later (checked)
const out = process.argv[2]
const browser = await chromium.launch({ args: ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist'] })
const page = await browser.newPage({ viewport: { width: 1100, height: 900 }, deviceScaleFactor: 2, colorScheme: process.env.DARK ? 'dark' : 'light' })
if (process.env.DARK) await page.addInitScript(() => { try { localStorage.setItem('theme', 'dark') } catch {} })
await page.goto('https://liquidglass.onemorethink.dev/docs/checkbox', { waitUntil: 'networkidle' })
await page.waitForTimeout(1500)
const boxes = await page.evaluate(() => [...document.querySelectorAll('button[role="checkbox"]')].slice(0, 2).map((b) => { const r = b.getBoundingClientRect(); return [r.x, r.y, r.width, r.height] }))
const f = await page.evaluate(() => { const r = document.querySelector('button[role="checkbox"]').closest('.flex-col').getBoundingClientRect(); return [r.x, r.y, r.width, r.height] })
console.log(JSON.stringify({ f, boxes }))
const [x, y, w, h] = f
const clip = { x: x - 48, y: y - 48, width: w + 96, height: h + 96 }
const action = process.env.ACTION ?? ''
if (action) {
  const [bx, by, bw, bh] = boxes[action === 'circle' ? 1 : 0]
  await page.mouse.move(bx + bw / 2, by + bh / 2)
  await page.waitForTimeout(200)
  await page.mouse.down()
  if (action === 'hold') await page.waitForTimeout(+(process.env.HOLD ?? 600))
  else {
    await page.mouse.up()
    await page.waitForTimeout(+(process.env.AT ?? 1500))
  }
}
await page.screenshot({ path: out, clip })
await browser.close()
