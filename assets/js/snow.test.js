import {test} from "node:test"
import assert from "node:assert/strict"
import {createField, driftAt, resize, settle, step} from "./snow.js"

// A seeded random, so each run spawns the same flakes.
const seeded = (seed = 1) => () => {
  seed = (seed * 16807) % 2147483647
  return (seed - 1) / 2147483646
}

test("spawns the flakes above the top, spread across the whole width", () => {
  const field = createField({width: 1000, height: 600, count: 120, rand: seeded()})
  assert.equal(field.flakes.length, 120)
  assert.ok(field.flakes.every((f) => f.y < 0), "all start above the top")
  const xs = field.flakes.map((f) => f.x)
  assert.ok(Math.min(...xs) < 100 && Math.max(...xs) > 900, "they reach both edges")
})

// Runs the field for `secs` seconds at 60 frames a second.
const run = (field, secs, pointer = null) => {
  for (let i = 0; i < secs * 60; i++) step(field, 1 / 60, pointer)
  return field
}

// A field holding just the given flakes.
const fieldOf = (flakes, opts = {}) => {
  const field = createField({width: 400, height: 300, count: 0, rand: seeded(), ...opts})
  field.flakes = flakes.map((f) => ({vx: 0, vy: 0, size: 4, phase: 0, ...f}))
  return field
}

test("a flake that lands adds to the drift under it and falls again from the top", () => {
  const field = fieldOf([{x: 200, y: 280}])
  run(field, 2)
  assert.ok(driftAt(field, 200) > 0, "the drift rose where it landed")
  assert.equal(driftAt(field, 20), 0, "and nowhere far off")
  assert.equal(field.flakes.length, 1)
  assert.ok(field.flakes[0].y < 200, `back near the top, at ${field.flakes[0].y}`)
})

test("a flake blown off one side comes back on the other", () => {
  const field = fieldOf([{x: 2, y: 0, vx: -600}, {x: 398, y: 0, vx: 600}], {height: 5000})
  for (let i = 0; i < 5 * 60; i++) {
    step(field, 1 / 60)
    field.flakes.forEach((f) => assert.ok(f.x >= 0 && f.x <= 400, `x ${f.x}`))
  }
})

test("the drift grows to its cap and no higher", () => {
  const field = createField({width: 400, height: 300, count: 200, cap: 30, rand: seeded(2)})
  run(field, 120)
  const deepest = Math.max(...field.drift)
  assert.ok(deepest <= 30, `deepest ${deepest}`)
  assert.ok(deepest > 25, `but it got there: ${deepest}`)
})

test("the drift slumps: snow dropped on one spot spreads out, not up", () => {
  const drops = Array.from({length: 40}, (_, i) => ({x: 200, y: 300, phase: Math.PI / 2}))
  const field = fieldOf(drops, {height: 300})
  field.flakes.forEach((f) => (f.vx = 0))
  step(field, 1 / 60)
  const pile = Array.from(field.drift)
  for (let c = 1; c < pile.length; c++) {
    assert.ok(Math.abs(pile[c] - pile[c - 1]) <= 2.01, `step of ${pile[c] - pile[c - 1]} at ${c}`)
  }
  assert.ok(driftAt(field, 230) > 0 && driftAt(field, 170) > 0, "and wide")
})

test("a moving pointer blows the flakes near it along", () => {
  const still = run(fieldOf([{x: 200, y: 100}], {height: 5000}), 0.5)
  const blown = fieldOf([{x: 200, y: 100}], {height: 5000})
  step(blown, 1 / 60, {x: 210, y: 100, px: 180, py: 100, vx: 900, vy: 0})
  run(blown, 0.5 - 1 / 60)
  assert.ok(blown.flakes[0].x > still.flakes[0].x + 40, `${blown.flakes[0].x} vs ${still.flakes[0].x}`)
})

