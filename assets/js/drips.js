// Drips off the topbar's icicles: every so often a drop forms on a random
// icicle tip, falls to the bottom of the screen and pops in a little splash.
// The maths is pure, so it runs under node tests; `startDrips` does the
// DOM work.

/**
 * Picks a random icicle tip on screen. `tips` are the tips in one tile of
 * the icicle row, `{x, y}` in px; the row repeats every `tile` px across
 * `width`.
 */
export function pickTip(tips, tile, width, rand = Math.random) {
  const all = []
  for (let k = 0; k * tile < width; k++) {
    for (const tip of tips) {
      const x = tip.x + k * tile
      if (x <= width) all.push({x, y: tip.y})
    }
  }
  return all[Math.floor(rand() * all.length)]
}

// Timings in ms, and the fall's pull in px/s².
const FORM = 900
const HANG = 400
const GRAVITY = 2200
const SQUASH = 70
const POP = 130
// The drop fades to this as it falls, so it reads as water, not ink.
const FALLEN = 0.6

/**
 * The keyframes for one drop that falls `fall` px, for the Web Animations
 * API; how long they run, and when in that the drop lands, in ms. The drop
 * swells on the tip, hangs, falls faster and faster while it fades a bit,
 * then squashes flat on the floor and pops: it bursts wide and is gone.
 */
export function dripFrames(fall) {
  const drop = Math.sqrt((2 * fall) / GRAVITY) * 1000
  const steps = [
    [0, 0, 1, "scale(0.2)", "ease-out"],
    [FORM, 0, 1, "scale(1)", "ease-in-out"],
    [HANG, 2, 1, "scale(0.9, 1.15)", "cubic-bezier(0.55, 0, 1, 1)"],
    [drop, fall, FALLEN, "scale(1, 1.2)", "ease-out"],
    [SQUASH, fall, FALLEN, "scale(1.7, 0.45)", "ease-out"],
    [POP, fall, 0, "scale(2.6, 0.15)", "linear"],
  ]
  const duration = steps.reduce((sum, [ms]) => sum + ms, 0)
  let at = 0
  const keyframes = steps.map(([ms, y, opacity, shape, easing]) => {
    at += ms
    return {offset: at / duration, transform: `translateY(${y}px) ${shape}`, opacity, easing}
  })
  return {keyframes, duration, landAt: FORM + HANG + drop}
}

// A pop throws SPRAY_MIN to SPRAY_MIN + SPRAY_SPREAD - 1 droplets up and out
// in short arcs, each over SPRAY_MS.
const SPRAY_MIN = 3
const SPRAY_SPREAD = 3
const SPRAY_MS = 420

/**
 * The splash a popping drop throws: a list of `{keyframes, duration}`, one
 * for each tiny droplet, moving from the point of impact. Each flies out to
 * one side, up and back down in an arc, and fades.
 */
export function splash(rand = Math.random) {
  const count = SPRAY_MIN + Math.floor(rand() * SPRAY_SPREAD)
  return Array.from({length: count}, (_, i) => {
    // Alternate sides, so the splash goes both ways.
    const side = i % 2 === 0 ? -1 : 1
    const out = side * (6 + rand() * 12)
    const up = 6 + rand() * 10
    const frames = [0, 0.25, 0.5, 0.75, 1].map((t) => {
      const x = +(out * t).toFixed(1)
      const y = +(-up * 4 * t * (1 - t) + 4 * t * t).toFixed(1)
      return {offset: t, transform: `translate(${x}px, ${y}px)`, opacity: t === 0 ? 0 : t < 0.5 ? FALLEN : FALLEN * 2 * (1 - t)}
    })
    return {keyframes: frames, duration: SPRAY_MS}
  })
}

/** Reads the tips the topbar lists in `data-tips`: "x:y x:y …", in px. */
export const readTips = (list) =>
  (list || "")
    .split(" ")
    .filter(Boolean)
    .map((pair) => {
      const [x, y] = pair.split(":").map(Number)
      return {x, y}
    })

// A new drop every WAIT_MIN to WAIT_MIN + WAIT_SPREAD ms, never more than
// MOST at once, and only when the floor lies at least LEAST px under the tip.
const WAIT_MIN = 1500
const WAIT_SPREAD = 4500
const MOST = 3
const LEAST = 40
// The drop's drawing: a small teardrop, round at the bottom, 7 by 10 px.
const DROP =
  '<svg viewBox="0 0 7 10" width="7" height="10"><path d="M3.5 0.8 C5 3.5 6.3 5 6.3 6.8 A2.8 2.8 0 0 1 0.7 6.8 C0.7 5 2 3.5 3.5 0.8 Z"/></svg>'

/**
 * Starts the drips. Each beat it looks for the topbar's icicles
 * (`.rg-winter[data-tips]`), so it follows live navigation and stays quiet
 * on pages with none (the admin). It drips nothing while the tab is hidden
 * or the player asks for less motion.
 */
export function startDrips(win = window) {
  const doc = win.document
  const reduce = win.matchMedia("(prefers-reduced-motion: reduce)")
  const beat = () => {
    if (!doc.hidden && !reduce.matches) drip(doc, win)
    win.setTimeout(beat, WAIT_MIN + Math.random() * WAIT_SPREAD)
  }
  win.setTimeout(beat, WAIT_MIN)
}

function drip(doc, win) {
  const winter = doc.querySelector(".rg-winter[data-tips]")
  const layer = winter?.querySelector(".rg-winter__drips")
  const ice = winter?.querySelector(".rg-winter__ice")
  if (!layer || !ice || layer.querySelectorAll(".rg-winter__drip").length >= MOST) return
  const box = ice.getBoundingClientRect()
  const tip = pickTip(readTips(winter.dataset.tips), Number(winter.dataset.tile), box.width)
  if (!tip) return
  // The drop hangs with its top just inside the tip, and lands with its
  // bottom on the floor.
  const top = box.top + tip.y - 3
  const fall = win.innerHeight - top - 10
  if (fall < LEAST) return
  const el = doc.createElement("span")
  el.className = "rg-winter__drip"
  el.innerHTML = DROP
  el.style.left = `${box.left + tip.x - 3.5}px`
  el.style.top = `${top}px`
  layer.append(el)
  const {keyframes, duration, landAt} = dripFrames(fall)
  play(el, keyframes, {duration, fill: "forwards"})
  // The splash waits, unseen, until the drop lands: its first frame is clear.
  for (const spray of splash()) {
    const bead = doc.createElement("span")
    bead.className = "rg-winter__spray"
    bead.style.left = `${box.left + tip.x - 1.5}px`
    bead.style.top = `${win.innerHeight - 3}px`
    layer.append(bead)
    play(bead, spray.keyframes, {duration: spray.duration, delay: landAt, fill: "both"})
  }
}

// Runs an animation on el, and takes el away once it ends.
function play(el, keyframes, options) {
  const gone = () => el.remove()
  el.animate(keyframes, options).finished.then(gone, gone)
}
