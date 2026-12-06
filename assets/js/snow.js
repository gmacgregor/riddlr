// Falling snow for Home: pure physics, no DOM, so it runs under node tests.
// The `.Snow` hook on Home draws the flakes and the drift and feeds in the
// pointer.

const SIZE_MIN = 2
const SIZE_MAX = 6

/** Makes one flake at a random spot across the width, above the top. */
export function spawnFlake(width, rand, above = 0) {
  const size = SIZE_MIN + rand() * (SIZE_MAX - SIZE_MIN)
  return {
    x: rand() * width,
    y: -size - rand() * above,
    vx: 0,
    vy: 0,
    size,
    phase: rand() * Math.PI * 2,
  }
}

// The drift's cap, in px, when the caller gives none.
const CAP = 48

/**
 * Makes a field with `count` flakes staggered above the top, so they reach
 * the page one after another. The drift at the bottom grows to `cap` px deep
 * and no deeper.
 */
export function createField({width, height, count, cap = CAP, rand = Math.random}) {
  const flakes = Array.from({length: count}, () => spawnFlake(width, rand, height))
  return {width, height, cap, rand, flakes}
}

// The drift is a height map: how deep the snow lies in each BIN-wide column.
const BIN = 4
const cols = (width) => Math.max(1, Math.ceil(width / BIN))

// The drift array, made or remade to fit the width.
function drift(field) {
  const n = cols(field.width)
  if (field.drift?.length !== n) field.drift = new Float32Array(n)
  return field.drift
}

/**
 * Fits the field to a new size. The drift stretches to the new width, and
 * flakes keep their place inside it.
 */
export function resize(field, width, height) {
  const old = drift(field)
  field.width = width
  field.height = height
  const pile = new Float32Array(cols(width))
  for (let c = 0; c < pile.length; c++) pile[c] = old[Math.floor((c * old.length) / pile.length)]
  field.drift = pile
  for (const flake of field.flakes) flake.x = Math.min(width, flake.x)
  return field
}

const col = (field, x) => Math.min(cols(field.width) - 1, Math.max(0, Math.floor(x / BIN)))

/** How deep the drift lies at `x`, in px. */
export const driftAt = (field, x) => drift(field)[col(field, x)]

// How much snow a landed flake adds, as a share of its size, in px of depth
// over the BIN-wide columns it covers.
const DEPTH = 0.5

// The steepest the drift stands: how much deeper, in px, one column may lie
// than the next. Snow that would stand steeper rolls down.
const SLOPE = 2
const GRAIN = 0.5

// Adds `amount` px of snow at column `c`, a grain at a time. Each grain rolls
// down to the lower side until it can lie no steeper than SLOPE. Past the
// cap, it is lost.
function pour(field, c, amount) {
  const pile = drift(field)
  const last = pile.length - 1
  for (; amount > 0; amount -= GRAIN) {
    const grain = Math.min(GRAIN, amount)
    let p = c
    for (;;) {
      const left = p > 0 ? pile[p - 1] : Infinity
      const right = p < last ? pile[p + 1] : Infinity
      const low = Math.min(left, right)
      if (pile[p] + grain - low <= SLOPE) break
      p = left < right || (left === right && field.rand() < 0.5) ? p - 1 : p + 1
    }
    pile[p] = Math.min(field.cap, pile[p] + grain)
  }
}

function land(field, flake) {
  const first = col(field, flake.x - flake.size / 2)
  const last = col(field, flake.x + flake.size / 2)
  for (let c = first; c <= last; c++) pour(field, c, flake.size * DEPTH)
}

// A flake that lands comes back above the top, somewhere new.
function respawn(field, flake) {
  Object.assign(flake, spawnFlake(field.width, field.rand, 40))
}

// Falling: a flake drifts toward its top speed (bigger flakes fall faster)
// and sways side to side as it goes.
const FALL_SPEED = 30
const FALL_PER_PX = 6
const DRAG = 1.6
const SWAY = 14
const SWAY_RATE = 1.1

const fallSpeed = (flake) => FALL_SPEED + flake.size * FALL_PER_PX

// A moving pointer that touches a flake knocks it along: the flake takes
// BUMP of the pointer's speed. TOUCH px of slack round the flake's edge
// make up for a pointer sampled only once a frame.
const TOUCH = 1
const BUMP = 0.6

const moving = (pointer) => pointer && (pointer.vx !== 0 || pointer.vy !== 0)

