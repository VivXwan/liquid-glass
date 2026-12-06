import { chromium } from 'playwright'
// tabs.mjs OUT.png [DARK=1] [NOGL=1] [GROUP=Range]: the Tabs demo's control (its radiogroup
// named GROUP), cropped with 40 px around it; prints the layout the example's SCENE=tabs
// rebuilds. ACTION picks what happens before the capture:
//   hold:Label     press that option and hold it HOLD ms (default 450)
//   click:Label    click it and capture AT ms later (default 120): the lens mid-travel
//   drag:Label:dx  press it, glide dx px over 200 ms, hold HOLD ms
// FRAMES=k: with click, capture exactly k frames of 1/60 s after it (the page's animation frames
// are driven by hand from the click on: a screenshot lands too late to time it in real time).
const out = process.argv[2]
const args = ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist']
if (process.env.NOGL) args.push('--disable-webgl', '--disable-webgl2')
const browser = await chromium.launch({ args })
const page = await browser.newPage({ viewport: { width: 1100, height: 900 }, deviceScaleFactor: 2, colorScheme: process.env.DARK ? 'dark' : 'light' })
if (process.env.DARK) await page.addInitScript(() => { try { localStorage.setItem('theme', 'dark') } catch {} })
// A clock of our own for requestAnimationFrame: real frames until __manual(), then only the frames
// __frames(n) runs, each 1/60 s on.
await page.addInitScript(() => {
  const real = window.requestAnimationFrame.bind(window)
  let clock = 0, manual = false, queue = []
  window.requestAnimationFrame = (cb) => {
    if (manual) { queue.push(cb); return queue.length }
    return real(() => { clock += 1000 / 60; cb(clock) })
  }
  window.__manual = () => { manual = true }
  window.__frames = (n) => {
    for (let i = 0; i < n; i++) {
      clock += 1000 / 60
      const q = queue; queue = []
      for (const cb of q) cb(clock)
    }
  }
})
await page.goto('https://liquidglass.onemorethink.dev/docs/tabs', { waitUntil: 'networkidle' })
const group = process.env.GROUP ?? 'Range'
const info = await page.evaluate((group) => {
  const g = document.querySelector(`[role="radiogroup"][aria-label="${group}"]`)
  g.scrollIntoView({ block: 'center' })
  const r = g.getBoundingClientRect()
  const opts = [...g.querySelectorAll('[role="radio"], [role="tab"], button')].filter((o) => o.getBoundingClientRect().width > 0)
  const st = getComputedStyle(g)
  return {
    group: [r.x, r.y, r.width, r.height],
    track: st.backgroundColor,
    page: getComputedStyle(document.body).backgroundColor,
    options: opts.map((o) => {
      const b = o.getBoundingClientRect(), s = getComputedStyle(o)
      return { text: o.textContent.trim(), box: [b.x - r.x, b.y - r.y, b.width, b.height], color: s.color, font: `${s.fontWeight} ${s.fontSize}/${s.lineHeight} ${s.fontFamily.slice(0, 30)}` }
    }),
  }
}, group)
console.log(JSON.stringify(info))
await page.waitForTimeout(1500)
const [x, y, w, h] = info.group
const clip = { x: x - 40, y: y - 40, width: w + 80, height: h + 80 }
const action = process.env.ACTION ?? ''
const at = (label) => {
  const o = info.options.find((o) => o.text === label)
  return [x + o.box[0] + o.box[2] / 2, y + o.box[1] + o.box[3] / 2]
}
if (action) {
  const [kind, label, dx] = action.split(':')
  const p = at(label)
  await page.mouse.move(p[0], p[1])
  await page.waitForTimeout(300)
  if (kind === 'click' && process.env.FRAMES) {
    await page.evaluate(() => window.__manual())
    await page.waitForTimeout(100)
    await page.mouse.down()
    await page.mouse.up()
    await page.waitForTimeout(50)
    await page.evaluate((n) => window.__frames(n), +process.env.FRAMES)
    await page.waitForTimeout(200)
  } else if (kind === 'click') {
    await page.mouse.down()
    await page.mouse.up()
    await page.waitForTimeout(+(process.env.AT ?? 120))
  } else {
    await page.mouse.down()
    if (kind === 'drag') {
      await page.waitForTimeout(100)
      for (let i = 1; i <= 12; i++) {
        await page.mouse.move(p[0] + (+dx * i) / 12, p[1])
        await page.waitForTimeout(16)
      }
    }
    await page.waitForTimeout(+(process.env.HOLD ?? 450))
  }
}
await page.screenshot({ path: out, clip })
await browser.close()