test("a pointer far off, or a still one, leaves the flakes be", () => {
  const still = run(fieldOf([{x: 200, y: 100}], {height: 5000}), 0.5)
  const far = run(fieldOf([{x: 200, y: 100}], {height: 5000}), 0.5, {x: 20, y: 400, vx: 900, vy: 0})
  const parked = run(fieldOf([{x: 200, y: 100}], {height: 5000}), 0.5, {x: 200, y: 100, vx: 0, vy: 0})
  assert.equal(far.flakes[0].x, still.flakes[0].x)
  assert.equal(parked.flakes[0].x, still.flakes[0].x)
})

// A field with a flat drift `depth` px deep and no flakes falling.
const drifted = (depth = 20) => {
  const field = fieldOf([])
  field.drift = new Float32Array(100).fill(depth)
  return field
}

test("a fast pointer through the drift digs a dip and throws the snow up", () => {
  const field = drifted()
  step(field, 1 / 60, {x: 210, y: 290, px: 190, py: 290, vx: 900, vy: 0})
  assert.ok(driftAt(field, 200) < 20, `dug to ${driftAt(field, 200)}`)
  assert.equal(driftAt(field, 50), 20, "and nowhere far off")
  assert.ok(field.flakes.length > 0, "a puff of snow")
  assert.ok(field.flakes.every((f) => f.vy < 0), "flies up")
})

test("a slow pointer, or one above the drift, leaves it be", () => {
  const slow = drifted()
  step(slow, 1 / 60, {x: 200, y: 290, vx: 40, vy: 0})
  const above = drifted()
  step(above, 1 / 60, {x: 200, y: 200, vx: 900, vy: 0})
  for (const field of [slow, above]) {
    assert.equal(driftAt(field, 200), 20)
    assert.equal(field.flakes.length, 0)
  }
})

test("a puff falls back into the drift and is gone, so the flakes stay as many", () => {
  const field = drifted()
  step(field, 1 / 60, {x: 210, y: 290, px: 190, py: 290, vx: 900, vy: 0})
  run(field, 10)
  assert.equal(field.flakes.length, 0)
})

test("on resize, the drift stretches to the new width and flakes stay inside it", () => {
  const field = fieldOf([{x: 390, y: 10}])
  field.drift = new Float32Array(100).map((_, c) => (c < 50 ? 10 : 0))
  resize(field, 200, 500)
  assert.equal(field.drift.length, 50)
  assert.equal(driftAt(field, 40), 10, "the deep half is still deep")
  assert.equal(driftAt(field, 160), 0, "the bare half still bare")
  assert.ok(field.flakes[0].x <= 200)
})

test("settle lays a still, soft bank of snow and stops the fall, for less motion", () => {
  const field = settle(createField({width: 1000, height: 600, count: 120, cap: 40, rand: seeded()}))
  assert.equal(field.flakes.length, 0)
  const pile = Array.from(field.drift)
  assert.ok(pile.every((d) => d > 0 && d <= 40), "snow all along, under the cap")
  for (let c = 1; c < pile.length; c++) assert.ok(Math.abs(pile[c] - pile[c - 1]) <= 2.01)
  assert.ok(Math.max(...pile) - Math.min(...pile) > 4, "rolling, not flat")
})

test("contact means contact: a pointer that passes a few px off a flake misses it", () => {
  const still = run(fieldOf([{x: 200, y: 100}], {height: 5000}), 0.5)
  const near = fieldOf([{x: 200, y: 100}], {height: 5000})
  step(near, 1 / 60, {x: 230, y: 108, px: 170, py: 108, vx: 900, vy: 0})
  run(near, 0.5 - 1 / 60)
  assert.equal(near.flakes[0].x, still.flakes[0].x)
})

test("a fast pointer just above the drift leaves it be: it must touch the snow", () => {
  const field = drifted()
  step(field, 1 / 60, {x: 210, y: 272, px: 190, py: 272, vx: 900, vy: 0})
  assert.equal(driftAt(field, 200), 20)
  assert.equal(field.flakes.length, 0)
})