// How far the point x, y lies from the pointer's path since its last move
// (px, py to x, y), so a quick swipe can't jump a flake between samples.
function reach(pointer, x, y) {
  const ax = pointer.px ?? pointer.x
  const ay = pointer.py ?? pointer.y
  const dx = pointer.x - ax
  const dy = pointer.y - ay
  const len = dx * dx + dy * dy
  const t = len === 0 ? 0 : Math.max(0, Math.min(1, ((x - ax) * dx + (y - ay) * dy) / len))
  return Math.hypot(x - (ax + t * dx), y - (ay + t * dy))
}

// A pointer faster than KICK px/s whose path runs into the drift digs up to
// DIG px from each column it passes through, and throws that snow up as a
// puff of flakes:
// at most PUFF a frame. A puff flake melts back into the drift where it
// lands, rather than falling again from the top.
const KICK = 80
const DIG = 6
const PUFF = 8
const LIFT = 0.3

// True when the pointer's path since its last move crosses column c at or
// below the top of the snow there.
function inSnow(field, pointer, c) {
  const ax = pointer.px ?? pointer.x
  const ay = pointer.py ?? pointer.y
  const left = c * BIN
  const right = left + BIN
  if (Math.max(ax, pointer.x) < left || Math.min(ax, pointer.x) > right) return false
  const dx = pointer.x - ax
  const t = dx === 0 ? 1 : Math.max(0, Math.min(1, (left + BIN / 2 - ax) / dx))
  return ay + t * (pointer.y - ay) >= field.height - drift(field)[c]
}

function dig(field, pointer) {
  const pile = drift(field)
  const speed = Math.hypot(pointer.vx, pointer.vy)
  const flakes = []
  let dug = 0
  for (let c = 0; c < pile.length; c++) {
    const x = (c + 0.5) * BIN
    if (pile[c] <= 0 || !inSnow(field, pointer, c)) continue
    const take = Math.min(DIG, pile[c])
    pile[c] -= take
    dug += take
    if (flakes.length < PUFF && dug >= flakes.length * DIG) {
      const flake = spawnFlake(field.width, field.rand)
      flake.x = x
      flake.y = field.height - pile[c] - flake.size
      flake.vx = pointer.vx * 0.5 + (field.rand() - 0.5) * 60
      flake.vy = -(60 + speed * LIFT * (0.5 + field.rand()))
      flake.puff = true
      flakes.push(flake)
    }
  }
  field.flakes.push(...flakes)
}

/**
 * Moves the field on by `dt` seconds. `pointer` is `{x, y, px, py, vx, vy}`
 * in px and px/s, with px, py where it was before its last move; or null.
 */
export function step(field, dt, pointer = null) {
  const pull = Math.min(1, DRAG * dt)
  const gust = moving(pointer)
  if (gust && Math.hypot(pointer.vx, pointer.vy) > KICK) dig(field, pointer)
  let melted = false
  for (const flake of field.flakes) {
    if (gust && reach(pointer, flake.x, flake.y) <= flake.size / 2 + TOUCH) {
      flake.vx += (pointer.vx - flake.vx) * BUMP
      flake.vy += (pointer.vy - flake.vy) * BUMP
    }
    flake.vy += (fallSpeed(flake) - flake.vy) * pull
    flake.vx -= flake.vx * pull
    flake.phase += SWAY_RATE * dt
    flake.x += (flake.vx + Math.sin(flake.phase) * SWAY) * dt
    flake.y += flake.vy * dt
    // The sides wrap: a flake blown off one comes back on the other.
    flake.x = ((flake.x % field.width) + field.width) % field.width
    if (flake.y >= field.height - driftAt(field, flake.x)) {
      land(field, flake)
      if (flake.puff) melted = flake.gone = true
      else respawn(field, flake)
    }
  }
  if (melted) field.flakes = field.flakes.filter((f) => !f.gone)
  return field
}

/**
 * Lays a still bank of snow, rolling gently between half and most of the
 * cap, and stops the fall: for players who ask for less motion.
 */
export function settle(field) {
  const pile = drift(field)
  const phase = field.rand() * Math.PI * 2
  for (let c = 0; c < pile.length; c++) {
    const x = c * BIN
    const roll = Math.sin(x / 140 + phase) * 0.6 + Math.sin(x / 53 + phase * 2) * 0.4
    pile[c] = field.cap * (0.65 + 0.2 * roll)
  }
  field.flakes = []
  return field
}
